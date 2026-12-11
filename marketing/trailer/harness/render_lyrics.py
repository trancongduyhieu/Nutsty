"""Render a Nutsty desktop-lyrics preset to a PNG sequence with original demo lyrics.

Draws on the GPU into a hidden window (QQuickRenderControl), so nothing shows on screen and
shader effects render as they do in the app. Frames are paced in real time so the views' own
animations keep their speed.

    python3 harness/render_lyrics.py --preset 2 --lang vi --start 0 --seconds 8 --out DIR
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import sys
import time
from pathlib import Path

from PySide6.QtCore import QSize, QUrl, qInstallMessageHandler
from PySide6.QtGui import QColor, QFontDatabase, QGuiApplication, QOffscreenSurface, QOpenGLContext
from PySide6.QtOpenGL import QOpenGLFramebufferObject
from PySide6.QtQml import QQmlComponent, QQmlEngine
from PySide6.QtQuick import (QQuickGraphicsDevice, QQuickRenderControl, QQuickRenderTarget,
                             QQuickWindow, QSGRendererInterface)

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]

ap = argparse.ArgumentParser()
ap.add_argument("--preset", type=int, default=2)
ap.add_argument("--lang", default="vi")
ap.add_argument("--start", type=float, default=0.0)
ap.add_argument("--seconds", type=float, default=8.0)
ap.add_argument("--scale", type=float, default=1.0, help="render this many pixels per point")
ap.add_argument("--fps", type=int, default=30)
ap.add_argument("--warmup", type=float, default=1.5, help="seconds run before the first saved frame")
ap.add_argument("--app-dir", default="", help="folder with only assets/, handed to pages that need one")
ap.add_argument("--qml", default="LyricsHarness.qml", help="harness page to render (in this folder)")
ap.add_argument("--dpr", action="store_true", help="render at --scale as a real device pixel ratio (crisp icons) instead of scaling the page")
ap.add_argument("--out", required=True)
args = ap.parse_args()
out = Path(args.out)
out.mkdir(parents=True, exist_ok=True)

import os
if args.dpr:
    os.environ["QT_SCALE_FACTOR"] = str(args.scale)  # images load at this density, as on a HiDPI screen
qInstallMessageHandler(lambda mode, ctx, msg: print("QT:", msg, file=sys.stderr))
app = QGuiApplication(sys.argv[:1])
for f in (REPO / "assets" / "fonts").glob("*.[ot]tf"):
    QFontDatabase.addApplicationFont(str(f))

QQuickWindow.setGraphicsApi(QSGRendererInterface.GraphicsApi.OpenGL)
gl = QOpenGLContext()
if not gl.create():
    sys.exit("no OpenGL context")
surface = QOffscreenSurface()
surface.setFormat(gl.format())
surface.create()
gl.makeCurrent(surface)

control = QQuickRenderControl()
window = QQuickWindow(control)
window.setColor(QColor(0, 0, 0, 0))  # keep alpha so the trailer can lay the words on its own backdrop
window.setGraphicsDevice(QQuickGraphicsDevice.fromOpenGLContext(gl))

engine = QQmlEngine()
engine.addImportPath(str(REPO / "compat"))  # Quickshell-free stand-ins (Windows build)
component = QQmlComponent(engine, QUrl.fromLocalFile(str(HERE / args.qml)))
root = component.create()
if root is None:
    sys.exit("\n".join(e.toString() for e in component.errors()))
root.setProperty("preset", args.preset)
root.setProperty("lang", args.lang)
root.setProperty("zoom", 1 if args.dpr else args.scale)
if args.app_dir:
    root.setProperty("fakeAppDir", args.app_dir)
SIZE = QSize(round(root.width()), round(root.height()))  # the page sizes itself from its zoom
window.resize(SIZE)
if args.dpr:
    SIZE = QSize(round(root.width() * args.scale), round(root.height() * args.scale))
root.setProperty("backdrop", QColor(0, 0, 0, 0))
root.setParentItem(window.contentItem())
if not control.initialize():
    sys.exit("could not start the GPU renderer")
fbo = QOpenGLFramebufferObject(SIZE, QOpenGLFramebufferObject.Attachment.CombinedDepthStencil)
target = QQuickRenderTarget.fromOpenGLTexture(fbo.texture(), SIZE)
if args.dpr:
    target.setDevicePixelRatio(args.scale)
window.setRenderTarget(target)

step = 1.0 / args.fps
total = int(args.seconds * args.fps)
warm = int(args.warmup * args.fps)
with ThreadPoolExecutor(max_workers=4) as pool:
    futures = []
    for i in range(-warm, total):
        t0 = time.monotonic()
        root.setProperty("t", args.start + i * step)
        app.processEvents()
        gl.makeCurrent(surface)
        control.polishItems()
        control.beginFrame()
        control.sync()
        control.render()
        control.endFrame()
        if i >= 0:
            image = fbo.toImage()
            path = str(out / f"f{i:05d}.png")
            futures.append(pool.submit(image.save, path))
        left = step - (time.monotonic() - t0)
        if left > 0:
            time.sleep(left)
    for fut in futures:
        fut.result()
print(f"wrote {total} frames to {out}", flush=True)
# Explicit teardown order so Qt/OpenGL objects release before QGuiApplication exits
gl.makeCurrent(surface)
window.setRenderTarget(QQuickRenderTarget())
del fbo
control.invalidate()
del root, component, engine, window, control
gl.doneCurrent()
del surface, gl
