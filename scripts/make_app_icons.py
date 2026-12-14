#!/usr/bin/env python3
"""Draw Nutsty's app icon, the thin white mark of assets/icons/nutsty-outline-symbolic.svg, into
every file the platforms read: the Windows .exe/taskbar/tray icon, the PNG the launcher loads, and
the 512 px icon of the AppImage. The MSIX logos come from draw_mark too (scripts/build_msix.py).

    python scripts/make_app_icons.py
"""
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 128, 256)


def draw_mark(side):
    """The Nutsty mark of assets/icons/nutsty-outline-symbolic.svg (a rounded square around three
    sound bars) in thin white, drawn at `side` px rather than scaled from a bitmap so it stays sharp.
    The square is filled near-black so the white still reads on a light Start menu or taskbar."""
    from PIL import Image, ImageDraw
    k = 8  # supersample, then downscale for smooth edges
    n = side * k
    u = n / 32.0  # the SVG's 32-unit grid
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # thin like the end card of the trailer; small sizes keep the SVG's weight so the line survives
    stroke = (2.6 if side <= 64 else 1.8) * u
    inset = 1.0 * u
    d.rounded_rectangle([inset, inset, n - inset, n - inset], radius=8.5 * u,
                        fill=(14, 14, 16, 255), outline=(255, 255, 255, 255), width=round(stroke))
    bar = 3.0 if side <= 64 else 2.4
    for cx, y, h in ((11.1, 11.5, 9), (16.0, 8, 16), (20.9, 11.5, 9)):
        d.rounded_rectangle([(cx - bar / 2) * u, y * u, (cx + bar / 2) * u, (y + h) * u], radius=bar / 2 * u,
                            fill=(255, 255, 255, 255))
    return img.resize((side, side), Image.LANCZOS)


def main():
    icons = os.path.join(REPO, "assets", "icons")
    draw_mark(256).save(os.path.join(icons, "nutsty.png"))
    draw_mark(512).save(os.path.join(REPO, "assets", "nutsty-app-icon.png"))
    # each .ico size drawn on its own so the small ones keep their heavier stroke
    frames = [draw_mark(s) for s in ICO_SIZES]
    frames[-1].save(os.path.join(icons, "nutsty.ico"), format="ICO", sizes=[(s, s) for s in ICO_SIZES],
                    append_images=frames[:-1])
    print("wrote assets/icons/nutsty.png, assets/icons/nutsty.ico, assets/nutsty-app-icon.png")


if __name__ == "__main__":
    main()
