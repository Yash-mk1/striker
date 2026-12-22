#!/usr/bin/env python3
"""Repaints the town's own surface textures at 1024 x 1024 with real relief: hewn stone, flagstones, clay tiles,
trowelled plaster, roof tiles and planks. Each one is a height field first; colour, normals, ambient occlusion and
roughness are all taken from it, so scratches, chips and joints agree with each other. All original, all tileable,
same names and average colours as before (tools/art/make_town_assets.py made the first, flat versions).
  python3 tools/art/make_surfaces.py [name ...]
"""
import os, sys
import cv2
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures")
N = 1024
Y, X = np.mgrid[0:N, 0:N].astype(np.float32)


def noise(beta, seed, sx=1.0, sy=1.0, hi=None):
    """Periodic noise, mean 0, deviation 1. sx / sy > 1 stretch it along that axis; hi cuts coarse waves."""
    f = np.fft.rfft2(np.random.default_rng(seed).standard_normal((N, N)))
    fy, fx = np.fft.fftfreq(N)[:, None] * N * sy, np.fft.rfftfreq(N)[None] * N * sx
    d = np.sqrt(fx * fx + fy * fy)
    d[0, 0] = 1
    f /= d ** beta
    if hi:
        f *= 1 - np.exp(-(d / hi) ** 2)
    f[0, 0] = 0
    a = np.fft.irfft2(f, s=(N, N)).astype(np.float32)
    return a / a.std()


def blur(a, s):
    k = int(s * 3) + 1
    return cv2.GaussianBlur(np.pad(a, k, mode="wrap"), (0, 0), s)[k:-k, k:-k]


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def warp(a, dx, dy):
    return cv2.remap(np.pad(a, 32, mode="wrap").astype(np.float32), X + dx.astype(np.float32) + 32, Y + dy.astype(np.float32) + 32, cv2.INTER_LINEAR)


def cells(count, seed):
    """Voronoi: distance to the nearest edge (pixels) and a random number per cell."""
    p = np.random.default_rng(seed).random((count, 2)) * N
    d1 = np.full((N, N), 1e9, np.float32); d2 = d1.copy(); idx = np.zeros((N, N), np.int32)
    v1 = np.zeros((N, N, 2), np.float32); v2 = v1.copy()
    for i, (px, py) in enumerate(p):
        v = np.stack([(X - px + N / 2) % N - N / 2, (Y - py + N / 2) % N - N / 2], -1)
        d = (v * v).sum(-1)
        near = d < d1; second = ~near & (d < d2)
        d2 = np.where(near, d1, np.where(second, d, d2)); v2 = np.where(near[..., None], v1, np.where(second[..., None], v, v2))
        d1 = np.where(near, d, d1); v1 = np.where(near[..., None], v, v1); idx[near] = i
    edge = (d2 - d1) / (2 * np.sqrt(((v1 - v2) ** 2).sum(-1)) + 1e-3)
    return edge.astype(np.float32), np.random.default_rng(seed + 1).random(count).astype(np.float32)[idx]


def cracks(seed, count, keep):
    e, _ = cells(count, seed)
    e = warp(e, noise(1.5, seed + 2) * 7, noise(1.5, seed + 3) * 7)
    return sstep(2.2, 0.4, e) * sstep(1 - keep * 2, 1.6 - keep * 2, noise(2.0, seed + 4) * 0.5 + 0.5)


def save(name, col, h, rough, relief, ao_amt=0.9, dirt=1.0):
    """h in pixels of height; col is the sRGB paint before the relief is worked into it."""
    cav = np.clip((blur(h, 7) - h) / 6, -1, 1)                        # hollows > 0, ridges < 0
    fine = np.clip((blur(h, 1.6) - h) / 1.6, -1, 1)
    col = col * (1 - dirt * (0.34 * np.clip(cav, 0, 1) - 0.12 * np.clip(-cav, 0, 1) + 0.16 * fine))[..., None]
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * relief
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * relief
    ln = np.sqrt(gx * gx + gy * gy + 1)
    nm = np.stack([-gx / ln, gy / ln, 1 / ln], -1) * 0.5 + 0.5
    ao = np.clip(1 - ao_amt * np.clip((blur(h, 10) - h) / 9, 0, 1), 0, 1)
    arm = np.stack([ao, np.clip(rough + 0.1 * cav, 0.05, 1), np.zeros_like(h)], -1)
    d = os.path.join(ROOT, name)
    for s, a, q in (("diff", col, 92), ("nor_gl", nm, 93), ("arm", arm, 90)):
        cv2.imwrite(os.path.join(d, f"{name}_{s}.jpg"), (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, q])
    print("wrote", name, "mean", (col.reshape(-1, 3).mean(0) * 255).round())


