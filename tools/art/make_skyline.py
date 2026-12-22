"""Renders the town and hills behind each map with Blender Cycles, as a see-through 360-degree strip that
foundry_props.gd wraps on a ring. Lit by the map's own sun, with haze added by distance.
  python3 tools/art/make_skyline.py foundry [monsoon] [range] [--width 8192] [--samples 48] [--out dir]
Needs: pip install bpy numpy pillow.
"""
import argparse, math, os, random, sys
import bpy
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
RADIUS, Y0, HEIGHT = 170.0, -4.0, 100.0        # FoundryProps.SKYLINE_RADIUS, bottom and height of the ring
LOOKS = {
    "foundry": dict(az=58.7, el=42.0, sun=(1.0, 0.86, 0.66), sun_e=4.2, sky=(0.42, 0.62, 1.0), sky_e=0.75, seed=7,
        walls=[0xE8C79A, 0xD98E5F, 0xF1DDB8, 0xC8683F, 0xE6B07A, 0xEFE3CF, 0xD9A9A0], roofs=[0xB4512F, 0xA8442A, 0xC4683E],
        haze=(0.80, 0.80, 0.84), haze_d=1500.0, far=(0.52, 0.66, 0.90), hill=0x6E8247, rock=0xA08A70, domes=[0x4E8F8C, 0x6BA39B]),
    "monsoon": dict(az=236.0, el=33.0, sun=(1.0, 0.70, 0.44), sun_e=4.0, sky=(0.50, 0.60, 0.78), sky_e=0.85, seed=21,
        walls=[0xA8664C, 0xC9A47C, 0x9C5B45, 0xD8C3A0, 0xB98A66, 0xA39A8C, 0xC58F5E], roofs=[0x8A4632, 0x6F4338, 0x9A5A3C],
        haze=(0.76, 0.72, 0.72), haze_d=1100.0, far=(0.46, 0.54, 0.66), hill=0x4F6B3C, rock=0x7B7266, domes=[0xC7A55A, 0x5C8C82]),
}


def lin(h):
    return tuple(((h >> s & 255) / 255) ** 2.2 for s in (16, 8, 0)) + (1.0,)


def material(name, col, rough=0.9, noise=0.0, scale=1.0, metal=0.0, tiles=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Base Color"].default_value = col
    if noise or tiles:
        co = nt.nodes.new("ShaderNodeTexCoord")
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = 6
        nt.links.new(co.outputs["Object"], n.inputs["Vector"])
        r = nt.nodes.new("ShaderNodeMapRange")
        r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = 0.3, 0.7
        r.inputs["To Min"].default_value, r.inputs["To Max"].default_value = 1 - noise, 1 + noise * 0.6
        nt.links.new(n.outputs["Fac"], r.inputs["Value"])
        info = nt.nodes.new("ShaderNodeObjectInfo")          # every house a slightly different shade
        rr = nt.nodes.new("ShaderNodeMapRange")
        rr.inputs["To Min"].default_value, rr.inputs["To Max"].default_value = 0.78, 1.12
        nt.links.new(info.outputs["Random"], rr.inputs["Value"])
        mu = nt.nodes.new("ShaderNodeMath"); mu.operation = "MULTIPLY"
        nt.links.new(r.outputs["Result"], mu.inputs[0]); nt.links.new(rr.outputs["Result"], mu.inputs[1])
        vm = nt.nodes.new("ShaderNodeVectorMath"); vm.operation = "SCALE"
        vm.inputs[0].default_value = col[:3]
        nt.links.new(mu.outputs[0], vm.inputs["Scale"])
        nt.links.new(vm.outputs[0], b.inputs["Base Color"])
        if tiles:
            w = nt.nodes.new("ShaderNodeTexWave")
            w.bands_direction = "X"
            w.inputs["Scale"].default_value = 1.1
            nt.links.new(co.outputs["Object"], w.inputs["Vector"])
            bu = nt.nodes.new("ShaderNodeBump")
            bu.inputs["Strength"].default_value = 0.8
            bu.inputs["Distance"].default_value = 0.2
            nt.links.new(w.outputs["Fac"], bu.inputs["Height"])
            nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
    return m


class M:
    """Little mesh builder: boxes, prisms, lathes with a material per face."""
    def __init__(s): s.v, s.f, s.m = [], [], []

    def add(s, vs, fs, mat):
        o = len(s.v); s.v += vs; s.f += [tuple(i + o for i in f) for f in fs]; s.m += [mat] * len(fs)

    def box(s, x0, x1, y0, y1, z0, z1, mat):
        s.add([(x, y, z) for z in (z0, z1) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))],
              [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat)

    def gable(s, x0, x1, y0, y1, z, h, mat, wall):
        ym = (y0 + y1) / 2
        s.add([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), (x0, ym, z + h), (x1, ym, z + h)], [(0, 1, 5, 4), (2, 3, 4, 5)], mat)
        s.add([(x0 + .3, y0 + .3, z), (x0 + .3, y1 - .3, z), (x0 + .3, ym, z + h * .95), (x1 - .3, y0 + .3, z), (x1 - .3, y1 - .3, z), (x1 - .3, ym, z + h * .95)], [(0, 2, 1), (3, 4, 5)], wall)

    def hip(s, x0, x1, y0, y1, z, h, mat):
        ins = min(x1 - x0, y1 - y0) / 2; ym = (y0 + y1) / 2; xa, xb = (x0 + ins, x1 - ins)
        if xb < xa: xa = xb = (x0 + x1) / 2
        s.add([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), (xa, ym, z + h), (xb, ym, z + h)], [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4)], mat)

    def lathe(s, prof, x, y, mat, n=20):
        vs = [(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n), z) for r, z in prof for i in range(n)]
        s.add(vs, [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(prof) - 1) for i in range(n)], mat)

    def mesh(s, name, mats, smooth=False):
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f)
        for m in mats: me.materials.append(m)
        me.polygons.foreach_set("material_index", s.m)
        if smooth: me.polygons.foreach_set("use_smooth", [True] * len(s.f))
        me.update(); return me


