#!/usr/bin/env python3
"""Blaze's Firewall as an Effekseer effect: 3 m of burning wall (local +Z along the wall, 4.5 m high), made for IRONX.
Paints the textures and writes the project (.efkproj) that the Effekseer editor opens; save it there as .efkefc.
  python3 make_firewall.py <out folder>"""
import os, sys
import numpy as np, cv2
OUT = sys.argv[1]; os.makedirs(OUT + "/tex", exist_ok=True); rng = np.random.default_rng(5)

def noise(w, h, fx, fy, seed, octs=4):
    """Tiling fractal noise 0..1."""
    r = np.random.default_rng(seed); s = np.zeros((h, w), np.float32); a = 1
    for o in range(octs):
        nx, ny = fx << o, fy << o; g = r.random((ny, nx)).astype(np.float32); g = np.pad(g, ((2, 2), (2, 2)), "wrap")
        X, Y = np.meshgrid((np.arange(w) + .5) / w * nx + 1.5, (np.arange(h) + .5) / h * ny + 1.5); s += a * cv2.remap(g, X.astype(np.float32), Y.astype(np.float32), cv2.INTER_CUBIC); a *= .5
    return (s - s.min()) / (s.max() - s.min())

def ramp(t, stops):
    t = np.clip(t, 0, 1); return np.stack([np.interp(t, [s[0] for s in stops], [s[1][c] for s in stops]) for c in range(3)], -1)
FIRE = [(0, (150, 16, 2)), (.28, (225, 48, 4)), (.52, (255, 118, 14)), (.76, (255, 196, 58)), (1, (255, 246, 190))]
def save(n, rgb, a): cv2.imwrite("%s/tex/%s.png" % (OUT, n), np.dstack([rgb[..., ::-1], a * 255]).clip(0, 255).astype(np.uint8))