def bond(rows, seed, gap, wob, chip, shift=0.5):
    """Coursed stones. rows = stones per course. Returns distance in from the joint (px) and random numbers per stone."""
    wx, wy = noise(1.7, seed, hi=3) * wob, noise(1.7, seed + 1, hi=3) * wob
    x, y = (X + wx) % N, (Y + wy) % N
    rh = N / len(rows)
    r = np.minimum((y / rh).astype(int), len(rows) - 1)
    cw = N / np.array(rows, np.float32)[r]
    xo = (x + (r % 2) * cw * shift) % N
    c = np.minimum((xo / cw).astype(int), np.array(rows)[r] - 1)
    fx, fy = xo - c * cw, y - r * rh
    dx, dy = np.minimum(fx, cw - fx), np.minimum(fy, rh - fy)
    rad = 9.0                                                         # rounded corners
    qx, qy = np.maximum(rad - dx, 0), np.maximum(rad - dy, 0)
    d = np.where((dx < rad) & (dy < rad), rad - np.hypot(qx, qy), np.minimum(dx, dy)) - gap
    d -= chip * sstep(0.7, 2.4, noise(1.1, seed + 5, hi=10)) * sstep(26, 0, d)
    ids = r * 16 + c
    rnd = np.random.default_rng(seed + 9).random((len(rows) * 16, 6)).astype(np.float32)[ids]
    return d, rnd, fx / cw - 0.5, fy / rh - 0.5


def tone(rnd, base, vary, hue):
    c = np.array(base, np.float32) * (1 + vary * (rnd[..., 0:1] * 2 - 1))
    return c + hue * (rnd[..., 1:4] * 2 - 1)


def hewn(name, rows, base, mortar, seed, gap=4.0, wob=2.6, chip=10, dome=5.0, rough=0.86, relief=0.8, pits=1.0, vary=0.09, hue=0.028, lines=0.5, shift=0.5):
    d, rnd, u, v = bond(rows, seed, gap, wob, chip, shift)
    inside = sstep(-1.0, 2.0, d)
    prof = sstep(0, 15, d) * 9 + sstep(0, 60, d) * dome * 0.5
    tilt = (u * (rnd[..., 4] - 0.5) + v * (rnd[..., 5] - 0.5)) * 7 + (rnd[..., 3] - 0.5) * 3
    rock = noise(1.25, seed + 20, hi=6) * 1.15 + noise(0.55, seed + 21, hi=40) * 0.42
    pit = sstep(1.35, 2.6, noise(0.75, seed + 22, hi=30)) * 3.2 * pits
    # tooling: faint chisel strokes, a different slant on every stone
    ang = rnd[..., 2] * np.pi
    tool = np.sin((X * np.cos(ang) + Y * np.sin(ang)) * 0.42 + noise(1.6, seed + 23) * 1.3) * lines * sstep(-0.2, 1.0, noise(2.0, seed + 24))
    crack = cracks(seed + 30, 26, 0.2) * (rnd[..., 0] > 0.55)            # only some stones are cracked
    stone = prof + tilt * sstep(0, 20, d) + rock - pit + tool - crack * 4
    sand = noise(0.35, seed + 40) * 0.5 - 3.0 + noise(1.6, seed + 41) * 0.8
    h = sand * (1 - inside) + stone * inside
    col = tone(rnd, base, vary, hue)
    veins = noise(1.7, seed + 50, sx=1.0, sy=2.6)
    col = col * (1 + 0.045 * veins + 0.05 * noise(1.9, seed + 51) + 0.03 * noise(0.4, seed + 52))[..., None]
    col += (sstep(0.9, 2.4, noise(1.5, seed + 53))[..., None]) * np.array([0.03, 0.0, -0.05])          # iron staining
    col *= (1 + 0.10 * sstep(14, 2, d) * inside * (0.5 + 0.5 * noise(1.0, seed + 54).clip(-1, 1)))[..., None]   # worn, paler edges
    col *= (1 - 0.4 * crack - 0.12 * np.clip(pit / 3, 0, 1))[..., None]
    m = np.array(mortar, np.float32) * (1 + 0.08 * noise(0.5, seed + 60))[..., None]
    save(name, m * (1 - inside[..., None]) + col * inside[..., None], h, rough, relief)


