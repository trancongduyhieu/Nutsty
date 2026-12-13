import assert from "node:assert/strict";
import worker, { SocialSocketHub } from "../src/index.js";

const order = [];
const sockets = [];
const hub = new SocialSocketHub({
  getWebSockets: () => sockets,
  acceptWebSocket: (socket) => sockets.push(socket),
}, {});
const db = {
  prepare(sql) {
    return {
      bind(...args) {
        return {
          first: async () => sql.includes("SELECT * FROM nutsty_users") && args[0] === "usr_target" && args[1] === "secret"
            ? { id: "usr_target", username: "Target", tag: "Target#0001" }
            : null,
          run: async () => { order.push("persisted"); return { success: true }; },
        };
      },
    };
  },
};
const sent = [];
const env = {
  DB: db,
  SOCIAL_SOCKETS: {
    idFromName: (id) => id,
    get: (id) => ({
      fetch: async (input, init) => {
        const url = typeof input === "string" ? input : input.url;
        assert.equal(id, "usr_target");
        if (url.endsWith("/wake")) {
          order.push("wake");
          return hub.fetch(new Request(url, init));
        }
        if (url.endsWith("/connect")) {
          const cues = input.headers.get("X-Playback-Cues") === "1";
          sockets.push({ deserializeAttachment: () => ({ cues }), send: (message) => sent.push(message) });
          return new Response("connected");
        }
        return hub.fetch(new Request(url, init));
      },
    }),
  },
};

globalThis.WebSocketPair = class {
  constructor() { this[0] = { client: true }; this[1] = { send: (message) => sent.push(message) }; }
};
const connected = await worker.fetch(new Request("https://relay/api/social/socket", {
  headers: { Upgrade: "websocket", "X-Playback-Cues": "1", "X-User-Id": "usr_target", Authorization: "Bearer secret" },
    }), env, {});
assert.equal(connected.status, 200);
assert.equal(sockets.length, 1);

const unauthorized = await worker.fetch(new Request("https://relay/api/social/socket", {
  headers: { Upgrade: "websocket", "X-User-Id": "usr_other", Authorization: "Bearer bad" },
}), env, {});
assert.equal(unauthorized.status, 401);

const eventResponse = await worker.fetch(new Request("https://relay/api/notes/events", {
  method: "POST", headers: { "Content-Type": "application/json" },
  body: JSON.stringify({ user_id: "usr_target", secret_key: "secret", to_user_id: "usr_target", event: "chat", data: { private: "must not be pushed" } }),
}), env, {});
assert.equal(eventResponse.status, 200);
assert.deepEqual(order, ["persisted", "wake"]);
assert.deepEqual(sent, ["wake"]);
console.log("ok: authenticated socket receives only a post-persistence wake hint");

const legacy = [];
sockets.push({deserializeAttachment: () => null, send: message => legacy.push(message)});
await worker.fetch(new Request("https://relay/api/notes/events", {
  method: "POST", headers: {"Content-Type": "application/json"},
  body: JSON.stringify({user_id:"usr_target",secret_key:"secret",to_user_id:"usr_target",
    event:"track_ready",data:{videoId:"abcdefghijk",position:0.1,relay_ms:1234,private:"never"}})
}),env,{});
const cue = JSON.parse(sent.at(-1));
assert.equal(cue.from_id, "usr_target");
assert.equal(cue.videoId, "abcdefghijk");
assert.equal(cue.private, undefined);
await worker.fetch(new Request("https://relay/api/notes/events", {
  method: "POST", headers: {"Content-Type": "application/json"},
  body: JSON.stringify({user_id:"usr_target",secret_key:"secret",to_user_id:"usr_target",
    event:"track_change",data:{track:{videoId:"abcdefghijk",path:"private"}}})
}),env,{});
assert.equal(JSON.parse(sent.at(-1)).opening, true);
assert.equal(JSON.parse(sent.at(-1)).path, undefined);
assert.deepEqual(order.slice(-2), ["persisted", "wake"]);
assert.deepEqual(legacy, ["wake", "wake"]);
