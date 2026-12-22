"""Models one sight per gun and takes the old solid optic off the gun models, so you can really look through them.
  python3 tools/props/make_sights.py            (pip: bpy numpy pillow shapely)
Writes models/weapons/sight_<id>.glb (origin = the point you aim through, base at -h) and trims gun_<id>.glb.
Where each one sits is "optic" in data/weapons.json. One small palette texture colours them all: one draw call each.
"""
import json, math, os, struct, sys
import bpy, bmesh
import numpy as np
from PIL import Image
from shapely.geometry import LineString, Polygon

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); W = os.path.join(ROOT, "models/weapons")
# name: colour, roughness, metal, glow
PAL = dict(black=((26, 27, 30), .42, .6, 0), grey=((62, 65, 40), .5, .5, 0), steel=((150, 154, 162), .3, .9, 0), matte=((9, 9, 11), .95, 0, 0), white=((245, 245, 240), .6, 0, .55),
           green=((60, 255, 130), .5, 0, 1), red=((255, 46, 36), .5, 0, 1), brass=((214, 160, 40), .3, .9, .12), orange=((255, 120, 26), .5, 0, .9), cyan=((60, 215, 255), .5, 0, .9), crimson=((255, 40, 92), .5, 0, .9), sand=((128, 112, 88), .6, .2, 0))
CELLS = list(PAL)


def shape(kind, *a):
    if kind == "circle": return Polygon([(a[0] * math.cos(t), a[0] * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 65)[:-1]])
    if kind == "rect": w, h, r = a; return Polygon([(-w / 2 + r, -h / 2 + r), (w / 2 - r, -h / 2 + r), (w / 2 - r, h / 2 - r), (-w / 2 + r, h / 2 - r)]).buffer(r, 12)
    pts, r = a; return Polygon(pts).buffer(-r).buffer(r, 12)


def loop(s, n=32, grow=0.0):
    s = s.buffer(grow, 12) if grow else s; out = []
    for t in np.linspace(0, 2 * math.pi, n, endpoint=False) + .0003:
        x = LineString([(0, 0), (math.cos(t), math.sin(t))]).intersection(s.exterior); p = x if x.geom_type == "Point" else list(x.geoms)[-1]; out.append((p.x, p.y))
    return out