WALL, ROOF, GLASS, TRIM, SHUT, DARK = range(6)


def windows(b, rng, w, d, z0, floors, fh, shutters):
    """Recessed windows with sills, frames and shutters on all four sides."""
    for side in range(4):
        L = w if side % 2 == 0 else d
        n = max(1, int(L / 2.9))
        for fl in range(floors):
            for i in range(n):
                if rng.random() < 0.08: continue
                c = -L / 2 + (i + .5) * L / n; z = z0 + fl * fh + 1.0; hw, h = .5, 1.55
                def q(a0, a1, za, zb, o0, o1, mat):
                    if side == 0: b.box(a0, a1, -d / 2 - o1, -d / 2 - o0, za, zb, mat)
                    elif side == 2: b.box(a0, a1, d / 2 + o0, d / 2 + o1, za, zb, mat)
                    elif side == 1: b.box(w / 2 + o0, w / 2 + o1, a0, a1, za, zb, mat)
                    else: b.box(-w / 2 - o1, -w / 2 - o0, a0, a1, za, zb, mat)
                q(c - hw, c + hw, z, z + h, -.05, .03, GLASS)
                q(c - hw - .12, c + hw + .12, z + h, z + h + .16, 0, .14, TRIM)
                q(c - hw - .18, c + hw + .18, z - .14, z, 0, .22, TRIM)
                q(c - .04, c + .04, z, z + h, .02, .07, TRIM)
                if shutters and rng.random() < .85:
                    q(c - hw - .55, c - hw - .04, z, z + h, 0, .08, SHUT); q(c + hw + .04, c + hw + .55, z, z + h, 0, .08, SHUT)
                if fl and rng.random() < .1:
                    q(c - .95, c + .95, z - .2, z - .08, 0, .85, TRIM); q(c - .95, c + .95, z + .75, z + .82, .78, .85, DARK)
                    for k in range(9): q(c - .93 + k * .232, c - .9 + k * .232, z - .1, z + .8, .79, .83, DARK)


