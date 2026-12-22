"""Sculpts the combat knife, and paints the Innate Hunter rifle (its model came without textures).
  python3 tools/props/make_melee.py [knife] [innate_hunter]     (pip: bpy numpy scikit-image pillow)
Writes models/weapons/gun_<id>.glb with baked colour, roughness/metal, normal and (rifle) glow textures inside.
Run tools/art/make_grips.py afterwards: the hands are fitted to these shapes."""
import math, os, sys
import bpy
import numpy as np
from skimage import measure

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); OUT = os.path.join(ROOT, "models/weapons/gun_%s.glb")
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)


def poly(z, y, P):                                               # signed distance to a polygon
    P = np.asarray(P, float); d = np.full(z.shape, 1e9); s = np.ones(z.shape); n = len(P)
    for i in range(n):
        a, b = P[i], P[i - 1]; ez, ey = b - a; wz, wy = z - a[0], y - a[1]; t = np.clip((wz * ez + wy * ey) / (ez * ez + ey * ey), 0, 1)
        d = np.minimum(d, (wz - ez * t) ** 2 + (wy - ey * t) ** 2); c = np.stack([y >= a[1], y < b[1], ez * wy > ey * wz]); s = np.where(c.all(0) | (~c).all(0), -s, s)
    return s * np.sqrt(d)


def noise(p, seed=0):
    i = np.floor(p).astype(np.int64); t = p - i; t = t * t * (3 - 2 * t); r = 0
    for c in range(8):
        k = np.array([c & 1, c >> 1 & 1, c >> 2]); h = np.sin(((i + k) * (127.1, 311.7, 74.7)).sum(-1) + seed) * 43758.5453; r = r + (h - np.floor(h)) * np.prod(np.where(k, t, 1 - t), -1)
    return r


BLADE = [(-.045, -.0165), (-.150, -.0170), (-.185, -.0145), (-.212, -.0070), (-.236, .0075), (-.215, .0095), (-.190, .0150), (-.168, .0165), (-.045, .0165)]
EDGE = [(-.062, -.0165), (-.150, -.0170), (-.185, -.0145), (-.212, -.0070), (-.236, .0075)]


def edge_dist(z, y):
    d = np.full(z.shape, 1e9)
    for (z0, y0), (z1, y1) in zip(EDGE, EDGE[1:]):
        t = np.clip(((z - z0) * (z1 - z0) + (y - y0) * (y1 - y0)) / ((z1 - z0) ** 2 + (y1 - y0) ** 2), 0, 1); d = np.minimum(d, np.hypot(z - z0 - t * (z1 - z0), y - y0 - t * (y1 - y0)))
    return d


def knife(x, y, z):
    """-> distance, part (0 blade, 1 grip rubber, 2 steel fittings, 3 accent)"""
    ax = np.abs(x)
    e = edge_dist(z, y); prof = poly(z, y, BLADE)
    teeth = np.maximum(np.abs(((z + .0) / .0075) % 1 - .5) * .0075 - .0021, np.maximum(.0135 - y, np.maximum(z + .068, -.128 - z)))   # saw back
    prof = np.maximum(prof, -teeth)
    half = np.minimum(.0029, .00035 + e * .27); fuller = smooth(.0042, .0018, np.abs(y - .0055)) * smooth(-.176, -.166, z) * smooth(-.060, -.070, z) * .0013
    blade = np.maximum(prof, (ax - (half - fuller)) * .92)
    # grip: oval, palm swell, finger grooves underneath, ribs on the sides
    swell = .0022 * np.sin((z + .045) / .1 * np.pi * 1.0) + .0018 * np.cos((z + .002) / .0235 * 2 * np.pi) * smooth(.004, -.012, y)
    ry, rx = .0152 + swell, .0112 + .4 * swell; cy = -.0015 * np.cos((z - .005) / .055 * np.pi)
    q = np.sqrt((x / rx) ** 2 + ((y - cy) / ry) ** 2); grip = (q - 1) * rx * .8
    rib = (np.abs(((z + y * .55) / .0056) % 1 - .5) * 2); grip = grip + .0011 * smooth(.45, .75, rib) * smooth(.0085, .0065, np.abs(y - cy)) * smooth(-.040, -.034, z) * smooth(.044, .038, z)
    grip = np.maximum(grip, np.maximum(-.044 - z, z - .049))
    guard = np.maximum(poly(z, y, [(-.053, -.026), (-.0445, -.028), (-.0425, -.018), (-.0425, .017), (-.0445, .0235), (-.052, .0225), (-.0535, .0)]), ax - .0088)
    collar = np.maximum(np.sqrt((x / .0088) ** 2 + (y / .0135) ** 2) * .0088 - .0088, np.abs(z + .0555) - .0045)
    pommel = np.maximum(np.sqrt((x / .0125) ** 2 + ((y + .0005) / .0168) ** 2) * .0125 - .0125, np.abs(z - .0545) - .0062); hole = np.hypot(y + .001, z - .0555) - .0036; pommel = np.maximum(pommel, -hole)
    ring = np.maximum(np.abs(q - 1.03) * rx - .0013, np.abs(z - .0405) - .0018)
    screws = np.minimum(np.hypot(y - cy, z + .030), np.hypot(y - cy, z - .033)); screw = np.maximum(screws - .0032, ax - rx - .0006)
    D = np.stack([blade, grip, smin(guard, collar, .002), pommel, ring, screw]); part = np.array([0, 1, 2, 2, 3, 2])[D.argmin(0)]
    return D.min(0) - .0004, part


