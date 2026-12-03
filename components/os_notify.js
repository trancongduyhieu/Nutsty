.pragma library

// System notifications for friend events (Listen Along chat, friend requests, listen invites,
// song suggestions) while the Nutsty window is not in front. OsNotifier.qml runs them; this file
// only holds the decisions so node can test them (scripts/test_os_notify.cjs).

var MAX_BODY = 200;

function shouldPost(windowActive) { return !windowActive; }

function clip(text, max) {
    var s = (text === null || text === undefined) ? "" : String(text);
    if (s.length <= max) return s;
    return s.slice(0, max - 1) + "…";
}

// notify-send 0.8: --wait keeps it running until the notification closes and prints the action
// the user picked; "default" is a click on the notification body. "--" keeps a message that
// starts with "-" from being read as a flag.
function notifySendArgs(o) {
    var args = ["notify-send", "-a", "Nutsty"];
    if (o.icon) args.push("-i", o.icon);
    if (o.wait) args.push("--wait", "--action=default=" + o.actionLabel);
    args.push("--", String(o.title || ""), String(o.body || ""));
    return args;
}

function isOpenAction(line) { return String(line || "").trim() === "default"; }

// `niri msg -j windows` -> the id of the window with this title, or -1
function niriWindowIdFor(windowsJson, title) {
    try {
        var list = JSON.parse(windowsJson);
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].title === title) return Number(list[i].id);
        }
    } catch (e) {}
    return -1;
}

// The sender's avatar as a local image notify-send can show: a local file is used as is, a web
// address gets a cache file named by its hash (OsNotifier downloads it there), anything else "".
function localImagePath(url) {
    var u = String(url || "");
    if (u.indexOf("file://") === 0) return decodeURIComponent(u.slice(7));
    if (u.charAt(0) === "/") return u;
    return "";
}

function isWebImage(url) { return /^https?:\/\//.test(String(url || "")); }

function avatarCachePath(cacheDir, url) {
    var h = 5381;
    var s = String(url || "");
    for (var i = 0; i < s.length; i++) h = ((h * 33) ^ s.charCodeAt(i)) >>> 0;
    return cacheDir + "/notify-avatars/" + h.toString(16) + "-" + s.length + ".png";
}
