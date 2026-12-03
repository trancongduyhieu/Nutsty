// node scripts/test_os_notify.cjs
const fs = require("fs");
const path = require("path");
const assert = require("assert");
const src = fs.readFileSync(path.join(__dirname, "../components/os_notify.js"), "utf8").replace(".pragma library", "");
const N = new Function(src + "; return { shouldPost, clip, notifySendArgs, isOpenAction, niriWindowIdFor, localImagePath, isWebImage, avatarCachePath };")();

// only when the window is not in front
assert.strictEqual(N.shouldPost(true), false);
assert.strictEqual(N.shouldPost(false), true);

// title and body always come after "--", so a message starting with "-" is never read as a flag
let a = N.notifySendArgs({ title: "-An", body: "--help", icon: "/x/chat.svg", actionLabel: "Mở Nutsty", wait: true });
assert.deepStrictEqual(a.slice(0, 5), ["notify-send", "-a", "Nutsty", "-i", "/x/chat.svg"]);
assert.ok(a.indexOf("--wait") > 0);
assert.ok(a.indexOf("--action=default=Mở Nutsty") > 0);
assert.deepStrictEqual(a.slice(-3), ["--", "-An", "--help"]);
// without waiting there is nothing to click
a = N.notifySendArgs({ title: "An", body: "hi", icon: "/x/chat.svg", actionLabel: "Open", wait: false });
assert.strictEqual(a.indexOf("--wait"), -1);
assert.ok(!a.some(s => s.indexOf("--action") === 0));
// no icon: no -i
a = N.notifySendArgs({ title: "An", body: "hi", icon: "", actionLabel: "Open", wait: false });
assert.strictEqual(a.indexOf("-i"), -1);

// long messages are cut
assert.strictEqual(N.clip("a".repeat(250), 200).length, 200);
assert.ok(N.clip("a".repeat(250), 200).endsWith("…"));
assert.strictEqual(N.clip("short", 200), "short");
assert.strictEqual(N.clip(null, 200), "");

// clicking the notification body prints "default"
assert.strictEqual(N.isOpenAction("default\n"), true);
assert.strictEqual(N.isOpenAction(""), false);
assert.strictEqual(N.isOpenAction("closed"), false);

// find the Nutsty window in `niri msg -j windows`
assert.strictEqual(N.niriWindowIdFor('[{"id":3,"title":"Claude"},{"id":17,"title":"Nutsty"}]', "Nutsty"), 17);
assert.strictEqual(N.niriWindowIdFor('[{"id":3,"title":"Claude"}]', "Nutsty"), -1);
assert.strictEqual(N.niriWindowIdFor("not json", "Nutsty"), -1);

// sender avatar
assert.strictEqual(N.localImagePath("file:///home/u/a%20b.png"), "/home/u/a b.png");
assert.strictEqual(N.localImagePath("/tmp/a.png"), "/tmp/a.png");
assert.strictEqual(N.localImagePath("https://x/a.png"), "");
assert.strictEqual(N.localImagePath(""), "");
assert.strictEqual(N.isWebImage("https://lh3.googleusercontent.com/a"), true);
assert.strictEqual(N.isWebImage("data:image/png;base64,xx"), false);
const c1 = N.avatarCachePath("/c", "https://x/a.png");
assert.ok(c1.startsWith("/c/notify-avatars/"));
assert.strictEqual(c1, N.avatarCachePath("/c", "https://x/a.png"));
assert.notStrictEqual(c1, N.avatarCachePath("/c", "https://x/b.png"));

console.log("ok");
