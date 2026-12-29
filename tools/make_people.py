"""People of the banks: MakeHuman bodies and clothes (CC0), wax prints, a shared set of animations.
Usage: python3 make_people.py <folder with mh/> <name>      (needs bpy and the MPFB extension)"""
import sys, os, math
import numpy as np
import bpy, addon_utils
from mathutils import Matrix, Vector, Quaternion
from PIL import Image
from scipy import ndimage as nd
SRC, WHO = sys.argv[1] + '/mh', sys.argv[2]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'people'); os.makedirs(OUT, exist_ok=True)
TMP = sys.argv[1] + '/ptmp_' + WHO; os.makedirs(TMP, exist_ok=True)
CAST = dict(
    pecheur=dict(g=1, age=.52, w=.45, m=.72, h=.52, skin='middleage_african_male', clothes=['male_casualsuit01'], hair='short01', shirt=None, tint=(.62, .60, .55), seed=1),
    piroguier=dict(g=1, age=.45, w=.45, m=.66, h=.55, skin='young_african_male', clothes=['male_casualsuit04'], hair='short04', shirt='jersey', tint=(.10, .42, .20), seed=2),
    docker=dict(g=1, age=.50, w=.52, m=.80, h=.6, skin='young_african_male', clothes=['male_worksuit01', 'shoes03'], hair=None, shirt='work', tint=(.90, .42, .10), seed=3),
    sapeur=dict(g=1, age=.55, w=.5, m=.5, h=.6, skin='middleage_african_male', clothes=['male_elegantsuit01', 'fedora01', 'shoes03'], hair=None, shirt='suit', tint=(.62, .10, .16), seed=4),
    maman=dict(g=0, age=.58, w=.72, m=.45, h=.42, skin='middleage_african_female', clothes=['female_casualsuit01'], hair=None, shirt='wax', tint=(.95, .62, .10), seed=5, pagne=True, scarf=True),
    commercante=dict(g=0, age=.42, w=.5, m=.45, h=.5, skin='young_african_female', clothes=['female_casualsuit02'], hair='braid01', shirt='wax', tint=(.10, .30, .62), seed=11, pagne=True))
C = CAST[WHO]

def wax(n, tint, seed):
    """A wax print: medallions and dots over a ground, with the crackle of the resin."""
    r = np.random.default_rng(seed); y, x = np.mgrid[0:n, 0:n] / n; k = 5 + seed % 3; a, b = np.array(tint), np.array([[.97, .93, .82], [.62, .08, .10], [.05, .12, .30]][seed % 3]); c = np.array([[.05, .15, .35], [.98, .80, .22], [.90, .45, .08]][seed % 3])
    row = np.floor(y * k); u = (x * k + .5 * (row % 2)) % 1 - .5; v = (y * k) % 1 - .5; d = np.hypot(u, v); th = np.arctan2(v, u)
    petal = d < .30 + .11 * np.cos(8 * th); core = d < .15 + .03 * np.cos(8 * th); ring = np.abs(d - .20) < .025; dots = np.hypot((x * k * 4) % 1 - .5, (y * k * 4) % 1 - .5) < .17
    im = np.where(petal[..., None], b, np.where(dots[..., None], c * .8 + a * .2, a)); im = np.where(core[..., None], c, im); im = np.where(ring[..., None], a * .5, im)
    crack = np.abs(nd.gaussian_filter(r.standard_normal((n, n)), 5, mode='wrap')); return im * (1 - .35 * (crack < .004)[..., None])

