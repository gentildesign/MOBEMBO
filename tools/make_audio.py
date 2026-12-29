"""Synthesised sounds: engines, water, weather, wildlife, likembe. Usage: python3 make_audio.py"""
import os, subprocess, wave, glob
import numpy as np
from scipy import signal as sg
R = 32000; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'audio'); os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(12)
def band(x, lo, hi, o=2): return sg.sosfilt(sg.butter(o, [lo, min(hi, R * .49)], 'band', fs=R, output='sos'), x)
def low(x, f, o=2): return sg.sosfilt(sg.butter(o, f, 'low', fs=R, output='sos'), x)
def noise(s): return rng.standard_normal(int(s * R))
def loop(x, f=1.0):
    k = int(f * R); w = np.sqrt(np.linspace(0, 1, k)); y = x[:-k].copy(); y[:k] = y[:k] * w + x[-k:] * w[::-1]; return y
def slow(n, hz, lo=0., hi=1.):
    q = np.interp(np.arange(n), np.linspace(0, n, max(4, int(n / R * hz) + 2)), rng.random(max(4, int(n / R * hz) + 2))); return lo + (hi - lo) * q
def out(n, x, lv=.8, q=4):
    x = np.asarray(x) / (np.abs(x).max() + 1e-9) * lv; p = f'/tmp/{n}.wav'
    with wave.open(p, 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype('<i2').tobytes())
    subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', p, '-c:a', 'libvorbis', '-q:a', str(q), f'{OUT}/{n}.ogg'], check=True); os.remove(p)
def engine(rate, cyl, sec, res, rough, hiss):
    """A train of combustion pulses through the exhaust's resonances. Whole number of cycles: it loops."""
    cyc = rate / 2; n = int(round(sec * cyc)) / cyc; N = int(n * R); x = np.zeros(N + R); k = 0; T = np.arange(0, n * cyc * cyl)
    gain = 1 + .18 * rng.standard_normal(cyl)
    for j in T:
        at = int((j / (cyc * cyl)) * R + rng.normal(0, rough * R / rate)); a = gain[int(j) % cyl] * (1 + .12 * rng.standard_normal()); L = int(R / rate * .9); e = np.exp(-np.arange(L) / (L * .16))
        x[max(0, at):max(0, at) + L] += a * e * (1 + .5 * rng.standard_normal(L))
    y = sum(g * band(x, f * .8, f * 1.25) for f, g in res) + .25 * low(x, 90); y += hiss * band(rng.standard_normal(len(x)), 1200, 6000) * (.4 + .6 * low(np.abs(x), 60)); y[:R] += y[N:N + R]; return y[:N]
out('moteur_hb', engine(52, 2, 3, ((120, 1.), (310, .8), (720, .5), (1700, .28)), .012, .05))
out('moteur_diesel', engine(17, 4, 4, ((55, 1.3), (140, 1.), (420, .5), (1100, .25)), .02, .04))
n = noise(13); a = slow(len(n), 1.6) ** 2
lap = band(n, 180, 900) * a + .6 * band(noise(13), 700, 2600) * slow(len(n), 3.5) ** 4 * 1.6
for _ in range(60):  # bubbles
    t = rng.integers(0, len(n) - 4000); f = rng.uniform(380, 1100); q = np.arange(3200) / R; lap[t:t + 3200] += .22 * rng.random() * np.sin(2 * np.pi * (f + 2200 * q) * q) * np.exp(-q * 42)
out('clapot', loop(lap)); w = band(noise(7), 250, 3800) * slow(7 * R, 7, .6, 1) + .7 * low(noise(7), 220); out('sillage', loop(w))
out('vent', loop(band(noise(13), 120, 620) * slow(13 * R, .7, .15, 1)))
r = band(noise(9), 900, 9000) * .5 + .5 * low(noise(9), 500)
for _ in range(2600): t = rng.integers(0, 9 * R - 400); r[t:t + 300] += rng.random() ** 3 * 2.4 * np.exp(-np.arange(300) / 40) * rng.standard_normal(300)
out('pluie', loop(r))
T = noise(6); e = np.exp(-np.linspace(0, 5, len(T))) * np.minimum(1, np.linspace(0, 14, len(T))); out('tonnerre', low(T, 130, 3) * e * slow(len(T), 6, .3, 1) + .25 * band(T, 150, 500) * e ** 2)
b = np.zeros(20 * R)
for _ in range(44):  # bulbuls, weavers, a coucal far off
    k = rng.integers(3); t = rng.integers(0, len(b) - 2 * R); g = rng.uniform(.15, 1)
    for j in range(rng.integers(3, 8)):
        d = [.09, .055, .22][k]; q = np.arange(int(d * R)) / R; f0 = [2600, 3900, 480][k] * rng.uniform(.92, 1.08); f = f0 * (1 + [.35, .2, -.05][k] * np.sin(np.pi * q / d * (1 + j % 2))); s = np.sin(2 * np.pi * np.cumsum(f) / R) * np.sin(np.pi * q / d) ** 1.5
        u = t + int(j * d * [1.5, 1.35, 1.25][k] * R); b[u:u + len(s)] += s * g * [.6, .4, .8][k]