def attrs(o, col, orm):
    for n, a in (("col", col), ("orm", orm)):
        at = o.data.color_attributes.new(n, "FLOAT_COLOR", "POINT"); at.data.foreach_set("color", np.hstack([np.clip(a, 0, 1), np.ones((len(a), 1))]).astype("f4").ravel())


def make(name, V, F):
    me = bpy.data.meshes.new(name); me.vertices.add(len(V)); me.vertices.foreach_set("co", np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1).astype("f4").ravel()); me.loops.add(len(F) * 3); me.loops.foreach_set("vertex_index", F.astype("i4").ravel())
    me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(len(F), dtype="i4") * 3); me.polygons.foreach_set("use_smooth", np.ones(len(F), bool)); me.update(calc_edges=True); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o


def bake(low, high, size, name, glow=None):
    """high None: the low mesh's own procedural materials (dict slot -> (rgb, orm, glow) node trees) are baked."""
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; b = sc.render.bake; b.margin = 8; sc.cycles.samples = 8; imgs = {}
    lm = bpy.data.materials.new("final"); lm.use_nodes = True; nt = lm.node_tree
    def target(kind, srgb):
        im = bpy.data.images.new(name + "_" + kind, size, size); im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"; imgs[kind] = im
        for m in {s.material for s in low.material_slots}:
            t = m.node_tree.nodes.get("BAKE") or m.node_tree.nodes.new("ShaderNodeTexImage"); t.name = "BAKE"; t.image = im; m.node_tree.nodes.active = t
        return im
    return lm, imgs, target


def finish(low, lm, imgs, name, markers):
    nt = lm.node_tree; bs = nt.nodes["Principled BSDF"]; T = {}
    for k, im in imgs.items(): T[k] = nt.nodes.new("ShaderNodeTexImage"); T[k].image = im; im.pack()
    L = nt.links.new; L(T["col"].outputs[0], bs.inputs["Base Color"]); sp = nt.nodes.new("ShaderNodeSeparateColor"); L(T["orm"].outputs[0], sp.inputs[0]); L(sp.outputs[1], bs.inputs["Roughness"]); L(sp.outputs[2], bs.inputs["Metallic"])
    if "nor" in T: nm = nt.nodes.new("ShaderNodeNormalMap"); L(T["nor"].outputs[0], nm.inputs["Color"]); L(nm.outputs[0], bs.inputs["Normal"])
    if "glow" in T: L(T["glow"].outputs[0], bs.inputs["Emission Color"]); bs.inputs["Emission Strength"].default_value = 1.0
    low.data.materials.clear(); low.data.materials.append(lm)
    for p in low.data.polygons: p.material_index = 0
    for n in list(low.data.color_attributes): low.data.color_attributes.remove(n)
    for o in list(bpy.data.objects):
        if o is not low: bpy.data.objects.remove(o)
    for n, p in markers.items(): e = bpy.data.objects.new(n, None); e.location = (p[0], -p[2], p[1]); bpy.context.scene.collection.objects.link(e)
    bpy.ops.export_scene.gltf(filepath=OUT % name, export_image_format="JPEG", export_jpeg_quality=92, export_yup=True, export_tangents=False); print("wrote", OUT % name, len(low.data.polygons), "faces")


