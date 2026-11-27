"""Original 360-degree industrial skyline backdrop (procedural), painted in the sunset sky's
colours. Transparent above the silhouettes so the real sky shows through.
Output: assets/sky/skyline.png (4096 x 512, RGBA). Run: python3 tools/props/skyline.py"""
import numpy as np, random
from PIL import Image, ImageDraw, ImageFilter

W, H = 4096, 512
rng = random.Random(21)
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))

def layer(color, base, draw_fn, blur=0):
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    draw_fn(d, color, base)
    if blur:
        lay = lay.filter(ImageFilter.GaussianBlur(blur))
    img.alpha_composite(lay)

def hills(d, color, base):
    pts = [(0, H)]
    y = base
    for x in range(0, W + 64, 64):
        y = base - 40 * (0.5 + 0.5 * np.sin(x / 520.0)) - 25 * (0.5 + 0.5 * np.sin(x / 190.0 + 1.3)) + rng.uniform(-6, 6)
        pts.append((x, y))
    pts.append((W, H))
    d.polygon(pts, fill=color)

def factories(d, color, base, tall=1.0, chimney_p=0.25, lights=None):
    x = 0
    while x < W:
        w = rng.randint(60, 220)
        h = int(rng.randint(30, 110) * tall)
        top = base - h
        kind = rng.random()
        if kind < 0.35:      # saw-tooth factory roof
            d.rectangle([x, top, x + w, H], fill=color)
            for sx in range(x, x + w, 28):
                d.polygon([(sx, top), (sx + 28, top), (sx + 28, top - 16)], fill=color)
        elif kind < 0.55:    # storage tanks
            d.rectangle([x, top + 20, x + w, H], fill=color)
            d.ellipse([x, top + 8, x + w, top + 32], fill=color)
        elif kind < 0.7:     # crane gantry
            d.rectangle([x, base - 30, x + w, H], fill=color)
            d.rectangle([x + 10, top - 40, x + 18, base], fill=color)
            d.rectangle([x + 10, top - 40, x + w + 40, top - 32], fill=color)
            d.line([(x + 14, top - 40), (x + w // 2, top - 70), (x + w + 40, top - 36)], fill=color, width=3)
        else:                # plain block
            d.rectangle([x, top, x + w, H], fill=color)
        if rng.random() < chimney_p:
            cx = x + rng.randint(10, max(11, w - 20))
            ch = int(rng.randint(70, 170) * tall)
            d.rectangle([cx, top - ch, cx + rng.randint(8, 16), top], fill=color)
        if lights:
            for _ in range(rng.randint(2, 10)):
                lx = x + rng.randint(4, max(5, w - 6))
                ly = rng.randint(min(top + 6, base - 2), base + 30)
                d.rectangle([lx, ly, lx + 3, ly + 2], fill=lights)
        x += w + rng.randint(-10, 30)

def smoke(d, color, base):
    for _ in range(14):
        cx = rng.randint(0, W)
        y = base - rng.randint(160, 260)
        for i in range(10):
            r = 14 + i * 7
            d.ellipse([cx + i * 16 - r, y - i * 9 - r, cx + i * 16 + r, y - i * 9 + r], fill=color)

# Far to near: haze hills, smoke plumes, distant plants, mid industry, near warehouses.
layer((196, 140, 150, 150), 330, hills, blur=2)
layer((150, 110, 120, 60), 330, smoke, blur=10)
layer((150, 108, 118, 210), 360, lambda d, c, b: factories(d, c, b, 1.0, 0.35, (255, 200, 140, 200)), blur=1)
layer((96, 68, 80, 245), 400, lambda d, c, b: factories(d, c, b, 0.8, 0.25, (255, 190, 120, 230)))
layer((52, 40, 46, 255), 440, lambda d, c, b: factories(d, c, b, 0.55, 0.12, (255, 180, 110, 255)))
# Seamless wrap: blend the last 200 px into the first.
a = np.array(img).astype(np.float32)
n = 200
for i in range(n):
    t = i / n
    a[:, W - n + i] = a[:, W - n + i] * (1 - t) + a[:, i] * t
Image.fromarray(a.clip(0, 255).astype(np.uint8)).save("assets/sky/skyline.png")
print("saved", W, H)
