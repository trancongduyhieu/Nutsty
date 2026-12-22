"""Keep a Now Playing queue menu visible while the pointer rests on it."""
import os
import sys
from pathlib import Path

if sys.platform != "win32":
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    os.environ.setdefault("QT_QUICK_BACKEND", "software")

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from PySide6.QtCore import QPoint, QPointF, Qt, QUrl
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

import launcher_win

app = QApplication([])
launcher_win.register_qml_types()
engine = QQmlApplicationEngine()
for path in ("compat", "", "components"):
    engine.addImportPath(str(ROOT / path))

qml = '''import QtQuick
import QtQuick.Window
import "components" as C
Window {
    id: testWindow
    visible: true; width: 1280; height: 820; color: "#28170f"
    property int menuCount: 0
    property int playCount: 0
    C.YTMusicNowPlayingView {
        anchors.fill: parent
        queueTracks: [
            {title: "Song A", artist: "Artist", duration: "3:30"},
            {title: "Song B", artist: "Artist", duration: "4:10"},
            {title: "Song C with a long title", artist: "Artist", duration: "2:24"}
        ]
        onTrackContextMenuRequested: function(track, x, y, isQueue) {
            if (isQueue) testWindow.menuCount++;
        }
        onPlayTrackRequested: function(track, index) { testWindow.playCount++; }
        Component.onCompleted: activeTab = "up_next"
    }
}'''
engine.loadData(qml.encode(), QUrl.fromLocalFile(str(ROOT / "queue-hover-test-wrapper.qml")))
assert engine.rootObjects(), "QML did not load"
window = engine.rootObjects()[0]


def menu_buttons(item):
    if item.property("icon") == "../assets/icons/material/ms-more_horiz.svg":
        yield item
    for child in item.childItems():
        yield from menu_buttons(child)


QTest.qWait(1100)
buttons = list(menu_buttons(window.contentItem()))
assert len(buttons) >= 2, f"queue buttons: {len(buttons)}"
button = buttons[1]
position = button.mapToScene(QPointF(button.width() / 2, button.height() / 2)).toPoint()
inside = position - QPoint(90, 0)
QTest.mouseMove(window, inside)
QTest.qWait(350)
assert button.isVisible(), "menu did not show over row"

changes = []
button.visibleChanged.connect(lambda: changes.append(button.isVisible()))
QTest.mouseMove(window, position)
QTest.qWait(900)
assert button.isVisible() and not changes, f"menu flickered: {changes}"

screenshot = os.environ.get("NUTSTY_TEST_QUEUE_SCREENSHOT")
if screenshot:
    window.grabWindow().save(screenshot)

QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, position)
QTest.qWait(150)
assert window.property("menuCount") == 1 and window.property("playCount") == 0
# Clicking the row body must still play it; right click must still open the row menu.
QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, inside)
QTest.qWait(100)
assert window.property("playCount") == 1 and window.property("menuCount") == 1
QTest.mouseClick(window, Qt.MouseButton.RightButton, Qt.KeyboardModifier.NoModifier, inside)
QTest.qWait(100)
assert window.property("playCount") == 1 and window.property("menuCount") == 2
QTest.mouseMove(window, QPoint(10, 10))
QTest.qWait(200)
assert not button.isVisible()

print("Queue row menu hover and click OK", flush=True)
window.close()