def house(rng):
    b = M(); w, d = rng.uniform(8, 16), rng.uniform(8, 12); fl = rng.choice([2, 3, 3, 4, 4, 5]); fh = 3.1; H = fl * fh + .5
    b.box(-w / 2, w / 2, -d / 2, d / 2, -14, H, WALL)
    b.box(-w / 2 - .12, w / 2 + .12, -d / 2 - .12, d / 2 + .12, H - .35, H, TRIM)
    windows(b, rng, w, d, 0, fl, fh, rng.random() < .7)
    e = .55; k = rng.random()
    if k < .45: b.gable(-w / 2 - e, w / 2 + e, -d / 2 - e, d / 2 + e, H, d * .24, ROOF, WALL)
    elif k < .85: b.hip(-w / 2 - e, w / 2 + e, -d / 2 - e, d / 2 + e, H, d * .24, ROOF)
    else:
        b.box(-w / 2, w / 2, -d / 2, d / 2, H, H + .15, TRIM)
        for x0, x1, y0, y1 in ((-w / 2, w / 2, -d / 2, -d / 2 + .25), (-w / 2, w / 2, d / 2 - .25, d / 2), (-w / 2, -w / 2 + .25, -d / 2, d / 2), (w / 2 - .25, w / 2, -d / 2, d / 2)): b.box(x0, x1, y0, y1, H, H + 1, WALL)
        b.box(-1.8, 1.8, 0, 3.2, H, H + 2.6, WALL); b.hip(-2.2, 2.2, -.4, 3.6, H + 2.6, .9, ROOF)
    for _ in range(rng.randint(1, 2)):
        x, y = rng.uniform(-w * .35, w * .35), rng.uniform(-d * .2, d * .2); b.box(x - .4, x + .4, y - .4, y + .4, H, H + d * .24 + .9, WALL)
    if rng.random() < .5:                                       # lower wing
        s = rng.choice([-1, 1]); a, c = sorted((s * w / 2, s * (w / 2 + rng.uniform(3, 6)))); h = H * rng.uniform(.4, .7)
        b.box(a, c, -d * .4, d * .4, -14, h, WALL); b.hip(a - .4, c + .4, -d * .4 - .4, d * .4 + .4, h, 1.6, ROOF)
    return b


def tower(rng, kind):
    b = M(); w = rng.uniform(5, 6.5); H = rng.uniform(30, 44)
    b.box(-w / 2, w / 2, -w / 2, w / 2, -14, H, WALL)
    for z in (H * .35, H * .7, H): b.box(-w / 2 - .25, w / 2 + .25, -w / 2 - .25, w / 2 + .25, z - .4, z, TRIM)
    for s in (-1, 1):                                            # belfry openings
        b.box(-w * .28, w * .28, s * w / 2 - .06, s * w / 2 + .06, H * .75, H * .94, GLASS); b.box(s * w / 2 - .06, s * w / 2 + .06, -w * .28, w * .28, H * .75, H * .94, GLASS)
        b.box(-.15, .15, s * w / 2 - .12, s * w / 2 + .12, H * .75, H * .94, TRIM)
    if kind == 0: b.hip(-w / 2 - .5, w / 2 + .5, -w / 2 - .5, w / 2 + .5, H, w * 1.5, ROOF); b.lathe([(.12, H + w * 1.5 - .3), (.05, H + w * 1.5 + 2.4)], 0, 0, DARK, 6)
    elif kind == 1:
        r = w * .42; b.lathe([(r, H), (r, H + 3)], 0, 0, WALL); b.lathe([(r * 1.1, H + 3), (r * 1.1, H + 3.3)] + [(r * 1.05 * math.cos(t), H + 3.3 + r * 1.35 * math.sin(t)) for t in np.linspace(0, 1.5, 9)] + [(.15, H + 3.3 + r * 1.5), (.05, H + 6 + r * 1.5)], 0, 0, SHUT)
    else:
        for i in range(-2, 3):
            for s in (-1, 1): b.box(i * w / 5 - .4, i * w / 5 + .4, s * w / 2 - .4 * (s > 0), s * w / 2 + .4 * (s < 0), H, H + 1.2, WALL); b.box(s * w / 2 - .4 * (s > 0), s * w / 2 + .4 * (s < 0), i * w / 5 - .4, i * w / 5 + .4, H, H + 1.2, WALL)
    return b


