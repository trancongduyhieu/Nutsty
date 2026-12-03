import QtQuick
import Quickshell
import Quickshell.Io
import "os_notify.js" as OsNotify
import "notification_kinds.js" as Kinds

// System notifications for friend events while the window is not in front, with the sender's
// avatar as the image (the kind's icon when there is none or it cannot be fetched).
// Linux: one `notify-send --wait` per notification; a click on it emits openRequested.
// Windows: the tray balloon (launcher_win.py fetches the avatar and opens the window on click).
Item {
    id: root
    property string appDir: ""
    property bool isWindows: false
    signal openRequested()

    // notify-send processes still waiting for a click; past this, new ones are shown without one
    readonly property int maxWaiting: 4
    property int waiting: 0
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/nutsty"
    // avatar URL -> local file fetched this session
    property var fetched: ({})

    function iconPath(kind) {
        // notification_kinds.js paths are relative to components/
        return root.appDir + "/" + Kinds.icon(kind).replace("../", "");
    }

    function post(kind, title, body, avatar) {
        var t = OsNotify.clip(title, 80);
        var b = OsNotify.clip(body, OsNotify.MAX_BODY);
        if (root.isWindows) {
            if (typeof __NutstyBridge === "undefined" || !__NutstyBridge) return;
            if (avatar && typeof __NutstyBridge.showTrayNotificationWithAvatar === "function")
                __NutstyBridge.showTrayNotificationWithAvatar(t, b, String(avatar));
            else if (typeof __NutstyBridge.showTrayNotification === "function")
                __NutstyBridge.showTrayNotification(t, b);
            return;
        }
        var local = OsNotify.localImagePath(avatar);
        if (local) { root.show(local, kind, t, b); return; }
        if (!OsNotify.isWebImage(avatar)) { root.show("", kind, t, b); return; }
        if (root.fetched[avatar]) { root.show(root.fetched[avatar], kind, t, b); return; }
        var path = OsNotify.avatarCachePath(root.cacheDir, avatar);
        var f = fetchProc.createObject(root, { url: String(avatar), path: path, kind: kind, title: t, body: b,
            command: ["curl", "-sfL", "--max-time", "4", "--max-filesize", "2000000", "--create-dirs",
                      "-o", path, "--", String(avatar)] });
        if (!f) { root.show("", kind, t, b); return; }
        f.running = true;
    }

    function show(image, kind, title, body) {
        var wait = root.waiting < root.maxWaiting;
        var args = OsNotify.notifySendArgs({ title: title, body: body, icon: image || root.iconPath(kind),
                                             actionLabel: I18n.tr("Mở Nutsty", "Open Nutsty"), wait: wait });
        if (!wait) { Quickshell.execDetached(args); return; }
        var p = waitingProc.createObject(root, { command: args });
        if (!p) return;
        root.waiting++;
        p.running = true;
    }

    Component {
        id: fetchProc
        Process {
            id: fetch
            property string url: ""
            property string path: ""
            property string kind: ""
            property string title: ""
            property string body: ""
            onExited: (code, status) => {
                if (code === 0) {
                    var m = root.fetched; m[fetch.url] = fetch.path; root.fetched = m;
                    root.show(fetch.path, fetch.kind, fetch.title, fetch.body);
                } else {
                    root.show("", fetch.kind, fetch.title, fetch.body);
                }
                Qt.callLater(function() { fetch.destroy(); });
            }
        }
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
