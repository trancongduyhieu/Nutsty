/**
 * Nutsty Global Friends Relay - Cloudflare Worker
 * Fully Serverless Backend on Cloudflare Edge + D1 SQLite
 */

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Requested-With, X-User-Id",
    },
  });
}

function errorResponse(message, status = 400, extra = {}) {
  return jsonResponse({ success: false, error: message, ...extra }, status);
}

function normalizeTag(username, discriminator) {
  return `${username.trim()}#${String(discriminator).padStart(4, "0")}`;
}

async function authenticateUser(db, userId, secretKey) {
  if (!userId || !secretKey) return null;
  const user = await db
    .prepare("SELECT * FROM nutsty_users WHERE id = ? AND secret_key = ?")
    .bind(userId, secretKey)
    .first();
  return user || null;
}

// A socket is only a hint to poll /api/social/tick. It never carries event data.
async function wakeUserSocket(env, userId, body = "wake") {
  if (!env.SOCIAL_SOCKETS || !userId) return;
  try {
    const id = env.SOCIAL_SOCKETS.idFromName(String(userId));
    await env.SOCIAL_SOCKETS.get(id).fetch("https://socket-hub/wake", { method: "POST", body });
  } catch (err) {
    // The durable queue is authoritative; a disconnected/failed hint must not fail event delivery.
    console.warn("social socket wake failed", err);
  }
}

function socketCredentials(request) {
  const userId = request.headers.get("X-User-Id") || "";
  const authorization = request.headers.get("Authorization") || "";
  const match = authorization.match(/^Bearer\s+(.+)$/i);
  return { userId, secretKey: match ? match[1] : "" };
}

// Friends' notes and presence plus the caller's own note (GET /api/notes and /api/social/tick).
async function buildNotesFeed(db, caller, userId) {
  const now = Date.now();

  // 1. Fetch caller's active note
  const myNoteRow = await db
    .prepare("SELECT * FROM nutsty_notes WHERE user_id = ? AND expires_at > ?")
    .bind(userId, now)
    .first();

  let myNote = null;
  if (myNoteRow) {
    let parsedTrack = null;
    try {
      parsedTrack = myNoteRow.track ? JSON.parse(myNoteRow.track) : null;
    } catch (_) {}
    let myNp = myNoteRow.now_playing || caller.now_playing || "";
    try {
      if (typeof myNp === "string" && myNp.trim().startsWith("{")) {
        myNp = JSON.parse(myNp);
      }
    } catch (_) {}
    const noteAccent = (parsedTrack && parsedTrack.accent_color)
      || (myNp && typeof myNp === "object" && myNp.accent_color)
      || "";
    myNote = {
      id: myNoteRow.id,
      user_id: myNoteRow.user_id,
      user_email: myNoteRow.tag.toLowerCase(),
      tag: myNoteRow.tag,
      user_name: myNoteRow.username,
      avatar_url: myNoteRow.avatar_url,
      note_text: myNoteRow.note_text,
      track: parsedTrack,
      now_playing: myNp,
      accent_color: noteAccent,
      created_at: new Date(myNoteRow.created_at).toISOString(),
      expires_at: new Date(myNoteRow.expires_at).toISOString(),
      _expires_ts: myNoteRow.expires_at / 1000,
    };
  }

  // 2. Fetch accepted friends and their notes
  const friendsWithNotes = await db
    .prepare(
      `SELECT u.id as user_id, u.username, u.discriminator, u.tag, u.avatar_url, u.now_playing, u.last_active_at,
              n.id as note_id, n.note_text, n.track as note_track, n.created_at as note_created_at, n.expires_at as note_expires_at
       FROM nutsty_friendships f
       JOIN nutsty_users u ON u.id = CASE WHEN f.user_id_1 = ? THEN f.user_id_2 ELSE f.user_id_1 END
       LEFT JOIN nutsty_notes n ON n.user_id = u.id AND n.expires_at > ?
       WHERE (f.user_id_1 = ? OR f.user_id_2 = ?) AND f.status = 'accepted'
       ORDER BY u.last_active_at DESC`
    )
    .bind(userId, now, userId, userId)
    .all();

  const ONLINE_THRESHOLD_MS = 25000;
  const notesList = (friendsWithNotes.results || []).map((row) => {
    let trk = null;
    if (row.note_track) {
      try {
        trk = JSON.parse(row.note_track);
      } catch (_) {}
    }
    const isOnline = (now - (row.last_active_at || 0)) < ONLINE_THRESHOLD_MS;
    let npVal = "";
    if (isOnline && row.now_playing) {
      try {
        if (typeof row.now_playing === "string" && row.now_playing.trim().startsWith("{")) {
          npVal = JSON.parse(row.now_playing);
        } else {
          npVal = row.now_playing;
        }
      } catch (_) {
        npVal = row.now_playing;
      }
    }
    return {
      user_id: row.user_id,
      user_email: row.tag ? row.tag.toLowerCase() : "",
      user_name: row.username,
      avatar_url: row.avatar_url || "",
      tag: row.tag,
      note_text: row.note_text || "",
      track: trk,
      created_at: row.note_created_at ? new Date(row.note_created_at).toISOString() : 0,
      is_friend: true,
      is_online: isOnline,
      last_active_at: row.last_active_at || 0,
      now_playing: npVal,
    };
  });

  return { notes: notesList, my_note: myNote };
}

// ── Account sync (playlists, liked songs, plays, listening progress) ──────────
// One row per item per account. Last write wins on updated_at; `seq` is a per-account change
// counter that devices pull from (`since`). Deleted items stay as tombstones so other devices
// learn about the delete instead of pushing the item back.
const SYNC_KINDS = new Set(["playlist", "favorite", "liked", "play", "progress", "device"]);
const SYNC_MAX_ITEMS = 100;
const SYNC_MAX_ITEM_BYTES = 1_500_000; // D1 caps a value at 2 MB
const SYNC_PULL_LIMIT = 200;
const SYNC_MAX_FUTURE_MS = 5 * 60 * 1000; // a device clock running ahead must not win forever
const LINK_CODE_TTL_MS = 10 * 60 * 1000;
const LINK_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // no 0/O, 1/I/L

let syncSchemaReady = false;

async function ensureSyncSchema(db) {
  if (syncSchemaReady) return;
  await db.batch([
    db.prepare(
      `CREATE TABLE IF NOT EXISTS nutsty_sync_items (
         user_id TEXT NOT NULL, kind TEXT NOT NULL, item_id TEXT NOT NULL,
         data TEXT NOT NULL DEFAULT '', deleted INTEGER NOT NULL DEFAULT 0,
         updated_at INTEGER NOT NULL, device_id TEXT NOT NULL DEFAULT '', seq INTEGER NOT NULL,
         PRIMARY KEY (user_id, kind, item_id)) WITHOUT ROWID`
    ),
    db.prepare("CREATE INDEX IF NOT EXISTS idx_sync_user_seq ON nutsty_sync_items(user_id, seq)"),
    db.prepare(
      `CREATE TABLE IF NOT EXISTS nutsty_link_codes (
         code TEXT PRIMARY KEY, user_id TEXT NOT NULL, expires_at INTEGER NOT NULL, created_at INTEGER NOT NULL)`
    ),
  ]);
  syncSchemaReady = true;
}

function newLinkCode() {
  const bytes = new Uint8Array(6);
  crypto.getRandomValues(bytes);
  let out = "";
  for (const b of bytes) out += LINK_CODE_ALPHABET[b % LINK_CODE_ALPHABET.length];
  return out;
}

