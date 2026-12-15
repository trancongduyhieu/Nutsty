#!/usr/bin/env python3
"""
Read an Apple Music playlist, album or song from its share link (music.apple.com).

Two ways, the same as Mochy (LinkImporter.fetchApple + AppleMusicModule.resolveLink):
  1. Catalog API at amp-api.music.apple.com with the developer token the web player ships in its
     main script (music.apple.com/assets/index-*.js). Full track list with pagination and ISRC.
     The token is Apple's, not ours: a grey zone the user accepted (research report, section 8).
     It is cached in the temp dir until it expires, so every worker process reads the script once.
  2. If that fails: the JSON the web page embeds for server-side rendering
     (<script id="serialized-server-data">). No ISRC, and long playlists may list only the first
     part (warning "partial").
Both try the storefront in the link, then us, gb, jp: a link from another country often fails in
the user's own storefront.

Every Apple track needs a match on YouTube Music (import_matcher); nothing is played from Apple.
"""
import base64
import json
import os
import re
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

try:
    from . import platform_compat as pc
except (ImportError, ValueError):
    import platform_compat as pc

URL_RE = re.compile(
    r"(?:music|geo\.music|beta\.music|classical\.music|itunes)\.apple\.com/(?:([a-zA-Z]{2})/)?"
    r"(playlist|album|song)/(?:[^/?#]+/)?(pl\.[A-Za-z0-9._-]+|\d+)", re.I)
SONG_QUERY_RE = re.compile(r"[?&]i=(\d+)")
JWT_RE = re.compile(r"eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+")
SCRIPT_RE = re.compile(r"/assets/index(?:-legacy)?[~-][A-Za-z0-9_-]+\.js")
SSR_RE = re.compile(r'<script[^>]*id="serialized-server-data"[^>]*>(.*?)</script>', re.S)

API = "https://amp-api.music.apple.com"
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
WEB_HEADERS = {"User-Agent": UA, "Origin": "https://music.apple.com", "Referer": "https://music.apple.com/",
               "Accept": "application/json"}
FALLBACK_STOREFRONTS = ("us", "gb", "jp")
MAX_TRACKS = 2500
MAX_PAGES = 50
TOKEN_FILE = os.path.join(tempfile.gettempdir(), "nutsty_apple_web_token.json")

_token_lock = threading.Lock()


class AppleError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "not_found" | "private" | "empty" | "network"


def _log(msg):
    sys.stderr.write(f"[import_apple] {msg}\n")


def parse_link(url):
    """-> (storefront or None, kind "playlist"|"album"|"song", id) or None."""
    text = str(url or "").strip()
    m = URL_RE.search(text)
    if not m:
        return None
    sf = (m.group(1) or "").lower() or None
    kind, rid = m.group(2).lower(), m.group(3)
    song = SONG_QUERY_RE.search(text)
    if kind == "album" and song:   # an album link with ?i= points at one song on it
        return sf, "song", song.group(1)
    return sf, kind, rid


def _http(url, headers=None, timeout=15):
    req = urllib.request.Request(url, headers=headers or {"User-Agent": UA})
    try:
        with urllib.request.urlopen(req, timeout=timeout, context=pc.get_ssl_context()) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, ""
    except Exception as e:
        _log(f"http {type(e).__name__}")
        return 0, ""


def jwt_expiry(token):
    try:
        part = token.split(".")[1]
        payload = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))
        return float(payload.get("exp") or 0)
    except Exception:
        return 0.0


def _load_cached_token(now):
    try:
        with open(TOKEN_FILE, "r", encoding="utf-8") as f:
            tok = json.load(f).get("token") or ""
        return tok if jwt_expiry(tok) > now + 300 else ""
    except Exception:
        return ""


def _save_token(tok):
    try:
        tmp = TOKEN_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"token": tok}, f)
        os.replace(tmp, TOKEN_FILE)
    except Exception:
        pass


