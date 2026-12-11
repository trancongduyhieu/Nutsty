import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // NUTSTY_LIBRARY_JSON: set by platform_compat in the MSIX build, whose install folder is read-only
    property string libraryPath: Quickshell.env("NUTSTY_LIBRARY_JSON") ? Quickshell.env("NUTSTY_LIBRARY_JSON")
        : (typeof win !== "undefined" && win.appDir)
        ? (win.appDir + "/library.json")
        : ((Quickshell.env("NUTSTY_APP_DIR") || (Quickshell.env("HOME") + "/Applications/FrostifyLocal")) + "/library.json")

    property var playlists: []
    property var allTracks: []
    signal loaded()

    Timer {
        id: parseDebounceTimer
        interval: 100
        repeat: false
        onTriggered: root.parseLibrary()
    }

    FileView {
        id: libFileView
        path: root.libraryPath
        watchChanges: true
        onLoadedChanged: {
            if (loaded) parseDebounceTimer.restart();
        }
        onFileChanged: {
            libFileView.reload();
            parseDebounceTimer.restart();
        }
        onTextChanged: {
            parseDebounceTimer.restart();
        }
    }

    function reload() {
        libFileView.reload();
        parseDebounceTimer.restart();
    }

    function parseLibrary() {
        var raw = libFileView.text();
        if (!raw || raw.trim() === "") return;
        try {
            var parsed = JSON.parse(raw);
            var validTracks = [];
            var rawTracks = [];
            if (Array.isArray(parsed)) {
                rawTracks = parsed;
            } else if (parsed && typeof parsed === "object") {
                if (parsed.playlists) root.playlists = parsed.playlists;
                if (parsed.tracks) rawTracks = parsed.tracks;
            }

            var dlMgr = (typeof downloadManager !== "undefined" && downloadManager) ? downloadManager : null;

            validTracks = rawTracks.filter(function(t) {
                if (!t || !t.path) return false;
                var p = String(t.path);

                // Filter out any track marked as deleted
                if (dlMgr) {
                    if (dlMgr.isPathDeleted && dlMgr.isPathDeleted(p)) return false;
                    if (t.videoId && dlMgr.isIdDeleted && dlMgr.isIdDeleted(t.videoId)) return false;
                    var tName = t.title || t.name || "";
                    if (dlMgr.isTitleDeleted && dlMgr.isTitleDeleted(tName)) return false;
                }

                if (p.startsWith("ytdl://") || p.startsWith("http:") || p.startsWith("https:")) return true;
                if (Qt.platform.os === "windows" && p.startsWith("/home/")) return false;
                if (Qt.platform.os === "linux" && (p.indexOf(":\\") !== -1 || p.startsWith("C:/") || p.startsWith("c:/"))) return false;
                return true;
            });

            root.allTracks = validTracks;
            console.log("LibraryLoader successfully loaded tracks count:", root.allTracks.length);
            root.loaded();
        } catch(e) {
            console.log("Failed to parse library:", e);
        }
    }

    Component.onCompleted: {
        root.parseLibrary();
    }
}
