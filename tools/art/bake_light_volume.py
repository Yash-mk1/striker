#!/usr/bin/env python3
"""Light-volume bake, step 2 (graphics loop: baked lighting).
In:  /tmp/<map>_grid.json from tools/art/export_light_grid.gd
Out: assets/textures/light/<map>_light.png  -- a 3D texture as 14 horizontal slices (0..7 m, 0.5 m each),
     R = sky openness, G = near occlusion; the map shader (shaders/map_surface.gdshader) reads it.
Usage: python3 tools/art/bake_light_volume.py foundry [monsoon ...]
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
VOX = 0.5
NY = 24            # occupancy up to 12 m
OUT_NY = 14        # baked layers 0..7 m
UPPER = 7.5        # town blocks: solid up to here (walls 5 m + the storeys drawn above them)

src = os.path.join(ROOT, "tools", "art", "bake_light_volume.c")
exe = "/tmp/bake_light"
subprocess.check_call(["gcc", "-O3", "-march=native", "-o", exe, src, "-lm"])

for mid in sys.argv[1:] or ["foundry", "monsoon"]:
    d = json.load(open(f"/tmp/{mid}_grid.json"))
    nx, nz, step = d["nx"], d["nz"], d["step"]
    assert abs(step - VOX) < 1e-6
    walk = np.array(d["walk"], np.uint8).reshape(nz, nx)
    roof = np.array(d["roof"], np.uint8).reshape(nz, nx)
    occ = np.zeros((NY, nz, nx), np.uint8)
    ys = (np.arange(NY) + 0.5) * VOX
    for j, y in enumerate(ys):
        occ[j][walk == 0] = 1 if y < UPPER else 0
        if abs(y - (d["wall_h"] + 0.25)) < 0.26:
            occ[j][roof == 1] = 1
    xs = d["x0"] + (np.arange(nx) + 0.5) * VOX
    zs = d["z0"] + (np.arange(nz) + 0.5) * VOX
    for bx, bz, sx, sy, sz in d["boxes"]:
        mx = np.abs(xs - bx) <= sx * 0.5
        mz = np.abs(zs - bz) <= sz * 0.5
        foot = np.outer(mz, mx)
        for j, y in enumerate(ys):
            if y < sy:
                occ[j][foot] = 1
    occ.tofile("/tmp/occ.bin")
    subprocess.check_call([exe, "/tmp/occ.bin", str(nx), str(NY), str(nz), str(VOX), "/tmp/light.bin", str(OUT_NY)])
    lv = np.fromfile("/tmp/light.bin", np.uint8).reshape(OUT_NY, nz, nx, 2).astype(np.float32)
    solid = occ[:OUT_NY] == 1
    # Fill solid voxels with the mean of their open neighbours (several passes), so trilinear filtering at
    # a wall surface does not pull towards black.
    for _ in range(3):
        acc = np.zeros_like(lv)
        cnt = np.zeros(lv.shape[:3], np.float32)
        for ax in range(3):
            for sh in (-1, 1):
                rl = np.roll(lv, sh, axis=ax)
                rs = np.roll(~solid, sh, axis=ax)
                acc += rl * rs[..., None]
                cnt += rs
        fill = acc / np.maximum(cnt, 1)[..., None]
        newly = solid & (cnt > 0)
        lv[newly] = fill[newly]
        solid = solid & ~newly
    img = np.zeros((nz, nx * OUT_NY, 4), np.uint8)
    for j in range(OUT_NY):
        img[:, j * nx:(j + 1) * nx, 0] = np.clip(lv[j, :, :, 0], 0, 255)
        img[:, j * nx:(j + 1) * nx, 1] = np.clip(lv[j, :, :, 1], 0, 255)
        img[:, j * nx:(j + 1) * nx, 3] = 255
    out_dir = os.path.join(ROOT, "assets", "textures", "light")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"{mid}_light.png")
    Image.fromarray(img, "RGBA").save(out)
    print("wrote", out, img.shape, "sky mean", lv[0, ..., 0].mean() / 255)
