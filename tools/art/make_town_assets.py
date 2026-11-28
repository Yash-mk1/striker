#!/usr/bin/env python3
"""Generates the original (procedural, no third-party art) textures for the sunny-town look:
stucco walls, flagstones, roof tiles, stone blocks, wood planks, a window/door atlas,
a day sky panorama and a distant-town skyline strip.  Run from the project root:
    python3 tools/art/make_town_assets.py
Tileable textures are 512x512 (diff + normal + arm: ao/rough/metal), jpg.
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TEX = os.path.join(ROOT, "assets", "textures")
SKY = os.path.join(ROOT, "assets", "sky")
N = 512


def fnoise(h, w, beta, seed):
    """Periodic 1/f^beta noise in [0,1]."""
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((h, w)))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    d = np.sqrt(fx * fx + fy * fy)
    d[0, 0] = 1.0
    f = f / d ** beta
    f[0, 0] = 0
    a = np.real(np.fft.ifft2(f))
    a = (a - a.min()) / (a.max() - a.min() + 1e-9)
    return a


def fbm(size, seed, octaves=((1.2, 0.6), (1.8, 0.3), (2.4, 0.1))):
    out = np.zeros((size, size))
    for i, (beta, wt) in enumerate(octaves):
        out += wt * fnoise(size, size, beta, seed + i * 17)
    return out / sum(w for _, w in octaves)


def normal_from_height(hm, strength=3.0):
    gx = (np.roll(hm, -1, 1) - np.roll(hm, 1, 1)) * strength
    gy = (np.roll(hm, -1, 0) - np.roll(hm, 1, 0)) * strength
    nz = np.ones_like(hm)
    ln = np.sqrt(gx * gx + gy * gy + nz * nz)
    nx, ny, nz = -gx / ln, gy / ln, nz / ln   # +Y up (GL convention)
    return np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)


def save_set(name, diff, hm, rough=0.85, ao_amt=0.35, nstrength=3.0):
    d = os.path.join(TEX, name)
    os.makedirs(d, exist_ok=True)
    diff = np.clip(diff, 0, 1)
    Image.fromarray((diff * 255).astype(np.uint8)).save(os.path.join(d, f"{name}_diff.jpg"), quality=90)
    nm = normal_from_height(hm, nstrength)
    Image.fromarray((nm * 255).astype(np.uint8)).save(os.path.join(d, f"{name}_nor_gl.jpg"), quality=90)
    ao = 1.0 - ao_amt * (1.0 - (hm - hm.min()) / (hm.max() - hm.min() + 1e-9))
    arm = np.stack([ao, np.full_like(hm, rough), np.zeros_like(hm)], -1)
    Image.fromarray((np.clip(arm, 0, 1) * 255).astype(np.uint8)).save(os.path.join(d, f"{name}_arm.jpg"), quality=90)
    print("wrote", name)


def stucco(name, rgb, seed):
    base = np.array(rgb)
    low = fbm(N, seed, ((2.2, 0.7), (2.8, 0.3)))                    # big soft patches
    grain = fnoise(N, N, 0.2, seed + 5)                              # fine plaster grain
    mid = fnoise(N, N, 1.4, seed + 9)
    hm = 0.55 * mid + 0.45 * grain
    shade = 0.90 + 0.14 * (low - 0.5) * 2 + 0.10 * (hm - 0.5)
    # trowel swirls: slightly lighter streaks
    streak = fnoise(N, N, 2.6, seed + 21)
    shade += 0.05 * (streak - 0.5)
    diff = base[None, None, :] * shade[..., None]
    # faint warm/cool drift so big walls are never one flat colour
    drift = (low - 0.5)[..., None] * np.array([0.05, 0.0, -0.05])
    save_set(name, diff + drift, hm * 0.6 + mid * 0.4, rough=0.9, nstrength=2.2)


def blocks_pattern(rows, cols_per_row, seed, mortar, base, vary, bevel=3, jitter_h=False):
    """Running-bond block pattern; returns diffuse and height arrays."""
    rng = random.Random(seed)
    diff = np.zeros((N, N, 3))
    hm = np.zeros((N, N))
    diff[:] = mortar
    row_h = N // rows
    for r in range(rows):
        y0, y1 = r * row_h, (r + 1) * row_h
        cols = cols_per_row[r % len(cols_per_row)]
        cw = N // cols
        off = (cw // 2) if r % 2 else 0
        for c in range(cols + 1):
            x0 = c * cw - off
            x1 = x0 + cw
            col = np.array(base) * (1 + rng.uniform(-vary, vary))
            col = col + np.array([rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03)])
            for xs in (x0, x0 + N, x0 - N):
                xa, xb = max(xs + 2, 0), min(xs + cw - 2, N)
                if xb <= xa:
                    continue
                ya, yb = y0 + 2, y1 - 2
                diff[ya:yb, xa:xb] = col
                hm[ya:yb, xa:xb] = 1.0
    # bevel via blur of the height map
    img = Image.fromarray((hm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(bevel))
    hm = np.asarray(img) / 255.0
    return diff, hm


def sandstone_tiles(name, seed):
    diff, hm = blocks_pattern(4, [4], seed, mortar=(0.45, 0.38, 0.3), base=(0.83, 0.71, 0.55), vary=0.07, bevel=2.5)
    g = fnoise(N, N, 0.5, seed + 3)
    m = fbm(N, seed + 7)
    diff = diff * (0.93 + 0.12 * (g - 0.5))[..., None] * (0.96 + 0.1 * (m - 0.5))[..., None]
    save_set(name, diff, hm * 0.7 + g * 0.3, rough=0.82, nstrength=2.4)


def terracotta_tiles(name, seed):
    # square floor tiles, 4x4, soft cream grout
    diff, hm = blocks_pattern(4, [4], seed, mortar=(0.78, 0.7, 0.58), base=(0.74, 0.4, 0.26), vary=0.1, bevel=2)
    # no running bond for floor tiles: rebuild straight grid
    rng = random.Random(seed)
    diff[:] = (0.78, 0.7, 0.58)
    hm[:] = 0
    s = N // 4
    for r in range(4):
        for c in range(4):
            col = np.array((0.74, 0.4, 0.26)) * (1 + rng.uniform(-0.1, 0.1))
            diff[r * s + 3:(r + 1) * s - 3, c * s + 3:(c + 1) * s - 3] = col
            hm[r * s + 3:(r + 1) * s - 3, c * s + 3:(c + 1) * s - 3] = 1
    hm = np.asarray(Image.fromarray((hm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2))) / 255.0
    g = fnoise(N, N, 0.6, seed + 3)
    diff = diff * (0.92 + 0.14 * g)[..., None]
    save_set(name, diff, hm * 0.8 + g * 0.2, rough=0.78, nstrength=2.0)


def stone_blocks(name, seed):
    diff, hm = blocks_pattern(4, [3, 2, 3, 2], seed, mortar=(0.5, 0.43, 0.34), base=(0.86, 0.76, 0.6), vary=0.08, bevel=3)
    g = fnoise(N, N, 0.5, seed + 3)
    m = fbm(N, seed + 7)
    diff = diff * (0.9 + 0.2 * (g - 0.5))[..., None] * (0.94 + 0.12 * (m - 0.5))[..., None]
    save_set(name, diff, hm * 0.75 + g * 0.25, rough=0.85, nstrength=3.0)


def roof_tiles(name, seed):
    rng = random.Random(seed)
    rows, cols = 8, 8
    rh, cw = N // rows, N // cols
    diff = np.zeros((N, N, 3))
    hm = np.zeros((N, N))
    ys, xs = np.mgrid[0:N, 0:N]
    for r in range(rows):
        off = (cw // 2) if r % 2 else 0
        for c in range(cols):
            x0 = c * cw + off
            col = np.array((0.78, 0.38, 0.24)) * (1 + rng.uniform(-0.12, 0.12))
            col = col + np.array([rng.uniform(-0.04, 0.04), 0, rng.uniform(-0.03, 0.03)])
            for xs0 in (x0, x0 - N):
                xa, xb = max(xs0, 0), min(xs0 + cw, N)
                if xb <= xa:
                    continue
                for y in range(r * rh, (r + 1) * rh):
                    t = (y - r * rh) / rh               # 0 top .. 1 bottom
                    for x in range(xa, xb):
                        u = (x - xs0) / cw               # 0..1 across the tile
                        curve = math.sin(u * math.pi)    # barrel curve
                        shade = 0.72 + 0.35 * curve - 0.28 * (t ** 3 if t > 0.7 else 0) - 0.18 * (1 - t) ** 3
                        diff[y, x] = col * shade
                        hm[y, x] = 0.4 * curve + 0.6 * t
    g = fnoise(N, N, 0.5, seed + 3)
    m = fbm(N, seed + 7)
    diff = diff * (0.92 + 0.14 * (g - 0.5))[..., None] * (0.92 + 0.2 * (m - 0.5))[..., None]
    save_set(name, diff, hm, rough=0.75, nstrength=2.2)


def wood_planks(name, seed, base=(0.6, 0.4, 0.22), planks=8):
    rng = random.Random(seed)
    diff = np.zeros((N, N, 3))
    hm = np.zeros((N, N))
    pw = N // planks
    grain = fnoise(N, N, 1.0, seed + 2)
    # stretch noise vertically for long grain
    g1 = np.asarray(Image.fromarray((fnoise(N, 64, 1.2, seed + 4) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)) / 255.0
    g2 = np.asarray(Image.fromarray((fnoise(64, N, 1.2, seed + 6) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)) / 255.0
    for p in range(planks):
        col = np.array(base) * (1 + rng.uniform(-0.12, 0.12))
        x0, x1 = p * pw, (p + 1) * pw
        diff[:, x0:x1] = col
        hm[:, x0 + 2:x1 - 2] = 1
        diff[:, x0:x0 + 2] *= 0.45
        diff[:, x1 - 2:x1] *= 0.45
    gr = g2 * 0.6 + g1 * 0.4
    diff = diff * (0.8 + 0.4 * (gr - 0.5) + 0.1)[..., None]
    hm = np.asarray(Image.fromarray((hm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))) / 255.0
    save_set(name, diff, hm * 0.8 + gr * 0.2, rough=0.7, nstrength=2.5)


# ---------------------------------------------------------------- window / door atlas
def window_atlas():
    cw, ch = 256, 384
    S = 2   # supersample
    img = Image.new("RGBA", (cw * 4 * S, ch * S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)

    def arch_path(x0, y0, x1, y1):
        # rectangle with a semicircular head; returns polygon points
        r = (x1 - x0) / 2
        pts = [(x0, y1), (x0, y0 + r)]
        for i in range(0, 25):
            a = math.pi + math.pi * i / 24
            pts.append((x0 + r + r * math.cos(a), y0 + r + r * math.sin(a)))
        pts += [(x1, y0 + r), (x1, y1)]
        return pts

    def window(cell, frame, glass_top, glass_bot, shutter=None, sill=(0.9, 0.82, 0.68)):
        ox = cell * cw * S
        m = 20 * S
        x0, y0, x1, y1 = ox + m, 14 * S, ox + cw * S - m, ch * S - 40 * S
        def C(c): return tuple(int(v * 255) for v in c) + (255,)
        dr.polygon(arch_path(x0, y0, x1, y1), fill=C(frame))                       # stone surround
        fx = 16 * S
        gx0, gy0, gx1, gy1 = x0 + fx, y0 + fx, x1 - fx, y1 - 4 * S
        # glass with a vertical sky-ish gradient
        glass = Image.new("RGBA", img.size, (0, 0, 0, 0))
        gd = ImageDraw.Draw(glass)
        for yy in range(int(gy0), int(gy1)):
            t = (yy - gy0) / (gy1 - gy0)
            c = tuple(int((glass_top[i] * (1 - t) + glass_bot[i] * t) * 255) for i in range(3)) + (255,)
            gd.line([(gx0, yy), (gx1, yy)], fill=c)
        mask = Image.new("L", img.size, 0)
        ImageDraw.Draw(mask).polygon(arch_path(gx0, gy0, gx1, gy1), fill=255)
        img.paste(glass, (0, 0), mask)
        # mullions
        mid = (gx0 + gx1) // 2
        dr.rectangle([mid - 3 * S, gy0 + 6 * S, mid + 3 * S, gy1], fill=C(frame))
        ym = int(gy0 + (gy1 - gy0) * 0.55)
        dr.rectangle([gx0, ym - 3 * S, gx1, ym + 3 * S], fill=C(frame))
        if shutter is not None:   # open shutters on both sides
            sw = 30 * S
            for sx0, sx1 in ((x0 - sw + 4 * S, x0 + 4 * S), (x1 - 4 * S, x1 + sw - 4 * S)):
                sx0 = max(sx0, ox + 2 * S)
                sx1 = min(sx1, ox + cw * S - 2 * S)
                dr.rectangle([sx0, y0 + 40 * S, sx1, y1 - 6 * S], fill=C(shutter))
                for k in range(5):
                    yy = y0 + 56 * S + k * ((y1 - y0 - 80 * S) // 5)
                    dr.line([(sx0 + 2 * S, yy), (sx1 - 2 * S, yy)], fill=C(tuple(v * 0.7 for v in shutter)), width=2 * S)
        # sill
        dr.rectangle([x0 - 8 * S, y1, x1 + 8 * S, y1 + 14 * S], fill=C(tuple(v * 0.92 for v in sill)))
        dr.rectangle([x0 - 8 * S, y1 + 12 * S, x1 + 8 * S, y1 + 17 * S], fill=C(tuple(v * 0.6 for v in sill)))

    window(0, (0.95, 0.9, 0.8), (0.35, 0.5, 0.72), (0.18, 0.26, 0.42), shutter=(0.3, 0.52, 0.6))
    window(1, (0.97, 0.94, 0.88), (0.2, 0.2, 0.3), (0.1, 0.1, 0.16), shutter=(0.55, 0.34, 0.2))
    window(2, (0.93, 0.85, 0.74), (0.45, 0.55, 0.75), (0.25, 0.3, 0.5), shutter=(0.5, 0.42, 0.62))
    # cell 3: arched wooden door with stone surround
    ox = 3 * cw * S
    def C(c): return tuple(int(v * 255) for v in c) + (255,)
    x0, y0, x1, y1 = ox + 18 * S, 14 * S, ox + cw * S - 18 * S, ch * S - 4 * S
    dr.polygon(arch_path(x0, y0, x1, y1), fill=C((0.94, 0.88, 0.76)))
    dx0, dy0, dx1, dy1 = x0 + 16 * S, y0 + 16 * S, x1 - 16 * S, y1
    dr.polygon(arch_path(dx0, dy0, dx1, dy1), fill=C((0.42, 0.26, 0.15)))
    for k in range(1, 5):
        xx = dx0 + k * (dx1 - dx0) // 5
        dr.line([(xx, dy0 + 70 * S), (xx, dy1)], fill=C((0.3, 0.18, 0.1)), width=2 * S)
    dr.ellipse([dx1 - 30 * S, (dy0 + dy1) // 2, dx1 - 18 * S, (dy0 + dy1) // 2 + 12 * S], fill=C((0.8, 0.65, 0.25)))
    img = img.resize((cw * 4, ch), Image.LANCZOS)
    d = os.path.join(TEX, "window_atlas")
    os.makedirs(d, exist_ok=True)
    img.save(os.path.join(d, "window_atlas.png"))
    print("wrote window_atlas")


# ---------------------------------------------------------------- sky panorama
def sky_day():
    W, H = 2048, 1024
    ys = np.linspace(0, 1, H)[:, None]            # 0 zenith .. 1 nadir
    top = np.array([0.16, 0.43, 0.86])
    mid = np.array([0.45, 0.70, 0.96])
    hor = np.array([0.90, 0.92, 0.96])
    below = np.array([0.88, 0.80, 0.82])
    img = np.zeros((H, W, 3))
    keys = [0.0, 0.18, 0.40, 0.49, 0.56, 0.62, 1.0]
    cols = [top, (top + mid) / 2, mid, hor, hor, below, below]
    for y in range(H):
        t = y / (H - 1)
        img[y, :] = [np.interp(t, keys, [c[i] for c in cols]) for i in range(3)]
    # clouds in the upper hemisphere: soft cumulus, flattened toward the horizon
    cl = fbm(1024, 31, ((1.6, 0.55), (2.2, 0.3), (2.8, 0.15)))
    cl = np.asarray(Image.fromarray((cl * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255.0
    cl2 = fnoise(H, W, 1.5, 77)
    dens = np.clip((cl - 0.5) * 3.2 + (cl2 - 0.5) * 0.9, 0, 1)
    vis = np.clip(1.0 - np.abs(ys - 0.33) / 0.32, 0, 1) ** 0.6     # clouds in a band above the horizon
    a = (dens * vis)[..., None]
    lit = np.array([1.0, 0.99, 0.97])
    shade = np.array([0.80, 0.84, 0.93])
    cc = lit * (0.4 + 0.6 * (1 - dens))[..., None] + shade * (0.6 * dens)[..., None]
    img = img * (1 - a * 0.92) + cc * (a * 0.92)
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(SKY, "sky_day.jpg"), quality=90)
    print("wrote sky_day")


# ---------------------------------------------------------------- skyline strip
def skyline_town():
    W, H = 4096, 512
    S = 1
    rng = random.Random(5)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    walls = [(0.93, 0.62, 0.45), (0.86, 0.72, 0.9), (0.97, 0.88, 0.7), (0.9, 0.55, 0.42), (0.78, 0.7, 0.92), (0.96, 0.8, 0.6),
             (0.98, 0.93, 0.82), (0.82, 0.88, 0.96)]
    roofs = [(0.74, 0.34, 0.22), (0.68, 0.3, 0.2), (0.8, 0.42, 0.26)]
    haze = np.array([0.82, 0.8, 0.93])

    def C(c, a=255): return tuple(int(max(0, min(1, v)) * 255) for v in c) + (a,)
    def mix(c, t): return tuple(c[i] * (1 - t) + haze[i] * t for i in range(3))
    def wrap(f, x, w):      # draw at x and wrapped copies so the strip tiles
        for dx in (0, -W, W):
            f(x + dx)

    # far hills (very hazy)
    pts = [(0, H)]
    for x in range(0, W + 64, 64):
        y = H - 190 - 40 * math.sin(x / 400.0) - 25 * math.sin(x / 130.0 + 1)
        pts.append((x, y))
    pts.append((W, H))
    dr.polygon(pts, fill=C(mix((0.55, 0.6, 0.78), 0.55)))

    def building(layer_t, base, hmin, hmax, wmin, wmax, count):
        for _ in range(count):
            w = rng.randint(wmin, wmax)
            h = rng.randint(hmin, hmax)
            x = rng.randint(0, W)
            wc = rng.choice(walls)
            rc = rng.choice(roofs)
            wallc = mix(wc, layer_t)
            roofc = mix(rc, layer_t)
            def draw(xx, w=w, h=h, wallc=wallc, roofc=roofc, wc=wc):
                x0, x1 = xx, xx + w
                y1 = base
                y0 = base - h
                dr.rectangle([x0, y0, x1, y1], fill=C(wallc))
                dr.rectangle([x1 - w // 5, y0, x1, y1], fill=C(tuple(v * 0.88 for v in wallc)))   # shaded side
                kind = rng.random()
                if kind < 0.6:      # low pitched tile roof
                    dr.polygon([(x0 - 6, y0), (x1 + 6, y0), (x1 - 8, y0 - 16), (x0 + 8, y0 - 16)], fill=C(roofc))
                elif kind < 0.85:   # gable
                    dr.polygon([(x0 - 4, y0), (x1 + 4, y0), ((x0 + x1) // 2, y0 - w // 3)], fill=C(roofc))
                else:               # flat parapet
                    dr.rectangle([x0 - 3, y0 - 6, x1 + 3, y0], fill=C(tuple(v * 0.94 for v in wallc)))
                if layer_t < 0.45:  # windows only on the nearer rows
                    cols = max(1, w // 38)
                    rows = max(1, (h - 20) // 46)
                    for r in range(rows):
                        for c in range(cols):
                            wx = x0 + (c + 0.5) * w / cols - 6
                            wy = y0 + 18 + r * 46
                            dr.rounded_rectangle([wx, wy, wx + 12, wy + 22], radius=6, fill=C(mix((0.18, 0.22, 0.38), layer_t)))
            wrap(draw, x, w)

    def towers(layer_t, base, count):
        for _ in range(count):
            w = rng.randint(34, 56)
            h = rng.randint(190, 300)
            x = rng.randint(0, W)
            wc = rng.choice(walls[:5])
            dome = rng.random() < 0.5
            def draw(xx, w=w, h=h, wc=wc, dome=dome):
                x0, x1 = xx, xx + w
                y0 = base - h
                dr.rectangle([x0, y0, x1, base], fill=C(mix(wc, layer_t)))
                dr.rectangle([x1 - w // 4, y0, x1, base], fill=C(mix(tuple(v * 0.86 for v in wc), layer_t)))
                if dome:
                    dr.ellipse([x0 - 6, y0 - w * 0.7, x1 + 6, y0 + w * 0.5], fill=C(mix((0.45, 0.72, 0.7), layer_t)))
                    dr.rectangle([(x0 + x1) // 2 - 2, y0 - w * 0.7 - 22, (x0 + x1) // 2 + 2, y0 - w * 0.7], fill=C(mix((0.9, 0.75, 0.3), layer_t)))
                else:
                    dr.polygon([(x0 - 4, y0), (x1 + 4, y0), ((x0 + x1) // 2, y0 - w * 1.3)], fill=C(mix((0.72, 0.32, 0.22), layer_t)))
                dr.rounded_rectangle([(x0 + x1) // 2 - 6, y0 + 22, (x0 + x1) // 2 + 6, y0 + 56], radius=6, fill=C(mix((0.2, 0.22, 0.36), layer_t)))
            wrap(draw, x, w)

    def trees(layer_t, base, count):
        for _ in range(count):
            x = rng.randint(0, W)
            kind = rng.random()
            def draw(xx, kind=kind):
                if kind < 0.5:   # cypress
                    h = rng.randint(80, 140)
                    dr.ellipse([xx - 9, base - h, xx + 9, base + 4], fill=C(mix((0.22, 0.42, 0.28), layer_t)))
                else:            # round tree
                    r = rng.randint(22, 36)
                    dr.rectangle([xx - 2, base - r, xx + 2, base], fill=C(mix((0.4, 0.28, 0.2), layer_t)))
                    dr.ellipse([xx - r, base - r * 2.1, xx + r, base - r * 0.3], fill=C(mix((0.3, 0.55, 0.32), layer_t)))
            wrap(draw, x, 0)

    # three depth layers: far (hazy) -> near
    building(0.62, H - 70, 70, 150, 50, 110, 70)
    towers(0.6, H - 70, 5)
    building(0.38, H - 42, 90, 200, 60, 130, 60)
    towers(0.35, H - 42, 4)
    trees(0.3, H - 40, 40)
    building(0.14, H - 16, 80, 210, 70, 150, 40)
    towers(0.12, H - 16, 3)
    trees(0.1, H - 14, 30)
    # fade the bottom so it melts into the ground haze
    a = np.array(img)
    fade = np.clip((H - np.arange(H)) / 40.0, 0, 1)[:, None]
    a[..., 3] = (a[..., 3] * fade).astype(np.uint8)
    out = Image.fromarray(a)
    out.save(os.path.join(SKY, "skyline_town.png"))
    print("wrote skyline_town")


if __name__ == "__main__":
    stucco("stucco_terracotta", (0.88, 0.5, 0.34), 11)
    stucco("stucco_lavender", (0.66, 0.6, 0.86), 23)
    stucco("stucco_cream", (0.96, 0.88, 0.72), 37)
    sandstone_tiles("sandstone_tiles", 41)
    terracotta_tiles("terracotta_tiles", 43)
    stone_blocks("stone_blocks", 47)
    roof_tiles("roof_tiles", 53)
    wood_planks("wood_planks", 59)
    window_atlas()
    sky_day()
    skyline_town()