def do_knife():
    bpy.ops.wm.read_factory_settings(use_empty=True); s = .0007; lo, hi = np.array([-.0165, -.031, -.241]), np.array([.0165, .0265, .064]); n = ((hi - lo) / s).astype(int) + 1
    g = np.meshgrid(*[lo[i] + np.arange(n[i]) * s for i in range(3)], indexing="ij"); D = knife(*g)[0]; V, F, _, _ = measure.marching_cubes(D, 0.0, spacing=(s,) * 3); V = V + lo
    f = lambda p: knife(p[:, 0], p[:, 1], p[:, 2])[0]; N = np.stack([f(V + np.eye(3)[i] * .0004) - f(V - np.eye(3)[i] * .0004) for i in range(3)], 1); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    if np.mean((np.cross(b - a, c - a) * N[F[:, 0]]).sum(1)) < 0: F = F[:, ::-1]
    part = knife(V[:, 0], V[:, 1], V[:, 2])[1]; ao = np.ones(len(V))
    for h, w in ((.0012, .3), (.003, .35), (.007, .3)): ao -= w * np.clip(1 - f(V + N * h) / h, 0, 1)
    wear = np.clip(f(V - N * .0011) / .0011 + 1, 0, 1); n1, n2 = noise(V * 260, 1), noise(V * (900, 900, 90), 2); e = edge_dist(V[:, 2], V[:, 1])
    honed = smooth(.0095, .0085, e) * (part == 0); razor = smooth(.0016, .0008, e) * (part == 0)
    col = np.zeros((len(V), 3)); rough = np.zeros(len(V)); metal = np.zeros(len(V))
    steel = np.array([.10, .105, .115]) * (.8 + .4 * n1)[:, None] + (n2 > .72)[:, None] * .05
    col[:] = steel; rough[:] = .42 + .12 * n1; metal[:] = .85
    mix = lambda A, B, t: A + (B - A) * t[:, None]
    col = mix(col, np.array([.60, .62, .65]) * (.85 + .3 * n2)[:, None], honed); rough = np.where(honed > .5, .24 + .14 * n2, rough); col = mix(col, np.array([.9, .92, .95]), razor)
    r = part == 1; col[r] = (np.array([.040, .042, .046]) * (.8 + .5 * n1)[:, None])[r]; rough[r] = .78; metal[r] = 0
    r = part == 2; col[r] = (np.array([.16, .165, .175]) * (.8 + .4 * n1)[:, None])[r]; rough[r] = .36
    r = part == 3; col[r] = [.95, .32, .06]; rough[r] = .45; metal[r] = .2
    col = mix(col, np.array([.62, .63, .65]), np.clip((wear - .25) * 1.6, 0, 1) * np.isin(part, (0, 2)) * (n1 > .35) * .8); col *= (.5 + .5 * ao)[:, None]
    high = make("high", V, F); attrs(high, col, np.stack([ao, rough, metal], 1)); low = make("knife", V, F); vl = bpy.context.view_layer; vl.objects.active = low; low.select_set(True)
    m = low.modifiers.new("d", "DECIMATE"); m.ratio = 4200 / len(F); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.006); bpy.ops.object.mode_set(mode="OBJECT")
    tmp = bpy.data.materials.new("t"); tmp.use_nodes = True; low.data.materials.append(tmp); lm, imgs, target = bake(low, high, 1024, "knife")
    hm = bpy.data.materials.new("h"); hm.use_nodes = True; nt = hm.node_tree; at = nt.nodes.new("ShaderNodeVertexColor"); em = nt.nodes.new("ShaderNodeEmission"); nt.links.new(at.outputs[0], em.inputs[0]); nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs[0]); high.data.materials.append(hm)
    high.select_set(True); bk = bpy.context.scene.render.bake; bk.use_selected_to_active = True; bk.cage_extrusion = .003; bk.max_ray_distance = .008
    at.layer_name = "col"; target("col", True); bpy.ops.object.bake(type="EMIT"); at.layer_name = "orm"; target("orm", False); bpy.ops.object.bake(type="EMIT"); target("nor", False); bpy.ops.object.bake(type="NORMAL")
    finish(low, lm, imgs, "knife", {"GripR": (0, -.005, -.005), "Muzzle": (0, .0075, -.237)})