class Sight:
    def __init__(s, name): bpy.ops.wm.read_factory_settings(use_empty=True); s.name = name; s.objs = []

    def put(s, bm, cell, bevel):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); me = bpy.data.meshes.new("m"); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("p", me); bpy.context.scene.collection.objects.link(o)
        if bevel: m = o.modifiers.new("b", "BEVEL"); m.width = bevel; m.segments = 1; m.limit_method = "ANGLE"; m.angle_limit = math.radians(38); m.harden_normals = False
        o["cell"] = CELLS.index(cell); s.objs.append(o); return o

    def ring(s, outer, inner, z0, z1, cell="black", bevel=.0007, back=1.0, y=0.0, x=0.0):
        """Tube with any outline along the barrel (z0 front .. z1 rear); back scales the rear end."""
        bm = bmesh.new(); L = []
        for pts, sc, z in ((outer, 1, z0), (outer, back, z1), (inner, back, z1), (inner, 1, z0)): L.append([bm.verts.new((px * sc + x, -z, py * sc + y)) for px, py in pts])
        n = len(outer)
        for k in range(4):
            a, b = L[k], L[(k + 1) % 4]
            for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        return s.put(bm, cell, bevel)

    def solid(s, pts, z0, z1, cell="black", bevel=.0007, top=1.0):
        """Outline (x, y) pushed along z."""
        bm = bmesh.new(); a = [bm.verts.new((x, -z0, y)) for x, y in pts]; b = [bm.verts.new((x * top, -z1, y)) for x, y in pts]; bm.faces.new(a); bm.faces.new(b)
        for i in range(len(pts)): bm.faces.new((a[i], a[(i + 1) % len(pts)], b[(i + 1) % len(pts)], b[i]))
        return s.put(bm, cell, bevel)

    def box(s, x0, x1, y0, y1, z0, z1, cell="black", bevel=.0007): return s.solid([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, cell, bevel)

    def side(s, pts, x0, x1, cell="black", bevel=.0007):
        """Outline (z, y) pushed along x."""
        bm = bmesh.new(); a = [bm.verts.new((x0, -z, y)) for z, y in pts]; b = [bm.verts.new((x1, -z, y)) for z, y in pts]; bm.faces.new(a); bm.faces.new(b)
        for i in range(len(pts)): bm.faces.new((a[i], a[(i + 1) % len(pts)], b[(i + 1) % len(pts)], b[i]))
        return s.put(bm, cell, bevel)

    def knob(s, p, r, h, axis="x", cell="grey", n=12):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r * .94, depth=h)
        from mathutils import Matrix
        if axis == "x": bm.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
        if axis == "z": bm.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
        bm.transform(Matrix.Translation((p[0], -p[2], p[1]))); return s.put(bm, cell, .0005)

    def bead(s, p, r, cell):
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=r); 
        from mathutils import Matrix
        bm.transform(Matrix.Translation((p[0], -p[2], p[1]))); return s.put(bm, cell, 0)

    def rail(s, h, w=.024, z0=-.028, z1=.028):
        """Clamp on the gun's rail."""
        s.solid([(-w / 2, -h), (w / 2, -h), (w / 2 + .002, -h + .004), (w / 2 - .002, -h + .009), (-w / 2 + .002, -h + .009), (-w / 2 - .002, -h + .004)], z0, z1, "black")
        s.knob((w / 2 + .003, -h + .0045, 0), .0038, .005, "x", "steel", 6)

    def save(s):
        for o in s.objs:
            bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
            for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
            uv = o.data.uv_layers.new(name="UVMap"); u = (o["cell"] + .5) / len(CELLS)
            for l in uv.data: l.uv = (u, .5)
        bpy.ops.object.select_all(action="SELECT"); bpy.context.view_layer.objects.active = s.objs[0]; bpy.ops.object.join(); o = bpy.context.object; o.name = "Sight_" + s.name; bpy.ops.object.shade_auto_smooth(angle=math.radians(40))
        for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        m = bpy.data.materials.new("sight"); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes["Principled BSDF"]; tx = {}
        for k in ("col", "orm", "glow"):
            im = bpy.data.images.load("/tmp/sight_%s.png" % k); im.name = "sight_" + k; im.colorspace_settings.name = "Non-Color" if k == "orm" else "sRGB"; t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; t.interpolation = "Closest"; tx[k] = t
        L = nt.links.new; L(tx["col"].outputs[0], bs.inputs["Base Color"]); sp = nt.nodes.new("ShaderNodeSeparateColor"); L(tx["orm"].outputs[0], sp.inputs[0]); L(sp.outputs[1], bs.inputs["Roughness"]); L(sp.outputs[2], bs.inputs["Metallic"]); L(tx["glow"].outputs[0], bs.inputs["Emission Color"]); bs.inputs["Emission Strength"].default_value = 1
        o.data.materials.clear(); o.data.materials.append(m); bpy.ops.export_scene.gltf(filepath=os.path.join(W, "sight_%s.glb" % s.name), export_image_format="AUTO", export_yup=True); print("sight", s.name, len(o.data.loop_triangles) or len(o.data.polygons), "faces")


def palette():
    c = 16
    for k, f in (("col", lambda p: p[0]), ("orm", lambda p: (255, int(p[1] * 255), int(p[2] * 255))), ("glow", lambda p: tuple(int(v * p[3]) for v in p[0]))):
        im = Image.new("RGB", (c * len(CELLS), c))
        for i, n in enumerate(CELLS): im.paste(f(PAL[n]), (i * c, 0, i * c + c, c))
        im.save("/tmp/sight_%s.png" % k)


# ---------------------------------------------------------------- one per gun; H = height of the aim line over the rail
H = dict(post=.016, night=.018, buckhorn=.015, micro=.034, delta=.034, holo=.034, prism=.036, visor=.034, breach=.036, flak=.046, hex=.036)


def post():      # Sidekick: square notch and post, three white dots
    s = Sight("post"); h = H["post"]
    for x in (-1, 1): s.box(*sorted((x * .0052, x * .0165)), -h, .0006, -.004, .004, "black", .0008); s.bead((x * .0104, -.0052, .0042), .0021, "white")
    s.box(-.0165, .0165, -h, -.0095, -.005, .005, "black", .0008); s.side([(-.137, -h), (-.121, -h), (-.124, .0004), (-.131, .0004)], -.0026, .0026, "black", .0004); s.bead((0, -.0030, -.1235), .0019, "white"); s.save()


def night():     # Hush: round peep with two tritium lamps, thin blade with a third
    s = Sight("night"); h = H["night"]; s.ring(loop(shape("circle", .0145)), loop(shape("circle", .0108)), -.0035, .0035, "black", .0009); s.solid([(-.0135, -h), (.0135, -h), (.0095, -.0095), (-.0095, -.0095)], -.0045, .0045)
    for x in (-1, 1): s.bead((x * .0126, 0, .0036), .0016, "green")
    s.side([(-.200, -h), (-.176, -h), (-.183, .0006), (-.188, .0006)], -.0017, .0017, "black", .0003); s.bead((0, -.0024, -.1825), .0017, "green"); s.save()


