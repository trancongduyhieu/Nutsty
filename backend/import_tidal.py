#!/usr/bin/env python3
"""
Read a TIDAL playlist, album or track from its share link, with the TIDAL session the user
signed into in Settings (tidal_source.py). TIDAL has no reading without an account: when no session
is saved the hub answers "tidal_login" and the UI says where to sign in.

Every track is matched on YouTube Music (ISRC first), like Apple Music: a TIDAL playlist plays for
everyone in Listen Along, with or without a TIDAL subscription.

Links: tidal.com/browse/playlist/<uuid>, tidal.com/playlist/<uuid>, listen.tidal.com/album/<id>,
tidal.com/track/<id>, tidal.com/browse/album/<id>/... (the hub follows tidal.link short links).
"""
import re
import sys

URL_RE = re.compile(r"tidal\.com/(?:browse/)?(playlist|album|track|mix)/([A-Za-z0-9-]+)", re.I)
TRACK_RE = re.compile(r"tidal\.com/(?:browse/)?(?:album/[A-Za-z0-9-]+/)?track/([A-Za-z0-9-]+)", re.I)
PAGE = 100
MAX_TRACKS = 5000


class TidalError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "tidal_login" | "not_found" | "empty" | "network" | "unsupported"


def _log(msg):
    sys.stderr.write(f"[import_tidal] {msg}\n")


def parse_link(url):
    s = str(url or "")
    m = TRACK_RE.search(s)
    if m:
        return ("track", m.group(1))
    m = URL_RE.search(s)
    return (m.group(1).lower(), m.group(2)) if m else None


def _session(profile=""):
    try:
        from . import tidal_source as ts
    except (ImportError, ValueError):
        import tidal_source as ts
    with ts.using_profile(profile):
        return ts._get_session()


def _image(obj, size):
    try:
        return obj.image(size) or ""
    except Exception:
        return ""


def track_from_obj(t, album_title="", album_image=""):
    if t is None or not getattr(t, "name", None):
        return None
    album = getattr(t, "album", None)
    artists = [a.name for a in (getattr(t, "artists", None) or []) if getattr(a, "name", None)]
    if not artists and getattr(t, "artist", None) is not None:
        artists = [t.artist.name]
    name = t.name + (f" ({t.version})" if getattr(t, "version", None) else "")
    out = {
        "title": name,
        "artist": ", ".join(artists),
        "album": (album.name if album is not None and getattr(album, "name", None) else album_title),
        "durationMs": int(getattr(t, "duration", 0) or 0) * 1000,
        "image": (_image(album, 640) if album is not None else "") or album_image,
        "needsMatch": True,
        "tidalId": str(getattr(t, "id", "") or ""),
    }
    if getattr(t, "isrc", None):
        out["isrc"] = t.isrc
    return out


def _paged(fetch_page, total):
    rows, offset = [], 0
    while offset < min(total, MAX_TRACKS):
        page = fetch_page(PAGE, offset) or []
        if not page:
            break
        rows.extend(page)
        offset += len(page)
    return rows[:MAX_TRACKS]


def fetch(url, profile="", session=None):
    parsed = parse_link(url)
    if not parsed:
        raise TidalError("invalid_link")
    kind, rid = parsed
    if kind == "mix":
        raise TidalError("unsupported")
    sess = session or _session(profile)
    if sess is None:
        raise TidalError("tidal_login")
    warnings = []
    known = 0
    try:
        if kind == "track":
            t = track_from_obj(sess.track(int(rid)))
            if not t:
                raise TidalError("not_found")
            return {"kind": "track", "title": t["title"], "owner": t["artist"], "image": t["image"],
                    "url": f"https://tidal.com/browse/track/{rid}", "tracks": [t], "warnings": []}
        if kind == "album":
            alb = sess.album(int(rid))
            title = alb.name or "TIDAL"
            image = _image(alb, 1280) or _image(alb, 640)
            owner = alb.artist.name if getattr(alb, "artist", None) else ""
            known = int(getattr(alb, "num_tracks", 0) or 0)
            total = known or MAX_TRACKS
            rows = _paged(lambda limit, offset: alb.tracks(limit=limit, offset=offset), total)
        else:
            pl = sess.playlist(rid)
            title = pl.name or "TIDAL"
            image = _image(pl, 1080) or _image(pl, 750) or _image(pl, 480)
            creator = getattr(pl, "creator", None)
            owner = getattr(creator, "name", "") or ""
            known = int(getattr(pl, "num_tracks", 0) or 0)
            total = known or MAX_TRACKS
            rows = _paged(lambda limit, offset: pl.tracks(limit=limit, offset=offset), total)
    except TidalError:
        raise
    except Exception as e:
        msg = f"{type(e).__name__}: {e}"
        _log(f"{kind} {rid}: {msg}")
        low = msg.lower()
        if "404" in low or "not found" in low or "objectnotfound" in low:
            raise TidalError("not_found", msg)
        if "401" in low or "403" in low:
            raise TidalError("tidal_login", msg)
        raise TidalError("network", msg)
    tracks = [x for x in (track_from_obj(r, album_title=title if kind == "album" else "",
                                         album_image=image if kind == "album" else "") for r in rows) if x]
    if known > MAX_TRACKS or (not known and len(rows) >= MAX_TRACKS):
        warnings.append("truncated")
    elif known and len(rows) < known:
        warnings.append("partial")
    if not tracks:
        raise TidalError("empty")
    return {"kind": kind, "title": title, "owner": owner, "image": image or tracks[0]["image"],
            "url": f"https://tidal.com/browse/{kind}/{rid}", "tracks": tracks, "warnings": warnings}