def outward(o):
    """Turns every loose part that is inside out (negative volume) the right way round."""
    import bmesh
    bm = bmesh.new(); bm.from_mesh(o.data); left = set(bm.faces); flips = 0
    while left:
        part, todo = [], [left.pop()]
        while todo:
            f = todo.pop(); part.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left: left.discard(g); todo.append(g)
        c = sum((v.co for f in part for v in f.verts), part[0].verts[0].co * 0) / sum(len(f.verts) for f in part)
        if sum((f.calc_center_median() - c).dot(f.normal) * f.calc_area() for f in part) < 0: bmesh.ops.reverse_faces(bm, faces=part); flips += 1
    bm.to_mesh(o.data); bm.free(); print("flipped", flips, "parts")


def do_innate():
    """Blackened steel, dark oiled wood, worn edges; green runes cut along the receiver, barrel and scope."""
    bpy.ops.wm.read_factory_settings(use_empty=True); src = os.path.join(os.environ.get("AGENT_SRC", "/tmp/agent_src"), "gun_innate_hunter.glb")
    bpy.ops.import_scene.gltf(filepath=src if os.path.exists(src) else OUT % "innate_hunter"); marks = {}
    for o in bpy.data.objects:
        if o.type == "EMPTY" and o.name in ("GripR", "GripL", "Mag", "Sight", "Muzzle"): t = o.matrix_world.translation; marks[o.name] = (t.x, t.z, -t.y)
    ms = [o for o in bpy.data.objects if o.type == "MESH"]; bpy.ops.object.select_all(action="DESELECT")
    for o in ms: o.select_set(True)
    low = ms[0]; bpy.context.view_layer.objects.active = low; bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.join(); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if low.data.has_custom_normals: bpy.ops.mesh.customdata_custom_splitnormals_clear()      # the file stores them inside out
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=.0002); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT"); outward(low); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    while len(low.data.uv_layers) > 1: low.data.uv_layers.remove(low.data.uv_layers[-1])
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=.004); bpy.ops.object.mode_set(mode="OBJECT"); bpy.ops.object.shade_auto_smooth(angle=math.radians(32))
    me = low.data; cen = np.empty(len(me.polygons) * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3); y, z = cen[:, 2], -cen[:, 1]
    wood = ((y < .056 + 0 * z) & (z > -.50) & ~((z > -.10) & (z < -.02) & (y < .0))) | ((z > .12) & (y < .07)); me.materials.clear()
    lm = None; setters = []
    for wd in (0, 1):
        m = bpy.data.materials.new("p%d" % wd); m.use_nodes = True; nt = m.node_tree; Nn, K = nt.nodes.new, nt.links.new; me.materials.append(m)
        tc = Nn("ShaderNodeTexCoord"); em = Nn("ShaderNodeEmission"); K(em.outputs[0], nt.nodes["Material Output"].inputs[0])
        ao = Nn("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = .03; ao.samples = 16
        bv = Nn("ShaderNodeBevel"); bv.inputs["Radius"].default_value = .0025; bv.samples = 8; ge = Nn("ShaderNodeNewGeometry"); dt = Nn("ShaderNodeVectorMath"); dt.operation = "DOT_PRODUCT"; K(bv.outputs[0], dt.inputs[0]); K(ge.outputs["Normal"], dt.inputs[1])
        def M(op, a, b=0.0, c=0.0):
            n = Nn("ShaderNodeMath"); n.operation = op
            for i, v in enumerate((a, b, c)):
                if hasattr(v, "links"): K(v, n.inputs[i])
                else: n.inputs[i].default_value = v
            return n.outputs[0]
        def mixc(f, a, b):
            n = Nn("ShaderNodeMix"); n.data_type = "RGBA"
            for i, v in ((0, f), (6, a), (7, b)):
                if hasattr(v, "links"): K(v, n.inputs[i])
                else: n.inputs[i].default_value = v
            return n.outputs[2]
        ns = Nn("ShaderNodeTexNoise"); ns.inputs["Scale"].default_value = 55; ns.inputs["Detail"].default_value = 8; K(tc.outputs["Object"], ns.inputs["Vector"])
        edge = M("MULTIPLY", M("SUBTRACT", 1.0, M("POWER", dt.outputs["Value"], 5.0)), M("GREATER_THAN", ns.outputs["Fac"], .42))
        if wd:
            mp = Nn("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (26, 2.6, 26); K(tc.outputs["Object"], mp.inputs["Vector"]); gr = Nn("ShaderNodeTexNoise"); gr.inputs["Scale"].default_value = 3.0; gr.inputs["Detail"].default_value = 9; gr.inputs["Distortion"].default_value = 1.2; K(mp.outputs[0], gr.inputs["Vector"])
            c = mixc(M("MULTIPLY_ADD", gr.outputs["Fac"], 2.2, -.6), (.045, .018, .010, 1), (.22, .092, .040, 1)); c = mixc(M("MULTIPLY", edge, .5), c, (.60, .34, .18, 1)); rough = M("MULTIPLY_ADD", gr.outputs["Fac"], .25, .32); metal = 0.0
        else: c = mixc(ns.outputs["Fac"], (.085, .095, .11, 1), (.20, .215, .235, 1)); c = mixc(M("MULTIPLY", edge, .9), c, (.52, .54, .55, 1)); rough = M("MULTIPLY_ADD", ns.outputs["Fac"], .3, .22); metal = .9
        # runes: strokes in 12 mm cells along the gun, only in two bands on the sides
        p = Nn("ShaderNodeSeparateXYZ"); K(tc.outputs["Object"], p.inputs[0]); u = M("DIVIDE", M("ADD", p.outputs[1], 2.0), .013); cell = M("FLOOR", u); fu = M("SUBTRACT", M("FRACT", u), .5)
        nx = Nn("ShaderNodeSeparateXYZ"); K(ge.outputs["Normal"], nx.inputs[0]); side = M("GREATER_THAN", M("ABSOLUTE", nx.outputs[0]), .75); g = None
        for bandy, h in ((.066, .0052),) if not wd else ((.020, .0065),):
            v = M("DIVIDE", M("SUBTRACT", p.outputs[2], bandy), h); wn = Nn("ShaderNodeTexWhiteNoise"); wn.noise_dimensions = "1D"; K(cell, wn.inputs["W"]); r = Nn("ShaderNodeSeparateColor"); K(wn.outputs["Color"], r.inputs[0]); inb = M("LESS_THAN", M("ABSOLUTE", v), 1.0)
            stem = M("LESS_THAN", M("ABSOLUTE", M("ADD", fu, .18)), .05); s1 = M("LESS_THAN", M("ABSOLUTE", M("SUBTRACT", M("SUBTRACT", v, M("MULTIPLY", fu, M("SUBTRACT", M("MULTIPLY", r.outputs[0], 4), 2))), M("SUBTRACT", r.outputs[1], .3))), .17); s2 = M("LESS_THAN", M("ABSOLUTE", M("ADD", M("ADD", v, M("MULTIPLY", fu, M("MULTIPLY", r.outputs[2], 3))), .45)), .15)
            on = M("MULTIPLY", M("MAXIMUM", stem, M("MULTIPLY", M("MAXIMUM", s1, s2), M("MULTIPLY", M("GREATER_THAN", fu, -.2), M("LESS_THAN", fu, .3)))), M("MULTIPLY", inb, side)); g = on if g is None else M("MAXIMUM", g, on)
        g = M("MULTIPLY", g, M("GREATER_THAN", M("FRACT", M("DIVIDE", cell, 9.0)), .3)); c = mixc(g, c, (.02, .05, .03, 1))
        aof = M("MULTIPLY_ADD", ao.outputs["AO"], .55, .45); dark = Nn("ShaderNodeVectorMath"); dark.operation = "SCALE"; K(c, dark.inputs[0]); K(aof, dark.inputs["Scale"]); orm = Nn("ShaderNodeCombineColor"); K(ao.outputs["AO"], orm.inputs[0]); K(rough, orm.inputs[1]); orm.inputs[2].default_value = metal
        gl = mixc(g, (0, 0, 0, 1), (.16, 1.0, .42, 1)); setters.append((nt, em, {"col": dark.outputs[0], "orm": orm.outputs[0], "glow": gl}))
    me.polygons.foreach_set("material_index", wood.astype("i4")); lm, imgs, target = bake(low, None, 1024, "innate_hunter"); low.select_set(True)
    for kind in ("col", "orm", "glow"):
        target(kind, kind != "orm")
        for nt, em, d in setters: nt.links.new(d[kind], em.inputs[0])
        bpy.ops.object.bake(type="EMIT")
    finish(low, lm, imgs, "innate_hunter", marks)


if __name__ == "__main__":
    want = sys.argv[1:] or ["knife", "innate_hunter"]
    if "knife" in want: do_knife()
    if "innate_hunter" in want: do_innate()