def buckhorn():  # Hammer: curled horns, brass bead on a tall blade
    s = Sight("buckhorn"); h = H["buckhorn"]
    for x in (-1, 1): s.solid([(x * a, b) for a, b in ((.0035, -h), (.016, -h), (.0195, -.006), (.0195, .004), (.0160, .0098), (.0105, .0108), (.0135, .0070), (.0142, .0010), (.0115, -.0045), (.0060, -.0072), (.0035, -.0076))], -.0028, .0028, "steel", .0008)
    s.box(-.0040, .0040, -h, -.0076, -.0028, .0028, "steel"); s.side([(-.258, -h), (-.232, -h), (-.240, -.0016), (-.246, -.0016)], -.0013, .0013, "steel", .0003); s.bead((0, 0, -.2425), .0027, "brass"); s.save()


def micro():     # Wasp: small round red-dot
    s = Sight("micro"); h = H["micro"]; s.rail(h, z0=-.018, z1=.018); s.ring(loop(shape("circle", .0192)), loop(shape("circle", .0162)), -.021, .021, "black", .001); s.ring(loop(shape("circle", .0206)), loop(shape("circle", .0168)), -.0225, -.0175, "grey"); s.ring(loop(shape("circle", .0204)), loop(shape("circle", .0166)), .0175, .0225, "grey")
    s.solid([(-.010, -h + .008), (.010, -h + .008), (.013, -.013), (-.013, -.013)], -.016, .016); s.knob((0, .0205, 0), .0065, .006, "y"); s.knob((.0225, 0, 0), .0075, .008); s.knob((.0268, 0, 0), .0055, .002, "x", "red"); s.save()


def delta():     # Hornet: open three-sided window, orange edge light
    s = Sight("delta"); h = H["delta"]; s.rail(h, z0=-.024, z1=.024); T = [(-.031, -.0175), (.031, -.0175), (.0085, .0245), (-.0085, .0245)]; a, b = shape("poly", T, .006), shape("poly", T, .006).buffer(-.0036)
    s.ring(loop(a), loop(b), -.011, .008, "black", .0009); s.ring(loop(b, grow=.0004), loop(b, grow=-.0006), .0082, .0092, "orange", 0); s.solid([(-.013, -h + .008), (.013, -h + .008), (.022, -.0165), (-.022, -.0165)], -.022, .020)
    for x in (-1, 1): s.side([(-.004, -.017), (.022, -.017), (.004, .002)], *sorted((x * .0225, x * .0255)), "grey")
    s.box(-.006, .006, -.0205, -.0165, .012, .021, "grey"); s.save()


def holo():      # Kestrel: hooded holographic box
    s = Sight("holo"); h = H["holo"]; s.rail(h, .028, -.034, .034); a, b = shape("rect", .062, .046, .007), shape("rect", .0525, .0365, .004)
    s.ring(loop(a), loop(b), -.020, .010, "black", .0012); s.box(-.027, .027, -h + .008, -.0195, -.034, .034, "black", .002); s.box(-.024, .024, -.0235, -.0185, .012, .032, "grey", .001)
    for x in (-1, 1): s.side([(-.030, -.021), (.024, -.021), (.012, .004), (.006, .019), (-.016, .019), (-.022, .010)], *sorted((x * .0305, x * .0335)), "grey", .0008)
    for i in range(3): s.box(-.015 + i * .011, -.007 + i * .011, -.0195, -.0175, .0335, .0355, ("red", "steel", "steel")[i], .0004)
    s.knob((.0355, -.012, -.018), .0055, .005); s.save()


def prism():     # Raptor: short fixed-power scope with a fibre strip on top
    s = Sight("prism"); h = H["prism"]; s.rail(h, .026, -.036, .030); c = lambda r: loop(shape("circle", r))
    s.ring(c(.0265), c(.0225), -.064, -.030, "black", .0012); s.ring(c(.0275), c(.0228), -.066, -.060, "grey"); s.ring(c(.0250), c(.0215), -.032, .030, "black", .0012); s.ring(c(.0280), c(.0222), .026, .042, "black", .0016)
    for i in range(8): s.box(-.0008 + .0285 * math.cos(i * .785) - .0010, .0008 + .0285 * math.cos(i * .785) + .0010, .0285 * math.sin(i * .785) - .0018, .0285 * math.sin(i * .785) + .0018, .029, .039, "black", .0003)
    s.solid([(-.012, -h + .008), (.012, -h + .008), (.016, -.018), (-.016, -.018)], -.034, .026); s.box(-.0052, .0052, .0225, .0285, -.050, .022, "black"); s.box(-.0022, .0022, .0280, .0296, -.046, .018, "red", .0006); s.knob((.027, 0, -.006), .0085, .010); s.knob((-.0265, 0, -.006), .0065, .006); s.save()


