"""Exercise Nutsty's font roles, local imports and history preview with a disposable vault."""
import json
import os
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")

import database
from font_store import store_font
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication, QFontDatabase
from PySide6.QtQml import QQmlComponent, QQmlEngine
from PySide6.QtQuick import QQuickWindow
from PySide6.QtTest import QTest


class History(BaseHTTPRequestHandler):
    def do_GET(self):
        assert self.path == "/api/listening/profile"
        data = {"success": True, "profile": database.get_profile_overview()}
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def log_message(self, *args):
        pass


def wait_until(predicate):
    end = time.monotonic() + 4
    while not predicate():
        assert time.monotonic() < end, "Timed out waiting for QML"
        QTest.qWait(10)


def exercise(folder, endpoint):
    database.init_db()
    engine = QQmlEngine()
    engine.addImportPath(str(ROOT / "compat"))
    engine.addImportPath(str(ROOT))
    component = QQmlComponent(engine)
    component.setData(b'''
        import QtQuick
        import components
        Window {
            visible: true
            width: 600; height: 740
            FontCustomizer { id: panel; width: 552 }
            AppIconPicker { id: icons; width: 552; y: panel.height + 10 }
            function prepare(url: string) { panel.historyUrl = url }
            function collapsed() { return !panel.expanded && !icons.expanded && !panel.request && !panel.tracks.length }
            function showFonts() { panel.expanded = true }
            function toggleIcons() { icons.expanded = !icons.expanded }
            function onlyIcons() { return !panel.expanded && icons.expanded }
            function ready() { return panel.visible && !panel.request && !panel.failed }
            function reload() { panel.refreshHistory() }
            function titles() { return JSON.stringify(panel.tracks.map(t => t.title)) }
            function loadFont(url: string) { AppFonts.importFile("global", url) }
            function family() { return Theme.fontFamily }
            function save() { return JSON.stringify(AppFonts.settings) }
            function restore(data: string) { AppFonts.restore(JSON.parse(data)) }
            function checkDesktopPicker() {
                const choices = ["Be Vietnam Pro", "Lora", "Nunito"];
                for (const family of choices) {
                    if (!AppFonts.builtins.includes(family)) return false;
                    AppFonts.choose("global", family);
                    if (AppFonts.familyFor("subheading") !== family) return false;
                }
                AppFonts.resetFont("global");
                return panel.width === 552 && panel.implicitHeight < 500;
            }
            function checkRoles() {
                AppFonts.choose("heading", "Instrument Serif");
                AppFonts.toggleStyle("global", "bold");
                AppFonts.toggleStyle("global", "light");
                AppFonts.toggleStyle("global", "italic");
                const valid = AppFonts.familyFor("heading") === "Instrument Serif"
                    && !AppFonts.styleOn("heading", "italic")
                    && !AppFonts.styleOn("global", "bold")
                    && AppFonts.styleOn("subheading", "light")
                    && AppFonts.styleOn("subheading", "italic");
                AppFonts.resetFont("heading");
                AppFonts.resetFont("global");
                return valid && AppFonts.familyFor("heading") === "Inter";
            }
        }''', QUrl.fromLocalFile(str(ROOT / "font-test.qml")))
    window = component.create()
    assert isinstance(window, QQuickWindow), component.errors()
    window.prepare(endpoint)
    QTest.qWait(100)
    assert window.collapsed()
    window.toggleIcons()
    assert window.onlyIcons()
    window.toggleIcons()
    window.showFonts()
    wait_until(window.ready)
    assert json.loads(window.titles()) == []
    db = database.get_connection()
    try:
        for index, title in enumerate(["A", "B", "C", "D", "B"]):
            db.execute("INSERT INTO playback_events(track_id,title,artist) VALUES(?,?,?)",
                       (str(index), title, "Artist"))
            db.commit()
            window.reload()
            wait_until(window.ready)
            assert len(json.loads(window.titles())) == min(index + 1, 3)
        assert json.loads(window.titles()) == ["B", "D", "C"]
    finally:
        db.close()
    QTest.qWait(60)
    assert {"Be Vietnam Pro", "Lora", "Nunito"}.issubset(QFontDatabase.families())
    assert window.checkDesktopPicker()
    assert window.checkRoles()
    original = folder / "My font.ttf"
    original.write_bytes((ROOT / "assets/fonts/BadScript-Regular.ttf").read_bytes())
    uri = store_font(original, folder)
    assert uri == store_font(original, folder)
    original.unlink()
    window.loadFont(uri)
    wait_until(lambda: window.family() == "Bad Script")
    saved = window.save()
    window.restore("{}")
    assert window.family() == "Inter"
    window.restore(saved)
    wait_until(lambda: window.family() == "Bad Script")
    original.write_bytes(b"broken")
    try:
        store_font(original, folder)
    except ValueError:
        pass
    else:
        raise AssertionError("Invalid font accepted")
    window.close()


if __name__ == "__main__":
    app = QGuiApplication([])
    with tempfile.TemporaryDirectory() as temp, HTTPServer(("127.0.0.1", 0), History) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            with patch.object(database, "get_vault_db_path", return_value=Path(temp) / "test.db"):
                exercise(Path(temp), f"http://127.0.0.1:{server.server_port}/api/listening/profile")
        finally:
            server.shutdown()
    print("OK: recent playback, font import, role inheritance, reset and restore")
