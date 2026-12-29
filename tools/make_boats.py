"""Hulls of the river Congo and the furniture of its banks. Bow towards -Z, y = 0 at the bottom of the keel.
Materials are names only: the game gives them their textures. Usage: python3 make_boats.py"""
import os
import numpy as np
from glb import Mesh, save, tube
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'models'); os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(3)

class Kit(dict):
    def __missing__(s, k): s[k] = Mesh(); return s[k]
    def box(s, mat, c, size, col=1.0, rot=0.0, pitch=0.0, bevel=0.0):
        c, h = np.array(c, float), np.array(size, float) / 2
        cy, sy, cp, sp = np.cos(rot), np.sin(rot), np.cos(pitch), np.sin(pitch)
        R = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
        for ax in range(3):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            for sg in (-1, 1):
                P = []; T = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3); p[ax] = sg * h[ax]; p[u] = a * h[u]; p[v] = b * h[v]; P.append(c + R @ p)
                    lo, hi = (u, v) if h[u] > h[v] else (v, u); T.append((p[lo], p[hi]))
                n = np.zeros(3); n[ax] = sg
                s[mat].add(P, [R @ n] * 4, T, [0, 1, 2, 0, 2, 3] if sg > 0 else [0, 2, 1, 0, 3, 2], rgba(col))
        return s
    def grid(s, mat, P, col=1.0, flip=False, uv=None):
        """A smooth surface from a (rows, cols, 3) lattice; UV in metres."""
        P = np.asarray(P, float); r, c = P.shape[:2]
        du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0); n = np.cross(du, dv); n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
        if flip: n = -n
        U = np.concatenate([np.zeros((r, 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), 1)], 1); V = np.concatenate([np.zeros((1, c)), np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=2), 0)], 0)
        T = np.dstack([V, U]) if uv is None else uv
        I = [q for j in range(r - 1) for i in range(c - 1) for q in ((j * c + i, j * c + i + 1, (j + 1) * c + i, j * c + i + 1, (j + 1) * c + i + 1, (j + 1) * c + i))]
        I = np.array(I).reshape(-1, 3); 
        if flip: I = I[:, ::-1]
        f = P.reshape(-1, 3); g = np.cross(f[I[:, 1]] - f[I[:, 0]], f[I[:, 2]] - f[I[:, 0]])
        # Godot shows clockwise glTF fronts as counter-clockwise: follow the normal
        bad = (g * n.reshape(-1, 3)[I[:, 0]]).sum(1) < 0; I[bad] = I[bad][:, [0, 2, 1]]
        s[mat].add(f, n.reshape(-1, 3), T.reshape(-1, 2), I, rgba(col)); return s
    def tube(s, mat, path, r, sides=8, col=1.0): tube(s[mat], path, r if hasattr(r, '__len__') else [r] * len(path), sides, 1.0, rgba(col)); return s
    def lathe(s, mat, c, prof, sides=14, col=1.0, squash=(1, 1)):
        a = np.linspace(0, 2 * np.pi, sides + 1); P = [[(c[0] + r * np.cos(w) * squash[0], c[1] + y, c[2] + r * np.sin(w) * squash[1]) for w in a] for r, y in prof]
        return s.grid(mat, P, col, flip=False) if prof[-1][1] < prof[0][1] else s.grid(mat, P, col, flip=True)
def rgba(c): return (c, c, c, 1) if np.isscalar(c) else tuple(c) + ((1,) if len(c) == 3 else ())

