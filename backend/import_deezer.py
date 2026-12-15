#!/usr/bin/env python3
"""
Read a Deezer playlist, album or song from its share link, through Deezer's public API
(api.deezer.com, no key, no sign-in; same as Mochy's LinkImporter.fetchDeezer).

Playlist rows carry the ISRC, album rows do not (the matcher then goes by title, artist and length).
Every track is matched on YouTube Music: nothing plays from Deezer.
Short links (link.deezer.com, deezer.page.link) are followed by the hub before this module runs.
"""
import json
import re
import sys
import urllib.error
import urllib.request

try:
    from . import platform_compat as pc
except (ImportError, ValueError):
    import platform_compat as pc

API = "https://api.deezer.com"
URL_RE = re.compile(r"deezer\.com/(?:[a-z]{2}(?:-[a-z]{2})?/)?(playlist|album|track)/(\d+)", re.I)
PAGE = 100
MAX_TRACKS = 5000
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"


class DeezerError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "not_found" | "private" | "empty" | "network"


def _log(msg):
    sys.stderr.write(f"[import_deezer] {msg}\n")


def parse_link(url):
    m = URL_RE.search(str(url or ""))
    return (m.group(1).lower(), m.group(2)) if m else None


def _get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=15, context=pc.get_ssl_context()) as r:
            data = json.loads(r.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError as e:
        raise DeezerError("not_found" if e.code == 404 else "network", str(e))
    except Exception as e:
        raise DeezerError("network", str(e))
    err = data.get("error") if isinstance(data, dict) else None
    if err:
        # code 800 "no data": removed, or a private playlist (Deezer answers both the same way)
        raise DeezerError("not_found", str(err))
    return data


def track_from_api(t, album_title="", album_image=""):
    if not isinstance(t, dict) or not t.get("title"):
        return None
    album = t.get("album") or {}
    artist = (t.get("artist") or {}).get("name", "")
    title = t.get("title") or ""
    out = {
        "title": title,
        "artist": artist,
        "album": album.get("title") or album_title,
        "durationMs": int(t.get("duration") or 0) * 1000,
        "image": album.get("cover_xl") or album.get("cover_big") or album_image or "",
        "needsMatch": True,
        "deezerId": str(t.get("id") or ""),
    }
    if t.get("isrc"):
        out["isrc"] = t["isrc"]
    return out


def _all_rows(first_page, next_url):
    rows = list(first_page or [])
    seen = set()
    while next_url and len(rows) < MAX_TRACKS:
        if next_url in seen:
            break
        seen.add(next_url)
        data = _get(next_url) or {}
        page = data.get("data") or []
        if not page:
            break
        rows.extend(page)
        next_url = data.get("next")
    truncated = len(rows) > MAX_TRACKS or (bool(next_url) and len(rows) >= MAX_TRACKS)
    return rows[:MAX_TRACKS], truncated


def fetch(url):
    parsed = parse_link(url)
    if not parsed:
        raise DeezerError("invalid_link")
    kind, rid = parsed
    warnings = []
    if kind == "track":
        t = track_from_api(_get(f"{API}/track/{rid}"))
        if not t:
            raise DeezerError("not_found")
        return {"kind": "track", "title": t["title"], "owner": t["artist"], "image": t["image"],
                "url": f"https://www.deezer.com/track/{rid}", "tracks": [t], "warnings": []}
    obj = _get(f"{API}/{kind}/{rid}")
    title = obj.get("title") or "Deezer"
    image = obj.get("picture_xl") or obj.get("cover_xl") or obj.get("picture_big") or obj.get("cover_big") or ""
    if kind == "playlist":
        owner = (obj.get("creator") or {}).get("name", "")
        first = (obj.get("tracks") or {}).get("data") or []
        total = int(obj.get("nb_tracks") or len(first))
        # the playlist object lists only its first rows: page through /tracks for the rest
        nxt = f"{API}/playlist/{rid}/tracks?index={len(first)}&limit={PAGE}" if total > len(first) else None
        rows, truncated = _all_rows(first, nxt)
        tracks = [x for x in (track_from_api(r) for r in rows) if x]
    else:
        owner = (obj.get("artist") or {}).get("name", "")
        first = (obj.get("tracks") or {}).get("data") or []
        total = int(obj.get("nb_tracks") or len(first))
        nxt = f"{API}/album/{rid}/tracks?index={len(first)}&limit={PAGE}" if total > len(first) else None
        rows, truncated = _all_rows(first, nxt)
        tracks = [x for x in (track_from_api(r, album_title=title, album_image=image) for r in rows) if x]
    if truncated or total > MAX_TRACKS:
        warnings.append("truncated")
    if min(total, MAX_TRACKS) > len(rows) or len(tracks) < len(rows):
        warnings.append("partial")
    if not tracks:
        raise DeezerError("empty")
    return {"kind": kind, "title": title, "owner": owner, "image": image or tracks[0]["image"],
            "url": f"https://www.deezer.com/{kind}/{rid}", "tracks": tracks, "warnings": warnings}