def scrape_web_token():
    status, page = _http("https://music.apple.com/us/browse")
    if status != 200:
        return ""
    now = time.time()
    for path in dict.fromkeys(SCRIPT_RE.findall(page)):
        st, js = _http("https://music.apple.com" + path, timeout=20)
        if st != 200:
            continue
        tokens = [t for t in JWT_RE.findall(js) if jwt_expiry(t) > now + 300]
        if tokens:
            return tokens[0]
    return ""


def developer_token(force=False):
    with _token_lock:
        now = time.time()
        if not force:
            tok = _load_cached_token(now)
            if tok:
                return tok
        tok = scrape_web_token()
        if tok:
            _save_token(tok)
        return tok


def artwork_url(template, size=600):
    if not template:
        return ""
    return (template.replace("{w}", str(size)).replace("{h}", str(size))
            .replace("{c}", "bb").replace("{f}", "jpg"))


def track_from_api(item, fallback_album="", fallback_art=""):
    a = item.get("attributes") or {}
    title = (a.get("name") or "").strip()
    if not title:
        return None
    return {
        "title": title,
        "artist": (a.get("artistName") or "").strip(),
        "album": a.get("albumName") or fallback_album or "",
        "durationMs": int(a.get("durationInMillis") or 0),
        "isrc": a.get("isrc") or "",
        "image": artwork_url((a.get("artwork") or {}).get("url")) or fallback_art,
        "appleId": str((a.get("playParams") or {}).get("id") or item.get("id") or ""),
        "needsMatch": True,
    }


class _Api:
    def __init__(self, token):
        self.token = token
        self.refreshed = False

    def get(self, path):
        headers = dict(WEB_HEADERS, Authorization=f"Bearer {self.token}")
        status, body = _http(API + path, headers)
        if status == 401 and not self.refreshed:
            # the web player rotated its token: read it again, once
            self.refreshed = True
            self.token = developer_token(force=True)
            if self.token:
                headers["Authorization"] = f"Bearer {self.token}"
                status, body = _http(API + path, headers)
        if status == 0:
            raise AppleError("network")
        if status != 200:
            return None
        try:
            return json.loads(body)
        except ValueError:
            return None

    def pages(self, rel, first_items, fallback_album="", fallback_art="", warnings=None):
        warn = warnings if warnings is not None else []
        tracks = [t for t in (track_from_api(i, fallback_album, fallback_art) for i in first_items) if t]
        nxt = rel.get("next") if isinstance(rel, dict) else None
        pages = 0
        while nxt and nxt.startswith("/v1/") and pages < MAX_PAGES and len(tracks) < MAX_TRACKS:
            pages += 1
            sep = "&" if "?" in nxt else "?"
            data = self.get(nxt + ("" if "limit=" in nxt else f"{sep}limit=100"))
            if not data:
                break
            tracks += [t for t in (track_from_api(i, fallback_album, fallback_art) for i in data.get("data") or []) if t]
            nxt = data.get("next")
        if len(tracks) > MAX_TRACKS or (nxt and len(tracks) >= MAX_TRACKS):
            warn.append("truncated")
        elif nxt:
            warn.append("partial")
        return tracks[:MAX_TRACKS]


def fetch_api(sf, kind, rid, api):
    if kind == "song":
        data = api.get(f"/v1/catalog/{sf}/songs/{rid}")
        item = ((data or {}).get("data") or [None])[0]
        t = track_from_api(item) if item else None
        if not t:
            return None
        return {"kind": "track", "title": t["title"], "owner": t["artist"], "image": t["image"],
                "url": ((item.get("attributes") or {}).get("url")) or f"https://music.apple.com/{sf}/song/{rid}",
                "tracks": [t], "warnings": []}
    path = "playlists" if kind == "playlist" else "albums"
    data = api.get(f"/v1/catalog/{sf}/{path}/{urllib.parse.quote(rid)}?include=tracks")
    obj = ((data or {}).get("data") or [None])[0]
    if not obj:
        return None
    a = obj.get("attributes") or {}
    name = (a.get("name") or "").strip() or "Apple Music"
    art = artwork_url((a.get("artwork") or {}).get("url"))
    rel = ((obj.get("relationships") or {}).get("tracks")) or {}
    warnings = []
    tracks = api.pages(rel, rel.get("data") or [], fallback_album=name if kind == "album" else "", fallback_art=art,
                       warnings=warnings)
    if not tracks:
        return None
    return {"kind": kind, "title": name, "owner": a.get("curatorName") or a.get("artistName") or "",
            "image": art or tracks[0].get("image", ""), "url": a.get("url") or f"https://music.apple.com/{sf}/{kind}/{rid}",
            "tracks": tracks, "warnings": warnings}