def dress(path):
    """Repaints a garment: no logo, a local fabric; keeps folds and denim."""
    a = np.array(Image.open(path).convert('RGBA').resize((1024, 1024), Image.LANCZOS)).astype(float) / 255; rgb, L = a[..., :3], a[..., :3].mean(2); n = 1024
    if C['shirt'] is None: rgb[:] = rgb * np.array(C['tint'])[None, None] * 1.5
    elif C['shirt'] == 'suit': rgb[:] = (nd.gaussian_filter(L, 1) * 2.6 + .22)[..., None] * np.array(C['tint']); 
    elif C['shirt'] == 'work': rgb[:] = np.where((rgb[..., 2] - rgb[..., 0] > .12)[..., None], (L * 1.35)[..., None] * np.array(C['tint']), rgb * .9)
    else:
        top = np.zeros((n, n), bool); top[:int(n * .415)] = True; top[:, int(n * .735):] = True; soft = nd.gaussian_filter(L, 22); fold = np.clip(1 + (nd.gaussian_filter(L, 1.5) - soft) * .7, .7, 1.2)
        P = wax(n, C['tint'], C['seed']) if C['shirt'] == 'wax' else np.where((np.abs(np.mgrid[0:n, 0:n][1] % 128 - 64) < 9)[..., None], [.92, .80, .12], np.array(C['tint'])) * np.ones((n, n, 3))
        rgb[top] = (P * fold[..., None])[top]
        if C.get('pagne'): rgb[~top] = wax(n, C['tint'], C['seed'] + (1 if WHO == 'maman' else 0))[~top] * .75
    a[..., :3] = rgb; Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8)).save(TMP + '/cloth.png'); return TMP + '/cloth.png'

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable('bl_ext.user_default.mpfb', default_set=True)
from bl_ext.user_default.mpfb.services import HumanService
body = HumanService.create_human(macro_detail_dict=dict(gender=C['g'], age=C['age'], muscle=C['m'], weight=C['w'], proportions=.55, height=C['h'], cupsize=.5, firmness=.5, race=dict(asian=0.0, caucasian=0.0, african=1.0)))
rig = HumanService.add_builtin_rig(body, 'game_engine')
def add(kind, name, typ):
    o = HumanService.add_mhclo_asset(f'{SRC}/{kind}/{name}/{name}.mhclo', body, asset_type=typ, subdiv_levels=0); o['part'] = kind; return o
parts = [add('clothes', c, 'Clothes') for c in C['clothes']]
if C['hair']: parts.append(add('hair', C['hair'], 'Hair'))
eyes = add('eyes', 'low-poly', 'Eyes'); parts.append(eyes); parts.append(add('eyebrows', 'eyebrow001', 'Eyebrows'))