def visor():     # Falcon: wide battle display with cyan light bars
    s = Sight("visor"); h = H["visor"]; s.rail(h, .030, -.036, .036); P = [(-.046, -.0205), (.046, -.0205), (.052, -.006), (.044, .0225), (-.044, .0225), (-.052, -.006)]; a, b = shape("poly", P, .004), shape("poly", P, .004).buffer(-.0042)
    s.ring(loop(a, 40), loop(b, 40), -.026, .008, "black", .001); s.solid([(-.018, -h + .007), (.018, -h + .007), (.034, -.0190), (-.034, -.0190)], -.034, .030, "black", .001)
    for x in (-1, 1): s.side([(-.018, -.010), (.0095, -.010), (.0095, .012), (-.010, .012)], *sorted((x * .0495, x * .0530)), "grey"); s.box(*sorted((x * .0438, x * .0452)), -.008, .010, .0082, .0092, "cyan", 0)
    s.box(-.020, .020, .0222, .0262, -.022, .002, "grey"); s.box(-.012, .012, -.0215, -.0178, .010, .026, "grey"); s.save()


def breach():    # Boar: big ghost ring between two ears, broad post
    s = Sight("breach"); h = H["breach"]; s.rail(h, .026, -.020, .020); c = lambda r: loop(shape("circle", r)); s.ring(c(.0262), c(.0218), -.005, .005, "black", .0014)
    s.solid([(-.015, -h + .007), (.015, -h + .007), (.011, -.022), (-.011, -.022)], -.012, .012)
    for x in (-1, 1): s.solid([(x * p, q) for p, q in ((.014, -.030), (.030, -.024), (.036, .006), (.032, .018), (.0295, .017), (.0315, .004), (.026, -.018), (.015, -.024))], -.007, .007, "sand", .001)
    s.side([(-.330, -.036), (-.296, -.036), (-.306, -.0012), (-.316, -.0012)], -.0036, .0036, "black", .0006); s.box(-.0036, .0036, -.0100, -.0014, -.3058, -.3040, "orange", .0004); s.save()


def flak():      # Rhino: anti-aircraft spider sight
    s = Sight("flak"); h = H["flak"]; s.rail(h, .034, -.026, .026); c = lambda r: loop(shape("circle", r)); s.ring(c(.0385), c(.0355), -.003, .003, "black", .0009); s.ring(c(.0190), c(.0176), -.0015, .0015, "steel", .0003)
    for i in range(8):
        t = i * math.pi / 4 + math.pi / 8; d = np.array([math.cos(t), math.sin(t)]); n = np.array([-d[1], d[0]]) * .0006; r0, r1 = d * .0185, d * .0362; s.solid([tuple(r0 + n), tuple(r1 + n * 1.6), tuple(r1 - n * 1.6), tuple(r0 - n)], -.0010, .0010, "steel", 0)
    s.solid([(-.016, -h + .008), (.016, -h + .008), (.010, -.036), (-.010, -.036)], -.008, .008)
    for x in (-1, 1): s.side([(-.018, -h + .006), (.020, -h + .006), (.006, -.012), (-.004, -.012)], *sorted((x * .0395, x * .0420)), "grey"); s.box(*sorted((x * .012, x * .0418)), -h + .003, -h + .009, -.018, .020, "black")
    s.save()


def hexa():      # Leech: six-sided glass in a crimson-lit shell
    s = Sight("hex"); h = H["hex"]; s.rail(h, .026, -.024, .024); P = [(.034, 0), (.0185, .0245), (-.0185, .0245), (-.034, 0), (-.0185, -.0245), (.0185, -.0245)]; a, b = shape("poly", P, .002), shape("poly", P, .002).buffer(-.0048)
    s.ring(loop(a, 40), loop(b, 40), -.030, .012, "black", .0011, .94); s.ring([(x * .94, y * .94) for x, y in loop(b, 40, .0003)], [(x * .94, y * .94) for x, y in loop(b, 40, -.0009)], .0122, .0134, "crimson", 0)
    s.solid([(-.012, -h + .008), (.012, -h + .008), (.016, -.0225), (-.016, -.0225)], -.026, .020)
    for x in (-1, 1): s.side([(-.026, -.006), (.004, -.010), (.010, 0), (.004, .010), (-.026, .006)], *sorted((x * .0325, x * .0362)), "grey")
    s.save()


