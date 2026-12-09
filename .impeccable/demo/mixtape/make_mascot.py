"""Linh vật ngồi mép kệ: tách hai cẳng chân thành lớp riêng để đung đưa quanh đầu gối, và cắt vùng mắt miệng
của bản nhắm mắt để chớp.

python -I make_mascot.py <ảnh mở mắt đã cắt nền> <ảnh nhắm mắt đã cắt nền>
Ra: render/mascot_body.png, mascot_leg_l.png, mascot_leg_r.png, mascot_face_closed.png, mascot.json
Hai ảnh không chung khung: bản nhắm mắt được kéo theo khung bao nhân vật cho khớp bản mở mắt.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent / "render"
W = 420                      # rộng ảnh ra (px gấp đôi màn hình như các ảnh render khác)

# toạ độ đo trên ảnh mở mắt (assets/mascot/shelf-sit-cut.png, 1154x1363)
LEDGE_Y = 742                # đáy bàn tay chống = mép kệ
KNEE_Y = 795                 # cắt cẳng chân ngay dưới xương bánh chè
MID_X = 603                  # khe giữa hai chân
OVER = 26                    # cẳng chân mọc lên dưới đùi chừng này px để xoay không hở khe ở gối
FACE = (515, 150, 735, 300)  # vùng mắt miệng đè khi chớp


def bbox(a):
    ys, xs = np.nonzero(a[..., 3] > 20)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def edge(n, ramp):
    t = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / ramp, 0, 1)
    return t * t * (3 - 2 * t)


# ảnh ChatGPT sáng trắng như giấy dưới đèn bàn; phòng trong demo vàng ấm và tối dần xuống mặt kệ
TINT = np.array([0.9, 0.83, 0.72], np.float32)


def tone(arr, y0, H):
    a = arr.astype(np.float32)
    rows = np.arange(y0, y0 + a.shape[0], dtype=np.float32) / H
    fall = 1.0 - 0.12 * np.clip((rows - 0.35) / 0.65, 0, 1)
    a[..., :3] *= TINT * fall[:, None, None]
    return a.clip(0, 255).astype(np.uint8)


def main():
    src = Image.open(sys.argv[1]).convert("RGBA")
    sa = np.asarray(src)
    bx = bbox(sa)
    box = (bx[0] - 4, bx[1] - 4, bx[2] + 4, bx[3] + 4)
    s = W / (box[2] - box[0])

    def fit(img):
        c = img.crop(box)
        return c.resize((W, round(c.height * s)), Image.LANCZOS)

    def X(v): return round((v - box[0]) * s)
    def Y(v): return round((v - box[1]) * s)

    fa = np.asarray(fit(src)).copy()
    H = fa.shape[0]
    fa = tone(fa, 0, H)
    knee, mid, over = Y(KNEE_Y), X(MID_X), round(OVER * s)
    legs = {}
    for side, (x0, x1) in (("l", (0, mid)), ("r", (mid, W))):
        part = np.zeros_like(fa)
        part[knee - over:, x0:x1] = fa[knee - over:, x0:x1]
        # mép trên cẳng chân mờ dần dưới đùi, không thành vệt cắt khi xoay
        part[knee - over:knee, :, 3] = (part[knee - over:knee, :, 3] * edge(2 * over, over)[:over, None]).astype(np.uint8)
        ys, xs = np.nonzero(part[..., 3] > 8)
        b = [int(xs.min()), int(knee - over), int(xs.max() + 1), int(ys.max() + 1)]
        row = np.nonzero(fa[knee, x0:x1, 3] > 8)[0] + x0
        legs[side] = {"pivot": [float(row.mean()) - b[0], float(over)], "box": b}
        Image.fromarray(part).crop(b).save(OUT / f"mascot_leg_{side}.png")
    Image.fromarray(fa[:knee].copy()).save(OUT / "mascot_body.png")

    # bản nhắm mắt: kéo khung bao nhân vật về khung bản mở mắt
    cl = Image.open(sys.argv[2]).convert("RGBA")
    cb = bbox(np.asarray(cl))
    cl = cl.crop(cb).resize((int(bx[2] - bx[0]), int(bx[3] - bx[1])), Image.LANCZOS)
    canvas = Image.new("RGBA", src.size)
    canvas.paste(cl, (int(bx[0]), int(bx[1])))
    ca = tone(np.asarray(fit(canvas)), 0, H)
    fx0, fy0, fx1, fy1 = X(FACE[0]), Y(FACE[1]), X(FACE[2]), Y(FACE[3])
    face = ca[fy0:fy1, fx0:fx1].copy()
    face[..., 3] = (face[..., 3] * np.outer(edge(face.shape[0], 9), edge(face.shape[1], 9))).astype(np.uint8)
    Image.fromarray(face).save(OUT / "mascot_face_closed.png")

    # bóng chỗ ngồi: vệt mềm dưới đùi trên mặt kệ
    sw, sh = round(W * 0.78), 40
    yy, xx = np.mgrid[0:sh, 0:sw]
    d = ((xx - sw / 2) / (sw / 2)) ** 2 + ((yy - sh / 2) / (sh / 2)) ** 2
    sa_ = np.clip(1 - d, 0, 1) ** 1.6
    sh_img = np.zeros((sh, sw, 4), np.uint8)
    sh_img[..., 3] = (sa_ * 255).astype(np.uint8)
    Image.fromarray(sh_img).save(OUT / "mascot_seat_shadow.png")
    meta = {"w": W, "h": H, "ledge": Y(LEDGE_Y), "knee": knee, "legs": legs, "face": [fx0, fy0, fx1 - fx0, fy1 - fy0]}
    (OUT / "mascot.json").write_text(json.dumps(meta))
    print(json.dumps(meta))


if __name__ == "__main__":
    main()
