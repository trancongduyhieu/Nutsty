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
