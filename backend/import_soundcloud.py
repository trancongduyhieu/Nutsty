#!/usr/bin/env python3
"""
Read a SoundCloud set (playlist / album) or a single track from its share link.

The api-v2 SoundCloud's own website uses, through yt-dlp's SoundCloud extractor: yt-dlp finds the
client id the website hands every visitor, keeps it in its cache and reads it again on a 401, so
this module does not scrape anything itself (same idea as Mochy's SoundCloudLink.kt).

A set only sends its first few tracks whole, the rest are ids: those are looked up 50 at a time
(the lookup answers in any order, so the set's order is put back).

Playback (user decision 2026-12-15: play from SoundCloud):
  policy ALLOW / MONETIZE  -> kept as a SoundCloud stream (path = the track's page, mpv's ytdl hook)
  policy SNIP              -> SoundCloud only serves a 30 s preview (Go+): marked needsMatch, the
                              hub finds the full song on YouTube Music (full length + ISRC kept)
  BLOCK / not streamable   -> needsMatch too
  private, no secret token -> needsMatch (the page link alone would not play)
"""
import re
import sys

SET_RE = re.compile(r"soundcloud\.com/([^/?#\s]+)/sets/([^/?#\s]+)(?:/(s-[A-Za-z0-9_-]+))?", re.I)
TRACK_RE = re.compile(r"soundcloud\.com/([^/?#\s]+)/([^/?#\s]+)(?:/(s-[A-Za-z0-9_-]+))?", re.I)
# first path parts that are SoundCloud pages, not users
_RESERVED = {"discover", "search", "you", "stream", "upload", "charts", "pages", "settings", "messages",
             "notifications", "people", "stations", "tags", "terms-of-use", "jobs", "imprint", "pro", "mobile"}
# second path parts that are a user's sub pages, not tracks
_USER_PAGES = {"sets", "likes", "tracks", "albums", "reposts", "followers", "following", "popular-tracks",
               "comments", "spotlight", "toptracks"}
TRACK_BATCH = 50
MAX_TRACKS = 5000
PLAYABLE_POLICIES = {"ALLOW", "MONETIZE"}


class SoundCloudError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "not_found" | "private" | "empty" | "network" | "unsupported"


def _log(msg):
    sys.stderr.write(f"[import_soundcloud] {msg}\n")


def parse_link(url):
    """-> ("set" | "track", canonical page url) or None."""
    text = str(url or "").strip()
    m = SET_RE.search(text)
    if m:
        page = f"https://soundcloud.com/{m.group(1)}/sets/{m.group(2)}"
        return "set", page + (f"/{m.group(3)}" if m.group(3) else "")
    m = TRACK_RE.search(text)
    if m and m.group(1).lower() not in _RESERVED and m.group(2).lower() not in _USER_PAGES:
        page = f"https://soundcloud.com/{m.group(1)}/{m.group(2)}"
        return "track", page + (f"/{m.group(3)}" if m.group(3) else "")
    return None


def artwork(url, fallback=""):
    url = url or fallback or ""
    return re.sub(r"-(mini|tiny|small|badge|t67x67|large|t300x300|crop)\.(jpg|png)$", r"-t500x500.\2", url)


def to_track(t, album=None, playlist_secret=None):
    """One api-v2 track -> the import track shape (see import_hub)."""
    pub = t.get("publisher_metadata") or {}
    user = t.get("user") or {}
    title = (t.get("title") or "").strip()
    artist = (pub.get("artist") or user.get("username") or "").strip()
    policy = str(t.get("policy") or "ALLOW").upper()
    full_ms = int(t.get("full_duration") or t.get("duration") or 0)
    page = t.get("permalink_url") or ""
    secret = t.get("secret_token") or (playlist_secret if t.get("sharing") == "private" else None)
    if t.get("sharing") == "private" and page:
        page = f"{page}/{secret}" if secret else ""
    reason = ""
    if not t.get("streamable", True) or policy == "BLOCK":
        reason = "blocked"
    elif policy not in PLAYABLE_POLICIES:
        reason = "preview_only"   # SNIP: SoundCloud serves a 30 s clip
    elif not page:
        reason = "private"
    out = {
        "title": title,
        "artist": artist,
        "album": pub.get("album_title") or album or "",
        "durationMs": full_ms,
        "image": artwork(t.get("artwork_url"), user.get("avatar_url")),
        "isrc": pub.get("isrc") or "",
        "scId": str(t.get("id") or ""),
        "scUrl": t.get("permalink_url") or "",
    }
    if reason:
        out["needsMatch"] = True
        out["scReason"] = reason
    else:
        out["path"] = page
    return out


