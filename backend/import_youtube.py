#!/usr/bin/env python3
"""
Read a YouTube / YouTube Music playlist, album or single video from its share link.

Nothing needs matching: every item already has a videoId, so the hub keeps it as it is
(path ytdl://<id>, the same as songs found in Nutsty's own search). Read with ytmusicapi through
the app's client (ytmusic_auth), which also sees the user's own unlisted playlists when signed in.

Links:
  music.youtube.com/playlist?list=PL..   youtube.com/playlist?list=..   watch?v=..&list=..
  music.youtube.com/browse/MPREb_..      (album)       music.youtube.com/browse/VL..  (playlist)
  youtube.com/watch?v=..  youtu.be/..  music.youtube.com/watch?v=..  youtube.com/shorts/..  (one video)
Radio / mix lists (RD.., except RDCLAK.. curated playlists) change on every visit and never end:
refused as "unsupported". So are Liked (LL) and Watch later (WL), which only their owner can read.
"""
import os
import re
import sys
import urllib.parse

VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
MAX_TRACKS = 5000


class YouTubeError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "not_found" | "empty" | "network" | "unsupported"


def _log(msg):
    sys.stderr.write(f"[import_youtube] {msg}\n")


def is_youtube(url):
    try:
        host = (urllib.parse.urlsplit(str(url or "").strip()).hostname or "").lower().rstrip(".")
    except ValueError:
        return False
    return bool(host) and any(host == d or host.endswith("." + d) for d in ("youtube.com", "youtu.be"))


def parse_link(url):
    """-> ("playlist", id) | ("album", browseId) | ("video", videoId) | ("radio", id) | None."""
    text = str(url or "").strip()
    if not is_youtube(text):
        return None
    parts = urllib.parse.urlsplit(text)
    query = urllib.parse.parse_qs(parts.query)
    path = parts.path.strip("/")
    if path.startswith("browse/"):
        bid = path.split("/", 1)[1]
        if bid.startswith("MPREb_"):
            return "album", bid
        if bid.startswith("VL") and len(bid) > 4:
            return "playlist", bid[2:]
        return None
    lst = (query.get("list") or [""])[0]
    if lst:
        # RDCLAK.. are YouTube Music's own curated playlists (fixed lists), other RD.. are radios
        if (lst.startswith("RD") and not lst.startswith("RDCLAK")) or lst.startswith("UL") or lst in ("LL", "WL"):
            return "radio", lst
        return "playlist", lst
    if parts.netloc.lower().endswith("youtu.be"):
        vid = path.split("/")[0]
    elif path.startswith("shorts/") or path.startswith("live/"):
        vid = path.split("/")[1] if "/" in path else ""
    else:
        vid = (query.get("v") or [""])[0]
    return ("video", vid) if VIDEO_ID_RE.match(vid or "") else None


def _client(profile=""):
    try:
        from . import ytmusic_auth
    except (ImportError, ValueError):
        import ytmusic_auth
    p = (profile or "").strip().lower()
    if p == ytmusic_auth.PROFILE_NAME:
        return ytmusic_auth.get_ytmusic_client()
    if p in (".", "..") or any(s and s in p for s in ("/", "\\", os.sep, os.altsep)):
        raise YouTubeError("invalid_profile")
    suffix = f"_{p}" if p else ""
    auth_file = os.path.join(os.path.dirname(ytmusic_auth.AUTH_FILE), f"ytmusic_auth{suffix}.json")
    return ytmusic_auth._build_ytmusic_client(ytmusic_auth.create_resilient_session(), auth_file=auth_file)


def _best_thumb(thumbs):
    thumbs = [t for t in (thumbs or []) if isinstance(t, dict) and t.get("url")]
    if not thumbs:
        return ""
    url = thumbs[-1]["url"]
    # googleusercontent covers scale by their suffix; ytimg ones are already the largest listed
    return re.sub(r"=w\d+-h\d+.*", "=w1200-h1200-l90-rj", url)


