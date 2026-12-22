"""Exercise the real floating chat input and playback shortcut after closing it."""
import os
import sys
from pathlib import Path

if sys.platform != "win32":
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    os.environ.setdefault("QT_QUICK_BACKEND", "software")

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from PySide6.QtCore import QPoint, QPointF, QUrl, Qt
from PySide6.QtQml import QQmlApplicationEngine, QQmlEngine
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
import "components/shortcuts.js" as ShortcutKeys
Window {
    id: testWindow
    visible: true; width: 1280; height: 820; color: "#211b18"
    property int sentCount: 0
    property int playCount: 0
    property string lastMessage: ""
    Shortcut {
        sequence: "Space"
        context: Qt.ApplicationShortcut
        enabled: !ShortcutKeys.isTextItem(testWindow.activeFocusItem)
        onActivated: testWindow.playCount++
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Space && !ShortcutKeys.isTextItem(testWindow.activeFocusItem)) {
                event.accepted = true
                testWindow.playCount++
            }
        }
        C.PlayerBarBottom {
            objectName: "bar"
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, implicitWidth)
            listeningAlongFriend: ({user_id: "host", user_name: "Friend"})
            currentTrack: ({title: "Song", artist: "Artist", duration: "3:45"})
            onSendChatMessageRequested: (message) => {
                testWindow.sentCount++;
                testWindow.lastMessage = message;
            }
        }
    }
}'''
engine.loadData(qml.encode(), QUrl.fromLocalFile(str(ROOT / "chat-focus-test-wrapper.qml")))
assert engine.rootObjects(), "QML did not load"
window = engine.rootObjects()[0]
QTest.qWait(750)
bar = window.findChild(type(window.contentItem()), "bar")
assert bar is not None


def walk(item):
    yield item
    for child in item.childItems():
        yield from walk(child)


def qml_id(item):
    context = QQmlEngine.contextForObject(item)
    return context.nameForObject(item) if context else ""


def center(item):
    return item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()


chat = next(item for item in walk(bar) if qml_id(item) == "chatTextInput")
chat_icon = next(
    item for item in walk(bar)
    if item.isVisible() and "chat-message-new-symbolic.svg" in str(item.property("source"))
)


def key(keycode):
    QTest.keyClick(window, keycode)
    QTest.qWait(30)


def type_message():
    for keycode in (Qt.Key.Key_A, Qt.Key.Key_Space, Qt.Key.Key_B):
        key(keycode)


def open_chat():
    QTest.mouseMove(window, center(chat_icon))
    QTest.qWait(100)
    QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, center(chat_icon))
    QTest.qWait(100)
    assert chat.isVisible() and chat.hasActiveFocus()
    QTest.mouseMove(window, QPoint(10, 10))
    QTest.qWait(350)


def check_closed(expected_sent):
    assert not chat.isVisible() and not chat.hasActiveFocus()
    previous_play_count = window.property("playCount")
    type_message()
    key(Qt.Key.Key_Return)
    assert window.property("sentCount") == expected_sent, "hidden chat sent a message"
    assert window.property("playCount") == previous_play_count + 1, "hidden chat captured Space"


# Hovering only shows a tooltip. The user must click before typing a message.
QTest.mouseMove(window, center(chat_icon))
QTest.qWait(450)
check_closed(0)

open_chat()
previous_play_count = window.property("playCount")
type_message()
assert chat.property("text") == "a b"
assert window.property("playCount") == previous_play_count
screenshot = os.environ.get("NUTSTY_TEST_CHAT_SCREENSHOT")
if screenshot:
    window.grabWindow().save(screenshot)
key(Qt.Key.Key_Return)
assert window.property("lastMessage") == "a b"
check_closed(1)

open_chat()
type_message()
key(Qt.Key.Key_Escape)
check_closed(1)

open_chat()
bar.setVisible(False)
QTest.qWait(100)
check_closed(1)
bar.setVisible(True)
QTest.qWait(100)
assert not chat.isVisible(), "chat reopened after returning to the player"

open_chat()
bar.setProperty("listeningAlongFriend", None)
QTest.qWait(100)
check_closed(1)
assert chat.property("text") == "", "draft survived leaving the room"

print("Listen Along chat hover, send, close, hide and room exit focus OK", flush=True)
window.close()