def stucco(name, base, seed):
    # Trowel sweeps: short curved ridges, from noise stretched two ways and bent.
    a = warp(noise(1.1, seed, sx=0.8, sy=1.7, hi=9), noise(2.0, seed + 1) * 22, noise(2.0, seed + 2) * 22)
    b = warp(noise(1.1, seed + 3, sx=1.7, sy=0.8, hi=9), noise(2.0, seed + 4) * 22, noise(2.0, seed + 5) * 22)
    m = sstep(-0.6, 0.6, noise(2.1, seed + 6))
    sweep = a * m + b * (1 - m)
    ridge = np.clip(1.2 - np.abs(sweep) * 2.2, 0, 1)
    sand = noise(0.3, seed + 7, hi=60)
    pit = sstep(2.1, 3.2, noise(0.7, seed + 8, hi=40))
    h = sweep * 1.0 + ridge * 0.9 + sand * 0.42 - pit * 2.5 + noise(2.2, seed + 10) * 1.2
    low = noise(2.3, seed + 11)
    col = np.array(base, np.float32) * (1 + 0.035 * low + 0.012 * sweep.clip(-2, 2) + 0.016 * sand)[..., None]
    col += low[..., None] * np.array([0.008, 0.0, -0.008])
    worn = sstep(1.1, 2.6, noise(1.6, seed + 12) + 0.25 * sweep)[..., None]
    col = col * (1 - worn * 0.10) + worn * 0.10 * np.array([0.93, 0.87, 0.78])                          # thin top coat
    col *= (1 - 0.16 * pit)[..., None]
    save(name, col, h, 0.9, 0.45, 0.5, 0.14)


