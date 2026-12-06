#!/usr/bin/env python3
"""Generates the original (procedural) decal textures for the Foundry detail pass:
soft contact-shadow gradient, wall grime / damage atlas, floor wear atlas, two floor mosaics.
Run from the project root:   python3 tools/art/make_map_decals.py
All output is RGBA png under assets/textures/decals/.
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "textures", "decals")
os.makedirs(OUT, exist_ok=True)


def fnoise(h, w, beta, seed):
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((h, w)))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    d = np.sqrt(fx * fx + fy * fy)
    d[0, 0] = 1.0
    f = f / d ** beta
    f[0, 0] = 0
    a = np.real(np.fft.ifft2(f))
    return (a - a.min()) / (a.max() - a.min() + 1e-9)


def rgba(rgb, alpha):
    a = np.clip(alpha, 0, 1)
    img = np.zeros(alpha.shape + (4,), np.uint8)
    img[..., 0] = rgb[0]
    img[..., 1] = rgb[1]
    img[..., 2] = rgb[2]
    img[..., 3] = (a * 255).astype(np.uint8)
    return img


def smooth(x, lo, hi):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def paste_cell(atlas, cell, tile, cs, cols):
    cx, cy = (cell % cols) * cs, (cell // cols) * cs
    atlas[cy:cy + cs, cx:cx + cs] = tile


# ----------------------------------------------------------------- contact shadow (u = across, v = along)
def ao_edge():
    w = 128
    t = np.linspace(0, 1, w)[None, :].repeat(8, 0)         # 0 at the wall, 1 away from it
    a = (1.0 - t) ** 2.2
    img = rgba((14, 10, 20), a * 0.62)
    Image.fromarray(img).save(os.path.join(OUT, "ao_edge.png"))


# ----------------------------------------------------------------- wall atlas 4 x 2 (cell 128)
def wall_atlas():
    cs, cols = 128, 4
    atlas = np.zeros((cs * 2, cs * cols, 4), np.uint8)
    yy, xx = np.mgrid[0:cs, 0:cs] / cs

    # 0: long vertical rain streaks (dark at the top, fading down)
    n = fnoise(cs, cs, 1.0, 1)
    streak = np.zeros((cs, cs))
    rng = np.random.default_rng(3)
    for _ in range(9):
        x0 = rng.uniform(0.1, 0.9)
        wd = rng.uniform(0.012, 0.04)
        ln = rng.uniform(0.5, 1.0)
        prof = np.exp(-((xx - x0) / wd) ** 2) * (1 - smooth(yy, 0.0, ln))
        streak += prof * rng.uniform(0.5, 1.0)
    paste_cell(atlas, 0, rgba((40, 32, 28), np.clip(streak, 0, 1) * 0.55 * (0.6 + 0.6 * n)), cs, cols)

    # 1: damp patch, dark mottled blob growing from the bottom
    n2 = fnoise(cs, cs, 1.6, 5)
    blob = 1.0 - smooth(yy + (n2 - 0.5) * 0.5, 0.15, 0.85)
    blob *= smooth(0.5 - np.abs(xx - 0.5) + (n2 - 0.5) * 0.35, 0.05, 0.3)
    paste_cell(atlas, 1, rgba((46, 40, 36), blob * 0.7), cs, cols)

    # 2: plaster loss showing brick (irregular edge)
    n3 = fnoise(cs, cs, 1.4, 7)
    d = np.sqrt(((xx - 0.5) * 1.3) ** 2 + ((yy - 0.5) * 1.0) ** 2)
    mask = smooth(0.42 - d + (n3 - 0.5) * 0.5, 0.0, 0.05)
    brick = np.zeros((cs, cs, 3))
    for r_i in range(10):
        for c_i in range(5):
            ox = (c_i + (0.5 if r_i % 2 else 0)) / 5.0
            oy = r_i / 10.0
            inside = (np.abs(xx - ox - 0.1) < 0.088) & (np.abs(yy - oy - 0.05) < 0.042)
            shade = 0.55 + 0.35 * ((r_i * 7 + c_i * 13) % 5) / 5
            brick[inside] = np.array([150, 70, 50]) * shade
    mortar = (brick.sum(2) == 0)
    brick[mortar] = np.array([120, 108, 96])
    edge = smooth(mask, 0.0, 1.0) - smooth(mask, 0.6, 1.0) * 0.0
    img = np.zeros((cs, cs, 4), np.uint8)
    img[..., :3] = brick.astype(np.uint8)
    shadow = smooth(0.43 - d + (n3 - 0.5) * 0.5, -0.05, 0.0) * (1 - mask)
    img[..., 3] = (np.clip(mask, 0, 1) * 255).astype(np.uint8)
    # dark rim so the hole reads as recessed
    rim = np.clip(smooth(0.43 - d + (n3 - 0.5) * 0.5, 0.0, 0.1) - smooth(0.43 - d + (n3 - 0.5) * 0.5, 0.1, 0.2), 0, 1)
    img[..., :3] = (img[..., :3] * (1 - 0.45 * rim[..., None])).astype(np.uint8)
    paste_cell(atlas, 2, img, cs, cols)

    # 3: cracks
    im = Image.new("L", (cs * 2, cs * 2), 0)
    dr = ImageDraw.Draw(im)
    rng = np.random.default_rng(11)
    def crack(x, y, ang, steps, wd):
        for _ in range(steps):
            ang += rng.normal(0, 0.45)
            nx, ny = x + math.cos(ang) * 9, y + math.sin(ang) * 9
            dr.line([x, y, nx, ny], fill=255, width=wd)
            if rng.random() < 0.18:
                crack(nx, ny, ang + rng.choice([-1, 1]) * 0.9, steps // 3, max(1, wd - 1))
            x, y = nx, ny
    crack(cs * 0.9, 4, math.pi / 2 + 0.1, 24, 3)
    crack(cs * 1.1, cs * 1.9, -math.pi / 2, 10, 2)
    im = im.filter(ImageFilter.GaussianBlur(0.9)).resize((cs, cs), Image.LANCZOS)
    paste_cell(atlas, 3, rgba((30, 24, 22), np.asarray(im) / 255.0 * 0.85), cs, cols)

    # 4: soot / grime band along the top edge
    n4 = fnoise(cs, cs, 1.2, 13)
    band = 1.0 - smooth(yy + (n4 - 0.5) * 0.35, 0.0, 0.55)
    paste_cell(atlas, 4, rgba((30, 26, 28), band * 0.6), cs, cols)

    # 5: sun-bleached / salt stains (light, patchy)
    n5 = fnoise(cs, cs, 1.7, 17)
    paste_cell(atlas, 5, rgba((255, 244, 222), smooth(n5, 0.45, 0.8) * 0.28), cs, cols)

    # 6: pasted poster (colourful rectangle, torn bottom)
    img = np.zeros((cs, cs, 4), np.uint8)
    pw, ph = 0.62, 0.8
    m = (np.abs(xx - 0.5) < pw / 2) & (yy > 0.1) & (yy < 0.1 + ph - 0.06 * np.abs(np.sin(xx * 30)))
    img[m] = (235, 222, 190, 255)
    band = m & (yy < 0.38)
    img[band] = (196, 60, 52, 255)
    star = m & (((xx - 0.5) ** 2 + (yy - 0.62) ** 2) < 0.012)
    img[star] = (40, 60, 120, 255)
    for k in range(4):
        ln = m & (np.abs(yy - (0.44 + k * 0.045)) < 0.008) & (np.abs(xx - 0.5) < 0.2)
        img[ln] = (70, 60, 56, 255)
    paste_cell(atlas, 6, img, cs, cols)

    # 7: painted arrow / marker stripe (clean, bold)
    img = np.zeros((cs, cs, 4), np.uint8)
    shaft = (np.abs(xx - 0.5) < 0.08) & (yy > 0.25) & (yy < 0.85)
    head = (yy > 0.1) & (yy < 0.34) & (np.abs(xx - 0.5) < (yy - 0.1) * 0.9)
    img[shaft | head] = (244, 238, 224, 235)
    paste_cell(atlas, 7, img, cs, cols)
    Image.fromarray(atlas).save(os.path.join(OUT, "wall_decals.png"))


# ----------------------------------------------------------------- floor atlas 4 x 2 (cell 128)
def floor_atlas():
    cs, cols = 128, 4
    atlas = np.zeros((cs * 2, cs * cols, 4), np.uint8)
    yy, xx = np.mgrid[0:cs, 0:cs] / cs
    r = np.sqrt((xx - .5) ** 2 + (yy - .5) ** 2)

    n = fnoise(cs, cs, 1.5, 21)
    paste_cell(atlas, 0, rgba((52, 40, 34), smooth(0.5 - r + (n - 0.5) * 0.55, 0.0, 0.22) * 0.55), cs, cols)  # dirt blotch

    im = Image.new("L", (cs * 2, cs * 2), 0)
    dr = ImageDraw.Draw(im)
    rng = np.random.default_rng(23)
    def crack(x, y, ang, steps, wd):
        for _ in range(steps):
            ang += rng.normal(0, 0.5)
            nx, ny = x + math.cos(ang) * 8, y + math.sin(ang) * 8
            dr.line([x, y, nx, ny], fill=255, width=wd)
            if rng.random() < 0.2:
                crack(nx, ny, ang + rng.choice([-1, 1]) * 0.8, steps // 3, max(1, wd - 1))
            x, y = nx, ny
    crack(cs, cs, 0.3, 22, 3)
    crack(cs, cs, 0.3 + math.pi, 22, 3)
    im = im.filter(ImageFilter.GaussianBlur(0.8)).resize((cs, cs), Image.LANCZOS)
    paste_cell(atlas, 1, rgba((34, 26, 24), np.asarray(im) / 255.0 * 0.85), cs, cols)                       # cracks

    n2 = fnoise(cs, cs, 1.9, 25)
    paste_cell(atlas, 2, rgba((90, 74, 60), smooth(0.46 - r + (n2 - 0.5) * 0.4, 0.0, 0.1) * 0.35), cs, cols)  # damp stain

    img = np.zeros((cs, cs, 4), np.uint8)                                                                   # manhole cover
    rr = r * 2
    disk = rr < 0.9
    ring = (rr > 0.78) & (rr < 0.9)
    img[disk] = (58, 56, 58, 255)
    img[ring] = (40, 38, 40, 255)
    for k in range(-4, 5):
        bar = disk & ~ring & (np.abs((xx - .5) * 0.7 + (yy - .5) * 0.7 - k * 0.07) < 0.012)
        img[bar] = (84, 80, 82, 255)
    paste_cell(atlas, 3, img, cs, cols)

    rng = np.random.default_rng(29)                                                                         # leaf litter
    img = np.zeros((cs, cs, 4), np.uint8)
    pil = Image.fromarray(img)
    dr = ImageDraw.Draw(pil)
    for _ in range(26):
        x, y = rng.uniform(10, cs - 10, 2)
        a = rng.uniform(0, math.tau)
        c = [(120, 130, 50, 235), (150, 110, 40, 235), (110, 70, 36, 235), (90, 120, 54, 235)][rng.integers(4)]
        dr.ellipse([x - 4, y - 2, x + 4, y + 2], fill=c)
    paste_cell(atlas, 4, np.asarray(pil.filter(ImageFilter.GaussianBlur(0.4))), cs, cols)

    n3 = fnoise(cs, cs, 1.1, 31)                                                                            # worn foot path (long scuff)
    lane = smooth(0.34 - np.abs(xx - 0.5) + (n3 - 0.5) * 0.3, 0.0, 0.2)
    paste_cell(atlas, 5, rgba((255, 238, 210), lane * 0.16), cs, cols)

    n4 = fnoise(cs, cs, 1.3, 35)                                                                            # chipped tile corner
    paste_cell(atlas, 6, rgba((44, 34, 30), smooth(0.28 - np.minimum(xx, yy) * 0.9 + (n4 - 0.5) * 0.3, 0.0, 0.08) * 0.6), cs, cols)

    img = np.zeros((cs, cs, 4), np.uint8)                                                                   # painted lane stripe / chevron
    chev = (np.abs((xx - 0.5)) + yy * 0.7 > 0.30) & (np.abs((xx - 0.5)) + yy * 0.7 < 0.42) & (yy < 0.7)
    img[chev] = (240, 214, 120, 190)
    paste_cell(atlas, 7, img, cs, cols)
    Image.fromarray(atlas).save(os.path.join(OUT, "floor_decals.png"))


# ----------------------------------------------------------------- mosaics (square, alpha circle)
def mosaic(name, points, c1, c2, c3, seed):
    s = 256
    yy, xx = np.mgrid[0:s, 0:s] / s
    x, y = xx - 0.5, yy - 0.5
    r = np.sqrt(x * x + y * y) * 2
    ang = np.arctan2(y, x)
    img = np.zeros((s, s, 4), np.uint8)
    disk = r < 0.98
    base = np.array(c1, float)
    img[disk, :3] = base
    ring1 = (r > 0.86) & (r < 0.94)
    ring2 = (r > 0.62) & (r < 0.68)
    ring3 = (r > 0.3) & (r < 0.34)
    img[ring1 & disk, :3] = c3
    img[ring2 & disk, :3] = c2
    img[ring3 & disk, :3] = c3
    star = (np.abs(np.cos(ang * points / 2)) ** 2.6 * 0.58 > r - 0.04) & (r < 0.6)
    img[star & disk, :3] = c2
    core = r < 0.16
    img[core, :3] = c3
    # tiny tile grid
    grid = ((np.floor(xx * 48) + np.floor(yy * 48)) % 2) * 6
    img[..., :3] = np.clip(img[..., :3].astype(int) - grid[..., None], 0, 255).astype(np.uint8)
    n = fnoise(s, s, 1.4, seed)
    img[..., :3] = np.clip(img[..., :3] * (0.9 + 0.2 * n[..., None]), 0, 255).astype(np.uint8)
    img[..., 3] = (disk * 255).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(OUT, name))


if __name__ == "__main__":
    ao_edge()
    wall_atlas()
    floor_atlas()
    mosaic("mosaic_a.png", 8, (176, 96, 66), (236, 196, 120), (84, 48, 40), 41)
    mosaic("mosaic_b.png", 6, (96, 98, 148), (214, 208, 232), (46, 48, 84), 43)
    print("decals written to", OUT)
