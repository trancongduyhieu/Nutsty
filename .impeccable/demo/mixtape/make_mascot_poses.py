"""Hai dáng phụ của linh vật cho cảnh nắp hộp mở: nhảy khỏi nắp và đứng vịn cạnh hộp.

python -I make_mascot_poses.py <nhảy> <đứng> <đứng nhắm mắt>   (ảnh đã cắt nền, cùng khung 1087x1447)
Ra: render/mascot_hop.png, mascot_stand.png, mascot_stand_closed.png (chỉ vùng mặt), mascot_poses.json
Tông màu dùng chung tone()/TINT với make_mascot.py để ba dáng cùng ánh đèn trong phòng.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from make_mascot import OUT, bbox, edge, tone

H = 600                         # cao ảnh ra (px gấp đôi màn hình)
FACE = (450, 120, 640, 290)     # vùng mắt miệng trên ảnh đứng gốc


def fit(img, box, s):
    c = img.crop(box)
    return c.resize((round(c.width * s), round(c.height * s)), Image.LANCZOS)


def register(o, c):
    """Ảnh nhắm mắt vẽ lại hơi lệch cỡ và chỗ: dò tỉ lệ và độ dời khớp nhất quanh đầu."""
    ref = np.asarray(o.convert("RGBA").resize((o.width // 2, o.height // 2)))[..., 3].astype(np.float32)
    best = None
    for s in np.arange(0.90, 1.06, 0.01):
        b = np.asarray(c.resize((round(c.width * s / 2), round(c.height * s / 2)))).astype(np.float32)[..., 3]
        for dy in range(-30, 31, 2):
            for dx in range(-30, 31, 2):
                y0, x0 = 30 - dy, 190 - dx      # vùng đầu y 30..180, x 190..400 (nửa cỡ)
                if y0 < 0 or x0 < 0 or y0 + 150 > b.shape[0] or x0 + 210 > b.shape[1]:
                    continue
                d = np.abs(ref[30:180, 190:400] - b[y0:y0 + 150, x0:x0 + 210]).mean()
                if best is None or d < best[0]:
                    best = (d, s, dx * 2, dy * 2)
    _, s, dx, dy = best
    cs = c.resize((round(c.width * s), round(c.height * s)), Image.LANCZOS)
    canvas = Image.new("RGBA", o.size)
    canvas.paste(cs, (dx, dy))
    return canvas


def main():
    hop, stand, closed = (Image.open(p).convert("RGBA") for p in sys.argv[1:4])
    meta = {}
    for name, img in (("hop", hop), ("stand", stand)):
        b = bbox(np.asarray(img))
        box = (b[0] - 4, b[1] - 4, b[2] + 4, b[3] + 4)
        s = H / (box[3] - box[1])
        a = tone(np.asarray(fit(img, box, s)), 0, H)
        Image.fromarray(a).save(OUT / f"mascot_{name}.png")
        meta[name] = {"w": a.shape[1], "h": a.shape[0]}
        if name == "stand":
            cl = tone(np.asarray(fit(register(stand, closed), box, s)), 0, H)
            f = [round((FACE[0] - box[0]) * s), round((FACE[1] - box[1]) * s),
                 round((FACE[2] - box[0]) * s), round((FACE[3] - box[1]) * s)]
            face = cl[f[1]:f[3], f[0]:f[2]].copy()
            face[..., 3] = (face[..., 3] * np.outer(edge(face.shape[0], 8), edge(face.shape[1], 8))).astype(np.uint8)
            Image.fromarray(face).save(OUT / "mascot_stand_closed.png")
            meta["face"] = [f[0], f[1], f[2] - f[0], f[3] - f[1]]
    (OUT / "mascot_poses.json").write_text(json.dumps(meta))
    print(json.dumps(meta))


if __name__ == "__main__":
    main()