def _artists(item):
    names = [a.get("name", "") for a in (item.get("artists") or []) if isinstance(a, dict) and a.get("name")]
    if names:
        return ", ".join(names)
    author = item.get("author")
    if isinstance(author, dict):
        return author.get("name", "")
    return str(author or "")


def track_from_item(item, album_name="", album_image=""):
    """A ytmusicapi playlist / album row -> hub track, or None when it cannot play."""
    if not isinstance(item, dict):
        return None
    vid = item.get("videoId")
    if not vid or item.get("isAvailable") is False:
        return None
    album = item.get("album")
    album_title = album.get("name", "") if isinstance(album, dict) else str(album or album_name or "")
    sec = item.get("duration_seconds")
    if sec is None and isinstance(item.get("duration"), str):
        try:
            nums = [int(x) for x in item["duration"].split(":")]
            sec = 0
            for n in nums:
                sec = sec * 60 + n
        except ValueError:
            sec = 0
    image = _best_thumb(item.get("thumbnails")) or album_image or f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"
    return {
        "title": (item.get("title") or "").strip(),
        "artist": _artists(item),
        "album": album_title or album_name,
        "durationMs": int(sec or 0) * 1000,
        "image": image,
        "path": f"ytdl://{vid}",
        "videoId": vid,
    }


def _fail(e):
    msg = str(e).lower()
    if any(k in msg for k in ("timed out", "connection", "resolve", "network", "temporarily")):
        return YouTubeError("network", str(e))
    return YouTubeError("not_found", str(e))


def fetch(url, client=None, profile=""):
    parsed = parse_link(url)
    if not parsed:
        raise YouTubeError("invalid_link")
    kind, rid = parsed
    if kind == "radio":
        raise YouTubeError("unsupported")
    yt = client or _client(profile)
    warnings = []
    try:
        if kind == "video":
            info = yt.get_song(rid) or {}
            vd = info.get("videoDetails") or {}
            if not vd.get("videoId"):
                raise YouTubeError("not_found")
            t = track_from_item({
                "videoId": vd["videoId"], "title": vd.get("title", ""), "author": vd.get("author", ""),
                "duration_seconds": int(vd.get("lengthSeconds") or 0),
                "thumbnails": (vd.get("thumbnail") or {}).get("thumbnails"),
            })
            return {"kind": "track", "title": t["title"], "owner": t["artist"], "image": t["image"],
                    "url": f"https://music.youtube.com/watch?v={rid}", "tracks": [t], "warnings": []}
        if kind == "album":
            alb = yt.get_album(rid) or {}
            image = _best_thumb(alb.get("thumbnails"))
            title = alb.get("title") or ""
            rows = alb.get("tracks") or []
            owner = ", ".join(a.get("name", "") for a in alb.get("artists") or [] if isinstance(a, dict))
            page = f"https://music.youtube.com/browse/{rid}"
        else:
            pl = yt.get_playlist(rid, limit=MAX_TRACKS) or {}
            image = _best_thumb(pl.get("thumbnails"))
            title = pl.get("title") or ""
            rows = pl.get("tracks") or []
            author = pl.get("author")
            owner = author.get("name", "") if isinstance(author, dict) else str(author or "")
            page = f"https://music.youtube.com/playlist?list={rid}"
    except YouTubeError:
        raise
    except Exception as e:
        _log(f"{kind} {rid}: {type(e).__name__}: {e}")
        raise _fail(e)
    tracks = []
    for row in rows[:MAX_TRACKS]:
        t = track_from_item(row, album_name=title if kind == "album" else "", album_image=image if kind == "album" else "")
        if t:
            tracks.append(t)
    if len(tracks) < len(rows):
        warnings.append("some_unavailable")
    if len(rows) >= MAX_TRACKS:
        warnings.append("truncated")
    if not tracks:
        raise YouTubeError("empty")
    return {"kind": kind, "title": title or "YouTube", "owner": owner, "image": image or tracks[0]["image"],
            "url": page, "tracks": tracks, "warnings": warnings}