def _extractor():
    import yt_dlp
    ydl = yt_dlp.YoutubeDL({"quiet": True, "no_warnings": True, "socket_timeout": 15})
    ie = ydl.get_info_extractor("SoundcloudSet")
    ie.initialize()   # loads or fetches the client id
    return ydl, ie


def _call(ie, url, query=None):
    try:
        return ie._call_api(url, None, query=query or {}, headers=getattr(ie, "_HEADERS", {}))
    except Exception as e:
        status = getattr(getattr(e, "cause", None), "status", None)
        if status == 404:
            raise SoundCloudError("not_found", str(e))
        if status in (401, 403):
            raise SoundCloudError("private", str(e))
        raise SoundCloudError("network", str(e))


def _fill_stubs(ie, entries, playlist_id=None, secret=None):
    """Tracks SoundCloud sent as ids only -> whole tracks, in the set's order."""
    full = {str(t.get("id")): t for t in entries if isinstance(t, dict) and t.get("title")}
    missing = [str(t.get("id")) for t in entries if isinstance(t, dict) and t.get("id") and not t.get("title")]
    base = getattr(ie, "_API_V2_BASE", "https://api-v2.soundcloud.com/")
    for i in range(0, len(missing), TRACK_BATCH):
        ids = missing[i:i + TRACK_BATCH]
        query = {"ids": ",".join(ids)}
        if playlist_id:
            query["playlistId"] = str(playlist_id)
        if secret:
            query["playlistSecretToken"] = secret
        got = _call(ie, base + "tracks", query) or []
        for t in got if isinstance(got, list) else []:
            if isinstance(t, dict) and t.get("id"):
                full[str(t["id"])] = t
    # a removed or blocked track never comes back from the lookup: it is left out
    return [full[str(t.get("id"))] for t in entries if isinstance(t, dict) and str(t.get("id")) in full]


def fetch(url):
    """-> {"source": "soundcloud", "kind", "title", "owner", "image", "url", "tracks": [...], "warnings": []}"""
    parsed = parse_link(url)
    if not parsed:
        raise SoundCloudError("invalid_link")
    kind, page = parsed
    try:
        _ydl, ie = _extractor()
    except SoundCloudError:
        raise
    except Exception as e:
        _log(f"extractor: {type(e).__name__}: {e}")
        raise SoundCloudError("network", str(e))
    resolve = ie._resolv_url(page) if hasattr(ie, "_resolv_url") else \
        "https://api-v2.soundcloud.com/resolve?url=" + page
    info = _call(ie, resolve)
    if not isinstance(info, dict) or info.get("errors"):
        raise SoundCloudError("not_found")

    rkind = info.get("kind")
    if rkind == "track":
        track = to_track(info)
        if not track["title"]:
            raise SoundCloudError("empty")
        return {"source": "soundcloud", "kind": "track", "title": track["title"], "owner": track["artist"],
                "image": track["image"], "url": info.get("permalink_url") or page, "tracks": [track], "warnings": []}
    if rkind != "playlist":
        raise SoundCloudError("unsupported")

    secret = page.rsplit("/", 1)[-1] if "/s-" in page else None
    entries = (info.get("tracks") or [])[:MAX_TRACKS]
    full = _fill_stubs(ie, entries, info.get("id"), secret)
    is_album = bool(info.get("is_album")) or str(info.get("set_type") or "") in ("album", "ep", "single")
    name = (info.get("title") or "").strip() or "SoundCloud"
    tracks = [to_track(t, album=name if is_album else None, playlist_secret=secret) for t in full]
    tracks = [t for t in tracks if t["title"]]
    if not tracks:
        raise SoundCloudError("empty")
    warnings = []
    if len(tracks) < len(info.get("tracks") or []):
        warnings.append("some_unavailable")
    if int(info.get("track_count") or 0) > MAX_TRACKS:
        warnings.append("truncated")
    first_art = next((t["image"] for t in tracks if t.get("image")), "")
    return {
        "source": "soundcloud",
        "kind": "album" if is_album else "playlist",
        "title": name,
        "owner": ((info.get("user") or {}).get("username") or "").strip(),
        "image": artwork(info.get("artwork_url")) or first_art,
        "url": info.get("permalink_url") or page,
        "tracks": tracks,
        "warnings": warnings,
    }
