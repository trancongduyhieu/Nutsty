import QtQuick
import Quickshell
import Quickshell.Io
import "os_notify.js" as OsNotify
import "notification_kinds.js" as Kinds

// System notifications for friend events while the window is not in front.
// Linux: one `notify-send --wait` per notification; a click on it emits openRequested.
// Windows: the tray balloon (launcher_win.py opens the window when it is clicked).
Item {
    id: root
    property string appDir: ""
    property bool isWindows: false
    signal openRequested()

    // notify-send processes still waiting for a click; past this, new ones are shown without one
    readonly property int maxWaiting: 4
    property int waiting: 0

    function iconPath(kind) {
        // notification_kinds.js paths are relative to components/
        return root.appDir + "/" + Kinds.icon(kind).replace("../", "");
    }

    function post(kind, title, body) {
        var t = OsNotify.clip(title, 80);
        var b = OsNotify.clip(body, OsNotify.MAX_BODY);
        if (root.isWindows) {
            if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && typeof __NutstyBridge.showTrayNotification === "function")
                __NutstyBridge.showTrayNotification(t, b);
            return;
        }
        var wait = root.waiting < root.maxWaiting;
        var args = OsNotify.notifySendArgs({ title: t, body: b, icon: root.iconPath(kind),
                                             actionLabel: I18n.tr("Mở Nutsty", "Open Nutsty"), wait: wait });
        if (!wait) { Quickshell.execDetached(args); return; }
        var p = waitingProc.createObject(root, { command: args });
        if (!p) return;
        root.waiting++;
        p.running = true;
    }

    Component {
        id: waitingProc
        Process {
            id: proc
            property bool opened: false
            stdout: SplitParser {
                splitMarker: "\n"
                onRead: data => { if (!proc.opened && OsNotify.isOpenAction(data)) { proc.opened = true; root.openRequested(); } }
            }
            onRunningChanged: {
                if (running) return;
                root.waiting = Math.max(0, root.waiting - 1);
                Qt.callLater(function() { proc.destroy(); });
            }
        }
    }
}
