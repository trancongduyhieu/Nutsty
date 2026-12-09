"""Bóng riêng của từng hộp trên kệ, tách khỏi ảnh ô để đi theo hộp khi hộp trượt sang ô khác.

Ảnh ô có hộp (slot<i>_plain) với ảnh ô trống (slot<i>_empty) cùng góc máy, cùng đèn: chỗ tường tối đi
giữa hai ảnh chính là bóng hộp đổ xuống. Lưu thành lớp đen có alpha = độ tối, đè lên tường là ra lại bóng.

python -I make_shadows.py   (chạy sau make_cutouts.py)
Ra: render/soft/shadow<i>.png, cùng khung với slot<i>_*.png
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

R = Path(__file__).resolve().parent / "render"
S = 2

txt = (R / "layout.js").read_text(encoding="utf-8")
cases = json.loads(txt[txt.index("{"):txt.rindex("}") + 1])["wall"]["cases"]


def edge(n, ramp):
    t = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / ramp, 0, 1)
    return t * t * (3 - 2 * t)


for i, c in enumerate(cases):
    p = np.asarray(Image.open(R / f"slot{i}_plain.png").convert("RGBA")).astype(np.float32)
    e = np.asarray(Image.open(R / f"slot{i}_empty.png").convert("RGBA")).astype(np.float32)
    lp, le = p[..., :3].mean(-1), e[..., :3].mean(-1)
    d = np.clip(1 - lp / np.maximum(le, 1), 0, 0.85)
    # chỉ chỗ cả hai ảnh đều có tường thật (hàng xóm là holdout nên alpha 0, màu ở đó vô nghĩa)
    d *= (p[..., 3] / 255) * (e[..., 3] / 255)
    # trong lòng hộp là việc của ảnh cắt rời, bóng chỉ ở tường và mặt kệ quanh hộp
    m = np.asarray(Image.open(R / f"case{i}.png").convert("RGBA"))[..., 3].astype(np.float32) / 255
    sx, sy = round((c["cut"][0] - c["slot"][0]) * S), round((c["cut"][1] - c["slot"][1]) * S)
    h, w = m.shape
    d[sy:sy + h, sx:sx + w] *= 1 - m
    # bỏ nhiễu khử nhiễu lệch giữa hai lần render: bóng thật mềm, vết lẻ tẻ dưới 4% là sạn
    d = np.where(d < 0.04, 0, d)
    d *= np.outer(edge(d.shape[0], 12), edge(d.shape[1], 12))
    out = np.zeros((*d.shape, 4), np.uint8)
    out[..., 3] = (d * 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(R / "soft" / f"shadow{i}.png")
print("shadow", len(cases))
