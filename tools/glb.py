"""A very small glTF-binary writer: numpy arrays in, .glb out."""
import json, struct
import numpy as np

class Mesh:
    def __init__(s): s.v, s.n, s.t, s.c, s.i, s.k = [], [], [], [], [], 0
    def add(s, v, n, t, i, c=None):
        v = np.asarray(v, np.float32); m = len(v)
        s.v.append(v); s.n.append(np.asarray(n, np.float32)); s.t.append(np.asarray(t, np.float32))
        s.c.append(np.ones((m, 4), np.float32) if c is None else np.broadcast_to(np.asarray(c, np.float32), (m, 4)).copy())
        s.i.append(np.asarray(i, np.uint32).reshape(-1) + s.k); s.k += m
    def arrays(s): return [np.concatenate(a) for a in (s.v, s.n, s.t, s.c, s.i)]
    def tris(s): return sum(len(a) for a in s.i) // 3

def save(path, meshes):
    """meshes: {mesh name: {material name: Mesh}}"""
    blob = bytearray(); views, accs, out, mats, nodes = [], [], [], [], []
    def acc(a, kind, ctype, target):
        while len(blob) % 4: blob.append(0)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=a.nbytes, target=target)); blob.extend(a.tobytes())
        d = dict(bufferView=len(views) - 1, componentType=ctype, count=len(a), type=kind)
        if kind == 'VEC3': d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        accs.append(d); return len(accs) - 1
    for name, parts in meshes.items():
        prims = []
        for mat, m in parts.items():
            if mat not in mats: mats.append(mat)
            v, n, t, c, i = m.arrays()
            prims.append(dict(attributes=dict(POSITION=acc(v, 'VEC3', 5126, 34962), NORMAL=acc(n, 'VEC3', 5126, 34962), TEXCOORD_0=acc(t, 'VEC2', 5126, 34962), COLOR_0=acc(c, 'VEC4', 5126, 34962)),
                              indices=acc(i, 'SCALAR', 5125, 34963), material=mats.index(mat)))
        out.append(dict(name=name, primitives=prims)); nodes.append(dict(name=name, mesh=len(out) - 1))
    j = dict(asset=dict(version='2.0', generator='mobembo'), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=out,
             materials=[dict(name=m) for m in mats], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(blob))])
    js = json.dumps(j).encode(); js += b' ' * (-len(js) % 4); blob += b'\0' * (-len(blob) % 4)
    open(path, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(blob), 0x004E4942) + blob)

def tube(m, path, radii, sides=8, vscale=1.0, color=None, cap=False):
    """Sweeps a circle along a path."""
    path = np.asarray(path, float); k = len(path); up = np.array([0.0, 0, 1.0]); V, N, T = [], [], []; L = 0
    for j in range(k):
        d = path[min(j + 1, k - 1)] - path[max(j - 1, 0)]; d /= np.linalg.norm(d) + 1e-9
        a = np.cross(d, up if abs(d @ up) < .95 else [1.0, 0, 0]); a /= np.linalg.norm(a); b = np.cross(d, a)
        if j: L += np.linalg.norm(path[j] - path[j - 1])
        for q in range(sides + 1):
            w = 2 * np.pi * q / sides; n = a * np.cos(w) + b * np.sin(w)
            V.append(path[j] + n * radii[j]); N.append(n); T.append((q / sides * max(1, round(6.3 * radii[0] / 1.0)), L / vscale))
    I = [[j * (sides + 1) + q, (j + 1) * (sides + 1) + q, j * (sides + 1) + q + 1, j * (sides + 1) + q + 1, (j + 1) * (sides + 1) + q, (j + 1) * (sides + 1) + q + 1] for j in range(k - 1) for q in range(sides)]
    I = np.array(I)
    # keep the faces turned outwards
    a, b, c = (np.array(V)[I[0][q]] for q in range(3))
    if np.cross(b - a, c - a) @ N[I[0][0]] < 0: I = I[:, [0, 2, 1, 3, 5, 4]]
    m.add(V, N, T, I, color)
