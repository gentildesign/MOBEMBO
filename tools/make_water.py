"""Tileable normal map of wind ripples (an ocean spectrum), and foam. Usage: python3 make_water.py"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'water'); os.makedirs(OUT, exist_ok=True); n = 1024; rng = np.random.default_rng(4)
kx, ky = np.meshgrid(np.fft.fftfreq(n, 1 / n), np.fft.fftfreq(n, 1 / n)); k = np.hypot(kx, ky); k[0, 0] = 1; c = (kx * .86 + ky * .5) / k
P = np.where(k < 3, 0, k ** -3.6 * np.exp(-(7 / k) ** 2) * np.exp(-(k / 190) ** 2) * (.28 + .72 * c ** 2)); h = np.fft.ifft2(np.sqrt(P) * (rng.standard_normal((n, n)) + 1j * rng.standard_normal((n, n)))).real; h /= h.std()
s = .0085 * n / 2; gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s; print('slope', gx.std()); f = .42 / gx.std(); gx, gy = gx * f, gy * f; q = np.sqrt(gx ** 2 + gy ** 2 + 1)
Image.fromarray((np.dstack([-gx / q, gy / q, 1 / q]) * 127.5 + 127.5).astype(np.uint8)).save(f'{OUT}/ripples_nor.png')
p = rng.random((900, 2)); im = np.ones((n, n)); ii = (p * n).astype(int); im[ii[:, 1], ii[:, 0]] = 0; t = nd.distance_transform_edt(np.tile(im, (3, 3)))[n:2 * n, n:2 * n]; t /= t.max()
p = rng.random((9000, 2)); im = np.ones((n, n)); ii = (p * n).astype(int); im[ii[:, 1], ii[:, 0]] = 0; u = nd.distance_transform_edt(np.tile(im, (3, 3)))[n:2 * n, n:2 * n]; u /= u.max()
g = nd.gaussian_filter(rng.standard_normal((n, n)), 30, mode='wrap'); g /= g.std(); F = np.clip((t * 1.3 - .25) * 1.2 + .25 * g, 0, 1) * .65 + .55 * np.clip(u * 1.7 - .2, 0, 1); Image.fromarray((F.clip(0, 1) * 255).astype(np.uint8)).save(f'{OUT}/foam.png')
b = sum(nd.zoom(np.pad(rng.standard_normal((2 ** o, 2 ** o)), 2, mode='wrap'), 512 / 2 ** o, order=3, mode='grid-wrap', grid_mode=True)[int(1024 / 2 ** o):int(1024 / 2 ** o) + 512, int(1024 / 2 ** o):int(1024 / 2 ** o) + 512] / 2 ** (o - 2) for o in range(2, 8)); b = (b - b.min()) / (b.max() - b.min()); Image.fromarray((b * 255).astype(np.uint8)).save(f'{OUT}/../tex/noise.png')
# Tileable fractal noise used by the ground, the clouds and the walls (replaces the one above)
kx, ky = np.meshgrid(np.fft.fftfreq(512, 1 / 512), np.fft.fftfreq(512, 1 / 512)); k = np.hypot(kx, ky); k[0, 0] = 1; r = np.random.default_rng(8)
h = np.fft.ifft2(np.where(k < 2, 0, k ** -1.75) * np.fft.fft2(r.standard_normal((512, 512)))).real; Image.fromarray((np.clip((h - h.mean()) / h.std() / 5 + .5, 0, 1) * 255).astype(np.uint8)).save(f'{OUT}/../tex/noise.png')
