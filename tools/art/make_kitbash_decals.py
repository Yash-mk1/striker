#!/usr/bin/env python3
"""Kitbash decals for the map walls (graphics loop): an atlas of 2D pieces laid over the 3D walls.
  cell 0: climbing ivy (alpha-cut leaves on stems)
  cell 1: exposed brick where the plaster has fallen off (irregular broken edge)
  cell 2: hanging vine strands (from a ledge)
  cell 3: water-stain / soot fan under a window or lamp
Run from the project root:  python3 tools/art/make_kitbash_decals.py  ->  assets/textures/decals/kitbash.png
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "textures", "decals", "kitbash.png")
C = 512                      # cell size; atlas is 4 cells wide, 1 high
rng = np.random.default_rng(7)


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


def leaf(draw, x, y, s, ang, col):
    pts = []
    for t in np.linspace(0, math.pi * 2, 14):
        r = s * (0.55 + 0.45 * math.cos(t)) * (1.0 if math.sin(t) > 0 else 0.8)
        px = x + math.cos(t + ang) * r * 0.75
        py = y + math.sin(t + ang) * r
        pts.append((px, py))
    draw.polygon(pts, fill=col)


def ivy(img, x0, w, h, seed, hanging=False):
    r = np.random.default_rng(seed)
    d = ImageDraw.Draw(img)
    stems = 13 if not hanging else 9
    for s in range(stems):
        x = x0 + r.uniform(0.15, 0.85) * w
        y = h - 4 if not hanging else 4
        length = r.uniform(0.45, 0.95) * h
        steps = int(length / 6)
        for i in range(steps):
            nx = x + r.normal(0, 2.2)
            ny = y - 6 if not hanging else y + 6
            d.line([(x, y), (nx, ny)], fill=(58, 44, 30, 255), width=2)
            if r.random() < 0.9:
                shade = r.uniform(0.6, 1.15)
                g = (int(min(255, 88 * shade)), int(min(255, 168 * shade)), int(min(255, 70 * shade)), 255)
                side = 1 if r.random() < 0.5 else -1
                leaf(d, nx + side * r.uniform(3, 10), ny, r.uniform(10, 17), r.uniform(0, 6.28), g)
            x, y = nx, ny
    # a fuller base for climbing ivy
    if not hanging:
        for i in range(320):
            px = x0 + r.uniform(0.05, 0.95) * w
            py = h - abs(r.normal(0, 0.16)) * h
            shade = r.uniform(0.55, 1.1)
            leaf(d, px, py, r.uniform(11, 18), r.uniform(0, 6.28),
                 (int(min(255, 82 * shade)), int(min(255, 158 * shade)), int(min(255, 64 * shade)), 255))


def brick_patch(cell):
    h, w = C, C
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    bh, bw = 26.0, 60.0
    row = np.floor(yy / bh)
    off = (row % 2) * bw * 0.5
    bx = np.mod(xx + off, bw)
    by = np.mod(yy, bh)
    mortar = (bx < 4) | (by < 4)
    rid = (np.floor((xx + off) / bw) * 13.1 + row * 7.7)
    tone = 0.75 + 0.35 * np.mod(np.sin(rid) * 43758.5, 1.0)
    n = fnoise(h, w, 1.2, 3)
    col = np.zeros((h, w, 3), np.float32)
    col[..., 0] = 150 * tone * (0.85 + 0.3 * n)
    col[..., 1] = 72 * tone * (0.85 + 0.3 * n)
    col[..., 2] = 52 * tone * (0.85 + 0.3 * n)
    col[mortar] = [168, 158, 140]
    # irregular broken-plaster outline: a blob with a lighter rim
    cx, cy = w / 2, h / 2
    rr = np.sqrt(((xx - cx) / (w * 0.46)) ** 2 + ((yy - cy) / (h * 0.40)) ** 2)
    edge = rr + (fnoise(h, w, 1.6, 9) - 0.5) * 0.55
    inside = edge < 0.78
    rim = (edge >= 0.78) & (edge < 0.86)
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(col, 0, 255).astype(np.uint8)
    out[..., 3] = np.where(inside, 255, 0)
    out[rim] = [205, 196, 178, 255]          # plaster lip
    # soft shadow just inside the rim
    shade = np.clip((0.78 - edge) / 0.06, 0, 1)
    out[..., :3] = (out[..., :3] * (0.55 + 0.45 * shade[..., None])).astype(np.uint8) * inside[..., None] + out[..., :3] * (~inside)[..., None]
    cell.paste(Image.fromarray(out, "RGBA"))


def stain(cell):
    h, w = C, C
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = fnoise(h, w, 1.4, 21)
    fan = np.clip(1.0 - np.abs(xx - w / 2) / (w * 0.18 + yy * 0.32), 0, 1)
    fade = np.clip(1.0 - yy / h, 0, 1) ** 1.4
    a = fan * fade * (0.45 + 0.55 * n) * 0.8
    out = np.zeros((h, w, 4), np.uint8)
    out[..., 0] = 38
    out[..., 1] = 34
    out[..., 2] = 32
    out[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    cell.paste(Image.fromarray(out, "RGBA"))


atlas = Image.new("RGBA", (C * 4, C), (0, 0, 0, 0))
c0 = Image.new("RGBA", (C, C), (0, 0, 0, 0))
ivy(c0, 0, C, C, 1)
atlas.paste(c0, (0, 0))
c1 = Image.new("RGBA", (C, C), (0, 0, 0, 0))
brick_patch(c1)
atlas.paste(c1, (C, 0))
c2 = Image.new("RGBA", (C, C), (0, 0, 0, 0))
ivy(c2, 0, C, C, 5, hanging=True)
atlas.paste(c2, (C * 2, 0))
c3 = Image.new("RGBA", (C, C), (0, 0, 0, 0))
stain(c3)
atlas.paste(c3, (C * 3, 0))
atlas = atlas.resize((C * 2, C // 2), Image.LANCZOS)    # 1024 x 256 in the game
atlas.save(OUT)
print("wrote", OUT, atlas.size)


# ---- puddles (Monsoon): 2x2 atlas of soft-edged water shapes; alpha = water, rgb unused (material tints it)
P = 256
pud = np.zeros((P * 2, P * 2, 4), np.uint8)
for idx in range(4):
    yy, xx = np.mgrid[0:P, 0:P].astype(np.float32)
    n = fnoise(P, P, 1.8, 40 + idx)
    rr = np.sqrt(((xx - P / 2) / (P * 0.42)) ** 2 + ((yy - P / 2) / (P * 0.34)) ** 2)
    shape = rr + (n - 0.5) * 0.9
    a = np.clip((0.82 - shape) / 0.12, 0, 1)
    cell = np.zeros((P, P, 4), np.uint8)
    cell[..., :3] = 255
    cell[..., 3] = (a * 255).astype(np.uint8)
    cy, cx = divmod(idx, 2)
    pud[cy * P:(cy + 1) * P, cx * P:(cx + 1) * P] = cell
Image.fromarray(pud, "RGBA").save(os.path.join(ROOT, "assets", "textures", "decals", "puddles.png"))
print("wrote puddles.png")
