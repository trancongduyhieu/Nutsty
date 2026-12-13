"""Run the shell's real Listen Along cadence bindings in a small Qt event loop."""
from pathlib import Path
from PySide6.QtCore import QCoreApplication, QUrl
from PySide6.QtQml import QQmlComponent, QQmlEngine

source = (Path(__file__).resolve().parent.parent / "shell.qml").read_text(encoding="utf-8")
timers = source[source.index("Timer { id: switchSyncTimer"):source.index("readonly property int socialNotesEveryMs")]
# QtObject has no default child list. Expose each timer as a named property.
for timer in ("switchSyncTimer", "socialRejoinGraceTimer"):
    declaration = "Timer { id: " + timer
    timers = timers.replace(declaration, "property Timer child_" + timer + ": " + declaration)
transition = source[source.index("onIsCoListeningActiveChanged:"):source.index("var t = LosslessLogic.suspendTransition")]
app = QCoreApplication([])
engine = QQmlEngine()
component = QQmlComponent(engine)
component.setData(('''import QtQml
QtObject {
    id: win
    property bool isCoListeningActive: false
    property bool coListeningWasActive: false
    property bool roomSocketReady: false
    property Timer pendingSeek: Timer { id: roomSeekCommit; interval: 300 }
    property var receivedSeekStamps: ({})
    property bool seekRunning: roomSeekCommit.running
    function queueSeek() { roomSeekCommit.restart() }
    property bool listeningAlongFriend: false
    property bool isUserActiveBoost: false
    property bool socialInBackground: false
    property bool anyFriendOnline: true
    property double pendingListenAlongSeekAt: 0
    property double lastHostSwitchTimestamp: 0
    property double lastManualSeekTimestamp: 0
    property int graceMs: socialRejoinGraceTimer.interval
    function expire() { socialRejoinGraceTimer.stop() }
    function updateListenAlongPrebuffer(vid) { }

''' + timers + transition + '''
        coListeningWasActive = isCoListeningActive
    }
}''').encode(), QUrl())
assert component.isReady(), component.errorString()
room = component.create()
assert room is not None
assert room.property("socialTickMs") == 10000
room.setProperty("isCoListeningActive", True)
assert room.property("socialTickMs") == 1500
room.setProperty("roomSocketReady", True)
assert room.property("socialTickMs") == 2400
room.setProperty("roomSocketReady", False)
assert room.property("socialTickMs") == 1500
room.queueSeek()
assert room.property("seekRunning")
room.setProperty("isCoListeningActive", False)
assert not room.property("seekRunning")
assert room.property("socialTickMs") == 1000 and room.property("graceMs") == 15000
room.expire()
assert room.property("socialTickMs") == 10000
room.setProperty("listeningAlongFriend", True)
room.setProperty("isCoListeningActive", True)
assert room.property("socialTickMs") == 600
print("Listen Along rejoin and guest polling passed")
