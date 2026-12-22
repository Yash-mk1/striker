"""Turns the sculpt from tiger_sculpt.c into a light game mesh plus bronze textures.
  gcc -O3 -march=native -ffast-math -fopenmp -o /tmp/tiger tools/props/tiger_sculpt.c -lm && /tmp/tiger /tmp/tiger 0.006
  python3 tools/props/tiger_make.py          # -> /tmp/tiger.bin and assets/props/tiger_*.jpg/png (pip: bpy scikit-image numpy pillow)
  godot --headless -s tools/props/tiger_build.gd -- /tmp/tiger.bin
"""
import math, os, subprocess
import bpy
import numpy as np
from PIL import Image
from skimage import measure

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "props"); SCALE, TRIS, SIZE = 1.25, 15000, 1024

f = open("/tmp/tiger.grid", "rb"); g = np.fromfile(f, "i4", 3); lo = np.fromfile(f, "f4", 3); s = np.fromfile(f, "f4", 1)[0]
V, F, N, _ = measure.marching_cubes(np.fromfile(f, "f4").reshape(g), 0.0); V = (V * s + lo).astype("f4"); N = -N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
if np.mean((N * (V - V.mean(0))).sum(1)) < 0: N = -N
with open("/tmp/tiger.pts", "wb") as o: o.write(np.int32(len(V)).tobytes()); o.write(np.hstack([V, N]).astype("f4").tobytes())
subprocess.check_call(["/tmp/tiger", "/tmp/tiger", "points"]); stripe, ao, wear = np.fromfile("/tmp/tiger.col", "f4").reshape(-1, 3).T


def noise(p, seed):                                              # smooth value noise
    i = np.floor(p).astype(np.int64); t = p - i; t = t * t * (3 - 2 * t); r = 0
    for c in range(8):
        k = np.array([c & 1, c >> 1 & 1, c >> 2]); h = np.sin(((i + k) * (127.1, 311.7, 74.7)).sum(1) + seed) * 43758.5453
        r = r + (h - np.floor(h)) * np.prod(np.where(k, t, 1 - t), 1)
    return r


# Bronze: dark in the creases, rubbed bright on the high spots, green where rain sits and runs.
n1, n2 = noise(V * 5, 1), noise(V * (26, 7, 26), 2); step = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1)
bronze = np.array([.27, .135, .055]); bright = np.array([.74, .42, .155]); dark = np.array([.055, .035, .028]); green = np.array([.17, .40, .33])
hi = step(.35, .8, ao) * step(-.1, .35, wear + .25 * (n2 - .5)) * (.45 + .55 * n1)
col = bronze + (bright - bronze) * hi[:, None]; col = col + (dark - col) * (stripe * .88)[:, None]
pat = np.clip(step(.62, .28, ao) * .75 + step(.55, .8, n2) * step(.45, .7, n1) * .55 * step(-.2, .5, N[:, 1] + .4), 0, 1) * step(.05, .3, n1) * .7
col = col + (green - col) * pat[:, None]; col *= (.55 + .45 * ao)[:, None]
rough = .30 + .22 * stripe + .32 * pat + .12 * (n2 - .5) - .08 * hi; metal = .92 - .75 * pat - .25 * stripe

bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
def obj(name, v, fc):
    me = bpy.data.meshes.new(name); me.vertices.add(len(v)); me.vertices.foreach_set("co", np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1).astype("f4").ravel()); me.loops.add(len(fc) * 3); me.loops.foreach_set("vertex_index", fc.astype("i4").ravel())
    me.polygons.add(len(fc)); me.polygons.foreach_set("loop_start", np.arange(len(fc), dtype="i4") * 3); me.polygons.foreach_set("use_smooth", np.ones(len(fc), bool)); me.update(calc_edges=True)
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); return o
a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
if np.mean((np.cross(b - a, c - a) * N[F[:, 0]]).sum(1)) < 0: F = F[:, ::-1]
high = obj("high", V, F)
for name, arr in (("col", col), ("orm", np.stack([ao, rough, metal], 1))):
    at = high.data.color_attributes.new(name, "FLOAT_COLOR", "POINT"); at.data.foreach_set("color", np.hstack([np.clip(arr, 0, 1), np.ones((len(V), 1))]).astype("f4").ravel())
low = obj("low", V, F); bpy.context.view_layer.objects.active = low; low.select_set(True)
m = low.modifiers.new("d", "DECIMATE"); m.ratio = TRIS / len(F); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.004); bpy.ops.object.mode_set(mode="OBJECT")
img = bpy.data.images.new("b", SIZE, SIZE, float_buffer=True); lm = bpy.data.materials.new("low"); lm.use_nodes = True; t = lm.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img; lm.node_tree.nodes.active = t; low.data.materials.append(lm)
hm = bpy.data.materials.new("high"); hm.use_nodes = True; nt = hm.node_tree; at = nt.nodes.new("ShaderNodeVertexColor"); em = nt.nodes.new("ShaderNodeEmission"); nt.links.new(at.outputs[0], em.inputs[0]); nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs[0]); high.data.materials.append(hm)
high.select_set(True); r = sc.render; r.engine = "CYCLES"; sc.cycles.samples = 4; r.bake.use_selected_to_active = True; r.bake.cage_extrusion = .02; r.bake.max_ray_distance = .05; r.bake.margin = 12
def bake(kind):
    bpy.ops.object.bake(type=kind); p = np.empty(SIZE * SIZE * 4, "f4"); img.pixels.foreach_get(p); return p.reshape(SIZE, SIZE, 4)[::-1, :, :3].copy()
img.colorspace_settings.name = "Non-Color"
at.layer_name = "col"; C = bake("EMIT"); at.layer_name = "orm"; O = bake("EMIT"); NM = bake("NORMAL")
sv = lambda x: Image.fromarray(np.clip(x * 255 + .5, 0, 255).astype(np.uint8))
sv(np.clip(C, 0, 1) ** (1 / 2.2)).save(os.path.join(OUT, "tiger_diff.jpg"), quality=92); sv(O).save(os.path.join(OUT, "tiger_orm.jpg"), quality=92); sv(NM).save(os.path.join(OUT, "tiger_nor.png"))

me = low.data; me.calc_loop_triangles(); L = len(me.loops); co = np.empty(len(me.vertices) * 3, "f4"); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
vi = np.empty(L, "i4"); me.loops.foreach_get("vertex_index", vi); uv = np.empty(L * 2, "f4"); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2); no = np.empty(L * 3, "f4"); me.corner_normals.foreach_get("vector", no); no = no.reshape(-1, 3)
tr = np.empty(len(me.loop_triangles) * 3, "i4"); me.loop_triangles.foreach_get("loops", tr)
rec = np.hstack([co[vi], no, uv]).astype("f4"); _, first, inv = np.unique(np.round(rec, 5), axis=0, return_index=True, return_inverse=True); rec = rec[first]; tr = inv.ravel()[tr].reshape(-1, 3)
P = np.stack([rec[:, 0], rec[:, 2], -rec[:, 1]], 1) * SCALE; Q = np.stack([rec[:, 3], rec[:, 5], -rec[:, 4]], 1); T = np.stack([rec[:, 6], 1 - rec[:, 7]], 1)
with open("/tmp/tiger.bin", "wb") as o:
    o.write(np.array([len(P), len(tr)], "i4").tobytes())
    for x in (P, Q, T): o.write(x.astype("f4").tobytes())
    o.write(tr.astype("i4").tobytes())
print("vertices", len(P), "triangles", len(tr))