def church(rng):
    b = M(); w, d, H = 16, 30, 15
    b.box(-w / 2, w / 2, -d / 2, d / 2, -14, H, WALL)
    b.add([(-w / 2 - .6, -d / 2 - .6, H), (w / 2 + .6, -d / 2 - .6, H), (w / 2 + .6, d / 2 + .6, H), (-w / 2 - .6, d / 2 + .6, H), (0, -d / 2 - .6, H + 5), (0, d / 2 + .6, H + 5)], [(1, 2, 5, 4), (3, 0, 4, 5)], ROOF)
    b.add([(-w / 2, -d / 2, H), (w / 2, -d / 2, H), (0, -d / 2, H + 4.8), (-w / 2, d / 2, H), (w / 2, d / 2, H), (0, d / 2, H + 4.8)], [(0, 1, 2), (4, 3, 5)], WALL)
    windows(b, rng, w, d, 4, 2, 5, False)
    r = 6.2; z = H + 3; b.lathe([(r, H - 1), (r, z + 5)], 0, 4, WALL, 28); b.lathe([(r + .5, z + 5), (r + .5, z + 5.6)] + [(r * math.cos(t), z + 5.6 + r * 1.12 * math.sin(t)) for t in np.linspace(0, 1.42, 12)], 0, 4, SHUT, 28)
    b.lathe([(1.1, z + 5.2 + r * 1.1), (1.1, z + 8 + r * 1.1), (0.05, z + 10.4 + r * 1.1)], 0, 4, TRIM, 12)
    for i in range(10):
        a = 2 * math.pi * i / 10; x, y = r * math.cos(a), 4 + r * math.sin(a); b.box(x - .45, x + .45, y - .45, y + .45, z + .8, z + 3.8, GLASS)
    return b


def noise1(a, seed, octs=((2, 1.0), (3, .8), (5, .6), (9, .35), (17, .18))):
    r = random.Random(seed); return sum(w * math.sin(f * a + r.uniform(0, 6.28)) for f, w in octs) / 1.7


def ground(col, name, rs, na, hf, mat):
    b = M(); vs = []
    for r in rs:
        for i in range(na): a = 6.28318 * i / na; vs.append((r * math.cos(a), r * math.sin(a), hf(r, a)))
    b.add(vs, [(k * na + i, k * na + (i + 1) % na, (k + 1) * na + (i + 1) % na, (k + 1) * na + i) for k in range(len(rs) - 1) for i in range(na)], 0)
    o = bpy.data.objects.new(name, b.mesh(name, [mat], True)); col.objects.link(o)


def ranges(col, L):
    from mathutils import noise as mn, Vector
    def range_h(base, peak, seed):
        def f(r, a):
            t = (r - base) / (base * .5); p = Vector((math.cos(a) * r / base * 3.2 + seed, math.sin(a) * r / base * 3.2, seed))
            rid = mn.ridged_multi_fractal(p, 0.9, 2.1, 7, 1.0, 2.0) / 2.2
            return peak * (max(0, math.sin(math.pi * min(1, max(0, t))))) * (.35 + .75 * rid) * (.75 + .35 * noise1(a, seed)) - 30
        return f
    rock = material("rock", lin(L["rock"]), 1, .4, .004)
    ground(col, "range1", list(np.linspace(2200, 3300, 60)), 1400, range_h(2200, 620, L["seed"] + 1), rock)
    ground(col, "range2", list(np.linspace(6000, 9000, 60)), 1400, range_h(6000, 2300, L["seed"] + 5), rock)


def sun_and_sky(sc, L):
    col = sc.collection
    az, el = math.radians(L["az"]), math.radians(L["el"])
    from mathutils import Vector as V
    to_sun = V((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)))   # game (x, y, z) -> here (x, -z, y)
    sd = bpy.data.lights.new("sun", "SUN"); sd.energy = L["sun_e"]; sd.color = L["sun"]; sd.angle = .02
    so = bpy.data.objects.new("sun", sd); so.rotation_euler = to_sun.to_track_quat("Z", "Y").to_euler(); col.objects.link(so)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (*L["sky"], 1); w.node_tree.nodes["Background"].inputs[1].default_value = L["sky_e"]


