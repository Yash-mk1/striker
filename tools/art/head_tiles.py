#!/usr/bin/env python3
"""Drawings for make_heads.py: cuts <id>_front/right/back.png tiles (960 px = .36 m, 1 cm above the head) out of the
agents' full-body view sheets. Agents without a sheet (Blaze, Tremor) use renders of their first model instead
(<id>_<view>_m.png: an orthographic, unlit camera of the same size, made in Blender).
  python3 tools/art/head_tiles.py <folder with <id>/front.png, right.png, back.png> /tmp/tiles
"""
import os, sys
import cv2
import numpy as np

TOP = dict(aria=1.784, deon=1.770, major=1.818, scout=1.772)          # height of each model, metres
src, dst = sys.argv[1:3]
for a, t in TOP.items():
    for n in ("front", "right", "back"):
        im = cv2.imread(os.path.join(src, a, n + ".png"), -1); ys, xs = np.where(im[..., 3] > 128)
        if n == "front": y0 = ys.min()
        s = 960 / .36 * t / 901; cx = (xs.min() + xs.max()) / 2; al = im[..., 3:].astype(np.float32) / 255
        o = cv2.warpAffine(np.dstack([im[..., :3] * al, al * 255]), np.float32([[s, 0, 480 - cx * s], [0, s, 27 - y0 * s]]), (960, 960), flags=cv2.INTER_CUBIC)
        rgb = np.clip(o[..., :3] / np.clip(o[..., 3:], 1, 255) * 255, 0, 255); rgb = np.clip(rgb + (rgb - cv2.GaussianBlur(rgb, (0, 0), 4)) * .7, 0, 255)
        cv2.imwrite(os.path.join(dst, "%s_%s.png" % (a, n)), np.dstack([rgb, np.clip(o[..., 3], 0, 255)]).astype(np.uint8))