def parse_page(html, kind):
    """The tracks of a music.apple.com page from the JSON it embeds for server-side rendering."""
    m = SSR_RE.search(html or "")
    if not m:
        return None
    try:
        root = json.loads(m.group(1))
    except ValueError:
        return None
    first = root.get("data") if isinstance(root, dict) else root
    page = (first[0] if isinstance(first, list) and first else {}).get("data") or {}
    sections = [s for s in page.get("sections") or [] if isinstance(s, dict)]
    header = next((s for s in sections if s.get("itemKind") in ("containerDetailHeaderLockup", "songDetailHeaderLockup")), None)
    head = ((header or {}).get("items") or [{}])[0] or {}
    name = (head.get("title") or "").strip() or "Apple Music"
    owner_links = head.get("subtitleLinks") or []
    owner = (owner_links[0].get("title") if owner_links and isinstance(owner_links[0], dict) else "") or ""
    cover = artwork_url(((head.get("artwork") or {}).get("dictionary") or {}).get("url"))
    tracks = []
    for s in sections:
        if s.get("itemKind") not in ("trackLockup", "songLockup", "musicTrackLockup"):
            continue
        for it in s.get("items") or []:
            if not isinstance(it, dict) or not it.get("title"):
                continue
            artists = [x.get("title") for x in it.get("subtitleLinks") or [] if isinstance(x, dict) and x.get("title")]
            album = name if kind == "album" else next(
                (x.get("title") for x in it.get("tertiaryLinks") or [] if isinstance(x, dict) and x.get("title")), "")
            art = artwork_url(((it.get("artwork") or {}).get("dictionary") or {}).get("url"))
            tracks.append({
                "title": it["title"].strip(),
                "artist": (it.get("artistName") or ", ".join(artists) or (owner if kind == "album" else "")).strip(),
                "album": album or "",
                "durationMs": int(it.get("duration") or 0),
                "isrc": "",
                "image": art or cover,
                "needsMatch": True,
            })
    if not tracks:
        return None
    warnings = []
    declared = int(head.get("trackCount") or 0)
    if declared > len(tracks):
        warnings.append("partial")
    return {"kind": "track" if kind == "song" else kind, "title": tracks[0]["title"] if kind == "song" else name,
            "owner": owner, "image": cover or tracks[0]["image"], "tracks": tracks, "warnings": warnings}


def fetch(url):
    parsed = parse_link(url)
    if not parsed:
        raise AppleError("invalid_link")
    sf, kind, rid = parsed
    storefronts = list(dict.fromkeys([s for s in (sf,) + FALLBACK_STOREFRONTS if s]))
    network_errors = 0

    token = ""
    try:
        token = developer_token()
    except Exception as e:
        _log(f"token: {type(e).__name__}")
    if token:
        api = _Api(token)
        for s in storefronts:
            try:
                res = fetch_api(s, kind, rid, api)
            except AppleError:
                network_errors += 1
                continue
            if res:
                res.update(source="apple", via="api")
                return res

    for s in storefronts:
        page_url = f"https://music.apple.com/{s}/{kind}/{urllib.parse.quote(rid)}"
        status, html = _http(page_url, {"User-Agent": UA, "Accept": "text/html"})
        if status == 0:
            network_errors += 1
            continue
        if status != 200:
            continue
        res = parse_page(html, kind)
        if res:
            res.update(source="apple", via="page", url=page_url)
            return res
    if network_errors and network_errors >= len(storefronts) * (2 if token else 1):
        raise AppleError("network")
    raise AppleError("not_found")
