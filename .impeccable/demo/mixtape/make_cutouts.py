"""Ảnh hộp băng tách khỏi kệ: màu lấy từ mảnh kệ đã render (nhựa trong còn thấy tường phía sau),
độ trong suốt lấy từ ảnh hộp render riêng. Nhờ vậy hộp nhấc lên hay bay đi vẫn giống hệt lúc đứng trên kệ.

python -I make_cutouts.py   (chạy sau render_assets.py)
Ra: render/cut<i>.png, cut<i>w.png (còn bọc màng), cut<i>o.png (màng để lâu ngả vàng).
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

R = Path(__file__).resolve().parent / "render"
S = 2   # ảnh render gấp đôi px logic

# ảnh ô kệ: màu từ lượt hộp hàng xóm hiện thật (qua nhựa trong thấy đúng hộp bên cạnh),
# alpha từ lượt hàng xóm là holdout (*_m.png) để chỉ đè đúng hộp này và tường quanh nó
for m in sorted(R.glob("slot*_m.png")):
    col = R / (m.name[:-6] + ".png")
    if not col.exists() or col.stat().st_mtime > m.stat().st_mtime + 600:
        continue
    alpha = np.asarray(Image.open(m).convert("RGBA"))[..., 3]
    out = np.asarray(Image.open(col).convert("RGBA")).copy()
    out[..., 3] = alpha
    Image.fromarray(out, "RGBA").save(col)
    # cuộn khác đứng ở ô này (slot<i>_a<art>[_t<f>]): cùng hình học với hộp trần nên mượn alpha
    base = m.name[:-6]
    if "_plain" in base:
        i, rest = base.split("_plain")
        for o in R.glob(f"{i}_a*{rest}.png"):
            if o.name[len(i) + 2:-4 - len(rest)].isdigit():
                im = np.asarray(Image.open(o).convert("RGBA")).copy()
                im[..., 3] = alpha
                Image.fromarray(im, "RGBA").save(o)
    m.unlink()

txt = (R / "layout.js").read_text(encoding="utf-8")
cases = json.loads(txt[txt.index("{"):txt.rindex("}") + 1])["wall"]["cases"]
for i, c in enumerate(cases):
    sx, sy = (c["cut"][0] - c["slot"][0]) * S, (c["cut"][1] - c["slot"][1]) * S
    for wrap, slot in (("", "plain"), ("w", "wrap"), ("o", "old")):
        if not (R / f"case{i}{wrap}.png").exists():
            continue
        mask = Image.open(R / f"case{i}{wrap}.png").convert("RGBA")
        w, h = mask.size
        rgb = Image.open(R / f"slot{i}_{slot}.png").convert("RGBA").crop((sx, sy, sx + w, sy + h))
        out = np.asarray(rgb).copy()
        out[..., 3] = (out[..., 3].astype(np.uint16) * np.asarray(mask)[..., 3] // 255).astype(np.uint8)
        Image.fromarray(out, "RGBA").save(R / f"cut{i}{wrap}.png")
    # cuộn khác đứng ở ô này: cùng mặt nạ hộp trần
    mask = np.asarray(Image.open(R / f"case{i}.png").convert("RGBA"))[..., 3]
    h, w = mask.shape
    for o in R.glob(f"slot{i}_a*.png"):
        a = o.stem[len(f"slot{i}_a"):]
        if not a.isdigit():
            continue
        out = np.asarray(Image.open(o).convert("RGBA").crop((sx, sy, sx + w, sy + h))).copy()
        out[..., 3] = (out[..., 3].astype(np.uint16) * mask // 255).astype(np.uint8)
        Image.fromarray(out, "RGBA").save(R / f"cut{i}_a{a}.png")
print("ok", len(cases))

# Mép mềm cho mọi mảnh ghép đè lên nền: mỗi ảnh khử nhiễu riêng nên ở mép khung cắt lệch nhau vài mức sáng,
# cắt thẳng là thấy đường đứt. Làm mờ dần alpha về 0 ở mép (ảnh gốc giữ nguyên, ảnh mềm ra render/soft/).
SOFT = R / "soft"
SOFT.mkdir(exist_ok=True)


def soften(path, ramp):
    im = np.asarray(Image.open(path).convert("RGBA")).copy()
    h, w = im.shape[:2]
    def edge(n):
        t = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / ramp, 0, 1)
        return t * t * (3 - 2 * t)
    a = np.outer(edge(h), edge(w))
    im[..., 3] = (im[..., 3] * a).astype(np.uint8)
    Image.fromarray(im, "RGBA").save(SOFT / path.name)


for f in sorted(R.glob("shelf*.png")):
    soften(f, 48)
for f in sorted(R.glob("slot*_*.png")):
    if not f.name.endswith("_m.png"):
        soften(f, 12)
print("soft", len(list(SOFT.glob("*.png"))))

# Vân khối băng quay theo trục: vòng quấn sáng tối không đều, hơi lệch tâm từng lớp, vài hạt bụi bám.
# Ánh sáng của khối băng (render/pack.png) đứng yên; chỉ lớp này quay nên không thấy đèn chạy vòng.
dk = json.loads(txt[txt.index("{"):txt.rindex("}") + 1])["desk"]
n = round(dk["packRect"][2] * S)
ro = dk["packR"] / (dk["packRect"][2] / 2)          # mép ngoài khối băng, tính theo nửa cạnh ảnh
rng = np.random.default_rng(7)
y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2
r = np.hypot(x, y) / (n / 2)
th = np.arctan2(y, x)
prof = np.convolve(rng.normal(0, 1.6, 2400), np.ones(3) / 3, "same")    # độ sáng từng dải lớp quấn (~1.5 px)
ecc = 0.006 * np.sin(th + 1.3) + 0.003 * np.sin(2 * th + 0.4) * np.clip(r - 0.6, 0, 1)
idx = np.clip(((r + ecc) * n / 3).astype(int), 0, 2399)
v = prof[idx] * (0.75 + 0.25 * np.sin(th * 1 + 2.0))
light = np.clip(v, 0, None)
dark = np.clip(-v, 0, None)
img = np.zeros((n, n, 4), np.float32)
img[..., :3] = np.where(light[..., None] > 0, [196, 150, 112], [20, 10, 4])
img[..., 3] = np.clip(np.maximum(light * 0.12, dark * 0.16), 0, 0.3) * 255
for _ in range(7):                                                         # bụi bám mặt băng
    a, rr = rng.uniform(0, 2 * np.pi), rng.uniform(0.55, 0.95)
    cx, cy = n / 2 + np.cos(a) * rr * n / 2, n / 2 + np.sin(a) * rr * n / 2
    d = np.hypot(x + (n - 1) / 2 - cx, y + (n - 1) / 2 - cy)
    s = np.clip(1.4 - d / rng.uniform(2.0, 3.4), 0, 1)
    img[..., :3] = img[..., :3] * (1 - s[..., None]) + np.array([214, 196, 170]) * s[..., None]
    img[..., 3] = np.maximum(img[..., 3], s * 150)
edge = np.clip((ro - r) * n / 2, 0, 1) * np.clip((r - ro / 2.05) * n / 2, 0, 1)   # trong vành băng
img[..., 3] *= edge
Image.fromarray(img.clip(0, 255).astype(np.uint8), "RGBA").save(R / "pack_grain.png")
print("pack grain", n)
