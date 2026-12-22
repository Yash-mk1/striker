"""The city beyond the Training range: glass towers, offices, flats with balconies, cranes and trees.
Used by make_skyline.py ("range"). Facades are drawn by shader nodes in metres; slabs, fins, balconies and
roof gear are real geometry. Glass reflects assets/sky/sky_range.jpg, so make that first (make_sky.c).
"""
import math, os, random
import bpy
import numpy as np
import make_skyline as S
from make_skyline import M, lin, material, noise1, ROOT

LOOK = dict(az=218.0, el=46.0, sun=(1.0, 0.89, 0.74), sun_e=5.2, sky=(1, 1, 1), sky_e=1.25, seed=5,
            haze=(0.78, 0.86, 0.95), haze_d=1900.0, far=(0.55, 0.68, 0.86), hill=0x6C8450, rock=0x8C8A86)
FACE, FRAME, ROOF, DARK, GREEN = range(5)


def facade(name, frame, glass, pw, ph, mull, sill, rough=.06, metal=.82, lit=.0, radius=0.0):
    """Window grid from object space: pw x ph metre panes, frames `mull` wide, solid band `sill` high."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; N = nt.nodes; K = nt.links.new
    for n in list(N): N.remove(n)
    def math_(op, a, b=None, c=None):
        n = N.new("ShaderNodeMath"); n.operation = op
        for i, x in enumerate((a, b, c)):
            if x is None: continue
            if isinstance(x, (int, float)): n.inputs[i].default_value = x
            else: K(x, n.inputs[i])
        return n.outputs[0]
    tc = N.new("ShaderNodeTexCoord"); p = N.new("ShaderNodeSeparateXYZ"); K(tc.outputs["Object"], p.inputs[0])
    nr = N.new("ShaderNodeSeparateXYZ"); K(tc.outputs["Normal"], nr.inputs[0])
    if radius: u = math_("MULTIPLY", math_("ARCTAN2", p.outputs[1], p.outputs[0]), radius)
    else:
        sx = math_("GREATER_THAN", math_("ABSOLUTE", nr.outputs[0]), .5)
        u = math_("ADD", math_("MULTIPLY", p.outputs[1], sx), math_("MULTIPLY", p.outputs[0], math_("SUBTRACT", 1.0, sx)))
    u = math_("DIVIDE", math_("ADD", u, 500 * pw), pw); v = math_("DIVIDE", math_("ADD", p.outputs[2], 100 * ph), ph)
    fu, fv = math_("FRACT", u), math_("FRACT", v)
    pane = math_("MULTIPLY", math_("GREATER_THAN", fu, mull / pw), math_("GREATER_THAN", fv, sill / ph))
    info = N.new("ShaderNodeObjectInfo")
    cell = N.new("ShaderNodeCombineXYZ"); K(math_("FLOOR", u), cell.inputs[0]); K(math_("FLOOR", v), cell.inputs[1]); K(math_("MULTIPLY", info.outputs["Random"], 90.0), cell.inputs[2])
    wn = N.new("ShaderNodeTexWhiteNoise"); K(cell.outputs[0], wn.inputs["Vector"])
    # Frame: light concrete or metal, a little different per building, with streaks.
    fr = N.new("ShaderNodeBsdfPrincipled"); fr.inputs["Roughness"].default_value = .7
    ns = N.new("ShaderNodeTexNoise"); ns.inputs["Scale"].default_value = .12; ns.inputs["Detail"].default_value = 5; K(tc.outputs["Object"], ns.inputs["Vector"])
    sc = N.new("ShaderNodeVectorMath"); sc.operation = "SCALE"; sc.inputs[0].default_value = frame[:3]
    K(math_("ADD", math_("MULTIPLY", info.outputs["Random"], .25), math_("ADD", .68, math_("MULTIPLY", ns.outputs["Fac"], .3))), sc.inputs["Scale"]); K(sc.outputs[0], fr.inputs["Base Color"])
    # Glass: mirrors the sky. Every pane sits at a slightly different angle, and some have blinds down.
    gl = N.new("ShaderNodeBsdfPrincipled"); gl.inputs["Roughness"].default_value = rough; gl.inputs["Metallic"].default_value = metal
    mx = N.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.inputs[6].default_value = glass; mx.inputs[7].default_value = (.62, .58, .52, 1)
    K(math_("MULTIPLY", math_("GREATER_THAN", wn.outputs["Value"], .86), .55), mx.inputs[0]); K(mx.outputs[2], gl.inputs["Base Color"])
    ge = N.new("ShaderNodeNewGeometry"); off = N.new("ShaderNodeVectorMath"); off.operation = "MULTIPLY_ADD"
    K(wn.outputs["Color"], off.inputs[0]); off.inputs[1].default_value = (.05,) * 3; off.inputs[2].default_value = (-.025,) * 3
    ad = N.new("ShaderNodeVectorMath"); K(ge.outputs["Normal"], ad.inputs[0]); K(off.outputs[0], ad.inputs[1])
    no = N.new("ShaderNodeVectorMath"); no.operation = "NORMALIZE"; K(ad.outputs[0], no.inputs[0]); K(no.outputs[0], gl.inputs["Normal"])
    if lit:
        gl.inputs["Emission Color"].default_value = (1, .74, .42, 1)
        w2 = N.new("ShaderNodeTexWhiteNoise"); w2.noise_dimensions = "4D"; K(cell.outputs[0], w2.inputs["Vector"]); w2.inputs["W"].default_value = 3.3
        K(math_("MULTIPLY", math_("GREATER_THAN", w2.outputs["Value"], 1 - lit), .5), gl.inputs["Emission Strength"])
    mi = N.new("ShaderNodeMixShader"); out = N.new("ShaderNodeOutputMaterial")
    K(pane, mi.inputs[0]); K(fr.outputs[0], mi.inputs[1]); K(gl.outputs[0], mi.inputs[2]); K(mi.outputs[0], out.inputs[0])
    return m


def slab(b, w, d, z0, z1, mat, cx=0.0, cy=0.0): b.box(cx - w / 2, cx + w / 2, cy - d / 2, cy + d / 2, z0, z1, mat)


def roof(b, rng, w, d, z, big, cx=0.0, cy=0.0):
    """Parapet, plant rooms, air handlers, ducts, masts."""
    for x0, x1, y0, y1 in ((-w / 2, w / 2, -d / 2, -d / 2 + .4), (-w / 2, w / 2, d / 2 - .4, d / 2), (-w / 2, -w / 2 + .4, -d / 2, d / 2), (w / 2 - .4, w / 2, -d / 2, d / 2)):
        b.box(cx + x0, cx + x1, cy + y0, cy + y1, z, z + 1.3, FRAME)
    pw, pd = w * rng.uniform(.3, .55), d * rng.uniform(.3, .55); h = rng.uniform(3, 5)
    slab(b, pw, pd, z, z + h, ROOF, cx, cy); slab(b, pw + .5, pd + .5, z + h, z + h + .3, FRAME, cx, cy)
    for _ in range(rng.randint(3, 7)):
        x, y = cx + rng.uniform(-.42, .42) * w, cy + rng.uniform(-.42, .42) * d; s = rng.uniform(.8, 1.8)
        b.box(x - s, x + s, y - s * .7, y + s * .7, z, z + rng.uniform(1.2, 2.6), ROOF if rng.random() < .6 else DARK)
    if big:
        for _ in range(rng.randint(1, 3)):
            x, y = cx + rng.uniform(-.3, .3) * pw, cy + rng.uniform(-.3, .3) * pd; b.lathe([(.3, z + h), (.2, z + h + 6), (.06, z + h + rng.uniform(9, 20))], x, y, DARK, 6)


def tower(rng, i):
    b = M(); w, d = rng.uniform(19, 30), rng.uniform(18, 26); H = rng.uniform(80, 150); k = i % 6; p = -14
    slab(b, w * 1.35, d * 1.35, p, 13, FACE); slab(b, w * 1.38, d * 1.38, 13, 13.8, FRAME)         # podium
    if k == 0:                                                   # straight shaft with fins that run past the roof
        slab(b, w, d, 13, H, FACE)
        for s in (-1, 1):
            for j in range(9):
                t = -w / 2 + w * j / 8; b.box(t - .22, t + .22, *sorted((s * d / 2, s * (d / 2 + .9))), 14, H + 5, FRAME)
        roof(b, rng, w, d, H, True)
    elif k == 1:                                                 # setbacks
        z, ww, dd = 13, w * 1.12, d * 1.12
        for f in (.5, .78, 1.0):
            slab(b, ww, dd, z, H * f, FACE); slab(b, ww + .7, dd + .7, H * f - .5, H * f + .5, FRAME); z = H * f; ww *= .8; dd *= .8
        roof(b, rng, ww / .8, dd / .8, H + .5, True)
    elif k == 2:                                                 # two slabs, one taller, with a dark core between
        slab(b, w * .46, d, 13, H, FACE, -w * .27); slab(b, w * .46, d * .9, 13, H * .84, FACE, w * .27); slab(b, w * .12, d * .8, 13, H * .97, DARK)
        roof(b, rng, w * .46, d, H, True, -w * .27); roof(b, rng, w * .46, d * .9, H * .84, False, w * .27)
    elif k == 3:                                                 # sloped crown
        x, y = w / 2, d / 2; slab(b, w, d, 13, H, FACE); h = w * .75
        b.add([(-x, -y, H), (x, -y, H), (x, y, H), (-x, y, H), (-x, -y, H + h), (-x, y, H + h)], [(0, 1, 4), (2, 3, 5), (3, 0, 4, 5), (1, 2, 5, 4)], FACE)
        for s in (-1, 1): b.box(-x - .4, -x + .4, s * y - .4, s * y + .4, 13, H + h + 1, FRAME)
    elif k == 4:                                                 # stacked boxes with recessed gardens
        z = 13; n = rng.randint(4, 5); step = (H - 13) / n
        for j in range(n):
            ox, oy = (rng.uniform(-2.4, 2.4), rng.uniform(-2.4, 2.4)); slab(b, w * .8, d * .8, z, z + 4, DARK); slab(b, w, d, z + 4, z + step, FACE, ox, oy)
            slab(b, w + .5, d + .5, z + 3.6, z + 4.2, FRAME, ox, oy); slab(b, w * .94, d * .94, z + step, z + step + .8, GREEN, ox, oy); z += step
        roof(b, rng, w * .8, d * .8, z, True)
    else:                                                        # round tower with ring slabs
        r = 12.5; b.lathe([(r, 13), (r, H)], 0, 0, FACE, 48)
        for j in range(int((H - 13) / 11.4)): b.lathe([(r, 13 + j * 11.4), (r + 1, 13 + j * 11.4), (r + 1, 13.7 + j * 11.4), (r, 13.7 + j * 11.4)], 0, 0, FRAME, 48)
        b.lathe([(r + 1, H - .6), (r + 1, H + 1.2), (r, H + 1.2), (r, H), (0.01, H)], 0, 0, FRAME, 48); b.lathe([(r * .6, H), (r * .6, H + 6), (.01, H + 6.5)], 0, 0, FACE, 32); b.lathe([(.4, H + 6), (.08, H + 26)], 0, 0, DARK, 6)
    return b, k == 5


def flats(rng):
    """Apartment block: floor slabs, balconies with rails, planting."""
    b = M(); w, d = rng.uniform(18, 30), rng.uniform(13, 17); fl = rng.randint(9, 20); fh = 3.2; H = fl * fh
    slab(b, w, d, -14, H, FACE)
    bays = [t for t in range(int(w // 6))]
    for f in range(1, fl + 1):
        slab(b, w + .5, d + .5, f * fh - .16, f * fh + .16, FRAME)
        if f == fl: break
        for s in (-1, 1):
            for t in bays:
                if (t + f) % 2 and rng.random() < .35: continue
                c = -w / 2 + (t + .5) * w / len(bays); y0, y1 = sorted((s * d / 2, s * (d / 2 + 1.9)))
                b.box(c - 2.1, c + 2.1, y0, y1, f * fh - .14, f * fh + .1, FRAME); e = s * (d / 2 + 1.85)
                b.box(c - 2.1, c + 2.1, e - .04, e + .04, f * fh + .1, f * fh + 1.15, DARK if t % 2 else FRAME)
                if rng.random() < .3: b.box(c - 1.9, c + 1.0, e - s * .5 - .3, e - s * .5 + .3, f * fh + .1, f * fh + rng.uniform(1.2, 1.7), GREEN)
    roof(b, rng, w, d, H, False)
    if rng.random() < .5: slab(b, w * .5, d * .8, H, H + 1.4, GREEN, w * .2)
    return b


def office(rng):
    b = M(); w, d = rng.uniform(20, 34), rng.uniform(15, 22); H = rng.uniform(18, 42)
    slab(b, w, d, -14, H, FACE); slab(b, w + .8, d + .8, H - .9, H, FRAME)
    for s in (-1, 1):
        if rng.random() < .5:                                    # vertical blades
            n = int(w / 2.6)
            for j in range(n + 1): t = -w / 2 + w * j / n; b.box(t - .14, t + .14, *sorted((s * d / 2, s * (d / 2 + .7))), 4, H, FRAME)
        else:
            for f in range(1, int(H / 3.8)): b.box(-w / 2 - .3, w / 2 + .3, *sorted((s * d / 2, s * (d / 2 + .8))), f * 3.8, f * 3.8 + .3, FRAME)
    if rng.random() < .45: slab(b, w * .6, d * .7, H, H + 7.6, FACE, w * .12); roof(b, rng, w * .6, d * .7, H + 7.6, False, w * .12)
    roof(b, rng, w, d, H, rng.random() < .3)
    return b


def crane(rng):
    """Tower crane: lattice mast, jib with trusses, counterweight."""
    b = M(); H = rng.uniform(95, 125); t = .13
    def lattice(o, L, ax, s):
        n = int(L / (2 * s))
        for q, r in ((-s, -s), (s, -s), (-s, s), (s, s)):
            if ax == 2: b.box(q - t, q + t, r - t, r + t, o, o + L, 0)
            else: b.box(o, o + L, q - t, q + t, H + r - t, H + r + t, 0)
        for i in range(n):
            a = o + i * 2 * s
            for q in (-s, s):
                if ax == 2: b.box(-s, s, q - t, q + t, a, a + t * 2, 0); b.add([(-s, q, a), (-s + .3, q, a), (s, q, a + 2 * s), (s - .3, q, a + 2 * s)], [(0, 1, 2, 3)], 0); b.box(q - t, q + t, -s, s, a, a + t * 2, 0)
                else: b.add([(a, q, H - s), (a + .3, q, H - s), (a + 2 * s, q, H + s), (a + 2 * s - .3, q, H + s)], [(0, 1, 2, 3)], 0); b.box(a, a + t * 2, q - t, q + t, H - s, H + s, 0)
    lattice(-14, H + 12, 2, 1.0); lattice(-16, 70, 0, .8)
    b.box(-17, -11, -1.3, 1.3, H - 3.5, H - .5, 1); b.box(-1.1, 1.1, 1, 3, H - 3, H - .5, 1); b.box(-.4, .4, -.4, .4, H, H + 9, 0)
    for x in (-14, 34): b.add([(0, -.08, H + 9), (0, .08, H + 9), (x, .08, H + .8), (x, -.08, H + .8), (0, 0, H + 8.8), (x, 0, H + .6)], [(0, 1, 2, 3), (0, 4, 5, 3)], 0)
    b.box(29.95, 30.05, -.05, .05, H - 34, H, 0)
    return b


def build(L):
    rng = random.Random(L["seed"]); bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; col = sc.collection
    white, stone, warm, steel = (.80, .78, .74, 1), (.60, .56, .50, 1), (.62, .40, .26, 1), (.36, .41, .47, 1)
    blue, teal, grey, bronze = (.42, .62, .82, 1), (.40, .70, .74, 1), (.52, .60, .68, 1), (.66, .52, .38, 1)
    glassy = [facade("g0", steel, blue, 1.5, 3.8, .12, .75), facade("g1", white, teal, 3.0, 3.8, .22, .9), facade("g2", steel, grey, 1.5, 7.6, .16, .5),
              facade("g3", white, blue, 1.5, 3.8, .55, .5), facade("g4", stone, bronze, 3.0, 3.8, .5, 1.1), facade("g5", white, teal, 1.6, 3.8, .1, 1.1)]
    round_ = [facade("r0", white, blue, 1.57, 3.8, .12, .9, radius=12.5), facade("r1", steel, teal, 1.57, 3.8, .3, .8, radius=12.5)]
    solid = [facade("s0", white, grey, 3.2, 3.2, 1.3, 1.1, .1, .3, .05), facade("s1", warm, grey, 3.0, 3.2, 1.4, 1.2, .1, .3, .05), facade("s2", stone, blue, 4.2, 3.2, 1.2, .9, .1, .3, .04), facade("s3", (.60, .52, .42, 1), grey, 2.6, 3.2, 1.1, 1.2, .1, .3, .05)]
    band = [facade("b0", white, blue, 6.0, 3.8, .12, 1.7), facade("b1", stone, teal, 1.5, 3.8, .2, 1.4), facade("b2", steel, grey, 3.0, 3.8, .2, 1.0), facade("b3", warm, bronze, 3.0, 3.8, .7, 1.3)]
    fr = [material("fr%d" % i, c, .6, .08, .2) for i, c in enumerate((white, (.56, .55, .53, 1), (.34, .36, .39, 1)))]
    plant = material("plant", (.42, .43, .44, 1), .8, .12, .4); dark = material("dark", (.05, .055, .065, 1), .4); leafm = material("green", lin(0x4F6F33), .95, .5, .8)
    def mats(face): return [face, rng.choice(fr), plant, dark, leafm]
    towers = []
    for i in range(18):
        b, rd = tower(rng, i); towers.append(b.mesh("t%d" % i, mats(rng.choice(round_ if rd else glassy))))
    blocks = [flats(rng).mesh("f%d" % i, mats(solid[i % 4])) for i in range(14)] + [office(rng).mesh("o%d" % i, mats(band[i % 4])) for i in range(14)]
    cranes = [crane(rng).mesh("k%d" % i, [material("ky%d" % i, lin((0xE8A21C, 0xD8452E)[i]), .5), plant]) for i in range(2)]
    grid = math.radians(8)                                       # everything follows one street grid
    def put(me, x, y, rot, s=1.0, z=0.0):
        o = bpy.data.objects.new(me.name, me); o.location = (x, y, z); o.rotation_euler = (0, 0, rot); o.scale = (s, s, s); col.objects.link(o)
    def crowd(a):                                                # downtown up-range, a smaller cluster to the east
        d = lambda c, w: math.exp(-(math.remainder(a - c, 2 * math.pi) / w) ** 2)
        return d(math.radians(97), .7) + .75 * d(math.radians(-10), .45) + .6 * d(math.radians(215), .4)
    n = 0; P = 46.0; k = int(900 / P)
    for i in range(-k, k + 1):
        for j in range(-k, k + 1):
            gx, gy = i * P + (12 if i % 4 == 0 else 0), j * P + (12 if j % 4 == 0 else 0)
            x, y = gx * math.cos(grid) - gy * math.sin(grid), gx * math.sin(grid) + gy * math.cos(grid); r = math.hypot(x, y); a = math.atan2(y, x)
            if r < 150 or r > 900: continue
            c = crowd(a); near = max(0, min(1, (r - 175) / 90)); far = max(0, 1 - max(0, r - 520) / 380)
            q = rng.random(); rot = grid + rng.choice((0, math.pi / 2, math.pi, -math.pi / 2)); jx, jy = rng.uniform(-3, 3), rng.uniform(-3, 3)
            if q < .9 * c * near * (.35 + .65 * far):
                t = rng.choice(towers); s = rng.uniform(.7, 1.12) * (.72 + .34 * min(1, c)); top = max(v.co.z for v in t.vertices)
                put(t, x + jx, y + jy, rot, min(s, .5 * r / top))                  # stay inside the picture
            elif q < .9 * (.45 + .55 * far): put(rng.choice(blocks), x + jx, y + jy, rot, rng.uniform(.8, 1.08))
            else: continue
            n += 1
    for a, r, rot, i in ((66, 260, 2.4, 0), (72, 285, .5, 0), (128, 250, -.6, 1), (8, 270, 1.9, 1)):
        put(cranes[i], r * math.cos(math.radians(a)), r * math.sin(math.radians(a)), rot, .95)
    leaf = [material("leaf%d" % i, lin(c), .95, .5, 1.2) for i, c in enumerate((0x3E5F2B, 0x557A35, 0x6A8A3C))]
    def crown(seed):
        q = random.Random(seed); b = M(); b.lathe([(.25, -3), (.2, 3)], 0, 0, 0, 6)
        for _ in range(7):
            x, y, z, s = q.uniform(-1.9, 1.9), q.uniform(-1.9, 1.9), q.uniform(4, 7.6), q.uniform(1.3, 2.3); o = len(b.v)
            b.lathe([(s * math.sin(t) + .02, z - s * math.cos(t)) for t in np.linspace(0, math.pi, 8)], x, y, 0, 10); b.v[o:] = [(p[0] + q.uniform(-.2, .2), p[1] + q.uniform(-.2, .2), p[2] + q.uniform(-.2, .2)) for p in b.v[o:]]
        return b
    trees = [crown(i).mesh("tr%d" % i, [leaf[i % 3]], True) for i in range(6)]
    for i in range(2600):                                        # park belt round the range, then street trees
        a = rng.uniform(0, 6.283); r = rng.uniform(135, 175) if i < 520 else rng.uniform(175, 800); put(rng.choice(trees), r * math.cos(a), r * math.sin(a), rng.uniform(0, 6), rng.uniform(.7, 1.35), -.3)
    S.ground(col, "ground", list(np.linspace(90, 940, 20)), 240, lambda r, a: -.3, material("street", (.30, .30, .30, 1), .9, .2, .05))
    S.ground(col, "hills", list(np.linspace(940, 2300, 50)), 900, lambda r, a: -2 + max(0, min(1, (r - 960) / 700)) ** 1.3 * (150 + 75 * noise1(a * 2, 4)) + 9 * noise1(a * 9 + r * .012, 3) * min(1, (r - 940) / 300), material("grass", lin(L["hill"]), 1, .5, .02))
    S.ranges(col, L); S.sun_and_sky(sc, L)
    nt = sc.world.node_tree; bg = nt.nodes["Background"]; t = nt.nodes.new("ShaderNodeTexEnvironment"); t.image = bpy.data.images.load(os.path.join(ROOT, "assets/sky/sky_range.jpg"))
    mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, -math.pi / 2); tc = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(tc.outputs["Generated"], mp.inputs["Vector"]); nt.links.new(mp.outputs[0], t.inputs["Vector"]); nt.links.new(t.outputs[0], bg.inputs[0])
    print("buildings", n, "objects", len(col.objects))
    return sc