def material(name, tex, rough=.85, alpha=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = rough
    if tex is not None:
        i = m.node_tree.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(tex); m.node_tree.links.new(i.outputs['Color'], b.inputs['Base Color'])
        if alpha: m.node_tree.links.new(i.outputs['Alpha'], b.inputs['Alpha']); m.surface_render_method = 'DITHERED'
    return m
def small(path, n, name, keep='JPEG', f=None):
    im = Image.open(path); im = im.convert('RGBA' if keep == 'PNG' else 'RGB').resize((n, n), Image.LANCZOS)
    if f: im = f(im)
    p = f'{TMP}/{name}.' + ('png' if keep == 'PNG' else 'jpg'); im.save(p, quality=90); return p
def diffuse(d):
    q = [f for f in os.listdir(d) if f.lower().endswith(('.png', '.jpg')) and ('diff' in f.lower())]; return os.path.join(d, sorted(q)[0])
skin = [f for f in os.listdir(f'{SRC}/skins/{C["skin"]}') if f.endswith('.png') and 'thumb' not in f]
print('SKIN', skin)
def flatten(o):
    """Applies shape keys and masks so the mesh can be exported."""
    bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    if o.data.shape_keys: bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for m in list(o.modifiers):
        if m.type in ('MASK', 'SUBSURF'):
            if m.type == 'SUBSURF': o.modifiers.remove(m)
            else: bpy.ops.object.modifier_apply(modifier=m.name)
def shrink(o, tris):
    bpy.context.view_layer.objects.active = o; n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > tris:
        d = o.modifiers.new('d', 'DECIMATE'); d.ratio = tris / n; 
        while o.modifiers[0] != d: bpy.ops.object.modifier_move_up(modifier=d.name)
        bpy.ops.object.modifier_apply(modifier=d.name)
for o in [body] + parts: flatten(o)
for o in [body] + parts: o.data.materials.clear()
mb = material('skin', small(f'{SRC}/skins/{C["skin"]}/' + [s for s in skin if 'diff' in s.lower() or len(skin) == 1][0], 1024, 'skin'), .55); body.data.materials.append(mb); shrink(body, 5200)
for o in parts:
    k = o['part']; nm = o.name.lower()
    if k == 'clothes':
        main = any(s in nm for s in ('suit',)); d = f'{SRC}/clothes/' + next(c for c in C['clothes'] if c in nm); t = diffuse(d)
        o.data.materials.append(material('cloth' if main else 'extra', small(dress(t), 1024, 'c') if main else small(t, 256, 'x_' + os.path.basename(d), f=(lambda im: Image.fromarray((np.array(im) * np.array(C['tint'])[None, None] * 1.6).clip(0, 255).astype(np.uint8))) if 'fedora' in nm else None), .9)); shrink(o, 3200 if main else 700)
    elif k == 'hair': o.data.materials.append(material('hair', small(diffuse(f'{SRC}/hair/{C["hair"]}'), 512, 'hair', 'PNG', lambda im: Image.fromarray(np.dstack([(np.array(im)[..., :3] * .28).astype(np.uint8), np.array(im)[..., 3]]))), .8, True)); shrink(o, 1800)
    elif k == 'eyebrows': o.data.materials.append(material('brow', small([os.path.join(f'{SRC}/eyebrows/eyebrow001', f) for f in os.listdir(f'{SRC}/eyebrows/eyebrow001') if f.endswith('.png')][0], 256, 'brow', 'PNG', lambda im: Image.fromarray(np.dstack([(np.array(im)[..., :3] * .15).astype(np.uint8), np.array(im)[..., 3]]))), .9, True))
    else: o.data.materials.append(material('eye', small([os.path.join(f'{SRC}/eyes/materials', f) for f in os.listdir(f'{SRC}/eyes/materials') if 'brown_' in f or f == 'brown_eye.png'][0], 256, 'eye'), .15)); shrink(o, 300)

co = np.array([rig.matrix_world.inverted() @ o.matrix_world @ v.co for o in [body] for v in o.data.vertices]); B = rig.data.bones
def loose(name, V, F, UV, weights, mat):
    me = bpy.data.meshes.new(name); me.from_pydata(V, [], F); me.update(); uv = me.uv_layers.new(name='UVMap')
    for p in me.polygons:
        p.use_smooth = True
        for l, v in zip(p.loop_indices, p.vertices): uv.data[l].uv = UV[v]
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.data.materials.append(mat); o.parent = rig
    for b in {b for w in weights for b in w}:
        g = o.vertex_groups.new(name=b)
        for i, w in enumerate(weights):
            if w.get(b, 0) > 0: g.add([i], w[b], 'REPLACE')
    o.modifiers.new('a', 'ARMATURE').object = rig; parts.append(o); return o
if C.get('pagne'):
    Image.fromarray((wax(1024, C['tint'], C['seed'] + (1 if WHO == 'maman' else 0)) * 255).clip(0, 255).astype(np.uint8)).save(TMP + '/wax.jpg', quality=90)
    hip, knee, ank = B['thigh_l'].head_local.z, B['calf_l'].head_local.z, B['foot_l'].head_local.z; top, low = hip + .15, ank + .045; V, F, UV, W = [], [], [], []; R, S = 15, 33
    cl = np.array([rig.matrix_world.inverted() @ parts[0].matrix_world @ v.co for v in parts[0].data.vertices])
    for j in range(R):
        t = j / (R - 1); z = top + (low - top) * t; sl = cl[np.abs(cl[:, 2] - max(z, cl[:, 2].min() + .03)) < .035]; cx, cy = 0, (sl[:, 1].max() + sl[:, 1].min()) / 2
        rx, ry = np.abs(sl[:, 0]).max() + .014, (sl[:, 1].max() - sl[:, 1].min()) / 2 + .016
        if j: rx, ry = max(rx, prx * .985), max(ry, pry * .98)
        prx, pry = rx, ry
        for i in range(S):
            a = 2 * math.pi * i / (S - 1); f = 1 + .025 * math.sin(a * 7 + 2) * t + (.02 if i > S - 6 else 0)
            x = rx * math.cos(a) * f; V.append((x, cy + ry * math.sin(a) * f, z)); UV.append((i / (S - 1) * 2.0, 1 - t * 1.3))
            q = np.clip((hip - z) / (hip - knee), 0, 1) * .9; s = .5 + .5 * np.clip(x / rx * 1.5, -1, 1); cq = np.clip((knee + .06 - z) / .2, 0, 1) * .55
            W.append({'pelvis': 1 - q, 'thigh_l': q * s * (1 - cq), 'thigh_r': q * (1 - s) * (1 - cq), 'calf_l': q * s * cq, 'calf_r': q * (1 - s) * cq})
    F = [(j * S + i, (j + 1) * S + i, (j + 1) * S + i + 1, j * S + i + 1) for j in range(R - 1) for i in range(S - 1)]
    loose('pagne', V, F, UV, W, material('pagne', TMP + '/wax.jpg', .9))
if C.get('scarf'):
    hd = co[co[:, 2] > B['head'].head_local.z + .04]; tz = hd[:, 2].max(); cen = np.array([0, (hd[:, 1].max() + hd[:, 1].min()) / 2 + .012, tz - .085]); V, F, UV, W = [], [], [], []; R, S = 10, 25
    for j in range(R):
        p = j / (R - 1) * 1.75
        for i in range(S):
            a = 2 * math.pi * i / (S - 1); bump = 1 + .03 * math.sin(a * 5 + p * 6); back = .035 * max(0, math.sin(a)) * math.sin(p)
            V.append((cen[0] + .094 * math.sin(p) * math.cos(a) * bump, cen[1] + .116 * math.sin(p) * math.sin(a) * bump + back, cen[2] + .115 * math.cos(p) * bump + (.03 * math.sin(a) * -1 if p > 1.2 else 0))); UV.append((i / S * .8, p * .3)); W.append({'head': 1.0})
    F = [(j * S + i, (j + 1) * S + i, (j + 1) * S + i + 1, j * S + i + 1) for j in range(R - 1) for i in range(S - 1)]
    loose('foulard', V, F, UV, W, bpy.data.materials['pagne'])

# --- Animation: each pose says where the limbs point (x = the person's left, y = back, z = up) ---
pb = rig.pose.bones
for b in pb: b.rotation_mode = 'QUATERNION'
ORDER = ['pelvis', 'spine_01', 'spine_02', 'spine_03', 'neck_01', 'head'] + [f'{b}_{s}' for s in 'lr' for b in ('clavicle', 'upperarm', 'lowerarm', 'hand', 'thigh', 'calf', 'foot')]
STAND = dict(back=(0, 0, 1), look=(0, 0, 1), upperarm_l=(.16, .04, -1), upperarm_r=(-.16, .04, -1), lowerarm_l=(.08, -.18, -1), lowerarm_r=(-.08, -.18, -1), thigh_l=(.05, 0, -1), thigh_r=(-.05, 0, -1), calf_l=(.02, .04, -1), calf_r=(-.02, .04, -1), hip=(0, 0, 0), twist=0)
rest = {b: (B[b].tail_local - B[b].head_local).normalized() for b in ORDER}
def apply(pose, frame):
    P = {**STAND, **pose}; G = {}
    for b in ORDER:
        par = B[b].parent.name if B[b].parent and B[b].parent.name in G else None; g = G[par].copy() if par else Quaternion(); tgt = None
        if b == 'pelvis': tilt = Vector((0, 0, 1)).rotation_difference(Vector(P.get('pel', (0, 0, 1)))); g = tilt
        elif b.startswith('spine'):
            k = {'spine_01': .33, 'spine_02': .66, 'spine_03': 1}[b]; q = Vector((0, 0, 1)).rotation_difference(Vector(P['back']).normalized()); tw = Quaternion((0, 0, 1), math.radians(P['twist']) * k); g = Quaternion().slerp(q, k) @ tw
        elif b in ('neck_01', 'head'): q = Vector((0, 0, 1)).rotation_difference(Vector(P['look']).normalized()); g = G['spine_03'].slerp(q @ Quaternion((0, 0, 1), math.radians(P.get('turn', 0))), .5 if b == 'neck_01' else 1)
        elif b in P: cur = g @ rest[b]; g = cur.rotation_difference(Vector(P[b]).normalized()) @ g
        elif b.startswith('hand') and b in P: pass
        elif b.startswith('foot'): g = G['calf_' + b[-1]].slerp(Quaternion(), P.get('flat', .9))
        G[b] = g; loc = (G[par].inverted() @ g) if par else g; M = B[b].matrix_local.to_quaternion(); pb[b].rotation_quaternion = M.inverted() @ loc @ M; pb[b].keyframe_insert('rotation_quaternion', frame=frame)
    M = B['pelvis'].matrix_local.to_3x3(); pb['pelvis'].location = M.inverted() @ Vector(P['hip']); pb['pelvis'].keyframe_insert('location', frame=frame)
H = B['thigh_l'].head_local.z
SIT = dict(hip=(0, 0, -H * .52), thigh_l=(.22, -1, .06), thigh_r=(-.22, -1, .06), calf_l=(.05, .05, -1), calf_r=(-.05, .05, -1), upperarm_l=(.2, -.35, -1), upperarm_r=(-.2, -.35, -1), lowerarm_l=(-.12, -1, -.25), lowerarm_r=(.12, -1, -.25))
def walk(arms=None, s=1.0):
    F = []
    for k in range(8):
        a = k / 8 * 2 * math.pi; L, R = math.sin(a), math.sin(a + math.pi); p = dict(hip=(0, 0, -.018 + .018 * math.cos(2 * a)), back=(0, -.05, 1), twist=-5 * L)
        for n, w, c, sd in (('l', L, math.cos(a), 1), ('r', R, math.cos(a + math.pi), -1)):
            p['thigh_' + n] = (.04 * sd, -.46 * w * s, -1); bend = .12 + .75 * max(0, c) ** 1.2; p['calf_' + n] = (.01 * sd, -.46 * w * s + bend, -1); p['upperarm_' + n] = (.15 * sd, .38 * w * s + .03, -1); p['lowerarm_' + n] = (.06 * sd, .38 * w * s - .32, -1)
        if arms: p.update(arms)
        F.append((k * 4, p))
    return F + [(32, F[0][1])]
UPR = dict(upperarm_r=(-.45, -.1, .75), lowerarm_r=(.42, .02, .9))
A = dict(
    idle=[(0, {}), (40, dict(hip=(.012, 0, -.004), back=(.02, -.01, 1), turn=14)), (80, dict(hip=(-.012, 0, -.004), back=(-.02, 0, 1), turn=-12, lowerarm_r=(.0, -.4, -1))), (120, {})],
    walk=walk(), carry=walk(UPR, .85),
    sit=[(0, SIT), (50, {**SIT, 'turn': 22, 'back': (0, -.06, 1)}), (100, {**SIT, 'turn': -18, 'back': (.03, -.03, 1)}), (150, SIT)],
    steer=[(0, {**SIT, 'upperarm_r': (-.5, .5, -.7), 'lowerarm_r': (-.25, .9, -.3), 'turn': 8}), (45, {**SIT, 'upperarm_r': (-.6, .45, -.7), 'lowerarm_r': (-.35, .85, -.3), 'turn': -10}), (90, {**SIT, 'upperarm_r': (-.5, .5, -.7), 'lowerarm_r': (-.25, .9, -.3), 'turn': 8})],
    talk=[(0, {}), (12, dict(lowerarm_r=(.1, -1, .25), upperarm_r=(-.25, -.2, -1), turn=6)), (24, dict(lowerarm_r=(-.45, -1, .1), upperarm_r=(-.3, -.15, -1), lowerarm_l=(.1, -1, -.2))), (38, dict(lowerarm_r=(.2, -1, .45), upperarm_r=(-.25, -.3, -1), turn=-8)), (54, dict(lowerarm_l=(.3, -.8, -.1))), (70, {})],
    wave=[(0, dict(upperarm_r=(-.8, -.1, .5), lowerarm_r=(-.35, -.1, 1))), (9, dict(upperarm_r=(-.8, -.1, .5), lowerarm_r=(.35, -.1, 1))), (18, dict(upperarm_r=(-.8, -.1, .5), lowerarm_r=(-.35, -.1, 1)))],
    paddle=[(0, {**SIT, 'back': (0, -.38, 1), 'twist': 24, 'upperarm_l': (-.1, -1, .55), 'lowerarm_l': (-.55, -.8, .25), 'upperarm_r': (-.35, -1, -.35), 'lowerarm_r': (-.2, -1, -.6)}), (10, {**SIT, 'back': (0, -.34, 1), 'twist': 6, 'upperarm_l': (-.15, -1, .1), 'lowerarm_l': (-.6, -.6, -.1), 'upperarm_r': (-.45, -.2, -1), 'lowerarm_r': (-.15, -.8, -.9)}), (20, {**SIT, 'back': (0, .02, 1), 'twist': -16, 'upperarm_l': (-.1, -.8, .0), 'lowerarm_l': (-.7, -.5, .1), 'upperarm_r': (-.5, .45, -.9), 'lowerarm_r': (-.2, -.5, -1)}), (30, {**SIT, 'back': (0, -.12, 1), 'twist': 2, 'upperarm_l': (0, -.9, .5), 'lowerarm_l': (-.5, -.7, .6), 'upperarm_r': (-.5, -.4, -.6), 'lowerarm_r': (-.3, -1, -.1)}), (40, {**SIT, 'back': (0, -.38, 1), 'twist': 24, 'upperarm_l': (-.1, -1, .55), 'lowerarm_l': (-.55, -.8, .25), 'upperarm_r': (-.35, -1, -.35), 'lowerarm_r': (-.2, -1, -.6)})],
    cast=[(0, dict(back=(0, -.1, 1), upperarm_l=(.1, -.6, -1), upperarm_r=(-.1, -.6, -1), lowerarm_l=(-.1, -1, -.3), lowerarm_r=(.1, -1, -.3))), (22, dict(back=(0, .05, 1), twist=-58, turn=-40, upperarm_l=(-.8, -.4, -.4), upperarm_r=(-.9, .4, -.3), lowerarm_l=(-1, .1, -.2), lowerarm_r=(-.8, .7, -.1), hip=(0, .03, -.05))), (32, dict(back=(0, -.3, 1), twist=36, upperarm_l=(.5, -1, .35), upperarm_r=(-.2, -1, .45), lowerarm_l=(.4, -1, .3), lowerarm_r=(.1, -1, .35), hip=(0, -.06, -.06))), (60, dict(back=(0, -.25, 1), twist=10, upperarm_l=(.2, -1, -.4), upperarm_r=(-.2, -1, -.4), lowerarm_l=(0, -1, -.4), lowerarm_r=(0, -1, -.4))), (90, dict(back=(0, -.1, 1), upperarm_l=(.1, -.6, -1), upperarm_r=(-.1, -.6, -1), lowerarm_l=(-.1, -1, -.3), lowerarm_r=(.1, -1, -.3)))],
    haul=[(0, dict(back=(0, -.55, 1), upperarm_l=(.1, -1, -.7), upperarm_r=(-.1, -1, -.1), lowerarm_l=(0, -1, -.8), lowerarm_r=(0, -1, -.3))), (18, dict(back=(0, -.12, 1), upperarm_l=(.35, .5, -1), upperarm_r=(-.1, -1, -.7), lowerarm_l=(.1, -1, .1), lowerarm_r=(0, -1, -.8))), (36, dict(back=(0, -.45, 1), upperarm_l=(.1, -1, -.1), upperarm_r=(-.35, .5, -1), lowerarm_l=(0, -1, -.3), lowerarm_r=(-.1, -1, .1))), (54, dict(back=(0, -.55, 1), upperarm_l=(.1, -1, -.7), upperarm_r=(-.1, -1, -.1), lowerarm_l=(0, -1, -.8), lowerarm_r=(0, -1, -.3)))],
    work=[(0, dict(back=(0, -.75, 1), pel=(0, -.2, 1), upperarm_l=(.1, -.8, -1), upperarm_r=(-.1, -.8, -1), lowerarm_l=(-.1, -.7, -1), lowerarm_r=(.1, -.7, -1))), (20, dict(back=(.1, -.65, 1), pel=(0, -.2, 1), upperarm_l=(.3, -.7, -1), upperarm_r=(-.1, -1, -.7), lowerarm_l=(.1, -.9, -1), lowerarm_r=(.3, -1, -.7))), (40, dict(back=(-.1, -.65, 1), pel=(0, -.2, 1), upperarm_l=(.1, -1, -.7), upperarm_r=(-.3, -.7, -1), lowerarm_l=(-.3, -1, -.7), lowerarm_r=(-.1, -.9, -1))), (60, dict(back=(0, -.75, 1), pel=(0, -.2, 1), upperarm_l=(.1, -.8, -1), upperarm_r=(-.1, -.8, -1), lowerarm_l=(-.1, -.7, -1), lowerarm_r=(.1, -.7, -1)))])
rig.animation_data_create()
for n, F in A.items():
    rig.animation_data.action = bpy.data.actions.new(n)
    for f, p in F: apply(p, f)
    act = rig.animation_data.action; t = rig.animation_data.nla_tracks.new(); t.name = n; t.strips.new(n, 0, act); t.mute = True
rig.animation_data.action = None
bpy.context.scene.render.fps = 30
for o in bpy.data.objects: o.select_set(o in [rig, body] + parts)
bpy.ops.export_scene.gltf(filepath=f'{OUT}/{WHO}.glb', use_selection=True, export_animation_mode='NLA_TRACKS', export_image_format='JPEG' if False else 'AUTO', export_skins=True, export_morph=False, export_yup=True, export_force_sampling=False, export_optimize_animation_size=True)
print('DONE', WHO, sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in [body] + parts), os.path.getsize(f'{OUT}/{WHO}.glb'))
