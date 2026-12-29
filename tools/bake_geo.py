"""Bakes OpenStreetMap + SRTM data into the files the game reads (data/).

World frame: metres, x = east, z = south, y = 0 at the river surface.
Usage: python3 bake_geo.py <folder with base.json, bld.json, dem/>
"""
import json, math, struct, sys, os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve
from shapely.geometry import LineString, Polygon, Point, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
os.makedirs(OUT, exist_ok=True)
LON0, LAT0 = 15.305, -4.290
KX, KZ = 111320 * math.cos(math.radians(LAT0)), 110574.0
X = lambda lon: (lon - LON0) * KX
Z = lambda lat: -(lat - LAT0) * KZ
W, H = 8192, 6144          # detailed zone, metres
CELL = 4                   # metres per height sample
OW, OH, OCELL = 16384, 12288, 32  # outer ring: horizon only
rng = np.random.default_rng(243)

base = json.load(open(f'{SRC}/geo/base.json'))['elements']
blds = json.load(open(f'{SRC}/geo/bld.json'))['elements']
pts = lambda g: [(X(p['lon']), Z(p['lat'])) for p in g if p]

# --- River polygon -------------------------------------------------------
frame = box(X(15.241), Z(-4.241), X(15.379), Z(-4.344))
pool = next(e for e in base if e['id'] == 8561)
lines = [LineString(pts(m['geometry'])) for m in pool['members'] if len(pts(m.get('geometry') or [])) > 1]
net = unary_union([l.intersection(frame) for l in lines] + [frame.exterior])
faces = list(polygonize(net))
mid = Point(X(15.305), Z(-4.286))
river = next(f for f in faces if f.contains(mid))
print('river km2', river.area / 1e6, 'islands', len(river.interiors))

wet = []
for e in base:
    if e.get('tags', {}).get('natural') == 'wetland':
        ls = [e['geometry']] if e['type'] == 'way' else [m['geometry'] for m in e['members'] if m.get('geometry') and m['role'] == 'outer']
        ls = [LineString(pts(g)) for g in ls if len(pts(g)) > 1]
        wet += list(polygonize(unary_union(ls))) if ls else []