def build(L):
    rng = random.Random(L["seed"])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene; col = sc.collection
    def hill(r, a):                                              # the town climbs a ring of hills
        k = max(0, min(1, (r - 135) / 330)); k = k * k * (3 - 2 * k)
        return k * (100 + 38 * noise1(a, L["seed"])) + 4 * math.sin(r * .021 + 5 * a) * k
    glass = material("glass", (.035, .045, .06, 1), .15); trim = material("trim", lin(0xE9DEC8), .8, .1, .5); dark = material("dark", (.03, .03, .035, 1), .6)
    walls = [material("w%d" % i, lin(c), .92, .17, .16) for i, c in enumerate(L["walls"])]
    roofs = [material("r%d" % i, lin(c), .85, .3, .5, tiles=True) for i, c in enumerate(L["roofs"])]
    shuts = [material("s%d" % i, lin(c), .7, .1, 1) for i, c in enumerate([0x3F6B63, 0x4B5E7D, 0x7A4A35, 0x5C7046])]
    domes = [material("d%d" % i, lin(c), .45, .2, .4, .3) for i, c in enumerate(L["domes"])]
    def mats(second=None): return [rng.choice(walls), rng.choice(roofs), glass, trim, second or rng.choice(shuts), dark]
    houses = [house(rng).mesh("h%d" % i, mats()) for i in range(44)]
    towers = [tower(rng, i % 3).mesh("t%d" % i, mats(rng.choice(domes))) for i in range(9)]
    churches = [church(rng).mesh("c%d" % i, mats(domes[i % 2])) for i in range(2)]
    def put(me, r, a, rot, s=1.0, dz=0.0):
        o = bpy.data.objects.new(me.name, me); o.location = (r * math.cos(a), r * math.sin(a), hill(r, a) + dz); o.rotation_euler = (0, 0, rot); o.scale = (s, s, s); col.objects.link(o); return o
    taken = []
    def free(r, a, d):
        x, y = r * math.cos(a), r * math.sin(a)
        if any((x - p) ** 2 + (y - q) ** 2 < (d + e) ** 2 for p, q, e in taken): return False
        taken.append((x, y, d)); return True
    for i in range(3):
        a = 6.283 * (i + rng.uniform(.1, .7)) / 3; r = rng.uniform(210, 300); free(r, a, 18); put(churches[i % 2], r, a, a + rng.uniform(-.6, .6) + math.pi / 2)
    for i in range(20):
        a = 6.283 * (i + rng.uniform(.1, .9)) / 20; r = rng.uniform(165, 400)
        if free(r, a, 5): put(rng.choice(towers), r, a, a + rng.uniform(-.3, .3), rng.uniform(.8, 1.15))
    n = 0; r = 138.0
    while r < 620:                                              # terraces of houses, looser higher up
        step = 15.5 + (r - 138) * .012; cnt = int(6.283 * r / step)
        for i in range(cnt):
            a = 6.283 * (i + rng.uniform(-.2, .2)) / cnt
            if rng.random() < .16 + .5 * max(0, (r - 330) / 290): continue
            rr = r + rng.uniform(-4, 4)
            if free(rr, a, 6.2): put(rng.choice(houses), rr, a, a + math.pi / 2 + rng.uniform(-.16, .16) + rng.choice([0, 0, math.pi / 2]), rng.uniform(.85, 1.12)); n += 1
        r += 15.5 + (r - 138) * .02
    # trees: cypresses and round pines
    leaf = [material("leaf%d" % i, lin(c), .95, .45, 1.6) for i, c in enumerate([0x2F4A26, 0x3D5A2C, 0x54702F])]
    def blob(prof, seed, n=14):
        b = M(); b.lathe(prof, 0, 0, 0, n); r2 = random.Random(seed); b.v = [(x * r2.uniform(.8, 1.15), y * r2.uniform(.8, 1.15), z + r2.uniform(-.2, .2)) for x, y, z in b.v]; return b
    trees = [blob([(.1, -.5), (.9, 1), (1.35, 3.5), (1.2, 7), (.7, 10), (.05, 12.5)], i).mesh("cy%d" % i, [leaf[0]], True) for i in range(4)]
    trees += [blob([(.25, -2), (.25, 2.2), (2.4, 2.8), (3.3, 4.2), (2.9, 5.8), (1.6, 7), (.05, 7.4)], 9 + i).mesh("pi%d" % i, [leaf[1 + i % 2]], True) for i in range(5)]
    for i in range(3400):
        a = rng.uniform(0, 6.283); r = 142 + 640 * rng.random() ** .8
        if free(r, a, .5): put(rng.choice(trees), r, a, rng.uniform(0, 6), rng.uniform(.7, 1.35), -.3)
    # ground: hills near, mountain ranges far
    ground(col, "hills", list(np.linspace(100, 1000, 70)), 700, lambda r, a: hill(r, a) - .1 - max(0, r - 760) * .35 + 2.5 * noise1(a * 7 + r * .013, 3) * max(0, min(1, (r - 600) / 200)) - (2 if r < 150 else 0), material("grass", lin(L["hill"]), 1, .5, .03))
    ranges(col, L); sun_and_sky(sc, L)
    print("houses", n, "objects", len(col.objects))
    return sc


