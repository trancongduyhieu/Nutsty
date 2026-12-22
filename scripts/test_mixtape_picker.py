"""Exercise real Mixtape picker delegates with delayed search responses and draft writes."""
import json
import os
import sys
import time
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

ORIGINAL = {"title": "Leave The Door Open", "artist": "Bruno Mars, Anderson .Paak, Silk Sonic",
            "videoId": "adLGHcj_fmA", "durationMs": 242000}
OLD = {"title": "Old search result", "artist": "Other", "videoId": "AAAAAAAAAAA", "durationMs": 180000}
MORE = [
    {"title": "Vết Mưa", "artist": "Vũ Cát Tường", "videoId": "FpL-aKcV940", "durationMs": 249000},
    {"title": "Bài hát dài có dấu trên mặt băng", "artist": "Ca sĩ thử", "videoId": "BBBBBBBBBBB", "durationMs": 180000},
]
drafts = []
queries = []


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, obj):
        body = json.dumps(obj).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        query = parse_qs(urlsplit(self.path).query).get("q", [""])[0]
        queries.append(query)
        if query == "old":
            time.sleep(1.6)
        self.answer({"songs": [OLD] if query == "old" else [ORIGINAL, *MORE]})

    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path.startswith("/api/mixtapes/draft"):
            drafts.append(request)
        self.answer({"success": True})


def main():
    # Exercise D3D11 on Windows; use offscreen software on Linux CI.
    if sys.platform != "win32":
        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        os.environ.setdefault("QT_QUICK_BACKEND", "software")
    from PySide6.QtCore import QObject, QPoint, QUrl, Qt, QEventLoop, QTimer
    from PySide6.QtQml import QQmlApplicationEngine
    from PySide6.QtTest import QTest
    from PySide6.QtWidgets import QApplication
    import launcher_win

    def wait(ms):
        loop = QEventLoop()
        QTimer.singleShot(ms, loop.quit)
        loop.exec()

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    app = QApplication([])
    launcher_win.register_qml_types()
    engine = QQmlApplicationEngine()
    for directory in ("compat", "", "components"):
        engine.addImportPath(str(ROOT / directory))
    asset_dir = os.environ.get("NUTSTY_TEST_MIXTAPE_ASSET_DIR", "")
    asset_base = Path(asset_dir).resolve().as_uri() + "/" if asset_dir else ""
    qml = """
import QtQuick
import QtQuick.Window
import "components" as C
Window {
    visible: true
    width: 1000; height: 780
    C.MixtapeStage {
        objectName: "stage"
        apiUrl: __API__
        assetBase: __ASSETS__
        Component.onCompleted: { startRecord(); recPanel = "picker" }
    }
}
""".replace("__API__", json.dumps(f"http://127.0.0.1:{server.server_port}")).replace("__ASSETS__", json.dumps(asset_base))
    try:
        engine.loadData(qml.encode(), QUrl.fromLocalFile(str(ROOT / "mixtape-test-wrapper.qml")))
        assert engine.rootObjects(), "Mixtape failed to open"
        window = engine.rootObjects()[0]
        stage = window.findChild(QObject, "stage")
        wait(900)
        stage.setProperty("recQuery", "old")
        wait(500)
        stage.setProperty("recQuery", "Leave The Door Open")
        wait(2000)
        results = stage.property("onlineSearchResults").toVariant()
        assert results and results[0]["videoId"] == ORIGINAL["videoId"], f"Stale search replaced new results: {results}; requests={queries}; panel={stage.property('recPanel')}"
        # Click the visible first song on the picker twice; it must only be saved once.
        for _ in range(2):
            QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, QPoint(790, 167))
            wait(600)
        assert drafts and len(drafts[-1]["tracks"]) == 1, f"Song selection failed: {drafts}"
        assert drafts[-1]["tracks"][0]["videoId"] == ORIGINAL["videoId"]
        assert drafts[-1]["tracks"][0]["dur"] == 242, drafts[-1]["tracks"][0]
        for y in (212, 256):
            QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, QPoint(790, y))
            wait(600)
        assert [t["videoId"] for t in drafts[-1]["tracks"]] == [ORIGINAL["videoId"], *(s["videoId"] for s in MORE)]
        assert window.isVisible()
        stage.setProperty("recQuery", "old")
        wait(450)
        stage.setProperty("recQuery", "")
        wait(1900)
        assert stage.property("onlineSearchResults").toVariant() == [], "An old query repopulated the cleared picker"
        wait(1000)
        screenshot = os.environ.get("NUTSTY_TEST_MIXTAPE_SCREENSHOT")
        if screenshot:
            window.grabWindow().save(screenshot)
        print("Mixtape picker: latest query, selected song, duration and draft verified")
        # mpv/bridge output is UTF-8 even on a Windows machine with cp1252.
        bridge = launcher_win.NutstyBridge()
        replies = []
        bridge.processFinished.connect(lambda _id, out, err, code: replies.append((out, err, code)))
        track_title = "Vết Mưa Ϗ"
        command = "import sys; sys.stdout.buffer.write(" + repr(track_title.encode("utf-8")) + ")"
        with patch("subprocess._text_encoding", return_value="cp1252"):
            bridge.runProcess([sys.executable, "-c", command], engine.evaluate("(function() {})"))
            for _ in range(50):
                if replies:
                    break
                wait(100)
        assert replies == [(track_title, "", 0)], f"UTF-8 worker output lost: {replies}"
        print("Windows process output: UTF-8 song title survives cp1252 locale")

        window.close()
    finally:
        server.shutdown()
        server.server_close()
        app.quit()


if __name__ == "__main__":
    main()