def raster(polys, w, h, cell, ss=1, value=1):
    im = Image.new('L', (w // cell * ss, h // cell * ss), 0)
    d = ImageDraw.Draw(im)
    f = lambda c: [((x + w / 2) / cell * ss, (z + h / 2) / cell * ss) for x, z in c]
    for p in polys:
        if p.is_empty: continue
        d.polygon(f(p.exterior.coords), fill=value)
        for i in p.interiors: d.polygon(f(i.coords), fill=0)
    return np.array(im)

def signed(w, h, cell, ss):
    """Distance to the shoreline in metres: positive on land."""
    m = raster([river], w, h, cell, ss) > 0
    # outside the known frame the river simply goes on
    s = (nd.distance_transform_edt(~m) - nd.distance_transform_edt(m)) * cell / ss
    s = nd.gaussian_filter(s, ss * 0.7)
    return s.reshape(h // cell, ss, w // cell, ss).mean((1, 3))

# --- Elevation -----------------------------------------------------------
n = 2 ** 14
tx = lambda lon: (lon + 180) / 360 * n
ty = lambda lat: (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
names = [tuple(map(int, f[:-4].split('_'))) for f in os.listdir(f'{SRC}/dem')]
x0, y0 = min(a for a, _ in names), min(b for _, b in names)
nx, ny = max(a for a, _ in names) - x0 + 1, max(b for _, b in names) - y0 + 1
dem = np.zeros((ny * 256, nx * 256), np.float32)
for a, b in names:
    r = np.array(Image.open(f'{SRC}/dem/{a}_{b}.png').convert('RGB')).astype(np.float32)
    dem[(b - y0) * 256:(b - y0 + 1) * 256, (a - x0) * 256:(a - x0 + 1) * 256] = r[..., 0] * 256 + r[..., 1] + r[..., 2] / 256 - 32768

def elevation(w, h, cell):
    xs = (np.arange(w // cell) + .5) * cell - w / 2
    zs = (np.arange(h // cell) + .5) * cell - h / 2
    u = [(tx(LON0 + x / KX) - x0) * 256 for x in xs]
    v = [(ty(LAT0 - z / KZ) - y0) * 256 for z in zs]
    vv, uu = np.meshgrid(v, u, indexing='ij')
    return nd.map_coordinates(nd.gaussian_filter(dem, 1.6), [vv, uu], order=1, mode='nearest'), xs, zs

def noise(shape, cell, scale, seed, octaves=4):
    r = np.random.default_rng(seed); out = np.zeros(shape)
    for o in range(octaves):
        s = scale / 2 ** o / cell
        g = r.standard_normal((int(shape[0] / s) + 4, int(shape[1] / s) + 4))
        yy, xx = np.meshgrid(np.arange(shape[0]) / s, np.arange(shape[1]) / s, indexing='ij')
        out += nd.map_coordinates(g, [yy, xx], order=3, mode='wrap') / 2 ** o
    return out / out.std()

def height(w, h, cell, ss):
    s = signed(w, h, cell, ss)
    e, xs, zs = elevation(w, h, cell)
    level = np.median(e[s < -150])
    e = np.maximum(e - level, 0)
    wm = nd.gaussian_filter(raster(wet, w, h, cell).astype(float), max(1, 8 / cell))
    nz = noise(s.shape, cell, 90, 5)
    # Banks: a muddy foot, then the slope up to the measured ground.
    land = 0.10 * np.minimum(s, 9) + np.clip((s - 9) / 26, 0, 1) ** 1.2 * np.maximum(e - 0.9, 1.5 + 0.35 * nz)
    marsh = 0.12 + 0.035 * np.minimum(s, 14) + 0.12 * nz
    land = land * (1 - wm) + marsh * wm
    # The bed: a shelf of silt, then the channel. No public sounding exists: plausible, not measured.
    d = np.maximum(-s, 0)
    shoal = noise(s.shape, cell, 700, 9, 3)
    bed = -(0.09 * np.minimum(d, 22) + 9.5 * (1 - np.exp(-np.maximum(d - 14, 0) / 130)) * (1 + 0.28 * shoal.clip(-1.6, 1.6)))
    bed = np.minimum(bed, -0.09 * np.minimum(d, 22))
    return np.where(s > 0, land, bed).astype(np.float32), s.astype(np.float32), wm, level

hi, sd, wm, level = height(W, H, CELL, 2)
print('river level m', level, 'max', hi.max(), 'min', hi.min())
ho, sdo, wmo, _ = height(OW, OH, OCELL, 4)
hi.astype('<f2').tofile(f'{OUT}/height.bin')
ho.astype('<f2').tofile(f'{OUT}/height_far.bin')

# --- Current: depth-averaged potential flow, scaled to the river's discharge ---
g = 32
dep = np.maximum(-ho, 0); wat = dep > 0.3
lab, k = nd.label(wat); wat = lab == np.bincount(lab[lab > 0]).argmax()
hh, ww = wat.shape
xs = (np.arange(ww) + .5) * g - OW / 2; zs = (np.arange(hh) + .5) * g - OH / 2
inside = (xs[None] > frame.bounds[0] + g) & (xs[None] < frame.bounds[2] - g) & (zs[:, None] > frame.bounds[1] + g) & (zs[:, None] < frame.bounds[3] - g)
wat &= inside
cond = np.where(wat, dep ** (5 / 3), 0)
idx = -np.ones(wat.shape, int); idx[wat] = np.arange(wat.sum())
fix = {}
ei = np.where(inside.any(0))[0]; zi = np.where(inside.any(1))[0]
for j in range(hh):
    if wat[j, ei[0]]: fix[idx[j, ei[0]]] = 0.0
    if wat[j, ei[-1]]: fix[idx[j, ei[-1]]] = 1.0
for i in range(ww):
    if wat[zi[0], i] and xs[i] > X(15.29): fix[idx[zi[0], i]] = 1.0
r, c, v = [], [], []; N = wat.sum(); diag = np.zeros(N); b = np.zeros(N)
for dj, di in ((0, 1), (1, 0)):
    a = (slice(0, hh - dj), slice(0, ww - di)); q = (slice(dj, hh), slice(di, ww))
    both = wat[a] & wat[q]
    ia, ib = idx[a][both], idx[q][both]
    k = 2 * cond[a][both] * cond[q][both] / (cond[a][both] + cond[q][both])
    r += [ia, ib]; c += [ib, ia]; v += [-k, -k]
    np.add.at(diag, ia, k); np.add.at(diag, ib, k)
r = np.concatenate(r); c = np.concatenate(c); v = np.concatenate(v)
isfix = np.zeros(N, bool); fk = np.array(list(fix)); isfix[fk] = True; b[fk] = list(fix.values())
keep = ~isfix[r]
A = coo_matrix((np.r_[v[keep], np.where(isfix, 1, diag)], (np.r_[r[keep], np.arange(N)], np.r_[c[keep], np.arange(N)]))).tocsc()
phi = np.zeros(wat.shape); phi[wat] = spsolve(A, b)
phi_f = nd.distance_transform_edt(~wat, return_distances=False, return_indices=True); phi = phi[tuple(phi_f)]
gz, gx = np.gradient(phi, g)
u = -gx * np.maximum(dep, .2) ** (2 / 3) * wat; w_ = -gz * np.maximum(dep, .2) ** (2 / 3) * wat
sec = np.abs(xs - X(15.300)).argmin()
Q = (np.abs(u[:, sec]) * dep[:, sec]).sum() * g
f = 38000 / Q  # mean discharge near 41 000 m3/s; a calm-season value
u, w_ = nd.gaussian_filter(u * f, .8), nd.gaussian_filter(w_ * f, .8)
sp = np.hypot(u, w_); lim = np.minimum(sp, 2.2) / np.maximum(sp, 1e-6); u *= lim; w_ *= lim
print('current median', np.median(sp[wat]), 'p95', np.percentile(sp[wat], 95))
np.stack([u, w_], -1).astype('<f2').tofile(f'{OUT}/flow.bin')

# --- Ground cover --------------------------------------------------------
def poly(e): 
    p = pts(e['geometry']); 
    return Polygon(p).buffer(0) if len(p) > 3 else Polygon()
WIDTH = dict(motorway=16, trunk=16, primary=14, secondary=11, tertiary=9, residential=6, unclassified=6)
im = Image.new('L', (W // 2, H // 2), 0); d = ImageDraw.Draw(im)
roads = []
for e in base:
    t = e.get('tags', {})
    if e['type'] == 'way' and t.get('highway') in WIDTH:
        q = pts(e['geometry'])
        if len(q) > 1:
            wd = WIDTH[t['highway']]; roads.append((LineString(q), wd, t))
            d.line([((x + W / 2) / 2, (z + H / 2) / 2) for x, z in q], fill=255 if wd > 6 else 190, width=max(2, wd // 2), joint='curve')
road = np.array(im); Image.fromarray(road).save(f'{OUT}/roads.png', optimize=True)

B = []
for e in blds:
    if e['type'] != 'way': continue
    q = pts(e['geometry'])[:-1]
    if len(q) < 3 or not (abs(q[0][0]) < OW / 2 and abs(q[0][1]) < OH / 2): continue
    p = Polygon(q)
    if not p.is_valid or p.area < 9: continue
    B.append((p.simplify(.35), e.get('tags', {})))
urb = raster([p.buffer(9) for p, _ in B], W, H, CELL)
sand_o = [poly(e) for e in base if e['type'] == 'way' and e.get('tags', {}).get('natural') in ('sand', 'beach')]
green = raster([poly(e) for e in base if e['type'] == 'way' and (e.get('tags', {}).get('landuse') in ('grass', 'forest', 'meadow', 'farmland', 'cemetery') or e.get('tags', {}).get('leisure') in ('park', 'garden', 'golf_course', 'pitch'))], W, H, CELL)
sand = np.clip(raster(sand_o, W, H, CELL) + (noise(sd.shape, CELL, 420, 31, 3) > 1.0) * (sd < 26), 0, 1)
smooth = lambda a, s=1.2: (nd.gaussian_filter(a.astype(np.float32), s) * 255).clip(0, 255).astype(np.uint8)
Image.fromarray(np.dstack([smooth(wm), smooth(urb), smooth(sand), smooth(green)])).save(f'{OUT}/cover.png', optimize=True)

# --- Buildings: compact footprints, sorted in 512 m chunks ---------------
def levels(t, area, x, z):
    if 'height' in t:
        try: 
            h = float(t['height'].split()[0]); 
            if h > 2: return max(1, round(h / 3.2))
        except ValueError: pass
    try: 
        l = int(float(t.get('building:levels', '0').split(';')[0]))
        if l > 0: return min(l, 40)
    except ValueError: pass
    gombe = z > Z(-4.296) and z < Z(-4.3215) and x < X(15.3215)
    if gombe: return int(rng.choice([1, 2, 3, 4, 5, 6], p=[.38, .33, .14, .08, .05, .02])) if area > 110 else int(rng.choice([1, 2], p=[.8, .2]))
    if z < Z(-4.29) and area > 260: return int(rng.choice([1, 2, 3, 4], p=[.45, .3, .15, .1]))
    return int(rng.choice([1, 2, 3], p=[.87, .11, .02]))
chunks = {}
for p, t in B:
    c = p.centroid
    s = sd[int(np.clip((c.y + H / 2) / CELL, 0, sd.shape[0] - 1)), int(np.clip((c.x + W / 2) / CELL, 0, sd.shape[1] - 1))]
    near = abs(c.x) < W / 2 and abs(c.y) < H / 2
    lv = levels(t, p.area, c.x, c.y)
    # Behind the skyline of the detailed zone only large masses are worth drawing
    if not near and p.area < 160 and lv < 3: continue
    port = t.get('building') in ('warehouse', 'industrial', 'hangar') or (p.area > 900 and lv <= 2 and s < 420 and c.x > X(15.3085) and near and c.y > Z(-4.296))
    kind = 3 if port else 2 if lv >= 12 else 1 if lv >= 3 or (p.area > 350 and lv > 1) else 0
    if t.get('name') == 'Tour Nambemba': kind, lv = 4, 33
    ring = list(p.exterior.coords)[:-1]
    if p.exterior.is_ccw: ring = ring[::-1]
    if len(ring) > 60: ring = ring[::len(ring) // 40]
    chunks.setdefault((int(c.x // 512), int(c.y // 512)), []).append((kind, lv, ring))
buf = bytearray(struct.pack('<4sI', b'MBLD', len(chunks))); tot = 0
for (cx, cz), L in sorted(chunks.items()):
    buf += struct.pack('<hhI', cx, cz, len(L)); body = bytearray()
    for kind, lv, ring in L:
        body += struct.pack('<BBBB', kind, lv, len(ring), int(rng.integers(256)))
        for x, z in ring: body += struct.pack('<hh', round((x - cx * 512) * 16), round((z - cz * 512) * 16))
        tot += 1
    buf += struct.pack('<I', len(body)) + body
open(f'{OUT}/buildings.bin', 'wb').write(buf); print('buildings', tot, 'chunks', len(chunks), len(buf) / 1e6, 'MB')

# --- Trees ---------------------------------------------------------------
occ = raster([p.buffer(2.2) for p, _ in B], W, H, CELL // 2) if False else np.array(Image.fromarray(raster([p.buffer(2) for p, _ in B], W, H, 2)))
free = (occ == 0) & (nd.maximum_filter(road, 3) == 0)
T = []
dens = noise(sd.shape, CELL, 260, 77, 3)
for _ in range(420000):
    x, z = rng.uniform(-W / 2, W / 2), rng.uniform(-H / 2, H / 2)
    j, i = int((z + H / 2) / CELL), int((x + W / 2) / CELL)
    s = sd[j, i]
    if s < 5 or not free[int((z + H / 2) / 2), int((x + W / 2) / 2)]: continue
    k = dens[j, i]
    isle = wm[j, i] > .4
    gombe = z > Z(-4.296) and z < Z(-4.3215) and x < X(15.3215)
    p = .05 + .05 * k + (.22 if s < 70 else 0) + (.16 if gombe else 0)
    if isle: p = .03 + .02 * k
    elif not urb[j, i]: p += .12
    if rng.random() > p: continue
    # 0 mango, 1 oil palm, 2 coconut, 3 spreading acacia
    q = rng.random()
    kind = (1 if q < .6 else 3) if isle else (1 if q < .22 else 2 if q < (.5 if s < 90 else .28) else 3 if q < .62 else 0)
    T.append((x, z, kind, rng.integers(256)))
T.sort(key=lambda t: (t[0] // 512, t[1] // 512))
open(f'{OUT}/trees.bin', 'wb').write(b''.join(struct.pack('<hhBB', round(x * 4) // 1 if abs(x * 4) < 32767 else 32767, round(z * 4), k, s) for x, z, k, s in T))
print('trees', len(T), {k: sum(t[2] == k for t in T) for k in range(4)})

# --- Reeds, papyrus along the marshes ---
R = []
for _ in range(1500000):
    j, i = rng.integers(sd.shape[0]), rng.integers(sd.shape[1])
    s = sd[j, i]
    if not -5 < s < 26: continue
    if rng.random() > (.95 if wm[j, i] > .3 else .16 * (dens[j, i] > -.2) * (urb[j, i] == 0)): continue
    R.append(((i + rng.random()) * CELL - W / 2, (j + rng.random()) * CELL - H / 2))
R.sort(key=lambda t: (t[0] // 256, t[1] // 256))
open(f'{OUT}/reeds.bin', 'wb').write(b''.join(struct.pack('<hh', min(32767, round(x * 4)), round(z * 4)) for x, z in R)); print('reeds', len(R))

# --- Piers and names ---
info = dict(world=dict(w=W, h=H, cell=CELL, ow=OW, oh=OH, ocell=OCELL, lon0=LON0, lat0=LAT0), piers=[], places=[])
for e in base:
    t = e.get('tags', {})
    if t.get('man_made') == 'pier' and e['type'] == 'way':
        info['piers'].append([[round(a, 1), round(b_, 1)] for a, b_ in pts(e['geometry'])])
    if t.get('man_made') == 'bridge': info['bridge'] = [[round(a, 1), round(b_, 1)] for a, b_ in pts(e['geometry'])]
json.dump(info, open(f'{OUT}/geo.json', 'w'))

# --- Chart used by the minimap and the navigation map: 4 m per pixel ---
dp = np.clip(-hi / 14, 0, 1)[..., None]
sea = np.array([126, 158, 152]) * (1 - dp) + np.array([28, 66, 78]) * dp
gnd = np.array([197, 187, 152]) * np.ones(hi.shape + (1,)); gnd = np.where(wm[..., None] > .4, [138, 160, 104], gnd)
gnd = np.where(road.reshape(H // 4, 2, W // 4, 2).max((1, 3))[..., None] > 200, [236, 228, 204], gnd)
gnd = np.where(raster([p for p, _ in B], W, H, CELL)[..., None] > 0, [158, 138, 108], gnd)
img = np.where(hi[..., None] < 0, sea, gnd); img = np.where((np.abs(sd) < 4)[..., None], [58, 52, 40], img)
Image.fromarray(img.astype(np.uint8)).save(f'{OUT}/chart.png', optimize=True)