def render(sc, W, samples, tmp):
    H = round(W * HEIGHT / (2 * math.pi * RADIUS))
    cam = bpy.data.cameras.new("cam"); co = bpy.data.objects.new("cam", cam); sc.collection.objects.link(co); sc.camera = co
    cam.type = "PANO"; cam.panorama_type = "CENTRAL_CYLINDRICAL"; cam.clip_end = 20000
    cam.central_cylindrical_range_u_min, cam.central_cylindrical_range_u_max = -math.pi, math.pi
    cam.central_cylindrical_range_v_min, cam.central_cylindrical_range_v_max = Y0 / RADIUS, (Y0 + HEIGHT) / RADIUS
    cam.central_cylindrical_radius = 1.0
    co.location = (0, 0, 0); co.rotation_euler = (math.pi / 2, 0, 0)                      # looks along +Y (= game -Z), z up
    r = sc.render; r.engine = "CYCLES"; r.resolution_x, r.resolution_y = W, H; r.film_transparent = True
    c = sc.cycles; c.samples = samples; c.use_adaptive_sampling = True; c.adaptive_threshold = .03; c.max_bounces = 4; c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"
    sc.view_settings.view_transform = "Standard"
    vl = sc.view_layers[0]; vl.use_pass_z = True
    r.image_settings.media_type = "MULTI_LAYER_IMAGE" if hasattr(r.image_settings, "media_type") else None
    r.image_settings.file_format = "OPEN_EXR_MULTILAYER"; r.image_settings.color_depth = "32"
    r.filepath = tmp; bpy.ops.render.render(write_still=True)


def main():
    p = argparse.ArgumentParser(); p.add_argument("maps", nargs="+"); p.add_argument("--width", type=int, default=8192); p.add_argument("--samples", type=int, default=48); p.add_argument("--out", default=os.path.join(ROOT, "assets/sky"))
    a = p.parse_args()
    for m in a.maps:
        if m == "range":
            import make_city; L = make_city.LOOK; sc = make_city.build(L)
        else:
            L = LOOKS[m]; sc = build(L)
        tmp = "/tmp/skyline_%s.exr" % m
        render(sc, a.width, a.samples, tmp); finish(m, L, tmp, a.out)


def finish(m, L, tmp, out):
    import OpenEXR
    ch = {k: c for part in OpenEXR.File(tmp, separate_channels=True).parts for k, c in part.channels.items()}
    g = lambda s: next(np.array(c.pixels, np.float32) for k, c in ch.items() if k.endswith(s))
    al = np.clip(g("Combined.A"), 0, 1); rgb = np.stack([g("Combined." + k) for k in "RGB"], -1) / np.maximum(al, 1e-3)[..., None]
    z = np.where(al > .01, g("Depth.V") if any(q.endswith("Depth.V") for q in ch) else g("Depth.Z"), 0); z = np.minimum(z, 9000)
    k = (1 - np.exp(-z / L["haze_d"]))[..., None] * .9; far = np.clip((z - 900) / 4500, 0, 1)[..., None]
    haze = np.array(L["haze"], np.float32) ** 2.2 * (1 - far) + np.array(L["far"], np.float32) ** 2.2 * far
    rgb = rgb * (1 - k) + haze * k
    rgb = np.where(rgb < .6, rgb, .6 + .4 * (1 - np.exp(-(rgb - .6) / .4)))
    solid = al > .5                                              # colour carried past the edges, so mipmaps stay clean
    im = np.clip(np.clip(rgb, 0, 1) ** (1 / 2.2) * 255, 0, 255)
    top = np.argmax(solid, 0)
    for x in range(im.shape[1]): im[:top[x], x] = im[min(top[x] + 1, im.shape[0] - 1), x]
    res = np.dstack([im, al * 255]).round().astype(np.uint8)
    f = os.path.join(out, "skyline_%s.png" % m); Image.fromarray(res, "RGBA").resize((res.shape[1], (res.shape[0] + 3) // 4 * 4), 1).save(f); print("wrote", f, res.shape)


if __name__ == "__main__":
    main()