def roof(name, seed):
    rows = 8; s = N // rows
    r = (Y // s).astype(int); xo = (X + (r % 2) * s / 2 + noise(1.6, seed) * 1.2) % N
    c = np.minimum((xo // s).astype(int), rows - 1); u = (xo - c * s) / s; t = (Y - r * s) / s
    rnd = np.random.default_rng(seed).random((rows * 16, 6)).astype(np.float32)[r * 16 + c]
    lip = 0.9 + 0.06 * (rnd[..., 4] - 0.5) - 0.03 * np.abs(u - 0.5)
    curve = np.sin(np.pi * np.clip(u, 0, 1)) ** 0.8
    h = curve * 26 + sstep(0, lip, t) * 20 * (t < lip) + (t < lip) * 3 + noise(1.0, seed + 1, hi=8) * 0.9 + noise(0.4, seed + 2) * 0.35
    h -= sstep(0.93, 1.0, np.abs(u * 2 - 1)) * 10
    col = tone(rnd, (0.70, 0.33, 0.20), 0.17, 0.035)
    col *= (0.86 + 0.2 * curve - 0.35 * (t >= lip) - 0.22 * sstep(0.25, 0.0, t))[..., None]
    col *= (1 + 0.07 * noise(1.5, seed + 3) + 0.03 * noise(0.4, seed + 4))[..., None]
    lich = sstep(1.5, 2.3, noise(1.05, seed + 5, hi=8))[..., None]
    col = col * (1 - 0.5 * lich) + 0.5 * lich * np.array([0.62, 0.58, 0.42])
    soot = sstep(0.6, 2.2, noise(1.8, seed + 6))[..., None]
    save(name, col * (1 - 0.25 * soot), h, 0.8, 0.34, 0.8)


def planks(name, seed, base=(0.53, 0.35, 0.19), cnt=8):
    w = N / cnt
    x = (X + noise(2.2, seed) * 1.0) % N
    c = np.minimum((x // w).astype(int), cnt - 1); f = x - c * w; d = np.minimum(f, w - f)
    rnd = np.random.default_rng(seed).random((cnt, 6)).astype(np.float32)[c]
    # grain: rings stretched along the board and bent round knots
    knot = np.zeros((N, N), np.float32); bend = np.zeros((N, N), np.float32)
    rg = np.random.default_rng(seed + 1)
    for k in range(9):
        kx, ky, kr = (rg.integers(cnt) + rg.uniform(.3, .7)) * w, rg.uniform(0, N), rg.uniform(7, 13)
        dx, dy = X - kx, (Y - ky + N / 2) % N - N / 2
        q = np.exp(-((dx / (kr * 2.2)) ** 2 + (dy / (kr * 5)) ** 2)); bend += q * np.sign(dx) * 14 * (1 - np.exp(-np.abs(dx) / 6))
        knot = np.maximum(knot, sstep(1.15, 0.8, np.hypot(dx, dy * 0.75) / kr))
    ys = (Y + rnd[..., 4] * 700) % N
    g = noise(1.0, seed + 2, sx=0.12, sy=2.6)
    g = cv2.remap(np.pad(g, 32, mode="wrap"), ((f + rnd[..., 5] * 600 - bend * (d > 3)) % N + 32).astype(np.float32), (ys + 32).astype(np.float32), cv2.INTER_LINEAR)
    fibre = noise(0.5, seed + 3, sx=0.05, sy=3.0)
    ring = np.sin((f - bend) * 0.33 + g * 2.4 + rnd[..., 3] * 6)
    h = sstep(0, 5, d) * 8 + ring * 0.55 + g * 0.5 + fibre * 0.55 + (rnd[..., 2] - .5) * 4 - sstep(1.5, 2.6, fibre) * 2 - knot * 1.5
    col = tone(rnd, base, 0.15, 0.018) * (1 + 0.09 * ring + 0.08 * g + 0.05 * fibre)[..., None]
    col *= (1 - 0.55 * knot * (0.75 + 0.25 * np.sin(np.hypot(X, Y))) - 0.62 * sstep(3.5, 0.5, d))[..., None]
    nail = np.zeros((N, N), np.float32)
    for yy in (40, 552):
        for k in range(cnt):
            for sx in (.25, .75): nail = np.maximum(nail, sstep(6.5, 4.5, np.hypot(X - (k + sx) * w, Y - yy)))
    col = col * (1 - nail[..., None]) + nail[..., None] * np.array([0.13, 0.115, 0.105])
    save(name, col, h + nail * 1.5, 0.74, 0.62, 0.8)


SETS = {
    "stone_blocks": lambda n: hewn(n, [3, 2, 3, 2], (0.78, 0.69, 0.545), (0.46, 0.395, 0.31), 11, dome=6),
    "sandstone_tiles": lambda n: hewn(n, [4, 4, 4, 4], (0.76, 0.645, 0.495), (0.40, 0.34, 0.27), 23, gap=3.4, wob=2.0, chip=8, dome=2.0, relief=0.6, pits=0.8, lines=0.25),
    "terracotta_tiles": lambda n: hewn(n, [4, 4, 4, 4], (0.70, 0.375, 0.245), (0.68, 0.60, 0.49), 37, gap=4.2, wob=0.9, chip=7, dome=1.6, relief=0.5, rough=0.74, pits=0.6, vary=0.12, hue=0.02, lines=0.0, shift=0.0),
    "stucco_terracotta": lambda n: stucco(n, (0.80, 0.45, 0.295), 101),
    "stucco_cream": lambda n: stucco(n, (0.87, 0.80, 0.655), 131),
    "stucco_lavender": lambda n: stucco(n, (0.585, 0.52, 0.735), 161),
    "roof_tiles": lambda n: roof(n, 71),
    "wood_planks": lambda n: planks(n, 83),
}

if __name__ == "__main__":
    for name in sys.argv[1:] or SETS:
        old = cv2.imread(os.path.join(ROOT, name, name + "_diff.jpg"))[..., ::-1].reshape(-1, 3).mean(0).round()
        SETS[name](name)
        print("   was", old)
