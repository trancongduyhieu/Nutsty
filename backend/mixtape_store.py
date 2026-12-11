#!/usr/bin/env python3
"""
Nutsty Mixtape Store & Cloud Relay Bridge.
Manages local recording drafts, shelf ordering, first-run coachmark flag,
Cloudflare D1 inbox/send/opened/dismiss proxying, and mpv clip preview commands.
"""
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Any, Dict

try:
    from . import platform_compat as pc
    from .cloud_relay_client import GLOBAL_RELAY_CLIENT, ensure_cloud_identity, resolve_profile_suffix
except (ImportError, ValueError):
    import platform_compat as pc
    from cloud_relay_client import GLOBAL_RELAY_CLIENT, ensure_cloud_identity, resolve_profile_suffix

_IO_LOCK = threading.RLock()


def _state_file(name: str, suffix: str = "") -> Path:
    return Path(pc.get_config_dir()) / f"mixtape_{name}{suffix}.json"


def _read_json(path: Path, default: Any) -> Any:
    with _IO_LOCK:
        if not path.is_file():
            return default
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            return default


def _write_json(path: Path, data: Any) -> None:
    with _IO_LOCK:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(path.suffix + ".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
        os.replace(tmp, path)


def _caller(profile: str = "", user_email: str = "") -> tuple[str, Dict[str, Any]]:
    suffix = resolve_profile_suffix(profile, user_email)
    ident = ensure_cloud_identity(suffix)
    return suffix, ident


def get_local_meta(suffix: str) -> Dict[str, Any]:
    shelf_meta = _read_json(_state_file("shelf", suffix), {"order": [], "first_run_seen": False})
    draft = _read_json(_state_file("draft", suffix), {"name": "", "recipients": [], "tracks": []})
    return {
        "shelf_order": shelf_meta.get("order") or [],
        "first_run_seen": bool(shelf_meta.get("first_run_seen", False)),
        "draft": draft if isinstance(draft, dict) else {"name": "", "recipients": [], "tracks": []},
    }


def save_shelf_meta(suffix: str, order=None, first_run_seen=None) -> Dict[str, Any]:
    path = _state_file("shelf", suffix)
    cur = _read_json(path, {"order": [], "first_run_seen": False})
    if order is not None and isinstance(order, list):
        cur["order"] = [str(x) for x in order[:40]]
    if first_run_seen is not None:
        cur["first_run_seen"] = bool(first_run_seen)
    cur["updated_at"] = int(time.time() * 1000)
    _write_json(path, cur)
    return cur


def save_draft(suffix: str, payload: Dict[str, Any]) -> Dict[str, Any]:
    path = _state_file("draft", suffix)
    draft = {
        "name": str(payload.get("name") or "")[:60],
        "recipients": payload.get("recipients") if isinstance(payload.get("recipients"), list) else [],
        "tracks": payload.get("tracks")[:10] if isinstance(payload.get("tracks"), list) else [],
        "updated_at": int(time.time() * 1000),
    }
    _write_json(path, draft)
    return draft


def _relay_call(suffix: str, ident: Dict[str, Any], fn):
    """Run a relay call and retry once after re-registering if Cloudflare returns 401."""
    res = fn(ident)
    if isinstance(res, dict) and res.get("unauthorized"):
        fresh = ensure_cloud_identity(suffix)
        if fresh.get("user_id") and fresh.get("secret_key"):
            res = fn(fresh)
    return res


def fetch_inbox(profile: str = "", user_email: str = "") -> Dict[str, Any]:
    suffix, ident = _caller(profile, user_email)
    meta = get_local_meta(suffix)
    tapes = []
    new_count = 0
    lead_color = ""
    lead_art = -1
    lead_sender = ""
    relay_ok = False
    if ident.get("user_id") and ident.get("secret_key"):
        try:
            res = _relay_call(
                suffix,
                ident,
                lambda idn: GLOBAL_RELAY_CLIENT.get(
                    "/api/mixtapes/inbox",
                    params={"user_id": idn["user_id"], "secret_key": idn["secret_key"]},
                    timeout=8.0,
                ),
            )
            if isinstance(res, dict) and res.get("success"):
                tapes = res.get("tapes") or []
                new_count = int(res.get("new_count") or 0)
                lead_color = str(res.get("lead_color") or "")
                try:
                    lead_art = int(res.get("lead_art", -1))
                except (TypeError, ValueError):
                    lead_art = -1
                lead_sender = str(res.get("lead_sender") or "")
                relay_ok = True
        except Exception:
            pass
    return {
        "success": True,
        "relay_ok": relay_ok,
        "tapes": tapes,
        "new_count": new_count,
        "lead_color": lead_color,
        "lead_art": lead_art,
        "lead_sender": lead_sender,
        **meta,
    }


def send_mixtape(payload: Dict[str, Any]) -> Dict[str, Any]:
    suffix, ident = _caller(payload.get("profile", ""), payload.get("user_email", ""))
    if not ident.get("user_id") or not ident.get("secret_key"):
        return {"success": False, "error": "Not signed in to Nutsty Social"}
    try:
        res = _relay_call(
            suffix,
            ident,
            lambda idn: GLOBAL_RELAY_CLIENT.post(
                "/api/mixtapes/send",
                {
                    "user_id": idn["user_id"],
                    "secret_key": idn["secret_key"],
                    "recipient_ids": payload.get("recipient_ids") or [],
                    "title": payload.get("title") or "",
                    "band_color": payload.get("band_color") or "",
                    "tracks": payload.get("tracks") or [],
                },
                timeout=12.0,
            ),
        )
        if isinstance(res, dict) and res.get("success"):
            # Clear local draft after successful send
            save_draft(suffix, {"name": "", "recipients": [], "tracks": []})
            return res
        return res if isinstance(res, dict) else {"success": False, "error": "Relay rejected mixtape"}
    except Exception as e:
        return {"success": False, "error": str(e)}


def mark_opened(payload: Dict[str, Any]) -> Dict[str, Any]:
    suffix, ident = _caller(payload.get("profile", ""), payload.get("user_email", ""))
    mix_id = str(payload.get("mixtape_id") or "").strip()
    if not ident.get("user_id") or not ident.get("secret_key") or not mix_id:
        return {"success": False, "error": "Missing parameters"}
    try:
        res = _relay_call(
            suffix,
            ident,
            lambda idn: GLOBAL_RELAY_CLIENT.post(
                "/api/mixtapes/opened",
                {"user_id": idn["user_id"], "secret_key": idn["secret_key"], "mixtape_id": mix_id},
                timeout=8.0,
            ),
        )
        return res if isinstance(res, dict) else {"success": False}
    except Exception as e:
        return {"success": False, "error": str(e)}


def dismiss_slip(payload: Dict[str, Any]) -> Dict[str, Any]:
    suffix, ident = _caller(payload.get("profile", ""), payload.get("user_email", ""))
    mix_id = str(payload.get("mixtape_id") or "").strip()
    if not ident.get("user_id") or not ident.get("secret_key") or not mix_id:
        return {"success": False, "error": "Missing parameters"}
    try:
        res = _relay_call(
            suffix,
            ident,
            lambda idn: GLOBAL_RELAY_CLIENT.post(
                "/api/mixtapes/dismiss",
                {"user_id": idn["user_id"], "secret_key": idn["secret_key"], "mixtape_id": mix_id},
                timeout=8.0,
            ),
        )
        return res if isinstance(res, dict) else {"success": False}
    except Exception as e:
        return {"success": False, "error": str(e)}


def trigger_clip_playback(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Start a trimmed clip on the room's tape deck (player_daemon.py tape_play, mixtape_deck.py):
    tape listening and the record desk's clip / pin previews all play there, never on the main mpv."""
    media = str(payload.get("path") or "").strip()
    vid = str(payload.get("videoId") or "").strip()
    if not media and vid:
        media = f"ytdl://{vid}"
    if not media:
        return {"success": False, "error": "Missing track path or videoId"}
    start_s = max(0.0, float(payload.get("start") or 0.0))
    end_s = max(0.0, float(payload.get("end") or 0.0))
    fade_s = max(0.0, min(5.0, float(payload.get("fade") if payload.get("fade") is not None else 1.5)))
    title = str(payload.get("title") or "")
    artist = str(payload.get("artist") or "")
    daemon_py = Path(pc.APP_ROOT) / "backend" / "player_daemon.py"
    cmd = [
        sys.executable,
        str(daemon_py),
        "tape_play",
        media,
        f"{start_s:.2f}",
        f"{end_s:.2f}",
        f"{fade_s:.2f}",
        title,
        artist,
        str(payload.get("token") or ""),
    ]
    try:
        subprocess.Popen(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            env=os.environ.copy(),
        )
        return {"success": True, "media": media, "start": start_s, "end": end_s, "fade": fade_s}
    except Exception as e:
        return {"success": False, "error": str(e)}


def _lyric_hook(title: str, artist: str) -> str:
    """The line a song is remembered by: the most repeated lyric line of a sensible length (the hook),
    else the longest such line. Read from the lyrics Nutsty already cached while playing it."""
    import glob
    import re
    try:
        try:
            from . import lyrics_helper as lh
        except (ImportError, ValueError):
            import lyrics_helper as lh
        path = lh.get_cache_path(title, artist)
        if not os.path.isfile(path):
            safe_t = lh.sanitize_filename(title)
            hits = glob.glob(os.path.join(glob.escape(lh.CACHE_DIR), "*" + glob.escape(safe_t) + "*.lrc")) if safe_t else []
            if not hits:
                return ""
            path = hits[0]
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            raw = f.read()
    except Exception:
        return ""
    lines = []
    for ln in raw.splitlines():
        if re.match(r"^\[(ar|ti|al|by|offset|length|re|ve):", ln.strip(), re.I):
            continue
        txt = re.sub(r"\[[^\]]*\]|<[^>]*>", "", ln).strip()
        if 16 <= len(txt) <= 64 and not re.search(r"(lyrics|lời bài hát|composer|sáng tác|♪)", txt, re.I):
            lines.append(txt)
    if not lines:
        return ""
    counts = {}
    for t in lines:
        counts[t.lower()] = counts.get(t.lower(), 0) + 1
    best = max(lines, key=lambda t: (counts[t.lower()], min(len(t), 48)))
    return best


def wall_extras() -> Dict[str, Any]:
    """What the room's wall needs beyond the monthly recap: the album played most this month and one
    remembered lyric line from each of the two most played songs."""
    out: Dict[str, Any] = {"album": None, "lyrics": []}
    try:
        try:
            from . import database as db
            from . import playlist_manager as plm
        except (ImportError, ValueError):
            import database as db
            import playlist_manager as plm
        # songs added from a playlist carry the playlist's name as their "album": never count those
        try:
            pl_names = {str(p.get("title") or p.get("name") or "").strip().lower() for p in (plm.load_playlists() or [])}
        except Exception:
            pl_names = set()
        conn = db.get_connection()
        month = "strftime('%Y-%m', timestamp, 'localtime') = strftime('%Y-%m', 'now', 'localtime')"
        rows = conn.execute(f"""
            SELECT lower(album) AS k, MAX(album) AS album, COUNT(*) AS plays,
                   COUNT(DISTINCT lower(title)) AS songs
            FROM playback_events WHERE {month} AND COALESCE(album, '') != ''
            GROUP BY lower(album) HAVING songs >= 3 ORDER BY songs DESC, plays DESC LIMIT 12;
        """).fetchall()
        for r in rows:
            if r["k"].strip() in pl_names:
                continue
            # an album is mostly one artist; a mix of many is a playlist or a compilation of someone's own
            top = conn.execute(f"""
                SELECT artist, COUNT(*) AS n, MAX(cover_url) AS cover FROM playback_events
                WHERE {month} AND lower(album) = ? GROUP BY lower(artist) ORDER BY n DESC LIMIT 1;
            """, (r["k"],)).fetchone()
            if not top or top["n"] < 0.6 * r["plays"]:
                continue
            out["album"] = {"title": r["album"], "artist": top["artist"] or "", "cover": top["cover"] or "",
                            "songs": int(r["songs"]), "plays": int(r["plays"])}
            break
        songs = conn.execute(f"""
            SELECT MAX(title) AS title, MAX(artist) AS artist, COUNT(*) AS n FROM playback_events
            WHERE {month} GROUP BY lower(title) || '|' || lower(COALESCE(artist, '')) ORDER BY n DESC LIMIT 8;
        """).fetchall()
        conn.close()
        for sg in songs:
            line = _lyric_hook(sg["title"] or "", sg["artist"] or "")
            if line:
                out["lyrics"].append({"line": line, "song": sg["title"] or ""})
            if len(out["lyrics"]) >= 2:
                break
    except Exception as e:
        out["error"] = str(e)
    return out


def handle_http_path(handler, method: str, clean_path: str, query_dict=None, req_json=None) -> bool:
    q = query_dict or {}
    body = req_json if isinstance(req_json, dict) else {}
    profile = str(body.get("profile") or (q.get("profile", [""])[0] if isinstance(q, dict) else "") or "")
    email = str(body.get("user_email") or (q.get("user_email", [""])[0] if isinstance(q, dict) else "") or "")

    if method == "GET" and clean_path == "/api/mixtapes/inbox":
        handler._send_json(fetch_inbox(profile, email), 200)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/send":
        res = send_mixtape(body)
        handler._send_json(res, 200 if res.get("success") else 400)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/opened":
        res = mark_opened(body)
        handler._send_json(res, 200 if res.get("success") else 400)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/dismiss":
        res = dismiss_slip(body)
        handler._send_json(res, 200 if res.get("success") else 400)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/draft":
        suffix, _ = _caller(profile, email)
        handler._send_json({"success": True, "draft": save_draft(suffix, body)}, 200)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/shelf":
        suffix, _ = _caller(profile, email)
        meta = save_shelf_meta(suffix, order=body.get("order"), first_run_seen=body.get("first_run_seen"))
        handler._send_json({"success": True, "shelf": meta}, 200)
        return True
    if method == "GET" and clean_path == "/api/mixtapes/wall":
        handler._send_json({"success": True, **wall_extras()}, 200)
        return True
    if clean_path == "/api/mixtapes/deck":
        try:
            from . import mixtape_deck as deck
        except (ImportError, ValueError):
            import mixtape_deck as deck
        if method == "GET":
            handler._send_json({"success": True, "deck": deck.status()}, 200)
            return True
        act = str(body.get("action") or "")
        if act in ("pause", "resume"):
            deck.command(["set_property", "pause", act == "pause"])
        elif act == "stop":
            deck.stop()
        else:
            handler._send_json({"success": False, "error": "unknown action"}, 400)
            return True
        handler._send_json({"success": True}, 200)
        return True
    if method == "POST" and clean_path == "/api/mixtapes/play_clip":
        res = trigger_clip_playback(body)
        handler._send_json(res, 200 if res.get("success") else 400)
        return True
    return False
