#!/usr/bin/env python3
"""Small pictures that ship inside Nutsty (assets/mixtape/), for the moments before the room's
pack is downloaded: the download screen and the way back. Cut from the same Blender renders and
textures as the room, so nothing switches look when the pack arrives.

    python3 make_bundled_assets.py

Out (assets/mixtape/):
  dl-desk.webp       the empty desk under the lamp (desk_bg), 1000 x 780
  dl-cassette.webp   the Nutsty blank tape as it lies on the record desk (rec_cassette), 2x
  dl-hub-l/r.webp    its two white hubs cut round, so they can turn while the pack comes down
  exit-tape.webp     a torn strip of masking tape for "back to Nutsty", 2x
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
RENDER = os.path.join(HERE, "render")
DEST = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "mixtape"))
os.makedirs(DEST, exist_ok=True)

# rec_cassette.png: 1112 x 712 (2x) for the logical rect cassRect; hub centres from render_assets.py
# (CASS_PX (282, 594), HUB_DX 2.125 cm, HUB_Y 0.5 cm, DPPC 46, sprite origin cassRect (17, 424))
DPPC, SCALE = 46, 2
CASS_PX, CASS_ORIGIN = (282, 594), (17, 424)
HUBS = [(CASS_PX[0] + s * 2.125 * DPPC - CASS_ORIGIN[0], CASS_PX[1] - 0.5 * DPPC - CASS_ORIGIN[1]) for s in (-1, 1)]
HUB_R = 0.93 * DPPC          # inside the white flange: the brown pack around it stays still


def save(img, name, q=86):
    path = os.path.join(DEST, name)
    img.save(path, "WEBP", quality=q, method=6)
    print(name, img.size, os.path.getsize(path) // 1024, "KB")


desk = Image.open(os.path.join(RENDER, "desk_bg.png")).convert("RGB").resize((1000, 780), Image.LANCZOS)
save(desk, "dl-desk.webp", 78)

cas = Image.open(os.path.join(RENDER, "rec_cassette.png")).convert("RGBA")
# the render's contact shadow runs to the sprite's edge (it was cut for the desk it lay on): fade it
# out over the last FEATHER px so it settles into any surface instead of ending on a straight line
FEATHER = 70
c = np.asarray(cas).copy()
h, w = c.shape[:2]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))
ramp = np.clip(edge / FEATHER, 0, 1) ** 1.5
c[..., 3] = (c[..., 3] * ramp).astype(np.uint8)
save(Image.fromarray(c, "RGBA"), "dl-cassette.webp", 88)
for side, (hx, hy) in zip("lr", HUBS):
    cx, cy, r = hx * SCALE, hy * SCALE, HUB_R * SCALE
    n = int(round(2 * r))
    x0, y0 = int(round(cx - n / 2)), int(round(cy - n / 2))
    box = (x0, y0, x0 + n, y0 + n)
    disc = cas.crop(box)
    n = disc.size[0]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) + 0.5
    d = np.sqrt((xx - n / 2) ** 2 + (yy - n / 2) ** 2)
    alpha = np.clip(n / 2 - d, 0, 1) * 255          # 1 px anti-aliased rim
    a = np.asarray(disc).copy()
    a[..., 3] = np.minimum(a[..., 3], alpha.astype(np.uint8))
    save(Image.fromarray(a, "RGBA"), f"dl-hub-{side}.webp", 92)
    print("  hub", side, "box in sprite px", box)

sys.path.insert(0, HERE)
import make_textures as mt  # noqa: E402
from pathlib import Path  # noqa: E402
mt.OUT = Path(os.path.join(HERE, "..", "..", "..", "assets", "mixtape")).resolve()
mt.tape("exit-tape.png", 360, 92, (232, 214, 160))
im = Image.open(mt.OUT / "exit-tape.png")
os.remove(mt.OUT / "exit-tape.png")
# the wall's strips are thin and see-through; this one carries words over any background, so it is
# the same paper laid thicker: more opaque, its mottling halved, still letting a little through
t = np.asarray(im).astype(np.float32)
mean = t[..., :3][t[..., 3] > 100].mean(axis=0)
t[..., :3] = mean + (t[..., :3] - mean) * 0.5
a = t[..., 3]
t[..., 3] = np.where(a > 120, 226 + (a - 170) * 0.12, a * 1.1)   # body near solid, torn fringe stays thin
im = Image.fromarray(np.clip(t, 0, 255).astype(np.uint8), "RGBA")
save(im, "exit-tape.webp", 90)