# ---------------------------------------------------------------- taking the old optic off
CUT = {   # gun: (keep below y, only between z0 and z1), and where the new sight goes: (sight, rail y, z)
    "sidekick": ((.0705, -.045, .010), ("post", .0695, -.006)), "hush": ((.1535, -.05, .02), ("night", .1520, .006)), "hammer": (None, ("buckhorn", .1130, -.095)),
    "wasp": ((.1235, -.02, .045), ("micro", .1225, .010)), "hornet": ((.1705, -.115, -.030), ("delta", .1690, -.072)), "kestrel": ((.1085, -.20, .04), ("holo", .0960, -.075)),
    "raptor": ((.0935, -.32, .03), ("prism", .0920, -.110)), "falcon": ((.1625, -.25, -.075), ("visor", .1610, -.150)), "boar": ((.1465, -.02, .085), ("breach", .1440, .030)),
    "rhino": ((.2085, -.20, .015), ("flak", .2060, -.095)), "leech": (None, ("hex", .1750, -.120)),
}


def trim(gun, y, z0, z1):
    """Drops the triangles of the old optic by rewriting the index lists; everything else in the file stays."""
    src = os.path.join(os.environ.get("GUN_SRC", "/tmp/gun_src"), "gun_%s.glb" % gun); b = bytearray(open(src, "rb").read()); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); base = 28 + n; gone = kept = 0
    def mat(node):
        if "matrix" in node: return np.array(node["matrix"], float).reshape(4, 4).T
        M = np.eye(4); q = node.get("rotation", [0, 0, 0, 1]); x, yy, z, w = q
        R = np.array([[1 - 2 * (yy * yy + z * z), 2 * (x * yy - z * w), 2 * (x * z + yy * w)], [2 * (x * yy + z * w), 1 - 2 * (x * x + z * z), 2 * (yy * z - x * w)], [2 * (x * z - yy * w), 2 * (yy * z + x * w), 1 - 2 * (x * x + yy * yy)]]); M[:3, :3] = R * np.array(node.get("scale", [1, 1, 1])); M[:3, 3] = node.get("translation", [0, 0, 0]); return M
    T = {5120: "i1", 5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
    def view(i, c):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; o = base + v.get("byteOffset", 0) + a.get("byteOffset", 0); d = np.dtype(T[a["componentType"]]); st = v.get("byteStride", d.itemsize * c)
        return a, o, d, np.ndarray((a["count"], c), d, bytes(b[o:o + st * (a["count"] - 1) + d.itemsize * c]), 0, (st, d.itemsize)).copy()
    def walk(i, P):
        nonlocal gone, kept
        nd = j["nodes"][i]; M = P @ mat(nd)
        if "mesh" in nd:
            for p in j["meshes"][nd["mesh"]]["primitives"]:
                pos = view(p["attributes"]["POSITION"], 3)[3].astype(float) @ M[:3, :3].T + M[:3, 3]; a, o, d, ix = view(p["indices"], 1); t = ix.reshape(-1, 3); c = pos[t]
                bad = (c[..., 1].max(1) > y) & (c[..., 1].min(1) > y - .010) & (c[..., 2].mean(1) > z0) & (c[..., 2].mean(1) < z1); keep = t[~bad].astype(d).tobytes(); b[o:o + len(keep)] = keep; a["count"] = int((~bad).sum() * 3); a.pop("min", None); a.pop("max", None); gone += int(bad.sum()); kept += int((~bad).sum())
        for k in nd.get("children", []): walk(k, M)
    for r in j["scenes"][j.get("scene", 0)]["nodes"]: walk(r, np.eye(4))
    js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4); rest = bytes(b[20 + n:]); out = b"glTF" + struct.pack("<II", 2, 20 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest
    open(os.path.join(W, "gun_%s.glb" % gun), "wb").write(out); print("trimmed", gun, "-%d triangles, %d left" % (gone, kept))


if __name__ == "__main__":
    palette()
    for f in (post, night, buckhorn, micro, delta, holo, prism, visor, breach, flak, hexa): f()
    d = json.load(open(os.path.join(ROOT, "data/weapons.json")))
    for g, (cut, (sid, y, z)) in CUT.items():
        if cut: trim(g, *cut)
        print('%s: "optic": {"model": "sight_%s", "pos": [0, %.4f, %.3f]}' % (g, sid, y + H[sid], z))
