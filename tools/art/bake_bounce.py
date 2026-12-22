#!/usr/bin/env python3
"""Baked light, step 2. In: /tmp/<map>_tris.bin(.json) from tools/art/export_map_tris.tscn and
/tmp/<map>_grid.json from tools/art/export_light_grid.gd.
Out: assets/textures/light/<map>_light.png, a 3D texture as horizontal slices (0..10 m, 0.25 x 0.5 x 0.25 m):
  RGB = sqrt(light / SCALE): coloured light thrown by sunlit walls, floors and lamps on everything near them
  A   = open sky seen from here, darkened in corners
shaders/map_surface.gdshaderinc reads it. Re-run both steps after changing a layout, wall colours or the sun.
Usage: python3 tools/art/bake_bounce.py foundry [monsoon ...]        (about 15 minutes a map on 2 cores)
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
VOX, VH, NY, SCALE = 0.25, 0.5, 20, 1.2
RAYS = int(os.environ.get("RAYS", 144))
SKY = {"foundry": (0.16, 0.21, 0.42), "monsoon": (0.17, 0.2, 0.32)}
exe = "/tmp/bake_bounce"
subprocess.check_call(["gcc", "-O3", "-march=native", "-ffast-math", "-fopenmp", "-o", exe, os.path.join(ROOT, "tools/art/bake_bounce.c"), "-lm"])


def spread(v, w, keep, axes=(0, 1, 2)):
    """Average with the 6 neighbours that are open; keep = weight of the voxel itself."""
    acc, cnt = v * w[..., None] * keep, w * keep
    for ax in axes:
        for sh in (-1, 1):
            rw = np.roll(w, sh, ax)
            if ax == 0:
                rw[0 if sh == 1 else -1] = 0                 # the top layer is not next to the floor
            acc += np.roll(v, sh, ax) * rw[..., None]
            cnt = cnt + rw
    ok = cnt > 0
    return np.where(ok[..., None], acc / np.maximum(cnt, 1e-6)[..., None], v), ok


for mid in sys.argv[1:] or ["foundry", "monsoon"]:
    j = json.load(open(f"/tmp/{mid}_tris.bin.json"))
    nx, nz = int(j["sx"] / VOX), int(j["sz"] / VOX)
    g = json.load(open(f"/tmp/{mid}_grid.json"))
    walk = np.array(g["walk"], np.uint8).reshape(g["nz"], g["nx"]).repeat(2, 0).repeat(2, 1)
    near = walk.copy()                                       # streets, plus 3 m round them above the wall tops
    for _ in range(12):
        near |= np.roll(near, 1, 0) | np.roll(near, -1, 0) | np.roll(near, 1, 1) | np.roll(near, -1, 1)
    mask = np.stack([walk if (y + 0.5) * VH < 5.0 else near for y in range(NY)])
    mask.tofile("/tmp/bake_mask.bin")
    sun = [c * j["sun_energy"] for c in j["sun"]]
    args = [f"/tmp/{mid}_tris.bin", f"/tmp/{mid}_vol.bin", nx, NY, nz, VOX, j["x0"], j["z0"], *j["to_sun"], *sun, *SKY[mid], RAYS, VH, "/tmp/bake_mask.bin"]
    if not os.environ.get("REUSE"):
        subprocess.check_call([exe] + [str(a) for a in args])
    d = np.fromfile(f"/tmp/{mid}_vol.bin", np.float32).reshape(NY, nz, nx, 6)
    w = d[..., 3].copy()
    contact = np.clip(1.0 - d[..., 5] * 1.15, 0.35, 1.0)
    v = np.concatenate([d[..., :3], (np.sqrt(d[..., 4]) * contact)[..., None]], -1)
    for _ in range(2):                                       # settle the ray noise inside open space
        v = np.where(w[..., None] > 0, spread(v, w, 2.0)[0], v)
    for _ in range(6):                                       # carry it into the walls, for clean filtering
        nv, ok = spread(v, w, 1.0, (1, 2))
        v = np.where(w[..., None] > 0, v, nv)
        w = np.maximum(w, ok.astype(np.float32))
    v[w == 0] = (0.02, 0.02, 0.02, 1.0)
    q = np.concatenate([np.sqrt(np.clip(v[..., :3] / SCALE, 0, 1)), np.clip(v[..., 3:], 0, 1)], -1) * 255
    q += np.random.default_rng(1).random(q.shape[:3])[..., None] - 0.5
    q = np.clip(np.rint(q), 0, 255).astype(np.uint8)
    img = np.concatenate(list(q), 1)
    out = os.path.join(ROOT, "assets", "textures", "light", f"{mid}_light.png")
    Image.fromarray(img, "RGBA").save(out)
    o = d[2][d[2][..., 3] > 0]
    print("wrote", out, img.shape, os.path.getsize(out) // 1024, "KB; mean light", o[:, :3].mean(0).round(3), "sky", o[:, 4].mean().round(2), "near", o[:, 5].mean().round(2))
    a = q[2, ..., 3]
    Image.fromarray(np.concatenate([q[2, ..., :3], np.stack([a] * 3, -1)], 1)).save(f"/tmp/{mid}_view.png")
