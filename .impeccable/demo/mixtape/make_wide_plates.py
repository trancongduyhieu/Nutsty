#!/usr/bin/env python3
"""Seam-free wide room plates for MixtapeView.

render_assets.py --wide renders desk_bg_wide / wall_bg_wide with the same orthographic camera, so the
middle 1000 px line up with desk_bg / wall_bg. The longer wall and desk bounce a little more light,
which leaves the margins a few levels off at the stage edge. Here the middle is replaced by the
normal plate itself and each margin is shifted, row by row, to meet it exactly at the edge; the
correction fades out over FADE px so the room further out keeps its own light.

    python3 make_wide_plates.py            (after: blender ... render_assets.py -- desk --wide ...)
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
RENDER = os.path.join(HERE, "render")
EDGE = 6          # px sampled on each side of the seam
FADE = 320        # px (2x) over which the correction fades out


def smooth_rows(v, k=41):
    pad = k // 2
    vp = np.pad(v, ((pad, pad), (0, 0)), mode="edge")
    ker = np.ones(k) / k
    return np.stack([np.convolve(vp[:, c], ker, mode="valid") for c in range(v.shape[1])], axis=1)


def fix(name):
    base = np.asarray(Image.open(os.path.join(RENDER, name + ".png")).convert("RGBA")).astype(np.float32)
    wide_path = os.path.join(RENDER, name + "_wide.png")
    wide = np.asarray(Image.open(wide_path).convert("RGBA")).astype(np.float32)
    h, bw = base.shape[:2]
    ext = (wide.shape[1] - bw) // 2
    if wide.shape[0] != h or ext <= 0:
        sys.exit(f"{name}: wide plate does not match ({wide.shape} vs {base.shape})")
    out = wide.copy()
    for side in ("l", "r"):
        if side == "l":
            ref = base[:, :EDGE, :3].mean(axis=1)
            got = wide[:, ext:ext + EDGE, :3].mean(axis=1)
            cols = np.arange(ext)
            dist = ext - 1 - cols
        else:
            ref = base[:, -EDGE:, :3].mean(axis=1)
            got = wide[:, ext + bw - EDGE:ext + bw, :3].mean(axis=1)
            cols = np.arange(ext + bw, wide.shape[1])
            dist = cols - (ext + bw)
        delta = smooth_rows(ref - got)
        ramp = np.clip(1 - dist / FADE, 0, 1) ** 2
        out[:, cols, :3] += delta[:, None, :] * ramp[None, :, None]
    out[:, ext:ext + bw] = base
    Image.fromarray(np.clip(out, 0, 255).round().astype(np.uint8), "RGBA").save(wide_path, optimize=True)
    print("fixed", name + "_wide")


for n in ("desk_bg", "wall_bg"):
    if os.path.exists(os.path.join(RENDER, n + "_wide.png")):
        fix(n)