out('oiseaux', b + .004 * noise(20), .6)
c = np.zeros(12 * R); q = np.arange(len(c)) / R
for _ in range(7): f = rng.uniform(3600, 5200); p = rng.uniform(1.6, 3.4); c += .25 * np.sin(2 * np.pi * f * q) * (np.sin(2 * np.pi * p * q + rng.uniform(0, 6)) > .1) * (.5 + .5 * np.sin(2 * np.pi * 42 * q)) * rng.uniform(.2, 1)
for _ in range(60): t = rng.integers(0, len(c) - R); s = np.arange(int(.16 * R)) / R; f = rng.uniform(420, 900); c[t:t + len(s)] += .9 * rng.random() * sg.square(2 * np.pi * 38 * s) * np.sin(2 * np.pi * f * s) * np.sin(np.pi * s / .16)
out('nuit', loop(band(c, 250, 7000)), .5)
q = np.arange(int(1.9 * R)) / R; e = np.minimum(1, q * 14) * np.minimum(1, (1.9 - q) * 9); out('corne', e * low(sum(sg.sawtooth(2 * np.pi * f * q) for f in (174, 219, 261.6)), 1500))
q = np.arange(int(1.1 * R)) / R; out('plouf', band(noise(1.1)[:len(q)], 200, 3500) * np.exp(-q * 5) * np.minimum(1, q * 60) + .4 * low(noise(1.1)[:len(q)], 200) * np.exp(-q * 9))
q = np.arange(int(.75 * R)) / R; out('pagaie', band(noise(.75)[:len(q)], 250, 2200) * np.sin(np.pi * np.minimum(1, q / .5)) ** 2 * np.exp(-q * 3))
q = np.arange(int(.5 * R)) / R; out('choc', (low(noise(.5)[:len(q)], 300) * 2 + sum(np.sin(2 * np.pi * f * q) for f in (92, 137, 241))) * np.exp(-q * 16))
q = np.arange(int(.09 * R)) / R; out('clic', np.sin(2 * np.pi * 640 * q) * np.exp(-q * 60), .35)
def pluck(f, d, bright=.5):
    """Likembe: a steel tongue over a gourd."""
    q = np.arange(int(d * R)) / R; return (np.sin(2 * np.pi * f * q) * np.exp(-q * 3.6) + bright * .35 * np.sin(2 * np.pi * f * 5.4 * q) * np.exp(-q * 17) + .22 * np.sin(2 * np.pi * f * 2 * q) * np.exp(-q * 7)) * np.minimum(1, q * 500) + .05 * band(rng.standard_normal(len(q)), 1500, 5000) * np.exp(-q * 45)
q = np.concatenate([pluck(784, .16), pluck(1046, .9)]); out('gain', q, .5)
bpm = 104; st = 60 / bpm / 3; bars = 16; N = int(bars * 12 * st * R); m = np.zeros(N + 3 * R); hz = lambda k: 220 * 2 ** ((k - 9 + 12) / 12)
CH = [(0, 4, 7), (5, 9, 12), (7, 11, 14), (5, 9, 12)]; PAT = [0, None, 2, 1, None, 2, 0, 2, None, 1, 2, None]
def put(t, s, g): k = max(0, int(t * R)); m[k:k + len(s)] += s * g
for bar in range(bars):
    c = CH[bar % 4]
    for i, p in enumerate(PAT):
        t = (bar * 12 + i) * st + rng.normal(0, .004)
        if p is not None: put(t, pluck(hz(c[p]) , 1.6), .5 * rng.uniform(.8, 1))
        if bar >= 4 and p is not None and rng.random() < .8: put(t, pluck(hz(c[(p + 1) % 3] + 12), 1.3, .8), .26 * rng.uniform(.7, 1))
        if i in (0, 6): put(t, pluck(hz(c[0]) / 4, 1.2, .1), .75)
        if bar >= 2 and i in (0, 3, 4, 7, 9): put(t, band(noise(.09), 2800, 7500) * np.exp(-np.linspace(0, 9, int(.09 * R))), .10)
        if bar >= 8 and i in (2, 5, 8, 11): k = [16, 14, 12, 11, 9, 7][(bar * 5 + i) % 6]; put(t, pluck(hz(k), 1.2, 1.0), .34)
m[:3 * R] += m[N:]; out('likembe', m[:N], .7, 5)
# A crowd made of the recorded voices, thrown together and heard from afar
V = []
for f in sorted(glob.glob(f'{OUT}/voix/*.ogg')): V.append(np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', f, '-f', 's16le', '-ac', '1', '-ar', str(R), '-'], capture_output=True).stdout, '<i2') / 32768)
c = np.zeros(26 * R)
for _ in range(190):
    v = V[rng.integers(len(V))]; p = rng.uniform(.84, 1.2); v = np.interp(np.arange(0, len(v) - 1, p), np.arange(len(v)), v); t = rng.integers(0, max(1, len(c) - len(v))); g = rng.uniform(.05, .5) ** 1.5; v = low(v, rng.uniform(900, 3500)); c[t:t + len(v)] += v[:len(c) - t] * g
d = int(.043 * R); c[d:] += .4 * low(c, 1500)[:-d]; out('foule', loop(c, 2), .7)
