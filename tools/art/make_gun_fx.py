"""Bakes assets/textures/fx/gun_fx.png, the atlas behind scripts/fx/effects_pool.gd (512 x 512).

Row 0 (128 px): four muzzle stars. Row 1: a flame tongue (left half) and a tracer streak (right half), both
running left to right. Row 2: four chipped bullet holes. Row 3: unused.
Run: python3 tools/art/make_gun_fx.py
"""
import os
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
C = 128
img = np.zeros((512, 512, 4), np.float32)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def hot(heat):
    """white-hot -> yellow -> orange -> red by heat 1..0"""
    stops = np.array([[0.75, 0.1, 0.02], [1.0, 0.38, 0.07], [1.0, 0.72, 0.28], [1.0, 0.97, 0.86]])
    x = np.clip(heat, 0, 1) * 3
    i = np.clip(x.astype(int), 0, 2)
    f = (x - i)[..., None]
    return stops[i] * (1 - f) + stops[i + 1] * f


def noise(h, w, cell, rng):
    g = rng.random((h // cell + 3, w // cell + 3)).astype(np.float32)
    y, x = np.mgrid[0:h, 0:w] / cell
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = y - yi, x - xi
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    return (g[yi, xi] * (1 - fx) + g[yi, xi + 1] * fx) * (1 - fy) + (g[yi + 1, xi] * (1 - fx) + g[yi + 1, xi + 1] * fx) * fy


yy, xx = (np.mgrid[0:C, 0:C] + 0.5) / C * 2 - 1
r = np.hypot(xx, yy)
ang = np.arctan2(yy, xx)
edge = 1 - ss(0.82, 0.97, r)
for k in range(4):
    rng = np.random.default_rng(100 + k)
    a = np.exp(-(r / 0.2) ** 2) * 1.2
    for _ in range(int(rng.integers(5, 8))):              # spikes of uneven length
        th, ln, wd = rng.uniform(-np.pi, np.pi), rng.uniform(0.45, 0.98), rng.uniform(0.05, 0.1)
        along = xx * np.cos(th) + yy * np.sin(th)
        across = np.abs(-xx * np.sin(th) + yy * np.cos(th))
        w = wd * np.clip(1 - along / ln, 0, 1) + 1e-4
        a += np.exp(-(across / w) ** 2) * (along > 0) * ss(0, 0.35, 1 - along / ln)
    a += np.exp(-(r / 0.42) ** 2) * (0.35 + 0.4 * noise(C, C, 14, rng))
    a = np.clip(a, 0, 1) * edge
    img[0:C, k * C:(k + 1) * C] = np.dstack([hot(a * 1.15 - 0.1), a])

rng = np.random.default_rng(7)
v, u = (np.mgrid[0:C, 0:256] + 0.5) / np.array([C, 256])[:, None, None]
v = v * 2 - 1
wob = (noise(C, 256, 26, rng) - 0.5) * 0.5 * u
w = 0.5 * np.sin(np.pi * np.clip(u * 0.92 + 0.08, 0, 1)) ** 0.7 * (1 - u * 0.45) + 1e-3
a = np.clip(1 - np.abs(v + wob) / w, 0, 1) ** 0.8 * (1 - ss(0.55, 0.98, u)) * ss(0, 0.05, u)
a *= 0.65 + 0.5 * noise(C, 256, 16, rng)
img[C:2 * C, 0:256] = np.dstack([hot(np.clip(a * 1.3 - u * 0.35, 0, 1)), np.clip(a, 0, 1)])
core = np.exp(-(v / 0.16) ** 2)
halo = np.exp(-(v / 0.42) ** 2) * 0.3
a = (core + halo) * ss(0.02, 0.8, u) * (1 - ss(0.94, 0.995, u)) * (1 - ss(0.8, 0.98, np.abs(v)))
img[C:2 * C, 256:512] = np.dstack([hot(0.35 + 0.65 * core), np.clip(a, 0, 1)])

for k in range(4):                                         # crater: dark core, chipped pale ring, soot
    rng = np.random.default_rng(300 + k)
    ph = rng.uniform(0, 6.28, 4)
    jag = 1 + 0.16 * np.sin(ang * 5 + ph[0]) + 0.12 * np.sin(ang * 8 + ph[1]) + 0.08 * np.sin(ang * 13 + ph[2])
    n = noise(C, C, 9, rng)
    rr = r / jag
    corea = 1 - ss(0.15, 0.24, rr)
    chip = (1 - ss(0.4, 0.5, rr + (n - 0.5) * 0.25)) * (1 - corea)
    soot = np.exp(-(r / 0.45) ** 2) * 0.42
    crack = np.zeros_like(r)
    for _ in range(4):
        th = rng.uniform(-np.pi, np.pi)
        along = xx * np.cos(th) + yy * np.sin(th)
        across = np.abs(-xx * np.sin(th) + yy * np.cos(th) + 0.04 * np.sin(along * 14 + ph[3]))
        crack = np.maximum(crack, (across < 0.016) * (along > 0.2) * (along < rng.uniform(0.55, 0.85)))
    light = 0.5 + 0.5 * np.clip((xx * 0.5 + yy) / np.maximum(r, 0.05), -1, 1)   # lit lower lip = reads as a dent
    col = np.dstack([(0.3 + 0.42 * light) * (0.75 + 0.5 * n) * s for s in (1.0, 0.96, 0.9)])
    alpha = np.clip(np.maximum.reduce([corea, chip * 0.92, soot, crack * 0.6]), 0, 1) * edge
    mixv = (chip * (1 - crack))[..., None]
    img[2 * C:3 * C, k * C:(k + 1) * C] = np.dstack([col * mixv + 0.025 * (1 - mixv), alpha])

out = os.path.join(ROOT, "assets", "textures", "fx", "gun_fx.png")
Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA").save(out)
print("wrote", os.path.normpath(out))
