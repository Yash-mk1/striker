#!/usr/bin/env python3
"""Ability effects for Effekseer, made for IRONX: ground fire, blast, Blight Field, Blessing of the Holyfire.
Paints the textures and writes the projects (.efkproj) that the Effekseer editor opens; save them there as .efkefc.
Uses the paint and project helpers (and the flame, ember and smoke textures) of make_firewall.py.
  python3 make_abilities.py <out folder>      -> <out>/firewall and <out>/abilities, next to each other"""
import os, sys
ROOT = sys.argv[1]; sys.argv[1] = ROOT + "/firewall"
import make_firewall as fw
from make_firewall import *
tag = fw.x
OUT = fw.OUT = ROOT + "/abilities"; os.makedirs(OUT + "/tex", exist_ok=True)

# Grey flame wisps to tint (the firewall's tongues without their fire colours).
g = cv2.imread(ROOT + "/firewall/tex/fw_flames.png", cv2.IMREAD_UNCHANGED).astype(np.float32); f = g[..., 3] / 255
fw.save("ab_wisp", np.repeat((150 + 105 * f ** 1.5)[..., None], 3, 2), f)
# Four boiling puffs of a fireball. Alpha is a height field again: the cut-off eats it into rags.
N = 256
def puffs(seed, stops, lo):
    out = np.zeros((2 * N, 2 * N, 4), np.float32)
    for k in range(4):
        y, x = np.mgrid[0:N, 0:N].astype(np.float32); u = (x + .5) / N * 2 - 1; v = (y + .5) / N * 2 - 1
        n = noise(N, N, 4, 4, seed + k, 5); m = noise(N, N, 3, 3, seed + 20 + k, 3); cell = 1 - np.abs(noise(N, N, 5, 5, seed + 40 + k, 3) * 2 - 1)
        d = np.hypot(u, v) + (m - .5) * .55; body = np.clip((.86 - d) * 2.2, 0, 1); h = np.clip(body * (.35 + .55 * cell + .35 * n), 0, 1) * np.clip((1 - np.hypot(u, v)) * 6, 0, 1)
        lit = np.clip(lo + .85 * cell * n * 1.5 + .12 * (-v), 0, 1)
        out[(k // 2) * N:(k // 2 + 1) * N, (k % 2) * N:(k % 2 + 1) * N] = np.dstack([ramp(lit, stops), h ** .6])
    return out
b = puffs(300, FIRE, .1); fw.save("ab_blast", b[..., :3], b[..., 3])
b = puffs(400, [(0, (120, 120, 120)), (1, (255, 255, 255))], .15); fw.save("ab_puff", b[..., :3], b[..., 3])
# Soft mist, lumpy but without an edge.
y, x = np.mgrid[0:256, 0:256].astype(np.float32); d = np.hypot(x - 127.5, y - 127.5) / 127.5; n = noise(256, 256, 4, 4, 61)
fw.save("ab_mist", np.repeat((190 + 65 * noise(256, 256, 3, 3, 62))[..., None], 3, 2), np.clip((1 - d) * 1.5, 0, 1) ** 1.3 * (.35 + .75 * n))
# A bubble: thin bright rim, a glint, almost clear inside.
y, x = np.mgrid[0:64, 0:64].astype(np.float32); d = np.hypot(x - 31.5, y - 31.5) / 31.5
a = np.exp(-((d - .8) / .09) ** 2) + .16 * (d < .8) + 1.1 * np.exp(-(((x - 21) / 6) ** 2 + ((y - 20) / 5) ** 2)); a = np.clip(a, 0, 1) * np.clip((1 - d) * 8, 0, 1)
fw.save("ab_bubble", np.full((64, 64, 3), 255.), a)

FW = "../../firewall/tex/fw_"
def disc(xml, rmin, rmax):
    """Start anywhere on a flat ring between two radii."""
    c = tag("GenerationLocationValues", {"EffectsRotation": "False", "Type": 3, "Circle": {"AxisDirection": 1, "Division": 97, "Radius": R(rmin, rmax), "AngleStart": R(0), "AngleEnd": R(360), "Type": 0}})
    return xml.replace("<RendererCommonValues>", c + "<RendererCommonValues>", 1)
def rgb(r, g, b, a=255): return {"Type": 0, "Fixed": {"R": r, "G": g, "B": b, "A": a}}
def fade_rgb(p, q): return {"Type": 2, "Easing": {"Start": col(*p), "End": col(*q), "StartSpeed": 0, "EndSpeed": 0}}
E = {}
# ---- ground fire: a burning disc, 4 m radius (Flames, Molotov, Artillery) ----
def tongues(n, every, r, w, h, pr): return disc(node(n, 0, (26, 40), every, (0, h[0] * .38, 0), grow(((w[0] * .8, w[1] * .8), (h[0] * .8, h[1] * .8), 1), ((w[0] * .9, w[1]), (h[0] * 1.5, h[1] * 1.7), 1)), FW + "flames", 1, 1, vel=(0, (.012, .026), 0), uv=FLIP, adv=cut(.38, .97), fade=(4, 0), prio=pr), *r)
E["ground_fire"] = [
    tongues("Edge flames", (1.05, 1.35), (2.7, 3.8), (1.2, 1.7), (1.0, 1.4), 1), tongues("Inner flames", (1.5, 1.9), (.3, 2.7), (1.3, 1.9), (1.3, 1.9), 2),
    disc(node("Licks", 0, (16, 24), (2.2, 3.0), (0, .35, 0), grow(((.6, .9), (.5, .8), 1), ((.5, .8), (1.1, 1.6), 1)), FW + "flames", 1, 1, vel=(0, (.01, .02), 0), uv=FLIP, adv=cut(.38, .97), prio=3), .2, 3.9),
    disc(node("Smoke", 0, (60, 90), (13, 18), (0, 2.6, 0), grow(((1.4, 1.9), (1.4, 1.9), 1), ((2.8, 3.6), (2.8, 3.6), 1)), FW + "smoke", 1, 3, vel=(0, (.018, .03), 0), rot=(0, 0, (0, 360)), spin=(0, 0, (-.5, .5)), color=rgb(110, 98, 95, 60), fade=(18, 40), prio=-1), 0, 2.6),
    disc(node("Embers", 0, (45, 85), (3.5, 5.5), (0, .4, 0), grow(((.09, .2), (.09, .2), 1), ((.02, .05), (.02, .05), 1)), FW + "ember", 2, 0, vel=((-.014, .014), (.03, .07), (-.014, .014)), acc=((-.0004, .0004), 0, (-.0004, .0004)), fade=(3, 14), prio=4), 0, 3.7)]
# ---- blast: 4 m radius, over in 2 s (Artillery Strike, Cataclysm) ----
def burst(n, count, life, spd, up, size, tex_, blend, adv=None, uv=None, drag=.93, **k):
    lo, hi = life; v = (-spd, spd); return node(n, count, life, (.08, .1), ((-.5, .5), (.3, 1.1), (-.5, .5)), size, tex_, blend, k.pop("bb", 0), vel=(v, up, v), uv=uv, adv=adv, forever=True, **k)
def oneshot(xml): return xml.replace("<WhenLifeIsExtinct>False", "<WhenLifeIsExtinct>True")
def ball(n, count, life, spd, up, s0, s1, pr, start=0): return oneshot(burst(n, count, life, spd, up, {"Type": 2, "Easing": {"Start": V(s0, s0, 1), "End": V(s1, s1, 1), "StartSpeed": 30, "EndSpeed": 0}}, "ab_blast", 1, adv=cut(.12, .98), uv=FLIP, rot=(0, 0, (0, 360)), spin=(0, 0, (-1.2, 1.2)), prio=pr, start=start))
E["blast"] = [
    oneshot(node("Flash", 1, (7, 7), (1, 1), (0, 1.3, 0), grow((5, 5, 1), (11, 11, 1)), FW + "ember", 2, 0, color=rgb(255, 235, 200), fade=(0, 6), forever=True, prio=6)),
    ball("Fireball core", 9, (22, 32), .05, (.02, .07), (1.4, 2.0), (3.2, 4.2), 3), ball("Fireball rim", 14, (26, 42), .115, (.01, .06), (1.0, 1.5), (2.2, 3.0), 2),
    ball("Fire column", 7, (30, 44), .03, (.09, .17), (1.0, 1.5), (2.2, 3.0), 4, 2),
    oneshot(burst("Smoke", 11, (55, 85), .035, (.02, .055), grow(((1.6, 2.2), (1.6, 2.2), 1), ((3.6, 4.8), (3.6, 4.8), 1)), "ab_puff", 1, uv=FLIP, rot=(0, 0, (0, 360)), spin=(0, 0, (-.4, .4)), color=rgb(120, 106, 98, 92), fade=(14, 50), prio=0, start=9)),
    oneshot(burst("Sparks", 46, (26, 55), .2, (.08, .3), grow(((.10, .18), (.10, .18), 1), ((.02, .05), (.02, .05), 1)), FW + "ember", 2, acc=(0, -.0062, 0), fade=(0, 10), prio=5)),
    oneshot(burst("Rubble", 22, (40, 62), .13, (.12, .26), grow(((.12, .3), (.12, .3), 1), ((.10, .26), (.10, .26), 1)), "ab_puff", 1, uv=FLIP, acc=(0, -.0088, 0), rot=(0, 0, (0, 360)), spin=(0, 0, (-9, 9)), color=rgb(70, 58, 50), adv={"AlphaCutoffParam": {"Enabled": "True", "Type": 0, "Fixed": {"Threshold": .5}}}, prio=1))]
# ---- Blight Field: 6 m radius, low and see-through: you must still see who stands in it ----
E["blight"] = [
    disc(node("Ground mist", 0, (100, 140), (3.0, 4.0), (0, .35, 0), grow(((2.0, 2.6), (1.0, 1.3), 1), ((3.4, 4.4), (1.5, 1.9), 1)), "ab_mist", 1, 0, vel=((-.007, .007), (.0005, .002), (-.007, .007)), color=fade_rgb((190, 255, 95, 120), (70, 170, 45, 120)), fade=(35, 55), prio=0), .3, 5.2),
    disc(node("Rim mist", 0, (70, 100), (1.8, 2.4), (0, .35, 0), grow(((1.2, 1.6), (.8, 1.0), 1), ((2.0, 2.6), (1.2, 1.6), 1)), "ab_mist", 1, 0, vel=(0, (.002, .005), 0), color=fade_rgb((205, 255, 90, 150), (90, 200, 40, 150)), fade=(22, 40), prio=1), 5.3, 5.8),
    disc(node("Vapour", 0, (60, 90), (4.0, 5.5), (0, .5, 0), grow(((.35, .6), (.6, .9), 1), ((.8, 1.2), (2.0, 2.8), 1)), "ab_mist", 1, 1, vel=((-.003, .003), (.010, .018), (-.003, .003)), color=fade_rgb((215, 255, 130, 130), (120, 230, 70, 130)), fade=(18, 45), prio=2), .4, 5.5),
    disc(node("Bubbles", 0, (50, 90), (2.4, 3.4), (0, .15, 0), grow(((.06, .14), (.06, .14), 1), ((.16, .34), (.16, .34), 1)), "ab_bubble", 1, 0, vel=((-.004, .004), (.012, .028), (-.004, .004)), color=rgb(205, 255, 120, 235), fade=(6, 5), prio=2), .2, 5.6)]
# ---- Blessing of the Holyfire: golden flames round a standing body (feet at 0) ----
E["holyfire"] = [
    disc(node("Golden flames", 0, (20, 32), (1.5, 2.1), (0, (.25, 1.15), 0), grow(((.45, .65), (.5, .8), 1), ((.35, .5), (1.0, 1.5), 1)), "ab_wisp", 2, 1, vel=(0, (.012, .024), 0), uv=FLIP, color=fade_rgb((255, 205, 90, 255), (255, 110, 20, 255)), adv=cut(.38, .97), fade=(4, 0), prio=1), .38, .55),
    disc(node("Foot flames", 0, (18, 28), (2.0, 2.8), (0, .25, 0), grow(((.6, .8), (.5, .7), 1), ((.5, .6), (.9, 1.3), 1)), FW + "flames", 1, 1, vel=(0, (.008, .016), 0), uv=FLIP, adv=cut(.38, .97), fade=(3, 0), prio=0), .2, .6),
    disc(node("Sparks", 0, (35, 60), (3, 4.5), (0, (.2, 1.5), 0), grow(((.06, .12), (.06, .12), 1), ((.02, .03), (.02, .03), 1)), FW + "ember", 2, 0, vel=((-.004, .004), (.014, .032), (-.004, .004)), color=rgb(255, 230, 150), fade=(4, 12), prio=2), .35, .7)]
for name, body in E.items():
    body = "".join(body).replace("tex/../../", "../")
    open("%s/%s.efkproj" % (OUT, name), "w").write('<?xml version="1.0" encoding="utf-8"?>\n<EffekseerProject><Root><Name>Root</Name><Children>%s</Children></Root><ToolVersion>1.80.7</ToolVersion><Version>3</Version><StartFrame>0</StartFrame><EndFrame>480</EndFrame><IsLoop>True</IsLoop></EffekseerProject>' % body)
