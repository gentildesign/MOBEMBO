"""Trees, reeds and water hyacinth of Kinshasa's banks, built from CC0 leaf photographs (Poly Haven).
Usage: python3 make_flora.py <folder of Poly Haven models>"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd
from glb import Mesh, save, tube
SRC = sys.argv[1]; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'flora'); os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def cut(path, thr=26, join=1, least=6000):
    a = np.array(Image.open(path).convert('RGB')).astype(int); m = a.max(2) > thr
    lab, k = nd.label(nd.binary_dilation(m, iterations=join)); lab = lab * m; out = []
    for s in nd.find_objects(lab):
        h, w = s[0].stop - s[0].start, s[1].stop - s[1].start
        if h * w < least: continue
        al = (nd.gaussian_filter((lab[s] > 0).astype(float), .8) * 255).clip(0, 255)
        out.append(Image.fromarray(np.dstack([a[s], al]).astype(np.uint8), 'RGBA'))
    return out
leaves = [l for l in cut(f'{SRC}/island_tree_01/textures/island_tree_01_leaves_diff_1k.jpg') if l.height > 200]
fronds = cut(f'{SRC}/jacaranda_tree/textures/jacaranda_tree_leaves_diff_1k.jpg', 30, 9, 60000)
blade = leaves[1].crop((0, 8, leaves[1].width, int(leaves[1].height * .97)))
print(len(leaves), len(fronds))

def tint(im, rgb, v=1.0):
    a = np.array(im).astype(float); a[..., :3] = (a[..., :3] * np.array(rgb) * v).clip(0, 255); return Image.fromarray(a.astype(np.uint8), 'RGBA')
def bleed(im):
    """Spreads leaf colour under the transparent texels so mipmaps stay green."""
    a = np.array(im).astype(float); w = a[..., 3:] / 255; acc = a[..., :3] * w; ww = w.copy(); c = acc.copy(); s = 2
    out = a[..., :3].copy(); done = w[..., 0] > .5
    for s in (2, 6, 18, 60):
        b = nd.gaussian_filter(acc, (s, s, 0)); q = nd.gaussian_filter(ww, (s, s, 0)); k = (~done) & (q[..., 0] > .02)
        out[k] = (b / np.maximum(q, 1e-4))[k]; done |= k
    out[~done] = a[..., :3][w[..., 0] > .5].mean(0); return Image.fromarray(np.dstack([out, a[..., 3]]).clip(0, 255).astype(np.uint8), 'RGBA')

S = 512
def spray(pieces, count, size, colour, spread=.40, droop=True):
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    for k in range(count):
        l = pieces[rng.integers(len(pieces))]; q = 1 - k / count
        r = spread * S * np.sqrt(q) * rng.uniform(.75, 1.08); a = rng.uniform(0, 2 * np.pi)
        h = size * rng.uniform(.75, 1.15); w = h * l.width / l.height
        l = tint(l, colour, rng.uniform(.62, 1.0) + .25 * (1 - q)).resize((max(2, int(w)), max(2, int(h))), Image.LANCZOS)
        l = l.rotate(-np.degrees(a) + 90 + rng.uniform(-35, 35) + (180 if droop else 0), expand=True, resample=Image.BICUBIC)
        im.alpha_composite(l, (int(np.clip(S / 2 + np.cos(a) * r - l.width / 2, 0, S - l.width)), int(np.clip(S / 2 + np.sin(a) * r - l.height / 2, 0, S - l.height))))
    return im
atlas = Image.new('RGBA', (S * 2, S * 2), (0, 0, 0, 0))
atlas.paste(spray(leaves, 120, 118, (.50, .74, .42)), (0, 0))                       # mango: dark and dense
atlas.paste(spray([f.rotate(90, expand=True) for f in fronds], 30, 330, (.72, .82, .55), .30), (S, 0))   # acacia, flamboyant
# Palm frond: leaflets on both sides of a rib, drawn along x
fr = Image.new('RGBA', (S, S), (0, 0, 0, 0)); leaf = blade
for k in range(74):
    t = k / 73; x = 8 + t * (S - 44)
    for side in (-1, 1):
        L = S * .47 * np.sin(np.pi * (.12 + .80 * t)) ** .7 * rng.uniform(.86, 1.04); w = 11 if t < .9 else 8
        l = tint(leaf, (.62, .80, .46), rng.uniform(.65, 1.1)).resize((w, max(4, int(L))), Image.LANCZOS)
        ang = 34 + 26 * t + rng.uniform(-5, 5)
        l = l.rotate(-ang if side < 0 else 180 + ang, expand=True, resample=Image.BICUBIC)
        fr.alpha_composite(l, (int(np.clip(x, 0, S - l.width)), int(S / 2 - l.height if side < 0 else S / 2)))
a = np.array(fr); a[S // 2 - 3:S // 2 + 3, 0:S - 16] = (138, 140, 74, 255); atlas.paste(Image.fromarray(a), (0, S))
# Lower right: papyrus/reed clump (left half) and hyacinth leaf (right half)
re = Image.new('RGBA', (S, S), (0, 0, 0, 0))
for k in range(46):
    x = rng.uniform(26, S / 2 - 30); h = rng.uniform(.62, .98) * S * (1 - .62 * abs(x / (S / 4) - 1) ** 1.6); w = rng.uniform(5, 11)
    l = tint(leaf, (.86, .88, .52) if rng.random() < .75 else (1.25, .95, .62), rng.uniform(.6, 1.05)).resize((int(w), int(h)), Image.LANCZOS).rotate(rng.uniform(-9, 9), expand=True, resample=Image.BICUBIC)
    re.alpha_composite(l, (int(np.clip(x - l.width / 2, 0, S / 2 - l.width)), S - l.height))
yy, xx = np.mgrid[0:S, 0:S // 2].astype(float); u, v = (xx - 128) / 108, (yy - 170) / 140
body = np.clip((1 - (u ** 2 + (v * (1 + .12 * v)) ** 2)) * 18, 0, 1); stem = (np.abs(xx - 128) < 15 + 12 * np.exp(-((yy - 410) / 50) ** 2)) & (yy > 290)
vein = .5 + .5 * np.cos(np.arctan2(u, 1.35 - v) * 46); g = np.array(tint(leaves[1], (1, 1, 1)).resize((S // 2, S)).convert('RGB'))[..., 1] / 255
col = np.dstack([70 + 28 * vein + 30 * (1 - v) * .5, 118 + 26 * vein + 26 * (1 - v) * .5, 38 + 12 * vein]) * (.86 + .14 * nd.gaussian_filter(rng.standard_normal((S, S // 2)), 6)[..., None] * 6)
al = np.maximum(body, stem) * 255; a = np.array(re); a[:, S // 2:] = np.dstack([col.clip(0, 255), al]).astype(np.uint8); atlas.paste(Image.fromarray(a), (S, S))
bleed(atlas).save(f'{OUT}/leaves.png', optimize=True)
Image.open(f'{SRC}/jacaranda_tree/textures/jacaranda_tree_branches_diff_1k.jpg').resize((512, 512)).save(f'{OUT}/bark.jpg', quality=88)
Image.open(f'{SRC}/jacaranda_tree/textures/jacaranda_tree_branches_nor_gl_1k.jpg').resize((512, 512)).save(f'{OUT}/bark_nor.jpg', quality=88)

def card(m, c, x, y, uv, n, shade, sway):
    V = [c - x - y, c + x - y, c + x + y, c - x + y]; u0, v0, u1, v1 = uv
    N = [(lambda q: q / np.linalg.norm(q))(n * 1.0 + .35 * (p - c) / (np.linalg.norm(p - c) + 1e-6)) for p in V]
    m.add(V, N, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)], [0, 1, 2, 0, 2, 3], (shade, sway, rng.random(), 1))
unit = lambda v: v / (np.linalg.norm(v) + 1e-9)
MANGO, FEATHER, FROND, REED, PAD = (0, 0, .5, .5), (.5, 0, 1, .5), (0, .5, .5, 1), (.5, .5, .75, 1), (.75, .5, 1, 1)

def crown(kind, cards, size, detail):
    bark, leaf = Mesh(), Mesh()
    if kind == 'mango': base, c, r = 2.4, np.array([0, 6.6, 0.0]), np.array([5.2, 4.4, 5.2])
    else: base, c, r = 4.2, np.array([0, 8.6, 0.0]), np.array([7.2, 2.3, 7.2])
    lobes = [(c, r * .74)] + [(c + r * np.array([np.cos(a) * .52, rng.uniform(-.25, .3), np.sin(a) * .52]), r * rng.uniform(.46, .62)) for a in np.linspace(0, 6.28, 7)[:-1] + rng.uniform(0, 1)]
    if detail:
        tube(bark, [(0, -.6, 0), (.05, base * .5, .05), (0, base, 0)], [.52 if kind == 'mango' else .4, .36, .30], 9, 1.6)
        for lc, lr in lobes[1:]:
            mid = np.array([0, base, 0]) * .45 + lc * .55 + rng.uniform(-.4, .4, 3); mid[1] -= .4
            tube(bark, [(0, base - .15, 0), mid, lc], [.24, .15, .05], 6, 1.6)
    else: tube(bark, [(0, -.6, 0), (0, c[1], 0)], [.45, .2], 4, 1.6)
    for k in range(cards):
        lc, lr = lobes[k % len(lobes)]; d = unit(rng.standard_normal(3)); d[1] = abs(d[1]) if rng.random() < .62 else d[1]
        p = lc + d * lr * rng.uniform(.72, 1.0); n = unit((p - c) / r + np.array([0, .25, 0]))
        x = unit(np.cross(d + rng.normal(0, .35, 3), rng.standard_normal(3))); y = unit(np.cross(d + rng.normal(0, .3, 3), x)); s = size * rng.uniform(.75, 1.2)
        depth = np.linalg.norm((p - c) / r)
        card(leaf, p, x * s, y * s, MANGO if kind == 'mango' else FEATHER, n, np.clip(.38 + .6 * depth * (.72 + .28 * n[1]), .3, 1), .4)
    return dict(bark=bark, leaves=leaf)

def palm(kind, fronds_, seg, detail):
    bark, leaf = Mesh(), Mesh(); coco = kind == 'coconut'; H, L = (12.5, 4.6) if coco else (7.5, 4.8)
    bend = 1.9 if coco else .25; path = [np.array([bend * t * t, H * t - .5 * (t == 0), 0]) for t in np.linspace(0, 1, 9 if detail else 3)]
    tube(bark, path, list(np.linspace(.24, .13, len(path)) if coco else np.linspace(.36, .30, len(path))), 9 if detail else 4, 1.1); top = path[-1]
    for k in range(fronds_):
        t = k / fronds_; az = k * 2.39996 + rng.uniform(-.15, .15); el = np.radians((78 - 120 * t ** 1.1) if coco else (82 - 100 * t)) + rng.uniform(-.08, .08)
        d = np.array([np.cos(az), 0, np.sin(az)]); side = np.array([-d[2], 0, d[0]]); p = top.copy(); ln = L * rng.uniform(.85, 1.08); P, D = [], []
        for q in range(seg + 1):
            P.append(p.copy()); f = d * np.cos(el) + np.array([0, np.sin(el), 0]); D.append(f); p = p + f * ln / seg; el -= (1.55 if coco else 1.25) / seg * (.6 + q / seg)
        for s in (-1, 1):
            V, N, T, C = [], [], [], []
            for q in range(seg + 1):
                up = np.cross(side, D[q]) * -1; up = up if up[1] > 0 or abs(D[q][1]) > .9 else -up; w = L * .24
                for e in (0, 1):
                    V.append(P[q] + e * s * side * w - e * up * w * .42); N.append(unit(up + side * s * .25 + np.array([0, .4, 0]))); T.append((.004 + .492 * q / seg, .75 + e * s * .245)); C.append((np.clip(1.0 - .42 * t, .45, 1), .25 + .75 * q / seg, rng.random() * .1 + t * .5, 1))
            I = [i for q in range(seg) for i in (2 * q, 2 * q + 1, 2 * q + 2, 2 * q + 1, 2 * q + 3, 2 * q + 2)]; leaf.add(V, N, T, I, C)
    return dict(bark=bark, leaves=leaf)

M = {}
for k, c, s in (('mango', 330, 1.05), ('acacia', 250, 1.35)):
    M[k] = crown(k, c, s, True); M[k + '_far'] = crown(k, 46, 2.3 if k == 'mango' else 2.6, False)
for k, f in (('oil_palm', 34), ('coconut', 24)): M[k] = palm(k, f, 7, True); M[k + '_far'] = palm(k, 12, 3, False)
r = Mesh()
for k in range(7):
    a = rng.uniform(0, np.pi); x = np.array([np.cos(a), 0, np.sin(a)]) * rng.uniform(.55, .8); h = rng.uniform(.85, 1.35); c = np.array([rng.uniform(-.8, .8), h - .15, rng.uniform(-.8, .8)])
    card(r, c, x, np.array([rng.uniform(-.15, .15), h, 0]), REED, np.array([0, 1.0, 0]), .8, 1)
M['reeds'] = dict(leaves=r)
h = Mesh()  # water hyacinth, kongo ya sika: a raft one metre across
for k in range(46):
    a = k * 2.4; q = np.sqrt(k / 46) * .62; c = np.array([np.cos(a) * q, 0, np.sin(a) * q]); out = np.array([np.cos(a), 0, np.sin(a)]); lean = rng.uniform(.25, .8); y = unit(np.array([0, 1, 0]) + out * lean); s = rng.uniform(.11, .17)
    x = unit(np.cross(y, out + rng.normal(0, .3, 3))); card(h, c + y * s * .8, x * s * .62, y * s, PAD, unit(np.array([0, 1, 0]) + out * .3), rng.uniform(.7, 1), .15)
M['hyacinth'] = dict(leaves=h)
save(f'{OUT}/flora.glb', M)
for k, p in M.items(): print(k, sum(m.tris() for m in p.values()))