# Four flame tongues. Alpha is a height field: raising the cut-off over a flame's life eats it from the edge inwards.
N = 256; sheet = np.zeros((2 * N, 2 * N, 4), np.float32)
for k in range(4):
    y, x = np.mgrid[0:N, 0:N].astype(np.float32); up = 1 - (y + .5) / N; u = (x + .5) / N * 2 - 1
    n1 = noise(N, N, 3, 2, 20 + k); n2 = noise(N, N, 5, 4, 40 + k)
    u = u + (n1 - .5) * 1.05 * up ** 1.1 + .16 * np.sin(up * 5 + k * 1.7) * up
    half = np.sqrt(np.clip(1 - (1 - np.clip(up * 3.6, 0, 1)) ** 2, 0, 1)) * (1 - np.clip(up, 0, 1) ** 1.7) * .72 + .001
    f = 1 - np.abs(u) / half; f = np.clip(f, 0, 1) ** .75 * np.clip(1.15 - up * .55, 0, 1); f = np.clip(f * (.55 + .75 * n2) , 0, 1) * np.clip(up * 6, 0, 1) * np.clip((1 - up) * 8, 0, 1)
    c = ramp(.34 + f * .95, FIRE); f = f ** .5; sheet[(k // 2) * N:(k // 2 + 1) * N, (k % 2) * N:(k % 2 + 1) * N] = np.dstack([c, f])
save("fw_flames", sheet[..., :3], sheet[..., 3])

# The sheet of fire on both faces: licks drawn out upwards, tiling both ways, scrolled up.
W = 512; a = noise(W, W, 8, 2, 3, 3); b = noise(W, W, 12, 4, 9); X, Y = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(W, dtype=np.float32))
wx, wy = (noise(W, W, 4, 3, 31) - .5) * 110, (noise(W, W, 4, 3, 32) - .5) * 150; warp = lambda t: cv2.remap(t, (X + wx) % (W - 1), (Y + wy) % (W - 1), cv2.INTER_LINEAR)
f = .62 * warp(a) + .38 * warp(b); f = np.clip((f - np.percentile(f, 3)) / (np.percentile(f, 99.5) - np.percentile(f, 3)), 0, 1) ** 1.25
save("fw_sheet", ramp(.2 + f * .9, FIRE), .35 + .65 * f)
# Where the sheet shows: all of it low down, only the strongest licks at the top.
up = 1 - (np.arange(256) + .5) / 256; m = np.interp(up, [0, .55, .8, .93, 1], [1, 1, .8, .45, 0]); m = np.repeat(m[:, None], 8, 1); save("fw_mask", np.repeat((m * 255)[..., None], 3, 2), np.ones_like(m))
y, x = np.mgrid[0:64, 0:64]; d = np.hypot(x - 31.5, y - 31.5) / 31.5; e = np.clip(1.25 * np.exp(-d * d * 9), 0, 1) * np.clip((1 - d) * 4, 0, 1); save("fw_ember", ramp(.35 + e, FIRE), e)
y, x = np.mgrid[0:128, 0:128]; d = np.hypot(x - 63.5, y - 63.5) / 63.5; s = noise(128, 128, 4, 4, 77) * np.clip((1 - d) * 1.7, 0, 1); save("fw_smoke", np.repeat((60 + 50 * noise(128, 128, 5, 5, 78))[..., None], 3, 2), np.clip(s * 1.2, 0, 1))

# ---------------------------------------------------------------- project
def x(tag, v):
    if isinstance(v, dict): v = "".join(x(k, w) for k, w in v.items())
    return "<%s>%s</%s>" % (tag, v, tag)
def R(lo, hi=None):
    hi = lo if hi is None else hi; return {"Center": (lo + hi) / 2, "Max": hi, "Min": lo}
def V(a, b, c): return {k: R(*(w if isinstance(w, tuple) else (w,))) for k, w in zip("XYZ", (a, b, c))}
def F3(a, b, c): return {"X": a, "Y": b, "Z": c}
def col(r, g, b, a=255): return {k: R(v) for k, v in zip("RGBA", (r, g, b, a))}

def node(name, count, life, every, loc, scale, tex, blend, billboard, vel=(0, 0, 0), acc=(0, 0, 0), rot=(0, 0, 0), spin=(0, 0, 0), uv=None, color=None, fade=(0, 0), adv=None, prio=0, forever=False, start=0):
    common = {"MaxGeneration": {"Value": count, "Infinite": "False"} if forever else {"Value": 1, "Infinite": "True"}, "Life": R(*life),
              "Generation": {"GenerationTime": R(*every), "GenerationTimeOffset": R(start)}}
    if forever: common["Removal"] = {"WhenLifeIsExtinct": "False"}
    rc = {"ColorTexture": "tex/%s.png" % tex, "AlphaBlend": blend, "ZWrite": "False"}
    if fade[0]: rc.update({"FadeInType": 1, "FadeIn": {"Frame": fade[0]}})
    if fade[1]: rc.update({"FadeOutType": 1, "FadeOut": {"Frame": fade[1]}})
    if uv: rc.update(uv)
    d = {"CommonValues": common, "LocationValues": {"Type": 1, "PVA": {"Location": V(*loc), "Velocity": V(*vel), "Acceleration": V(*acc)}},
         "RotationValues": {"Type": 1, "PVA": {"Rotation": V(*rot), "Velocity": V(*spin)}}, "ScalingValues": scale, "RendererCommonValues": rc,
         "DrawingValues": {"ColorAll": color or {"Type": 0}, "Sprite": {"Billboard": billboard}}, "DepthValues": {"DrawingPriority": prio}}
    if adv: d["AdvancedRendererCommonValuesValues"] = adv
    return x("Node", x("Name", name) + "".join(x(k, w) for k, w in d.items()) + "<Children />")

def grow(a, b): return {"Type": 2, "Easing": {"Start": V(*a), "End": V(*b), "StartSpeed": 0, "EndSpeed": 10}}
def fixed(a, b, c): return {"Type": 0, "Fixed": {"Scale": F3(a, b, c)}}
FLIP = {"UV": 2, "UVAnimation": {"AnimationParams": {"Size": {"X": 256, "Y": 256}, "FrameLength": {"Value": 1, "Infinite": "True"}, "FrameCountX": 2, "FrameCountY": 2, "LoopType": 1, "StartSheet": R(0, 3)}}, "UVFlipHorizontalProbability": 50}
def scroll(u0, w, h, su, sv): return {"UV": 3, "UVScroll": {"Start": {"X": R(u0), "Y": R(0)}, "Size": {"X": R(w), "Y": R(h)}, "Speed": {"X": R(su), "Y": R(sv)}}}
def cut(a, b): return {"AlphaCutoffParam": {"Enabled": "True", "Type": 2, "Easing": {"Start": R(a), "End": R(b), "StartSpeed": 0, "EndSpeed": 0}}}
def sheet_at(side):
    adv = {"AlphaTextureParam": {"Enabled": "True", "Texture": "tex/fw_mask.png", "Wrap": 1}, "AlphaCutoffParam": {"Enabled": "True", "Type": 0, "Fixed": {"Threshold": .34}}}
    return node("Sheet " + side, 1, (600, 600), (1, 1), (.27 if side == "right" else -.27, 2.72, 0), fixed(3.0, 5.44, 1), "fw_sheet", 1, 2, rot=(0, 90 if side == "right" else -90, 0),
                uv=scroll(0 if side == "right" else 190, 512, 512, 0, 6.5), adv=adv, fade=(6, 0), prio=0, forever=True)
nodes = [sheet_at("right"), sheet_at("left"),
    node("Base flames", 0, (26, 40), (4.5, 6.5), ((-.45, .45), (.7, 1.1), (-1.45, 1.45)), grow((( .8, 1.2), (1.0, 1.5), 1), ((1.1, 1.6), (2.2, 3.0), 1)), "fw_flames", 1, 1, vel=(0, (.010, .022), 0), uv=FLIP, adv=cut(.38, .97), fade=(4, 0), prio=1),
    node("Crest flames", 0, (26, 44), (3, 4.2), ((-.2, .2), (3.8, 4.6), (-1.5, 1.5)), grow(((1.2, 1.7), (1.5, 2.1), 1), ((1.0, 1.4), (2.2, 3.2), 1)), "fw_flames", 1, 1, vel=(0, (.012, .028), 0), uv=FLIP, adv=cut(.38, .97), fade=(4, 0), prio=1),
    node("Smoke", 0, (60, 85), (24, 32), ((-.2, .2), (5.0, 5.4), (-1.3, 1.3)), grow(((1.6, 2.0), (1.6, 2.0), 1), ((3.0, 3.8), (3.0, 3.8), 1)), "fw_smoke", 1, 3, vel=((-.004, .004), (.016, .026), 0), rot=(0, 0, (0, 360)), spin=(0, 0, (-.5, .5)), color={"Type": 0, "Fixed": {"R": 120, "G": 105, "B": 100, "A": 55}}, fade=(18, 40), prio=-1),
    node("Embers", 0, (45, 80), (5, 8), ((-.45, .45), (.4, 4.8), (-1.5, 1.5)), grow(((.09, .2), (.09, .2), 1), ((.02, .05), (.02, .05), 1)), "fw_ember", 2, 0, vel=((-.014, .014), (.022, .055), (-.014, .014)), acc=((-.0004, .0004), 0, (-.0004, .0004)), fade=(3, 14), prio=2)]
# One end of the wall: a column of flames over the edge (played at both ends).
end = [node("End flames", 0, (26, 40), (3, 4), ((-.16, .16), (.5, 3.9), (-.12, .12)), grow(((1.0, 1.4), (1.4, 1.9), 1), ((.9, 1.3), (2.2, 3.0), 1)), "fw_flames", 1, 1, vel=(0, (.012, .026), 0), uv=FLIP, adv=cut(.38, .97), fade=(4, 0), prio=1)]
for name, body in (("firewall", nodes), ("firewall_end", end)):
    open("%s/%s.efkproj" % (OUT, name), "w").write('<?xml version="1.0" encoding="utf-8"?>\n<EffekseerProject><Root><Name>Root</Name><Children>%s</Children></Root><ToolVersion>1.80.7</ToolVersion><Version>3</Version><StartFrame>0</StartFrame><EndFrame>480</EndFrame><IsLoop>True</IsLoop></EffekseerProject>' % "".join(body))