function cleanLinkCode(raw) {
  return String(raw || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
}

async function findAvailableDiscriminator(db, username, preferred = null) {
  const cleanUsername = username.trim();
  if (preferred && /^\d{4}$/.test(preferred)) {
    const candidateTag = normalizeTag(cleanUsername, preferred);
    const existing = await db
      .prepare("SELECT id FROM nutsty_users WHERE tag = ?")
      .bind(candidateTag)
      .first();
    if (!existing) return preferred;
  }

  for (let attempt = 0; attempt < 25; attempt++) {
    const randomNum = String(Math.floor(1000 + Math.random() * 9000));
    const candidateTag = normalizeTag(cleanUsername, randomNum);
    const existing = await db
      .prepare("SELECT id FROM nutsty_users WHERE tag = ?")
      .bind(candidateTag)
      .first();
    if (!existing) return randomNum;
  }

  // Fallback sequential search
  for (let i = 1; i <= 9999; i++) {
    const padNum = String(i).padStart(4, "0");
    const candidateTag = normalizeTag(cleanUsername, padNum);
    const existing = await db
      .prepare("SELECT id FROM nutsty_users WHERE tag = ?")
      .bind(candidateTag)
      .first();
    if (!existing) return padNum;
  }

  return null;
}

async function consolidateDuplicateUserAccounts(db, keepUserId, username, avatarUrl) {
  if (!keepUserId) return;
  const cleanName = (username || "").trim();
  const isGenericName = !cleanName || ["user", "nutsty user", "khách", "guest"].includes(cleanName.toLowerCase());
  if (isGenericName) return;

  // Only abandoned accounts: one that synced data, or was active in the last 30 days, may be
  // another device of a real user (two laptops with the same name used to delete each other).
  await ensureSyncSchema(db);
  const staleBefore = Date.now() - 30 * 24 * 3600 * 1000;
  const res = await db
    .prepare(
      `SELECT id FROM nutsty_users u WHERE id != ? AND LOWER(username) = LOWER(?) AND last_active_at < ?
         AND NOT EXISTS (SELECT 1 FROM nutsty_sync_items s WHERE s.user_id = u.id)`
    )
    .bind(keepUserId, cleanName, staleBefore)
    .all();
  const staleRows = res.results || [];

  for (const r of staleRows) {
    const oldId = r.id;
    if (!oldId || oldId === keepUserId) continue;

    // Migrate friendships from oldId -> keepUserId
    const fRows = await db
      .prepare("SELECT * FROM nutsty_friendships WHERE user_id_1 = ? OR user_id_2 = ?")
      .bind(oldId, oldId)
      .all();
    for (const f of fRows.results || []) {
      const peerId = f.user_id_1 === oldId ? f.user_id_2 : f.user_id_1;
      if (!peerId || peerId === keepUserId) continue;
      const u1 = keepUserId < peerId ? keepUserId : peerId;
      const u2 = keepUserId < peerId ? peerId : keepUserId;
      const initBy = f.initiated_by === oldId ? keepUserId : f.initiated_by;
      await db
        .prepare(
          `INSERT INTO nutsty_friendships (id, user_id_1, user_id_2, status, initiated_by, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(user_id_1, user_id_2) DO UPDATE SET
             status = CASE WHEN nutsty_friendships.status = 'accepted' OR excluded.status = 'accepted' THEN 'accepted' ELSE excluded.status END,
             updated_at = MAX(nutsty_friendships.updated_at, excluded.updated_at)`
        )
        .bind("fr_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16), u1, u2, f.status, initBy, f.created_at, f.updated_at)
        .run();
    }
    await db.prepare("DELETE FROM nutsty_friendships WHERE user_id_1 = ? OR user_id_2 = ?").bind(oldId, oldId).run();
    await db.prepare("DELETE FROM nutsty_notes WHERE user_id = ?").bind(oldId).run();
    await db.prepare("DELETE FROM nutsty_users WHERE id = ?").bind(oldId).run();
  }
}

let _mixtapeSchemaReady = false;
const MIXTAPE_TTL_MS = 7 * 24 * 3600 * 1000;
const MIXTAPE_SIDE_SEC = 30 * 60;
const MIXTAPE_BANDS = ["#deb06c", "#86a6c8", "#c98a7f", "#9fb98a", "#b49ac9", "#e0a15a", "#d07b6a"];

async function ensureMixtapeSchema(db) {
  if (_mixtapeSchemaReady) return;
  await db.batch([
    db.prepare(
      `CREATE TABLE IF NOT EXISTS nutsty_mixtapes (
         id TEXT PRIMARY KEY,
         sender_id TEXT NOT NULL,
         sender_name TEXT NOT NULL,
         sender_tag TEXT DEFAULT '',
         recipient_id TEXT NOT NULL,
         title TEXT NOT NULL,
         band_color TEXT DEFAULT '#deb06c',
         art_idx INTEGER DEFAULT 0,
         tracks_json TEXT NOT NULL,
         status TEXT NOT NULL DEFAULT 'wrapped',
         created_at INTEGER NOT NULL,
         expires_at INTEGER NOT NULL,
         opened_at INTEGER DEFAULT 0
       )`
    ),
    db.prepare(
      "CREATE INDEX IF NOT EXISTS idx_mixtapes_recipient ON nutsty_mixtapes(recipient_id, status, created_at)"
    ),
    db.prepare(
      "CREATE INDEX IF NOT EXISTS idx_mixtapes_sender ON nutsty_mixtapes(sender_id, created_at)"
    ),
  ]);
  _mixtapeSchemaReady = true;
}

export default {
  async fetch(request, env, ctx) {
    if (request.method === "OPTIONS") {
      return new Response(null, {
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Requested-With, X-User-Id",
        },
      });
    }

    const db = env.DB;
    if (!db) {
      return errorResponse("Database binding (DB) not configured", 500);
    }

    const url = new URL(request.url);
    const path = url.pathname;

    if (path === "/api/social/socket" && request.method === "GET") {
      if (!env.SOCIAL_SOCKETS) return errorResponse("Socket notifications unavailable", 404);
      if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
        return errorResponse("WebSocket upgrade required", 426);
      }
      const { userId, secretKey } = socketCredentials(request);
      if (!(await authenticateUser(db, userId, secretKey))) return errorResponse("Unauthorized", 401);
      const id = env.SOCIAL_SOCKETS.idFromName(String(userId));
      return env.SOCIAL_SOCKETS.get(id).fetch(new Request("https://socket-hub/connect", {
        method: "GET", headers: { Upgrade: "websocket",
          "X-Playback-Cues": request.headers.get("X-Playback-Cues") === "1" ? "1" : "0" },
      }));
    }

    try {
      if (path === "/" || path === "/health") {
        return jsonResponse({
          status: "ok",
          service: "Nutsty Global Relay",
          version: "1.0.0",
          time: Date.now(),
        });
      }

      // 1. REGISTER OR RESTORE IDENTITY
      if (path === "/api/users/register" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { username, avatar_url, client_secret, user_id, preferred_discriminator } = body;

        const cleanUsername = (username || "User").trim().slice(0, 32);

        // Restore if secret and user_id match
        if (user_id && client_secret) {
          const existing = await authenticateUser(db, user_id, client_secret);
          if (existing) {
            const now = Date.now();
            await db
              .prepare(
                "UPDATE nutsty_users SET avatar_url = COALESCE(NULLIF(?, ''), avatar_url), last_active_at = ? WHERE id = ?"
              )
              .bind(avatar_url || "", now, user_id)
              .run();

            const refreshed = await db
              .prepare("SELECT id, username, discriminator, tag, avatar_url, now_playing, created_at FROM nutsty_users WHERE id = ?")
              .bind(user_id)
              .first();

            await consolidateDuplicateUserAccounts(db, user_id, refreshed.username, refreshed.avatar_url);

            return jsonResponse({
              success: true,
              user: refreshed,
              secret_key: client_secret,
              restored: true,
            });
          }
        }

        // Generate new user
        const newUserId = "usr_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        const newSecret = crypto.randomUUID().replace(/-/g, "") + crypto.randomUUID().replace(/-/g, "");
        const disc = await findAvailableDiscriminator(db, cleanUsername, preferred_discriminator);
        if (!disc) {
          return errorResponse("All tags for this username are occupied", 409);
        }

        const tag = normalizeTag(cleanUsername, disc);
        const now = Date.now();

        await db
          .prepare(
            `INSERT INTO nutsty_users (id, secret_key, username, discriminator, tag, avatar_url, now_playing, created_at, updated_at, last_active_at)
             VALUES (?, ?, ?, ?, ?, ?, '', ?, ?, ?)`
          )
          .bind(newUserId, newSecret, cleanUsername, disc, tag, avatar_url || "", now, now, now)
          .run();

        await consolidateDuplicateUserAccounts(db, newUserId, cleanUsername, avatar_url || "");

        return jsonResponse({
          success: true,
          user: {
            id: newUserId,
            username: cleanUsername,
            discriminator: disc,
            tag: tag,
            avatar_url: avatar_url || "",
            now_playing: "",
            created_at: now,
          },
          secret_key: newSecret,
          restored: false,
        });
      }

      // 2. UPDATE PROFILE (Change name or discriminator)
      if (path === "/api/users/update_profile" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, new_username, new_discriminator, avatar_url } = body;

        const user = await authenticateUser(db, user_id, secret_key);
        if (!user) return errorResponse("Unauthorized", 401);

        const targetUsername = (new_username !== undefined && new_username !== null ? new_username.trim() : user.username).slice(0, 32);
        if (!targetUsername) return errorResponse("Username cannot be empty", 400);

        let targetDisc = user.discriminator;
        if (new_discriminator !== undefined && new_discriminator !== null) {
          const dStr = String(new_discriminator).padStart(4, "0");
          if (!/^\d{4}$/.test(dStr) || dStr === "0000") {
            return errorResponse("Discriminator must be a 4-digit number between 0001 and 9999", 400);
          }
          targetDisc = dStr;
        }

        const targetTag = normalizeTag(targetUsername, targetDisc);

        if (targetTag !== user.tag) {
          const collision = await db
            .prepare("SELECT id FROM nutsty_users WHERE tag = ? AND id != ?")
            .bind(targetTag, user_id)
            .first();

          if (collision) {
            const suggested = await findAvailableDiscriminator(db, targetUsername);
            return errorResponse("Tag already taken by another user", 409, {
              suggested_discriminator: suggested,
              suggested_tag: suggested ? normalizeTag(targetUsername, suggested) : null,
            });
          }
        }

        const now = Date.now();
        const targetAvatar = avatar_url !== undefined ? avatar_url : user.avatar_url;

        await db
          .prepare(
            `UPDATE nutsty_users 
             SET username = ?, discriminator = ?, tag = ?, avatar_url = ?, updated_at = ?, last_active_at = ? 
             WHERE id = ?`
          )
          .bind(targetUsername, targetDisc, targetTag, targetAvatar, now, now, user_id)
          .run();

        await consolidateDuplicateUserAccounts(db, user_id, targetUsername, targetAvatar);

        const updated = await db
          .prepare("SELECT id, username, discriminator, tag, avatar_url, now_playing, created_at FROM nutsty_users WHERE id = ?")
          .bind(user_id)
          .first();

        return jsonResponse({
          success: true,
          user: updated,
        });
      }

      // 3. SEARCH USERS
      if (path === "/api/users/search" && request.method === "GET") {
        const rawQ = (url.searchParams.get("q") || "").trim();
        const callerUserId = url.searchParams.get("user_id") || "";

        if (!rawQ) {
          return jsonResponse({ results: [] });
        }

        const q = rawQ.replace(/\s+/g, " ");

        let querySql = "";
        let binds = [];

        if (q.includes("#")) {
          const parts = q.split("#");
          const u = parts[0].trim();
          const d = parts[1].trim();
          if (d.length > 0) {
            // Fault-tolerant tag search: matches exact tag, or discriminator if username mistyped, or username
            const padDisc = d.padStart(4, "0");
            querySql = `SELECT id, username, discriminator, tag, avatar_url, now_playing, last_active_at 
                        FROM nutsty_users 
                        WHERE LOWER(tag) LIKE ? 
                           OR discriminator = ?
                           OR discriminator LIKE ?
                           OR (LOWER(username) LIKE ? AND discriminator LIKE ?)
                           OR LOWER(username) LIKE ?
                        ORDER BY 
                          CASE 
                            WHEN LOWER(tag) = ? THEN 1
                            WHEN LOWER(tag) LIKE ? THEN 2
                            WHEN discriminator = ? AND LOWER(username) LIKE ? THEN 3
                            WHEN discriminator = ? THEN 4
                            WHEN LOWER(username) LIKE ? THEN 5
                            ELSE 6
                          END,
                          last_active_at DESC
                        LIMIT 20`;
            binds = [
              `${u.toLowerCase()}#${d}%`,
              padDisc,
              `${d}%`,
              `%${u.toLowerCase()}%`, `${d}%`,
              `%${u.toLowerCase()}%`,
              `${u.toLowerCase()}#${d}`,
              `${u.toLowerCase()}#${d}%`,
              padDisc, `%${u.toLowerCase()}%`,
              padDisc,
              `%${u.toLowerCase()}%`
            ];
          } else {
            querySql = "SELECT id, username, discriminator, tag, avatar_url, now_playing, last_active_at FROM nutsty_users WHERE LOWER(username) LIKE ? ORDER BY last_active_at DESC LIMIT 20";
            binds = [`%${u.toLowerCase()}%`];
          }
        } else if (/^\d{1,4}$/.test(q)) {
          // Searching by discriminator
          const padDisc = q.padStart(4, "0");
          querySql = `SELECT id, username, discriminator, tag, avatar_url, now_playing, last_active_at 
                      FROM nutsty_users 
                      WHERE discriminator = ? OR discriminator LIKE ? OR LOWER(username) LIKE ? 
                      ORDER BY CASE WHEN discriminator = ? THEN 1 ELSE 2 END, last_active_at DESC 
                      LIMIT 20`;
          binds = [padDisc, `${q}%`, `%${q.toLowerCase()}%`, padDisc];
        } else {
          // General search by username or tag
          querySql = `SELECT id, username, discriminator, tag, avatar_url, now_playing, last_active_at 
                      FROM nutsty_users 
                      WHERE LOWER(username) LIKE ? OR LOWER(tag) LIKE ? 
                      ORDER BY CASE WHEN LOWER(username) = ? THEN 1 WHEN LOWER(username) LIKE ? THEN 2 ELSE 3 END, last_active_at DESC 
                      LIMIT 20`;
          binds = [
            `%${q.toLowerCase()}%`,
            `%${q.toLowerCase()}%`,
            q.toLowerCase(),
            `${q.toLowerCase()}%`
          ];
        }

        const stmt = db.prepare(querySql);
        const { results } = await stmt.bind(...binds).all();
        const rawList = results || [];

        // Auto-consolidate duplicate accounts (keep the most recently active row per username/avatar)
        const seenPersons = new Set();
        const list = [];
        for (const item of rawList) {
          const unameLow = (item.username || "").trim().toLowerCase();
          const av = (item.avatar_url || "").trim();
          const pKey = unameLow && !["user", "nutsty user", "khách", "guest"].includes(unameLow) ? `u:${unameLow}` : (av ? `av:${av}` : `id:${item.id}`);
          if (!seenPersons.has(pKey)) {
            seenPersons.add(pKey);
            list.push(item);
            await consolidateDuplicateUserAccounts(db, item.id, item.username, item.avatar_url);
          }
        }

        // Check friendship status if callerUserId is present
        const processed = [];
        for (const item of list) {
          if (callerUserId && item.id === callerUserId) continue; // skip self

          let status = "none";
          let initiatedBy = "";

          if (callerUserId) {
            const u1 = callerUserId < item.id ? callerUserId : item.id;
            const u2 = callerUserId < item.id ? item.id : callerUserId;
            const f = await db
              .prepare("SELECT status, initiated_by FROM nutsty_friendships WHERE user_id_1 = ? AND user_id_2 = ?")
              .bind(u1, u2)
              .first();
            if (f) {
              status = f.status;
              initiatedBy = f.initiated_by;
            }
          }

          processed.push({
            id: item.id,
            username: item.username,
            discriminator: item.discriminator,
            tag: item.tag,
            avatar_url: item.avatar_url,
            now_playing: item.now_playing,
            last_active_at: item.last_active_at,
            friendship_status: status,
            is_friend: status === "accepted",
            initiated_by: initiatedBy,
          });
        }

        return jsonResponse({ results: processed });
      }

      // 4. SEND FRIEND REQUEST
      if (path === "/api/friends/request" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { from_user_id, secret_key, target_user_id } = body;

        const caller = await authenticateUser(db, from_user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        if (!target_user_id || target_user_id === from_user_id) {
          return errorResponse("Invalid target user", 400);
        }

        const target = await db
          .prepare("SELECT id, username, discriminator, tag, avatar_url FROM nutsty_users WHERE id = ?")
          .bind(target_user_id)
          .first();
        if (!target) return errorResponse("Target user not found", 404);

        const u1 = from_user_id < target_user_id ? from_user_id : target_user_id;
        const u2 = from_user_id < target_user_id ? target_user_id : from_user_id;

        const existing = await db
          .prepare("SELECT * FROM nutsty_friendships WHERE user_id_1 = ? AND user_id_2 = ?")
          .bind(u1, u2)
          .first();

        const now = Date.now();

        if (existing) {
          if (existing.status === "accepted") {
            return jsonResponse({ success: true, message: "Already friends", status: "accepted" });
          }
          if (existing.status === "pending") {
            if (existing.initiated_by === from_user_id) {
              return jsonResponse({ success: true, message: "Friend request already sent", status: "pending" });
            } else {
              // Mutual request auto-accepts
              await db
                .prepare("UPDATE nutsty_friendships SET status = 'accepted', updated_at = ? WHERE id = ?")
                .bind(now, existing.id)
                .run();

              // Send event to target
              const eventId = "evt_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
              await db
                .prepare(
                  `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
                   VALUES (?, ?, ?, 'friend_accepted', ?, 0, ?)`
                )
                .bind(
                  eventId,
                  target_user_id,
                  from_user_id,
                  JSON.stringify({
                    id: caller.id,
                    username: caller.username,
                    discriminator: caller.discriminator,
                    tag: caller.tag,
                    avatar_url: caller.avatar_url,
                  }),
                  now
                )
                .run();

              return jsonResponse({ success: true, message: "Friend request accepted", status: "accepted" });
            }
          }
        }

        // Create new pending friendship
        const relId = "rel_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        await db
          .prepare(
            `INSERT INTO nutsty_friendships (id, user_id_1, user_id_2, status, initiated_by, created_at, updated_at)
             VALUES (?, ?, ?, 'pending', ?, ?, ?)
             ON CONFLICT(user_id_1, user_id_2) DO UPDATE SET status = 'pending', initiated_by = ?, updated_at = ?`
          )
          .bind(relId, u1, u2, from_user_id, now, now, from_user_id, now)
          .run();

        // Queue event for target user
        const eventId = "evt_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        await db
          .prepare(
            `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
             VALUES (?, ?, ?, 'friend_request', ?, 0, ?)`
          )
          .bind(
            eventId,
            target_user_id,
            from_user_id,
            JSON.stringify({
              id: caller.id,
              username: caller.username,
              discriminator: caller.discriminator,
              tag: caller.tag,
              avatar_url: caller.avatar_url,
            }),
            now
          )
          .run();

        return jsonResponse({
          success: true,
          message: "Friend request sent",
          status: "pending",
        });
      }

      // 5. RESPOND TO FRIEND REQUEST (Accept or Reject)
      if (path === "/api/friends/respond" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, from_user_id, action } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        const u1 = user_id < from_user_id ? user_id : from_user_id;
        const u2 = user_id < from_user_id ? from_user_id : user_id;

        const rel = await db
          .prepare("SELECT * FROM nutsty_friendships WHERE user_id_1 = ? AND user_id_2 = ?")
          .bind(u1, u2)
          .first();

        if (!rel) return errorResponse("No friendship relation found", 404);

        const now = Date.now();

        if (action === "accept") {
          await db
            .prepare("UPDATE nutsty_friendships SET status = 'accepted', updated_at = ? WHERE id = ?")
            .bind(now, rel.id)
            .run();

          // Notify sender
          const eventId = "evt_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
          await db
            .prepare(
              `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
               VALUES (?, ?, ?, 'friend_accepted', ?, 0, ?)`
            )
            .bind(
              eventId,
              from_user_id,
              user_id,
              JSON.stringify({
                id: caller.id,
                username: caller.username,
                discriminator: caller.discriminator,
                tag: caller.tag,
                avatar_url: caller.avatar_url,
              }),
              now
            )
            .run();

          return jsonResponse({ success: true, status: "accepted" });
        } else {
          // Reject: remove relationship
          await db
            .prepare("DELETE FROM nutsty_friendships WHERE id = ?")
            .bind(rel.id)
            .run();

          return jsonResponse({ success: true, status: "rejected" });
        }
      }

      // 6. REMOVE FRIEND
      if (path === "/api/friends/remove" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, target_user_id } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        const u1 = user_id < target_user_id ? user_id : target_user_id;
        const u2 = user_id < target_user_id ? target_user_id : user_id;

        await db
          .prepare("DELETE FROM nutsty_friendships WHERE user_id_1 = ? AND user_id_2 = ?")
          .bind(u1, u2)
          .run();

        const now = Date.now();
        const eventId = "evt_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        await db
          .prepare(
            `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
             VALUES (?, ?, ?, 'friend_removed', ?, 0, ?)`
          )
          .bind(eventId, target_user_id, user_id, JSON.stringify({ user_id }), now)
          .run();

        return jsonResponse({ success: true, message: "Friend removed" });
      }

      // 7. GET FRIENDS & INCOMING REQUESTS
      if (path === "/api/friends" && request.method === "GET") {
        const userId = url.searchParams.get("user_id");
        const secretKey = url.searchParams.get("secret_key");

        const caller = await authenticateUser(db, userId, secretKey);
        if (!caller) return errorResponse("Unauthorized", 401);

        // Fetch accepted friends
        const friendsQuery = await db
          .prepare(
            `SELECT u.id, u.username, u.discriminator, u.tag, u.avatar_url, u.now_playing, u.last_active_at, f.created_at as friendship_created_at
             FROM nutsty_friendships f
             JOIN nutsty_users u ON u.id = CASE WHEN f.user_id_1 = ? THEN f.user_id_2 ELSE f.user_id_1 END
             WHERE (f.user_id_1 = ? OR f.user_id_2 = ?) AND f.status = 'accepted'
             ORDER BY u.last_active_at DESC`
          )
          .bind(userId, userId, userId)
          .all();

        // Fetch incoming pending requests
        const requestsQuery = await db
          .prepare(
            `SELECT u.id, u.username, u.discriminator, u.tag, u.avatar_url, f.created_at as requested_at
             FROM nutsty_friendships f
             JOIN nutsty_users u ON u.id = f.initiated_by
             WHERE (f.user_id_1 = ? OR f.user_id_2 = ?) AND f.status = 'pending' AND f.initiated_by != ?
             ORDER BY f.created_at DESC`
          )
          .bind(userId, userId, userId)
          .all();

        const now = Date.now();
        const ONLINE_THRESHOLD_MS = 25000;
        const processedFriends = (friendsQuery.results || []).map((u) => {
          const isOnline = (now - (u.last_active_at || 0)) < ONLINE_THRESHOLD_MS;
          let npVal = "";
          if (isOnline && u.now_playing) {
            try {
              if (typeof u.now_playing === "string" && u.now_playing.trim().startsWith("{")) {
                npVal = JSON.parse(u.now_playing);
              } else {
                npVal = u.now_playing;
              }
            } catch (_) {
              npVal = u.now_playing;
            }
          }
          return {
            ...u,
            is_online: isOnline,
            now_playing: npVal,
          };
        });

        return jsonResponse({
          success: true,
          friends: processedFriends,
          incoming_requests: requestsQuery.results || [],
        });
      }

      // 8. GET REALTIME EVENTS
      if (path === "/api/events" && request.method === "GET") {
        const userId = url.searchParams.get("user_id");
        const secretKey = url.searchParams.get("secret_key");

        const caller = await authenticateUser(db, userId, secretKey);
        if (!caller) return errorResponse("Unauthorized", 401);

        const events = await db
          .prepare(
            "SELECT id, to_user_id, from_user_id, event_type, payload, created_at FROM nutsty_events WHERE to_user_id = ? AND consumed = 0 ORDER BY created_at ASC LIMIT 100"
          )
          .bind(userId)
          .all();

        const list = events.results || [];
        if (list.length > 0) {
          await db
            .prepare(`UPDATE nutsty_events SET consumed = 1 WHERE id IN (${list.map(() => "?").join(",")})`)
            .bind(...list.map((e) => e.id))
            .run();
        }

        const parsedEvents = list.map((e) => {
          let payloadObj = null;
          try {
            payloadObj = JSON.parse(e.payload);
          } catch (_) {
            payloadObj = e.payload;
          }
          return {
            id: e.id,
            from_user_id: e.from_user_id,
            event_type: e.event_type,
            payload: payloadObj,
            created_at: e.created_at,
          };
        });

        return jsonResponse({ success: true, events: parsedEvents });
      }

      // 9. UPDATE PRESENCE (Now Playing)
      if ((path === "/api/users/presence" || path === "/api/now_playing") && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, now_playing } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        const now = Date.now();
        const nowPlayingStr = typeof now_playing === "object" ? JSON.stringify(now_playing) : String(now_playing || "");

        await db
          .prepare("UPDATE nutsty_users SET now_playing = ?, last_active_at = ? WHERE id = ?")
          .bind(nowPlayingStr, now, user_id)
          .run();

        return jsonResponse({ success: true });
      }

      // 9b. SET OFFLINE (Disconnect signal)
      if (path === "/api/users/offline" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        await db
          .prepare("UPDATE nutsty_users SET now_playing = '', last_active_at = 0 WHERE id = ?")
          .bind(user_id)
          .run();

        return jsonResponse({ success: true, message: "User is now offline" });
      }

      // 10. POST 24H NOTE
      if (path === "/api/notes" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, note_text, track, now_playing } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        const cleanText = (note_text || "").trim().slice(0, 80);
        let trackObj = track;
        if (typeof track === "object" && track !== null) {
          if (!track.title && !track.name && !track.id) {
            trackObj = null;
          }
        } else {
          trackObj = null;
        }

        if (!cleanText && !trackObj) {
          return errorResponse("Either text or track is required", 400);
        }

        const now = Date.now();
        const ttl = 86400 * 1000;
        const expiresAt = now + ttl;
        const noteId = "nte_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        const trackJson = trackObj ? JSON.stringify(trackObj) : "";
        const nowPlayingStr = now_playing ? (typeof now_playing === "object" ? JSON.stringify(now_playing) : String(now_playing)) : "";

        await db
          .prepare(
            `INSERT INTO nutsty_notes (id, user_id, tag, username, avatar_url, note_text, track, now_playing, created_at, expires_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
             ON CONFLICT(user_id) DO UPDATE SET
               tag = excluded.tag,
               username = excluded.username,
               avatar_url = excluded.avatar_url,
               note_text = excluded.note_text,
               track = excluded.track,
               now_playing = excluded.now_playing,
               created_at = excluded.created_at,
               expires_at = excluded.expires_at`
          )
          .bind(noteId, user_id, caller.tag, caller.username, caller.avatar_url || "", cleanText, trackJson, nowPlayingStr, now, expiresAt)
          .run();

        const accentColor = (trackObj && trackObj.accent_color)
          || (now_playing && typeof now_playing === "object" && now_playing.accent_color)
          || (caller.now_playing && typeof caller.now_playing === "object" && caller.now_playing.accent_color)
          || "";

        const savedNote = {
          id: noteId,
          user_id: user_id,
          user_email: caller.tag.toLowerCase(),
          tag: caller.tag,
          user_name: caller.username,
          avatar_url: caller.avatar_url || "",
          note_text: cleanText,
          track: trackObj,
          now_playing: now_playing || caller.now_playing || "",
          accent_color: accentColor,
          created_at: new Date(now).toISOString(),
          expires_at: new Date(expiresAt).toISOString(),
          _expires_ts: expiresAt / 1000,
        };

        return jsonResponse({ success: true, note: savedNote });
      }

      // 11. GET 24H NOTES (Friends & My Note)
      if (path === "/api/notes" && request.method === "GET") {
        const userId = url.searchParams.get("user_id");
        const secretKey = url.searchParams.get("secret_key");

        const caller = await authenticateUser(db, userId, secretKey);
        if (!caller) return errorResponse("Unauthorized", 401);

        const feed = await buildNotesFeed(db, caller, userId);
        return jsonResponse({
          success: true,
          count: feed.notes.length,
          notes: feed.notes,
          my_note: feed.my_note,
        });
      }

      // 12. DELETE 24H NOTE
      if (path === "/api/notes/delete" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        await db.prepare("DELETE FROM nutsty_notes WHERE user_id = ?").bind(user_id).run();
        return jsonResponse({ success: true });
      }

      // 13. POST SOCIAL EVENT (Danmaku, reactions, suggestions)
      if (path === "/api/notes/events" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, event, to_user_id, to_tag, data } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        let targetId = to_user_id;
        if (!targetId && to_tag) {
          const t = await db.prepare("SELECT id FROM nutsty_users WHERE LOWER(tag) = LOWER(?)").bind(to_tag).first();
          if (t) targetId = t.id;
        }

        if (!targetId) return errorResponse("Recipient user_id or tag required", 400);

        // First-audio timing expires quickly. The regular track_change stays durable.
        if (event === "track_ready") {
          if (typeof data?.videoId !== "string" || !/^[A-Za-z0-9_-]{11}$/.test(data.videoId)
              || !Number.isFinite(data.position) || !Number.isFinite(data.relay_ms))
            return errorResponse("Invalid playback cue", 400);
          const cue = JSON.stringify({
            from_id: caller.id, videoId: data.videoId, position: data.position, relay_ms: data.relay_ms,
            title: String(data.title || "").slice(0, 80), artist: String(data.artist || "").slice(0, 60),
          });
          const delivery = wakeUserSocket(env, targetId, cue);
          if (ctx?.waitUntil) ctx.waitUntil(delivery);
          else await delivery;
          return jsonResponse({ success: true });
        }

        const eventId = "evt_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        const now = Date.now();
        const payloadStr = JSON.stringify({
          from_id: caller.id,
          from_name: caller.username,
          from_tag: caller.tag,
          from_avatar: caller.avatar_url || "",
          data: data,
        });

        await db
          .prepare(
            `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
             VALUES (?, ?, ?, ?, ?, 0, ?)`
          )
          .bind(eventId, targetId, user_id, event || "chat_bubble", payloadStr, now)
          .run();

        const track = event === "track_change" ? data?.track : null;
        const vid = track?.videoId;
        const hint = typeof vid === "string" && /^[A-Za-z0-9_-]{11}$/.test(vid)
          ? JSON.stringify({ from_id: caller.id, videoId: vid, opening: true, relay_ms: now,
              title: String(track.title || "").slice(0, 80), artist: String(track.artist || "").slice(0, 60) })
          : "wake";
        const delivery = wakeUserSocket(env, targetId, hint);
        if (ctx?.waitUntil) ctx.waitUntil(delivery);
        else await delivery;

        return jsonResponse({ success: true, event_id: eventId });
      }

      // 13b. SOCIAL TICK: presence + unread events (+ notes feed, + one friend's presence) in one
      // request, so a client polls once instead of three times (free plan: 100k requests a day).
      // Body: { user_id, secret_key, now_playing?, notes?: bool, watch?: friend user_id }.
      // `now_playing` present means "update my presence"; the same value within 10 s skips the write.
      if (path === "/api/social/tick" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key } = body;

        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);

        const now = Date.now();
        if (Object.prototype.hasOwnProperty.call(body, "now_playing")) {
          const np = body.now_playing;
          const npStr = np && typeof np === "object" ? JSON.stringify(np) : String(np || "");
          if (npStr !== (caller.now_playing || "") || now - (caller.last_active_at || 0) > 10000) {
            await db
              .prepare("UPDATE nutsty_users SET now_playing = ?, last_active_at = ? WHERE id = ?")
              .bind(npStr, now, user_id)
              .run();
          }
        }

        const evRows = await db
          .prepare(
            "SELECT id, from_user_id, event_type, payload, created_at FROM nutsty_events WHERE to_user_id = ? AND consumed = 0 ORDER BY created_at ASC LIMIT 100"
          )
          .bind(user_id)
          .all();
        const evList = evRows.results || [];
        if (evList.length > 0) {
          // Mark exactly the rows read: an event sent between the two statements stays for the next tick
          await db
            .prepare(`UPDATE nutsty_events SET consumed = 1 WHERE id IN (${evList.map(() => "?").join(",")})`)
            .bind(...evList.map((e) => e.id))
            .run();
        }
        const events = evList.map((e) => {
          let payloadObj = null;
          try {
            payloadObj = JSON.parse(e.payload);
          } catch (_) {
            payloadObj = e.payload;
          }
          return { id: e.id, from_user_id: e.from_user_id, event_type: e.event_type, payload: payloadObj, created_at: e.created_at };
        });

        const out = { success: true, events, server_time: now };

        if (body.notes) {
          const feed = await buildNotesFeed(db, caller, user_id);
          out.notes = feed.notes;
          out.my_note = feed.my_note;
        }

        if (body.watch) {
          const w = await db
            .prepare(
              `SELECT u.id, u.username, u.tag, u.avatar_url, u.now_playing, u.last_active_at
               FROM nutsty_friendships f
               JOIN nutsty_users u ON u.id = CASE WHEN f.user_id_1 = ? THEN f.user_id_2 ELSE f.user_id_1 END
               WHERE (f.user_id_1 = ? OR f.user_id_2 = ?) AND f.status = 'accepted' AND u.id = ?`
            )
            .bind(user_id, user_id, user_id, body.watch)
            .first();
          if (w) {
            const isOnline = (now - (w.last_active_at || 0)) < 25000;
            let npVal = "";
            if (isOnline && w.now_playing) {
              try {
                npVal = String(w.now_playing).trim().startsWith("{") ? JSON.parse(w.now_playing) : w.now_playing;
              } catch (_) {
                npVal = w.now_playing;
              }
            }
            out.watch = {
              user_id: w.id,
              user_email: w.tag ? w.tag.toLowerCase() : "",
              user_name: w.username,
              avatar_url: w.avatar_url || "",
              tag: w.tag,
              is_friend: true,
              is_online: isOnline,
              last_active_at: w.last_active_at || 0,
              now_playing: npVal,
            };
          }
        }

        return jsonResponse(out);
      }

      // 14. ACCOUNT SYNC: push changed items (last write wins on updated_at)
      if (path === "/api/sync/push" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key, device_id, items } = body;
        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        if (!Array.isArray(items) || items.length === 0) return jsonResponse({ success: true, results: [] });
        if (items.length > SYNC_MAX_ITEMS) return errorResponse("Too many items", 413);
        await ensureSyncSchema(db);

        const now = Date.now();
        const dev = String(device_id || "").slice(0, 64);
        const stmts = [];
        const results = [];
        for (const it of items) {
          const kind = String(it?.kind || "");
          const itemId = String(it?.item_id || "").slice(0, 256);
          const data = typeof it?.data === "string" ? it.data : JSON.stringify(it?.data ?? "");
          let updatedAt = Math.floor(Number(it?.updated_at) || 0);
          if (!SYNC_KINDS.has(kind) || !itemId || updatedAt <= 0) {
            results.push({ kind, item_id: itemId, accepted: false, error: "invalid" });
            continue;
          }
          if (data.length > SYNC_MAX_ITEM_BYTES) {
            results.push({ kind, item_id: itemId, accepted: false, error: "too_large" });
            continue;
          }
          if (updatedAt > now + SYNC_MAX_FUTURE_MS) updatedAt = now;
          results.push({ kind, item_id: itemId, accepted: false, updated_at: updatedAt, _i: stmts.length });
          stmts.push(
            db
              .prepare(
                `INSERT INTO nutsty_sync_items (user_id, kind, item_id, data, deleted, updated_at, device_id, seq)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7,
                         (SELECT COALESCE(MAX(seq), 0) + 1 FROM nutsty_sync_items WHERE user_id = ?1))
                 ON CONFLICT(user_id, kind, item_id) DO UPDATE SET
                   data = excluded.data, deleted = excluded.deleted, updated_at = excluded.updated_at,
                   device_id = excluded.device_id, seq = excluded.seq
                 WHERE excluded.updated_at > nutsty_sync_items.updated_at`
              )
              .bind(user_id, kind, itemId, it?.deleted ? "" : data, it?.deleted ? 1 : 0, updatedAt, dev)
          );
        }
        const out = stmts.length ? await db.batch(stmts) : [];
        for (const r of results) {
          if (r._i !== undefined) {
            r.accepted = (out[r._i]?.meta?.changes || 0) > 0;
            delete r._i;
          }
        }
        const top = await db
          .prepare("SELECT COALESCE(MAX(seq), 0) AS seq FROM nutsty_sync_items WHERE user_id = ?")
          .bind(user_id)
          .first();
        return jsonResponse({ success: true, results, seq: top?.seq || 0 });
      }

      // 15. ACCOUNT SYNC: pull items changed after `since`
      if (path === "/api/sync/pull" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const { user_id, secret_key } = body;
        const caller = await authenticateUser(db, user_id, secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureSyncSchema(db);
        const since = Math.max(0, Math.floor(Number(body.since) || 0));
        const limit = Math.min(SYNC_PULL_LIMIT, Math.max(1, Math.floor(Number(body.limit) || SYNC_PULL_LIMIT)));
        const rows = await db
          .prepare(
            `SELECT kind, item_id, data, deleted, updated_at, device_id, seq FROM nutsty_sync_items
             WHERE user_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?`
          )
          .bind(user_id, since, limit)
          .all();
        const items = rows.results || [];
        const cursor = items.length ? items[items.length - 1].seq : since;
        return jsonResponse({ success: true, items, cursor, has_more: items.length === limit });
      }

      // 16. LINK A DEVICE: the signed-in device makes a short one-time code
      if (path === "/api/devices/link_code" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const caller = await authenticateUser(db, body.user_id, body.secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureSyncSchema(db);
        const now = Date.now();
        await db.prepare("DELETE FROM nutsty_link_codes WHERE user_id = ? OR expires_at < ?").bind(caller.id, now).run();
        let code = "";
        for (let tries = 0; tries < 5 && !code; tries++) {
          const c = newLinkCode();
          const res = await db
            .prepare("INSERT OR IGNORE INTO nutsty_link_codes (code, user_id, expires_at, created_at) VALUES (?, ?, ?, ?)")
            .bind(c, caller.id, now + LINK_CODE_TTL_MS, now)
            .run();
          if ((res.meta?.changes || 0) > 0) code = c;
        }
        if (!code) return errorResponse("Could not create a code", 503);
        return jsonResponse({ success: true, code, expires_at: now + LINK_CODE_TTL_MS });
      }

      // 17. LINK A DEVICE: the new device trades the code for the account's identity
      if (path === "/api/devices/link_claim" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const code = cleanLinkCode(body.code);
        if (code.length !== 6) return errorResponse("invalid_code", 400);
        await ensureSyncSchema(db);
        const now = Date.now();
        const row = await db
          .prepare("SELECT user_id, expires_at FROM nutsty_link_codes WHERE code = ?")
          .bind(code)
          .first();
        if (!row || row.expires_at < now) return errorResponse("invalid_code", 400);
        await db.prepare("DELETE FROM nutsty_link_codes WHERE code = ?").bind(code).run();
        const target = await db.prepare("SELECT * FROM nutsty_users WHERE id = ?").bind(row.user_id).first();
        if (!target) return errorResponse("invalid_code", 400);

        // The new device's own throwaway account goes away when nothing points at it yet
        const old = await authenticateUser(db, body.old_user_id, body.old_secret_key);
        let oldKept = false;
        if (old && old.id !== target.id) {
          const used = await db
            .prepare(
              `SELECT (SELECT COUNT(*) FROM nutsty_friendships WHERE (user_id_1 = ?1 OR user_id_2 = ?1) AND status = 'accepted')
                    + (SELECT COUNT(*) FROM nutsty_notes WHERE user_id = ?1) AS n`
            )
            .bind(old.id)
            .first();
          if (!used?.n) {
            await db.batch([
              db.prepare("DELETE FROM nutsty_friendships WHERE user_id_1 = ?1 OR user_id_2 = ?1").bind(old.id),
              db.prepare("DELETE FROM nutsty_events WHERE to_user_id = ?1 OR from_user_id = ?1").bind(old.id),
              db.prepare("DELETE FROM nutsty_sync_items WHERE user_id = ?1").bind(old.id),
              db.prepare("DELETE FROM nutsty_users WHERE id = ?1").bind(old.id),
            ]);
          } else {
            // Parked: the device keeps its key and comes back on detach. A sync row keeps the account
            // out of consolidateDuplicateUserAccounts, which only removes accounts with no sync data
            oldKept = true;
            await db
              .prepare(
                `INSERT INTO nutsty_sync_items (user_id, kind, item_id, data, deleted, updated_at, device_id, seq)
                 VALUES (?1, 'parked', 'parked', '{}', 0, ?2, '',
                         (SELECT COALESCE(MAX(seq), 0) + 1 FROM nutsty_sync_items WHERE user_id = ?1))
                 ON CONFLICT(user_id, kind, item_id) DO UPDATE SET updated_at = excluded.updated_at`
              )
              .bind(old.id, now)
              .run();
          }
        }
        return jsonResponse({
          success: true,
          user: {
            id: target.id,
            username: target.username,
            discriminator: target.discriminator,
            tag: target.tag,
            avatar_url: target.avatar_url || "",
            created_at: target.created_at,
          },
          secret_key: target.secret_key,
          old_kept: oldKept,
        });
      }

      // 18. MIXTAPE: send a cassette mixtape to 1 or more accepted friends
      if (path === "/api/mixtapes/send" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const caller = await authenticateUser(db, body.user_id, body.secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureMixtapeSchema(db);

        const rawRecipients = Array.isArray(body.recipient_ids)
          ? body.recipient_ids
          : (body.recipient_id ? [body.recipient_id] : []);
        const recipients = [...new Set(rawRecipients.map((r) => String(r || "").trim()).filter((r) => r && r !== caller.id))].slice(0, 12);
        if (recipients.length === 0) return errorResponse("No valid recipients", 400);

        const tracks = Array.isArray(body.tracks) ? body.tracks.slice(0, 10) : [];
        if (tracks.length < 1) return errorResponse("Mixtape needs at least 1 track", 400);

        const cleanTracks = tracks.map((t) => ({
          videoId: String(t.videoId || t.id || "").slice(0, 64),
          path: String(t.path || "").slice(0, 260),
          title: String(t.title || "").slice(0, 120),
          artist: String(t.artist || "").slice(0, 120),
          dur: Math.max(1, Math.min(3600, Math.round(Number(t.dur || t.duration) || 180))),
          clipStart: Math.max(0, Math.round(Number(t.clipStart) || 0)),
          clipEnd: Math.max(0, Math.round(Number(t.clipEnd) || 0)),
          letter: String(t.letter || "").slice(0, 1600),
          pinAt: t.pinAt !== undefined && t.pinAt !== null ? Math.round(Number(t.pinAt)) : -1,
          pinText: String(t.pinText || "").slice(0, 240),
          cover: String(t.cover || t.thumbnail || "").slice(0, 400),
        }));
        // a C60 tape, as the record desk draws it: each clip inside its song, a song at most one
        // side (30 min), the whole tape at most 60 min; the desk never sends more, a direct call could
        let tapeSec = 0;
        for (const t of cleanTracks) {
          if (t.clipEnd > t.dur) t.clipEnd = t.dur;
          if (t.clipStart >= (t.clipEnd || t.dur)) t.clipStart = 0;
          const len = (t.clipEnd || t.dur) - t.clipStart;
          if (len > MIXTAPE_SIDE_SEC) return errorResponse("A song on a mixtape can be at most 30 minutes", 400);
          tapeSec += len;
        }
        if (tapeSec > 2 * MIXTAPE_SIDE_SEC) return errorResponse("A mixtape can be at most 60 minutes", 400);
        const tracksJson = JSON.stringify(cleanTracks);
        if (tracksJson.length > 32768) return errorResponse("Mixtape payload too large", 413);

        const title = String(body.title || "").trim().slice(0, 60) || `Băng từ ${caller.username}`;
        const now = Date.now();
        const expiresAt = now + MIXTAPE_TTL_MS;
        const sentIds = [];

        for (const recId of recipients) {
          const u1 = caller.id < recId ? caller.id : recId;
          const u2 = caller.id < recId ? recId : caller.id;
          const fr = await db
            .prepare("SELECT status FROM nutsty_friendships WHERE user_id_1 = ? AND user_id_2 = ?")
            .bind(u1, u2)
            .first();
          if (!fr || fr.status !== "accepted") continue;

          const mixId = "mx_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
          const artIdx = Math.floor(Math.random() * 12);
          const bandColor = String(body.band_color || MIXTAPE_BANDS[artIdx % MIXTAPE_BANDS.length]).slice(0, 24);
          const evId = "ev_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
          const evPayload = JSON.stringify({
            mixtape_id: mixId,
            title,
            sender_id: caller.id,
            sender_name: caller.username,
            sender_tag: caller.tag,
            band_color: bandColor,
            track_count: cleanTracks.length,
            expires_at: expiresAt,
          });
          await db.batch([
            db.prepare(
              `INSERT INTO nutsty_mixtapes
                 (id, sender_id, sender_name, sender_tag, recipient_id, title, band_color, art_idx, tracks_json, status, created_at, expires_at, opened_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'wrapped', ?, ?, 0)`
            ).bind(mixId, caller.id, caller.username, caller.tag, recId, title, bandColor, artIdx, tracksJson, now, expiresAt),
            db.prepare(
              `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
               VALUES (?, ?, ?, 'mixtape_received', ?, 0, ?)`
            ).bind(evId, recId, caller.id, evPayload, now),
          ]);
          sentIds.push({ id: mixId, recipient_id: recId });
        }

        if (sentIds.length === 0) return errorResponse("No accepted friends among recipients", 403);
        return jsonResponse({ success: true, sent: sentIds, expires_at: expiresAt });
      }

      // 19. MIXTAPE: fetch recipient's inbox (auto-returns expired unopened tapes)
      if (path === "/api/mixtapes/inbox" && request.method === "GET") {
        const userId = url.searchParams.get("user_id") || "";
        const secretKey = url.searchParams.get("secret_key") || "";
        const caller = await authenticateUser(db, userId, secretKey);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureMixtapeSchema(db);

        const now = Date.now();
        const expiredRows = await db
          .prepare("SELECT id, sender_id, title FROM nutsty_mixtapes WHERE recipient_id = ? AND status = 'wrapped' AND expires_at <= ?")
          .bind(caller.id, now)
          .all();
        const expired = expiredRows.results || [];
        if (expired.length > 0) {
          const stmts = [];
          for (const ex of expired) {
            stmts.push(db.prepare("UPDATE nutsty_mixtapes SET status = 'returned' WHERE id = ?").bind(ex.id));
            const evId = "ev_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16);
            stmts.push(
              db.prepare(
                `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
                 VALUES (?, ?, ?, 'mixtape_returned', ?, 0, ?)`
              ).bind(evId, ex.sender_id, caller.id, JSON.stringify({ mixtape_id: ex.id, title: ex.title, recipient_name: caller.username }), now)
            );
          }
          await db.batch(stmts);
        }

        const rows = await db
          .prepare(
            `SELECT id, sender_id, sender_name, sender_tag, title, band_color, art_idx, tracks_json, status, created_at, expires_at, opened_at
             FROM nutsty_mixtapes
             WHERE recipient_id = ? AND status != 'dismissed'
             ORDER BY CASE WHEN status = 'wrapped' THEN 0 WHEN status = 'returned' THEN 1 ELSE 2 END, created_at DESC
             LIMIT 32`
          )
          .bind(caller.id)
          .all();

        const tapes = (rows.results || []).map((r) => {
          let parsedTracks = [];
          try { parsedTracks = JSON.parse(r.tracks_json || "[]"); } catch (_) {}
          const daysLeft = r.status === "wrapped" ? Math.max(0, Math.ceil((r.expires_at - now) / (24 * 3600 * 1000))) : 0;
          return {
            id: r.id,
            sender_id: r.sender_id,
            sender: r.sender_name,
            sender_tag: r.sender_tag || "",
            title: r.title,
            band: r.band_color || "#deb06c",
            art: Number(r.art_idx || 0) % 12,
            tracks: parsedTracks,
            status: r.status,
            isNew: r.status === "wrapped",
            returned: r.status === "returned",
            heard: r.status === "heard",
            daysLeft,
            created_at: r.created_at,
            expires_at: r.expires_at,
            opened_at: r.opened_at || 0,
          };
        });
        const wrapped = tapes.filter((t) => t.isNew);
        return jsonResponse({
          success: true,
          tapes,
          new_count: wrapped.length,
          lead_color: wrapped.length > 0 ? wrapped[0].band : "",
          lead_art: wrapped.length > 0 ? wrapped[0].art : -1,
          lead_sender: wrapped.length > 0 ? (wrapped[0].sender || "") : "",
        });
      }

      // 20. MIXTAPE: the receiver's milestones on a tape. stage "opened": the first song was heard, the
      // cellophane comes off (no longer new, no auto-return), the sender is not told anything yet.
      // stage "finished" (what clients before 3.4.3 send, with no stage): the whole tape was heard,
      // told to the sender once. stage "reply": one line back to the sender after listening.
      if (path === "/api/mixtapes/opened" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const caller = await authenticateUser(db, body.user_id, body.secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureMixtapeSchema(db);
        const mixId = String(body.mixtape_id || "").trim();
        if (!mixId) return errorResponse("Missing mixtape_id", 400);
        const stage = ["opened", "finished", "reply"].includes(body.stage) ? body.stage : "finished";

        const row = await db
          .prepare("SELECT id, sender_id, title, status, opened_at FROM nutsty_mixtapes WHERE id = ? AND recipient_id = ?")
          .bind(mixId, caller.id)
          .first();
        if (!row) return errorResponse("Mixtape not found", 404);

        const now = Date.now();
        const tell = (type, extra) => db.prepare(
          `INSERT INTO nutsty_events (id, to_user_id, from_user_id, event_type, payload, consumed, created_at)
           VALUES (?, ?, ?, ?, ?, 0, ?)`
        ).bind("ev_" + crypto.randomUUID().replace(/-/g, "").slice(0, 16), row.sender_id, caller.id, type,
               JSON.stringify({ mixtape_id: mixId, title: row.title, recipient_name: caller.username, ...extra }), now);

        if (stage === "opened") {
          if (row.status === "wrapped") {
            await db.prepare("UPDATE nutsty_mixtapes SET status = 'opened', opened_at = ? WHERE id = ?").bind(now, mixId).run();
          }
          return jsonResponse({ success: true, status: row.status === "wrapped" ? "opened" : row.status });
        }
        if (stage === "finished") {
          if (row.status === "wrapped" || row.status === "opened") {
            await db.batch([
              db.prepare("UPDATE nutsty_mixtapes SET status = 'heard', opened_at = ? WHERE id = ?").bind(row.opened_at || now, mixId),
              tell("mixtape_finished", {}),
            ]);
          }
          return jsonResponse({ success: true, status: "heard" });
        }
        const text = String(body.text || "").replace(/[\r\n]+/g, " ").trim().slice(0, 240);
        if (!text) return errorResponse("Empty reply", 400);
        if (row.status === "returned" || row.status === "dismissed") return errorResponse("Mixtape is no longer on the shelf", 409);
        await tell("mixtape_reply", { text }).run();
        return jsonResponse({ success: true });
      }

      // 21. MIXTAPE: dismiss a returned-tape slip from the shelf
      if (path === "/api/mixtapes/dismiss" && request.method === "POST") {
        const body = await request.json().catch(() => ({}));
        const caller = await authenticateUser(db, body.user_id, body.secret_key);
        if (!caller) return errorResponse("Unauthorized", 401);
        await ensureMixtapeSchema(db);
        const mixId = String(body.mixtape_id || "").trim();
        if (!mixId) return errorResponse("Missing mixtape_id", 400);
        await db
          .prepare("UPDATE nutsty_mixtapes SET status = 'dismissed' WHERE id = ? AND recipient_id = ?")
          .bind(mixId, caller.id)
          .run();
        return jsonResponse({ success: true });
      }

      return errorResponse("Endpoint not found", 404);
    } catch (err) {
      return errorResponse(err.message || "Internal Server Error", 500);
    }
  },
};

// SQLite-backed Durable Object. Hibernating sockets stay connected without a running Worker.
export class SocialSocketHub {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/wake" && request.method === "POST") {
      const message = await request.text();
      for (const socket of this.ctx.getWebSockets()) {
        try {
          const cues = socket.deserializeAttachment()?.cues;
          socket.send(cues && message ? message : "wake");
        } catch (_) {}
      }
      return new Response(null, { status: 204 });
    }
    if (url.pathname !== "/connect" || request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("Not found", { status: 404 });
    }
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ cues: request.headers.get("X-Playback-Cues") === "1" });
    return new Response(null, { status: 101, webSocket: client });
  }

  // Client messages carry no commands or data; the socket is receive-only.
  webSocketMessage() {}
  webSocketClose() {}
  webSocketError() {}
}