def hull(k, L, beam, keel, sheer, full=2.4, bilge=2.0, thick=.05, mat='wood', inner='wood_in', rim='wood', transom=0.0, col=1.0, rows=41, cols=17, stripe=None, floor=.12, flat=.0):
    """Lofted open hull. keel(t), sheer(t): heights; t from -1 (bow) to 1 (stern). transom: stern width kept."""
    t = np.linspace(-1, 1, rows); z = t * L / 2
    half = lambda t: beam / 2 * np.where(t < 0, (1 - np.abs(t) ** full), 1 - (1 - transom) * np.abs(t) ** full) + .012
    q = np.linspace(-1, 1, cols)
    def shell(inset):
        P = np.zeros((rows, cols, 3))
        for j in range(rows):
            h = max(half(t[j]) - inset, .004); kb, sh = keel(t[j]) + inset * 1.3, sheer(t[j])
            a = np.abs(q); w = np.sign(q) * h * np.clip(a / .62, 0, 1) ** (1 - flat * .45) * np.where(a > .62, 1, 1); 
            y = np.where(a < .62, (a / .62) ** bilge * (.34 if flat < .5 else .10), 0) + np.where(a >= .62, (.34 if flat < .5 else .10) + (a - .62) / .38 * (.66 if flat < .5 else .90), 0)
            w = w * (.80 + .20 * np.clip(y, 0, 1) ** .7)
            P[j] = np.c_[w, kb + (sh - kb) * y, np.full(cols, z[j])]
        return P
    A, B = shell(0), shell(thick)
    if stripe:
        k.grid(mat, A[:, 3:-3], col, flip=False)
        k.grid(stripe, A[:, :4], 1.0); k.grid(stripe, A[:, -4:], 1.0)
    else: k.grid(mat, A, col)
    k.grid(inner, B, .8, flip=True)
    for e in (0, -1): k.grid(rim, np.stack([A[:, e] + [0, .012, 0], B[:, e] + [0, .012, 0]], 1), .9, flip=(e == 0))
    if transom > 0: k.grid(mat, np.stack([A[-1], np.repeat(A[-1][cols // 2][None], cols, 0) * [0, 0, 1] + [0, sheer(1.0) * .6, 0]], 0) if False else np.stack([np.c_[A[-1][:, 0], np.minimum(A[-1][:, 1], sheer(1.)), A[-1][:, 2]], np.c_[A[-1][:, 0], np.full(cols, sheer(1.) - .02), A[-1][:, 2]]], 0), col, flip=True)
    if floor:
        fl = [(tt, max(half(tt) * .72 - thick, .02)) for tt in np.linspace(-.86, .93, 25)]
        k.grid(inner, [[(-h, keel(tt) + floor, tt * L / 2), (h, keel(tt) + floor, tt * L / 2)] for tt, h in fl], .9, flip=True)
    return half, z

def outboard(k, z, y, x=0, s=1.0, cowl=(.10, .11, .13)):
    k.box('paint_dark', (x, y + .30 * s, z + .20 * s), (.30 * s, .34 * s, .46 * s), cowl); k.box('paint_dark', (x, y + .50 * s, z + .18 * s), (.24 * s, .10 * s, .38 * s), cowl)
    k.box('metal', (x, y + .33 * s, z + .20 * s), (.306 * s, .05 * s, .466 * s), (.75, .1, .08))
    k.box('metal', (x, y - .22 * s, z + .22 * s), (.10 * s, .78 * s, .20 * s), .35); k.box('metal', (x, y - .58 * s, z + .30 * s), (.22 * s, .02, .34 * s), .3)
    k.lathe('metal', (x, y - .74 * s, z + .24 * s), [(.075 * s, .06 * s), (.075 * s, -.06 * s)], 10, .3); k.box('metal', (x, y + .02, z + .04), (.22 * s, .30 * s, .12), .25)
    k.tube('metal', [(x, y + .28 * s, z), (x, y + .36 * s, z - .34), (x, y + .36 * s, z - .62)], .018, 6, .2)

def bow_rise(a, b, p=3): return lambda t: a + b * np.abs(np.minimum(t, 0)) ** p
M = {}
# 1. Dug-out: cut from one trunk, long flat ends that rise over the water
k = Kit(); kl = lambda t: .40 * abs(t) ** 5; sh = lambda t: .46 + .16 * abs(t) ** 4
hull(k, 8.6, .92, kl, sh, 3.2, 2.2, .045, 'log', 'log_in', 'log', floor=0)
for z in (-1.7, .3, 2.2): k.box('log_in', (0, .34, z), (.74, .035, .22), .95)
for z, s in ((-4.42, 1), (4.42, -1)): k.box('log', (0, .60, z), (.26, .06, .42), .9, 0, .08 * s)
M['pirogue'] = k
# 2. Planked pirogue with an outboard
k = Kit(); kl = lambda t: .55 * max(-t, 0) ** 4 + .06 * max(t, 0) ** 3; sh = lambda t: .74 + .50 * max(-t, 0) ** 3 + .04 * max(t, 0) ** 2
hull(k, 12.4, 1.75, kl, sh, 3.0, 1.7, .05, 'plank', 'plank_in', 'plank', .62, 1.0, stripe='paint')
for z in (-3.9, -2.4, -.9, .6, 2.1, 3.6, 5.0): k.box('plank_in', (0, .50, z), (1.50 if abs(z) < 4 else 1.25, .045, .28), .95)
for z in np.arange(-4.8, 5.8, .75): 
    for s in (-1, 1): k.box('plank_in', (s * .80 * (1 - abs(z / 6.2) ** 3 * (.95 if z < 0 else .32)), .46, z), (.05, .56, .06), .7)
outboard(k, 6.2, .74, s=1.15); M['pirogue_moteur'] = k
# 3. Canot rapide: the fibreglass taxi of Beach Ngobila
k = Kit(); kl = lambda t: .80 * max(-t, 0) ** 3; sh = lambda t: .98 + .36 * max(-t, 0) ** 2
hull(k, 7.6, 2.35, kl, sh, 2.7, 1.25, .07, 'gel', 'gel', 'gel', .86, 1.0, stripe='paint', floor=.34)
deck = [[(x * (1.17 * (1 - abs(t) ** 2.7)), sh(t) + .03 * (1 - x * x) + .01, t * 3.8) for x in np.linspace(-1, 1, 7)] for t in np.linspace(-.99, -.42, 9)]; k.grid('gel', deck, 1.0, flip=True)
P = [[(x * w, y, z) for x in np.linspace(-1, 1, 7)] for (w, y, z) in ((1.08, 1.06, -1.62), (.98, 1.56, -1.18))]; k.grid('glass', P, 1.0); k.tube('metal', [(-.98, 1.56, -1.18), (.98, 1.56, -1.18)], .02, 6, .8)
for z in (-.45, .45, 1.35, 2.25): k.box('seat', (0, .66, z), (1.86, .09, .42), (.16, .25, .42)); k.box('gel', (0, .48, z), (1.8, .30, .34), .85); k.box('seat', (0, .92, z + .22), (1.86, .40, .06), (.16, .25, .42))
top = [[(x * 1.12, 2.16 + .10 * (1 - x * x), z) for x in np.linspace(-1, 1, 7)] for z in np.linspace(-1.35, 2.75, 5)]; k.grid('tarp', top, (.12, .28, .55), flip=True); k.grid('tarp', np.array(top) - [0, .02, 0], (.10, .22, .42))
for z in (-1.25, .6, 2.65):
    for s in (-1, 1): k.tube('metal', [(s * 1.10, .98, z), (s * 1.10, 2.16, z)], .02, 6, .75)
k.box('gel', (.55, 1.02, -.95), (.62, .36, .30), .8); k.tube('rubber', [(.55 + .17 * np.cos(a), 1.20 + .17 * np.sin(a), -.76) for a in np.linspace(0, 6.283, 15)], .014, 5)
outboard(k, 3.82, 1.02, -.42, 1.3, (.86, .87, .88)); outboard(k, 3.82, 1.02, .42, 1.3, (.86, .87, .88)); M['canot_rapide'] = k
# 4. Baleinière: the wooden lorry of the river
k = Kit(); kl = lambda t: 1.0 * max(-t, 0) ** 4 + .10 * max(t, 0) ** 3; sh = lambda t: 1.62 + .85 * max(-t, 0) ** 2.6 + .12 * max(t, 0) ** 2
half, _ = hull(k, 19.5, 4.1, kl, sh, 3.1, 1.6, .09, 'plank', 'plank_in', 'plank', .74, 1.0, rows=61, stripe='paint', floor=.42)
for z in np.arange(-7.4, 9, 1.1):
    for s in (-1, 1): k.box('plank_in', (s * (float(half(z / 9.75)) - .16), 1.02, z), (.09, 1.2, .11), .7)
for z in np.arange(-5.4, 7.2, 2.1): k.box('plank_in', (0, 1.34, z), (float(half(z / 9.75)) * 1.86, .06, .34), .9)
arch = lambda z, dy=0: [(np.sin(a) * 1.92, 1.62 + dy + 1.72 * np.cos(a) ** .8 * 1.0 if abs(a) < 1.35 else 2.1 + dy, z) for a in np.linspace(-1.28, 1.28, 11)]
zs = np.linspace(-4.6, 6.6, 15); sag = .05 * np.cos((zs + 4.6) / 11.2 * 2 * np.pi * 5)
k.grid('tarp', [arch(z, s_) for z, s_ in zip(zs, sag)], (.15, .30, .52), flip=True); k.grid('tarp', [arch(z, s_ - .03) for z, s_ in zip(zs, sag)], (.10, .18, .30))
for z in np.linspace(-4.6, 6.6, 6):
    A = arch(z, -.05); k.tube('plank_in', A, .035, 6, .8)
    for s in (-1, 1): k.tube('plank_in', [(s * 1.86, 1.4, z), (A[0 if s < 0 else -1][0], A[0][1], z)], .04, 6, .8)
k.box('plank', (0, 1.62, 8.2), (2.9, .07, 2.3), .9); k.box('plank_in', (0, 2.1, 7.5), (1.0, .9, .12), .85); k.tube('metal', [(.28 * np.cos(a), 2.42 + .28 * np.sin(a), 7.62) for a in np.linspace(0, 6.283, 17)], .02, 5, .3)
k.tube('metal', [(1.1, 1.6, 8.4), (1.1, 3.5, 8.45)], .06, 8, .22); outboard(k, 9.75, 1.55, -.5, 1.5); outboard(k, 9.75, 1.55, .5, 1.5)
for z in (-6, -2, 2, 6):
    for s in (-1, 1): k.tube('rubber', [(s * (float(half(z / 9.75)) + .05), 1.02 + .27 * np.cos(a), z + .27 * np.sin(a)) for a in np.linspace(0, 6.283, 15)], .085, 7)
M['baleiniere'] = k
# 5. Pusher tug, and the barge it drives
k = Kit(); kl = lambda t: .9 * max(-t, 0) ** 6 + .8 * max(t, 0) ** 5; sh = lambda t: 2.3 + .35 * max(-t, 0) ** 3
hull(k, 17.5, 6.4, kl, sh, 7, 2, .08, 'steel', 'steel', 'steel', .9, 1.0, flat=1.0, floor=0, stripe='paint')
k.box('deck', (0, 2.2, .1), (6.1, .08, 17.0), .8); k.box('white', (0, 3.5, 1.4), (4.6, 2.5, 9.8)); k.box('deck', (0, 4.82, 1.4), (5.5, .12, 10.8), .7); k.box('white', (0, 6.0, -1.6), (3.9, 2.3, 3.8)); k.box('white', (0, 7.24, -1.6), (4.5, .14, 4.6), .9)
k.box('glass', (0, 6.35, -3.52), (3.5, 1.0, .04)); 
for s in (-1, 1): k.box('glass', (s * 1.96, 6.35, -1.7), (.04, 1.0, 3.0))
for z in np.arange(-2.4, 5.8, 1.5):
    for s in (-1, 1): k.box('glass', (s * 2.31, 3.8, z), (.04, .7, .75)); 
for x in (-1.2, 1.2): k.lathe('paint', (x, 4.9, 4.6), [(.36, 0), (.36, 2.3), (.30, 2.5)], 12)
for y0, x, z0, z1 in ((2.24, 2.95, -8, 8.2), (4.88, 2.65, -3.8, 6.6)):
    for s in (-1, 1):
        for h in (.5, 1.0): k.tube('metal', [(s * x, y0 + h, z0), (s * x, y0 + h, z1)], .022, 5, .8)
        for z in np.arange(z0, z1 + .1, 1.4): k.tube('metal', [(s * x, y0, z), (s * x, y0 + 1.0, z)], .022, 5, .8)
for x in (-1.7, 1.7): k.box('rubber', (x, 1.9, -8.95), (.7, 2.6, .5), .5)
k.tube('metal', [(0, 7.3, -1.2), (0, 9.8, -1.2)], .05, 6, .7); M['pousseur'] = k
k = Kit(); kl = lambda t: 1.3 * abs(t) ** 14; sh = lambda t: 2.1
hull(k, 42, 10.5, kl, sh, 26, 2, .1, 'steel', 'steel', 'steel', 1.0, 1.0, rows=31, flat=1.0, floor=0)
k.box('steel', (0, 1.0, -20.6), (10.3, 2.0, .3), .9); k.box('deck', (0, 2.06, 0), (10.3, .1, 41.4), .75)
for s in (-1, 1): k.box('steel', (s * 4.6, 2.55, 0), (.12, .95, 34), .85)
for z in np.arange(-19, 20, 6.3):
    for s in (-1, 1): k.lathe('metal', (s * 4.95, 2.1, z), [(.16, 0), (.16, .45), (.24, .5), (.24, .6), (.02, .62)], 10, .3)
M['barge'] = k
save(f'{OUT}/boats.glb', M)

# --- Banks -----------------------------------------------------------------
B = {}
k = Kit(); k.box('steel', (0, -.15, 0), (24, 1.5, 7), .9); k.box('deck', (0, .62, 0), (23.8, .06, 6.8), .9)
for x in np.arange(-11, 12, 5.5):
    for s in (-1, 1): k.lathe('metal', (x, .64, s * 3.1), [(.14, 0), (.14, .4), (.22, .45), (.22, .55), (.02, .56)], 10, .3)
    k.tube('rubber', [(x + .36 * np.cos(a), .1 + .36 * np.sin(a), -3.58) for a in np.linspace(0, 6.283, 15)], .11, 7)
B['pontoon'] = k
k = Kit(); k.box('plank', (0, 0, 0), (2.2, .10, 6), .95)
for x in (-.95, .95):
    for z in (-2.6, 0, 2.6): k.tube('log', [(x, -4.5, z), (x, .5, z)], .09, 7, .7)
    k.box('plank', (x, -.12, 0), (.12, .16, 6), .7)
B['jetty'] = k
k = Kit(); k.box('corr', (0, 1.30, 0), (2.44, 2.55, 6.06)); 
for x in (-1.22, 1.22):
    for z in (-3.03, 3.03): k.box('steel', (x, 1.3, z), (.16, 2.6, .16), .8)
for y in (.06, 2.56):
    for x in (-1.22, 1.22): k.box('steel', (x, y, 0), (.14, .14, 6.06), .8)
    for z in (-3.03, 3.03): k.box('steel', (0, y, z), (2.44, .14, .14), .8)
B['container'] = k
# Level-luffing port crane, as on the SCTP quays
k = Kit()
for x in (-2.6, 2.6):
    for z in (-2.6, 2.6): k.tube('paint', [(x, 0, z), (x * .62, 9.5, z * .62)], .22, 6)
for z in (-1.6, 1.6): k.tube('paint', [(-1.6, 9.4, z), (1.6, 9.4, z)], .2, 6)
k.lathe('steel', (0, 9.4, 0), [(1.9, 0), (1.9, .6)], 16, .6); k.box('paint', (0, 11.4, .8), (3.2, 2.9, 4.6)); k.box('glass', (1.62, 11.6, -.8), (.05, 1.3, 1.6))
def truss(a, b, w0, w1, n=9):
    a, b = np.array(a, float), np.array(b, float); q = np.linspace(0, 1, n + 1)
    c = lambda t, sx, sy: a + (b - a) * t + np.array([sx, sy, 0]) * (w0 + (w1 - w0) * t)
    for sx, sy in ((-1, -1), (1, -1), (0, 1)): k.tube('paint', [c(0, sx, sy), c(1, sx, sy)], .10, 5)
    for i in range(n):
        for (p, r) in (((-1, -1), (0, 1)), ((1, -1), (0, 1)), ((-1, -1), (1, -1))): k.tube('paint', [c(q[i], *p), c(q[i + 1], *r)], .045, 4)
truss((0, 11.5, -1.4), (0, 26, -17), .8, .3); truss((0, 12.6, 1.4), (0, 18.5, 1.0), .8, .3, 4); k.tube('metal', [(0, 18.8, 1.0), (0, 26, -17)], .04, 4, .2); k.tube('metal', [(0, 26, -17), (0, 9, -17)], .025, 4, .2); k.box('metal', (0, 8.8, -17), (.4, .6, .4), .3); k.box('steel', (0, 12.3, 4.4), (2.6, 1.8, 1.4), .5)
B['crane'] = k
# Market stall under a parasol
k = Kit(); k.box('plank', (0, .78, 0), (1.9, .05, .95))
for x in (-.85, .85):
    for z in (-.4, .4): k.box('plank_in', (x, .39, z), (.06, .78, .06), .7)
k.tube('metal', [(.1, 0, .55), (.1, 2.35, .55)], .022, 6, .7); a = np.linspace(0, 2 * np.pi, 9)
for i in range(8):
    R, y = 1.45, (2.05, 2.45); P = [[(.1, y[1], .55)] * 2, [(.1 + R * np.cos(a[i]), y[0], .55 + R * np.sin(a[i])), (.1 + R * np.cos(a[i + 1]), y[0], .55 + R * np.sin(a[i + 1]))]]
    c = [(.75, .08, .07), (.93, .80, .10)][i % 2]; P = np.array(P) + np.array([[[0, 0, 0]], [[0, 0, 0]]]); P[0, 0] += [.02 * np.cos(a[i]), 0, .02 * np.sin(a[i])]; P[0, 1] += [.02 * np.cos(a[i + 1]), 0, .02 * np.sin(a[i + 1])]
    k.grid('cloth', P, c); k.grid('cloth', P, tuple(q * .7 for q in c), flip=True)
for i in range(5): 
    c = [(.85, .10, .08), (.95, .75, .15), (.30, .55, .15), (.45, .25, .12), (.92, .92, .88)][i]; x = -.75 + i * .37
    k.lathe('plastic', (x, .81, -.08), [(.10, 0), (.165, .10), (.17, .10)], 12, [(.1, .3, .7), (.8, .15, .15), (.1, .5, .25)][i % 3])
    for _ in range(9): 
        q = rng.uniform(-.09, .09, 2); k.lathe('cloth', (x + q[0], .86 + rng.uniform(0, .06), -.08 + q[1]), [(.004, -.035), (.036, -.01), (.036, .015), (.004, .035)], 6, c)
B['stall'] = k
# Fisher's hut on stilts, plank walls and a tin roof
k = Kit()
for x in (-1.9, 1.9):
    for z in (-1.5, 1.5): k.tube('log', [(x, -1.6, z), (x, 2.6, z)], .07, 6, .7)
k.box('plank', (0, .55, .3), (4.4, .07, 4.2), .8); k.box('plank', (0, 1.5, -1.5), (3.8, 1.9, .05), .9); 
for x in (-1.9, 1.9): k.box('plank', (x, 1.5, -.1), (.05, 1.9, 2.8), .85)
k.box('plank', (-1.15, 1.5, 1.3), (1.5, 1.9, .05), .9); k.box('plank', (1.25, 1.5, 1.3), (1.3, 1.9, .05), .9); k.box('dark', (.1, 1.4, 1.24), (1.1, 1.7, .03), .05)
for s in (-1, 1): k.grid('tin', [[(-2.4, 3.15, .2), (2.4, 3.15, .2)], [(-2.4, 2.38, .2 + s * 2.35), (2.4, 2.38, .2 + s * 2.35)]], 1.0, flip=(s > 0)); k.grid('tin', [[(-2.4, 3.13, .2), (2.4, 3.13, .2)], [(-2.4, 2.36, .2 + s * 2.35), (2.4, 2.36, .2 + s * 2.35)]], .5, flip=(s < 0))
B['hut'] = k
# Fish rack, sacks, basin, net on poles, paddle, sign
k = Kit()
for x in (-1.4, 0, 1.4):
    for z in (-.45, .45): k.tube('log', [(x, -.2, z), (x, .95, z)], .03, 5, .7)
for z in np.linspace(-.5, .5, 12): k.tube('log', [(-1.6, .97, z), (1.6, .97, z)], .012, 4, .9)
for i in range(44): 
    x, z = rng.uniform(-1.5, 1.5), rng.uniform(-.42, .42); k.lathe('fish', (x, .995, z), [(.003, -.0), (.026, .004), (.02, .018), (.002, .02)], 6, rng.uniform(.5, 1), (1, 3.6))
B['rack'] = k
k = Kit()
def sack(x, y, z, r): 
    a = np.linspace(0, 2 * np.pi, 13); P = [[(x + (np.cos(w) * np.cos(r) * .46 - np.sin(w) * np.sin(r) * .27) * f, y + h, z + (np.cos(w) * np.sin(r) * .46 + np.sin(w) * np.cos(r) * .27) * f) for w in a] for f, h in ((.05, .30), (.72, .285), (1.0, .2), (1.04, .12), (.9, .02), (.05, 0))]; k.grid('sack', P, rng.uniform(.8, 1.05))
for i, (x, y, z) in enumerate([(-.5, 0, -.3), (.5, 0, -.28), (-.5, 0, .3), (.5, 0, .32), (0, .27, -.28), (.1, .27, .3), (-.75, .27, .0), (0, .54, 0)]): sack(x, y, z, rng.uniform(-.2, .2))
B['sacks'] = k
k = Kit(); k.lathe('plastic', (0, 0, 0), [(.0, .02), (.20, .015), (.30, .16), (.315, .165), (.30, .15), (.19, .0), (0, 0)], 18, 1.0); B['basin'] = k
k = Kit()
for x in (-2.6, 0, 2.6): k.tube('log', [(x, -.6, 0), (x, 1.9, 0)], .035, 5, .7)
P = [[(x, 1.8 - .32 * np.sin((x + 2.6) / 2.6 * np.pi) ** 2 - y, .06 * np.sin(x * 5 + y * 3)) for x in np.linspace(-2.6, 2.6, 21)] for y in np.linspace(0, 1.25, 5)]; k.grid('net', P); k.grid('net', P, flip=True); B['net'] = k
k = Kit(); k.tube('log_in', [(0, 0, 0), (0, 1.45, 0)], .018, 6); a = np.linspace(0, 1, 9); P = [[(s * .085 * np.sin(np.pi * min(.97, .12 + t * .88)) ** .7, -.62 * t + .02, 0) for s in (-1, 0, 1)] for t in a]; k.grid('log_in', P); k.grid('log_in', P, flip=True); B['paddle'] = k
k = Kit(); k.box('steel', (0, 1.6, 0), (3.4, .9, .06), (.08, .22, .50))
for x in (-1.4, 1.4): k.tube('metal', [(x, -.4, .05), (x, 2.1, .05)], .04, 6, .6)
B['sign'] = k
k = Kit(); k.lathe('paint', (0, -.5, 0), [(.0, -.5), (.62, -.45), (.66, .35), (.60, .5), (.18, 1.4), (.18, 1.9), (0, 1.95)], 16); k.lathe('white', (0, 1.42, 0), [(.12, 0), (.12, .16), (.0, .2)], 8); B['buoy'] = k
save(f'{OUT}/props.glb', B)
for D in (M, B):
    for n, kk in D.items(): print(n, sum(m.tris() for m in kk.values()), sorted(kk))
