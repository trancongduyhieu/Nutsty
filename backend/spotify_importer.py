#!/usr/bin/env python3
"""
Nutsty Spotify Playlist Importer & Audio Resolution Engine
Extracts Spotify playlists and resolves audio streams to YouTube Music for offline/online persistence.
Follows DRY & SSOT principles by reusing lyrics_helper, playlist_manager, and ytmusic_helper.
"""

import os
import sys
import re
import base64
import json
import time
import threading
import uuid
import urllib.request
import urllib.error
import urllib.parse

try:
    from . import lyrics_helper
    from . import playlist_manager
    from . import ytmusic_helper
    from . import platform_compat as pc
except (ImportError, ValueError):
    import lyrics_helper
    import playlist_manager
    import ytmusic_helper
    import platform_compat as pc

pc.configure_windows_ssl()


_RAW_PLAYLIST_ID_RE = re.compile(r"[A-Za-z0-9]{22}")
_PLAYLIST_URI_RE = re.compile(
    r"(?<![A-Za-z0-9:])spotify:(?:user:[^:\s/]+:)?playlist:([A-Za-z0-9]{22})(?![A-Za-z0-9])",
    re.IGNORECASE,
)
_SPOTIFY_URL_CANDIDATE_RE = re.compile(
    r"(?<![A-Za-z0-9.@/=?&%#_~+-])(?:https?://)?(?:[A-Za-z0-9-]+\.)*spotify\.com(?![A-Za-z0-9-])[^\s<>\"'()\[\]{}]*",
    re.IGNORECASE,
)
_SPOTI_FI_RE = re.compile(
    r"(?<![A-Za-z0-9.@/=?&%#_~+-])(?:https?://)?spoti\.fi/[A-Za-z0-9_-]+",
    re.IGNORECASE,
)
_INTL_SEGMENT_RE = re.compile(r"intl-[A-Za-z]{2}(?:[-_][A-Za-z0-9]{2,4})?")
_EMBED_SEGMENTS = ("embed", "embed-legacy")


def _playlist_id_from_spotify_url(candidate):
    candidate = candidate.rstrip(".,;:!?")
    if not re.match(r"https?://", candidate, re.IGNORECASE):
        candidate = "https://" + candidate
    try:
        parts = urllib.parse.urlsplit(candidate)
        host = (parts.hostname or "").lower()
    except ValueError:
        return ""
    if parts.username or parts.password:
        return ""
    if host != "spotify.com" and not host.endswith(".spotify.com"):
        return ""
    segs = [urllib.parse.unquote(s) for s in parts.path.split("/") if s]
    i = 0
    seen_intl = seen_embed = False
    while i < len(segs):
        low = segs[i].lower()
        if not seen_intl and _INTL_SEGMENT_RE.fullmatch(low):
            seen_intl = True
        elif not seen_embed and low in _EMBED_SEGMENTS:
            seen_embed = True
        else:
            break
        i += 1
    if i + 1 < len(segs) and segs[i].lower() == "user":
        i += 2
    if (i + 2 == len(segs) and segs[i].lower() == "playlist"
            and _RAW_PLAYLIST_ID_RE.fullmatch(segs[i + 1])):
        return segs[i + 1]
    return ""


def _resolve_spotify_short_link(text):
    match = _SPOTI_FI_RE.search(str(text or ""))
    if not match:
        return ""
    link = match.group(0)
    if not re.match(r"https?://", link, re.IGNORECASE):
        link = "https://" + link
    try:
        try:
            from . import import_hub
        except (ImportError, ValueError):
            import import_hub
        resolved = import_hub.resolve_short_link(link)
    except Exception as e:
        sys.stderr.write(f"[spotify_importer] Short link resolve failed: {e}\n")
        return ""
    if not isinstance(resolved, str):
        return ""
    return extract_playlist_id(resolved)


def extract_playlist_id(url_or_id):
    """
    Extracts the 22-character Spotify playlist ID from URLs, URIs, or raw strings.
    Example:
      https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=... -> 37i9dQZF1DXcBWIGoYBM5M
      spotify:playlist:37i9dQZF1DXcBWIGoYBM5M -> 37i9dQZF1DXcBWIGoYBM5M
    """
    if not url_or_id:
        return ""
    text = str(url_or_id).strip()
    if _RAW_PLAYLIST_ID_RE.fullmatch(text):
        return text
    uri = _PLAYLIST_URI_RE.search(text)
    if uri:
        return uri.group(1)
    for m in _SPOTIFY_URL_CANDIDATE_RE.finditer(text):
        pid = _playlist_id_from_spotify_url(m.group(0))
        if pid:
            return pid
    return ""


def parse_duration_to_seconds(val):
    if not val:
        return 0.0
    if isinstance(val, (int, float)):
        return float(val)
    s = str(val).strip()
    parts = s.split(":")
    try:
        if len(parts) == 1:
            return float(parts[0])
        elif len(parts) == 2:
            return int(parts[0]) * 60 + float(parts[1])
        elif len(parts) == 3:
            return int(parts[0]) * 3600 + int(parts[1]) * 60 + float(parts[2])
    except Exception:
        pass
    return 0.0


def normalize_text_tokens(text):
    if not text:
        return set()
    cleaned = re.sub(r"[\(\[\{].*?[\)\]\}]", " ", str(text).lower())
    cleaned = re.sub(r"[^\w\s]", " ", cleaned)
    return {w.strip() for w in cleaned.split() if len(w.strip()) > 1}


def calculate_track_match_score(sp_track, yt_candidate):
    """
    Scores how well a YouTube Music search candidate matches the Spotify track.
    Strictly verifies title token overlap and artist matching to eliminate language/track desync.
    """
    sp_name = str(sp_track.get("name") or sp_track.get("title") or "").strip().lower()
    yt_name = str(yt_candidate.get("title") or yt_candidate.get("name") or "").strip().lower()
    if not sp_name or not yt_name:
        return -1000.0

    sp_tokens = normalize_text_tokens(sp_name)
    yt_tokens = normalize_text_tokens(yt_name)

    title_match = False
    if sp_tokens and yt_tokens:
        overlap = sp_tokens.intersection(yt_tokens)
        overlap_ratio = len(overlap) / max(1, len(sp_tokens))
        if overlap_ratio >= 0.5 or sp_name in yt_name or yt_name in sp_name:
            title_match = True
    elif sp_name in yt_name or yt_name in sp_name:
        title_match = True

    sp_artist = str(sp_track.get("artist") or "").strip().lower().replace("\xa0", " ")
    yt_artist = str(yt_candidate.get("artist") or "").strip().lower().replace("\xa0", " ")
    sp_art_tokens = normalize_text_tokens(sp_artist)
    yt_art_tokens = normalize_text_tokens(yt_artist)

    artist_match = False
    if sp_art_tokens and yt_art_tokens:
        if sp_art_tokens.intersection(yt_art_tokens) or sp_artist in yt_artist or yt_artist in sp_artist:
            artist_match = True
    elif sp_artist and yt_artist and (sp_artist in yt_artist or yt_artist in sp_artist):
        artist_match = True

    # Critical Guard: Reject immediately if NEITHER title nor artist matches
    if not title_match and not artist_match:
        return -1000.0

    # Duration comparison
    sp_sec = int(sp_track.get("duration_ms", 0)) / 1000.0
    if yt_candidate.get("durationMs"):
        yt_sec = float(yt_candidate["durationMs"]) / 1000.0
    else:
        yt_sec = parse_duration_to_seconds(yt_candidate.get("duration", 0))

    delta = abs(sp_sec - yt_sec) if (sp_sec > 0 and yt_sec > 0) else 0.0

    score = 0.0
    if title_match:
        score += 55.0
    if artist_match:
        score += 35.0

    if sp_sec > 0 and yt_sec > 0:
        if delta <= 2.5:
            score += 25.0
        elif delta <= 6.0:
            score += 15.0
        elif delta <= 12.0:
            score -= 10.0
        elif delta <= 25.0:
            score -= 35.0
        else:
            score -= min(70.0, delta * 2.5)

    # Penalize karaoke / instrumental unless requested
    if "karaoke" in yt_name and "karaoke" not in sp_name:
        score -= 50.0
    if "instrumental" in yt_name and "instrumental" not in sp_name:
        score -= 40.0
    if "cover" in yt_name and "cover" not in sp_name:
        score -= 25.0

    return score


PLAYLIST_LIST_TTL_SEC = 6 * 3600


def fetch_user_spotify_playlists(spdc=None, limit=50):
    """
    Fetches the authenticated user's Spotify playlists using the stored or provided sp_dc cookie.
    """
    if not spdc:
        spdc = lyrics_helper.get_spotify_spdc()
    if not spdc:
        return {"success": False, "error": "Chưa có cookie Spotify (sp_dc).", "playlists": []}

    cached_p = os.path.join(pc.get_config_dir(), "spotify_cached_playlists.json")
    if os.path.exists(cached_p):
        try:
            with open(cached_p, "r", encoding="utf-8") as cf:
                cdata = json.load(cf)
            # {"fetchedAt", "playlists"}; the old bare-list format counts as expired
            if (isinstance(cdata, dict) and cdata.get("playlists")
                    and time.time() - float(cdata.get("fetchedAt") or 0) < PLAYLIST_LIST_TTL_SEC):
                return {"success": True, "playlists": cdata["playlists"]}
        except Exception:
            pass

    token = lyrics_helper.get_spotify_access_token(spdc)
    if not token:
        return {"success": False, "error": "Cookie Spotify đã hết hạn hoặc không hợp lệ.", "playlists": []}

    url = f"https://api.spotify.com/v1/me/playlists?limit={min(limit, 50)}"
    req = urllib.request.Request(url, headers={
        "Authorization": f"Bearer {token}",
        "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
    })

    try:
        with urllib.request.urlopen(req, timeout=10, context=pc.get_ssl_context()) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            items = data.get("items", [])
            playlists = []
            for item in items:
                if not item:
                    continue
                images = item.get("images") or []
                cover_url = images[0].get("url") if images else ""
                playlists.append({
                    "id": item.get("id"),
                    "title": item.get("name"),
                    "description": item.get("description", ""),
                    "image": cover_url,
                    "trackCount": item.get("tracks", {}).get("total", 0),
                    "owner": item.get("owner", {}).get("display_name", "")
                })
            if playlists:
                try:
                    with open(cached_p, "w", encoding="utf-8") as cf:
                        json.dump({"fetchedAt": time.time(), "playlists": playlists}, cf, ensure_ascii=False)
                except Exception:
                    pass
            return {"success": True, "playlists": playlists}
    except Exception as e:
        err_msg = str(e)
        if "429" in err_msg:
            return {
                "success": False,
                "error": "Spotify tạm thời giới hạn tần suất gọi API (HTTP 429). Bạn vẫn có thể dán link playlist trực tiếp vào ô bên trên để chuyển giao ngay.",
                "playlists": []
            }
        return {"success": False, "error": f"Lỗi gọi Spotify API: {err_msg}", "playlists": []}




def _public_playlist_total(pid):
    """Return verified playlist total from public page initialState, else None."""
    try:
        req = urllib.request.Request(
            f"https://open.spotify.com/playlist/{urllib.parse.quote(pid, safe='')}",
            headers={"User-Agent": "Mozilla/5.0"},
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            html = resp.read(3_000_000).decode("utf-8", "replace")
        m = re.search(r'<script[^>]*\bid=["\']initialState["\'][^>]*>([^<]+)</script>', html)
        if not m:
            return None
        raw = m.group(1).strip()
        raw += "=" * (-len(raw) % 4)
        state = json.loads(base64.b64decode(raw).decode("utf-8"))
        total = state["entities"]["items"]["spotify:playlist:" + pid]["content"]["totalCount"]
        if isinstance(total, int) and not isinstance(total, bool) and total >= 0:
            return total
    except Exception as e:
        sys.stderr.write(f"[spotify_importer] Public total unavailable for {pid}: {type(e).__name__}\n")
    return None


def _public_api_tracks(pid, expected_total=None):
    """Fetch all playlist tracks via the Spotify Web API using an operator app token.

    Returns a complete list, or None if no token, on any failure or inconsistency.
    """
    token = (os.environ.get("NUTSTY_SPOTIFY_APP_TOKEN") or "").strip()
    market = (os.environ.get("NUTSTY_SPOTIFY_MARKET") or "VN").strip().upper()
    if (not token or not re.fullmatch(r"[\x21-\x7e]+", token)
            or not isinstance(pid, str) or not re.fullmatch(r"[A-Za-z0-9]{1,64}", pid)
            or not re.fullmatch(r"[A-Z]{2}", market)):
        return None
    if expected_total is not None and (type(expected_total) is not int
                                       or not 0 <= expected_total <= 5000):
        return None

    class _NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None  # never forward credentials to another URL

    def _map(entry):
        if not isinstance(entry, dict) or entry.get("is_local"):
            return None
        tr = entry.get("item")
        if tr is None:
            tr = entry.get("track")
        if not isinstance(tr, dict) or tr.get("type") != "track" or tr.get("is_local"):
            return None
        name, tid, dur = tr.get("name"), tr.get("id"), tr.get("duration_ms")
        artists, album = tr.get("artists"), tr.get("album")
        if not (isinstance(name, str) and name and isinstance(tid, str) and tid
                and type(dur) is int and dur >= 0 and isinstance(album, dict)
                and isinstance(artists, list) and artists):
            return None
        names = [a.get("name") if isinstance(a, dict) else None for a in artists]
        if not all(isinstance(n, str) and n for n in names):
            return None
        album_name = album.get("name") or ""
        imgs = album.get("images")
        image = imgs[0].get("url") if (isinstance(imgs, list) and imgs
                                      and isinstance(imgs[0], dict)) else None
        ext = tr.get("external_ids")
        isrc = ext.get("isrc") if isinstance(ext, dict) else None
        if not isinstance(album_name, str) or not isinstance(image, (str, type(None))) \
                or not isinstance(isrc, (str, type(None))):
            return None
        return {"name": name, "artist": ", ".join(names), "album": album_name,
                "duration_ms": dur, "image": image, "spotifyId": tid, "isrc": isrc}

    opener = urllib.request.build_opener(
        urllib.request.HTTPSHandler(context=pc.get_ssl_context()), _NoRedirect())
    base = "https://api.spotify.com/v1/playlists/%s/items" % pid
    tracks, total, offset, seen = [], None, 0, set()
    while True:
        if offset in seen:
            return None
        seen.add(offset)
        query = urllib.parse.urlencode({"limit": 50, "offset": offset, "market": market})
        req = urllib.request.Request(base + "?" + query, headers={
            "Authorization": "Bearer " + token, "Accept": "application/json"})
        try:
            with opener.open(req, timeout=15) as resp:
                if resp.status != 200 or resp.geturl() != req.full_url:
                    return None
                data = json.loads(resp.read(8_000_000))
        except Exception:
            return None
        if not isinstance(data, dict):
            return None
        items, t, off = data.get("items"), data.get("total"), data.get("offset")
        if (not isinstance(items, list) or len(items) > 50 or type(t) is not int
                or type(off) is not int or off != offset or not 0 <= t <= 5000):
            return None
        if total is None:
            if expected_total is not None and t != expected_total:
                return None
            total = t
        elif t != total:
            return None
        for entry in items:
            track = _map(entry)
            if track is None:
                return None
            tracks.append(track)
        offset += len(items)
        if offset == total:
            break
        if not items or offset > total:
            return None
    return tracks if len(tracks) == total else None


def fetch_spotify_playlist_from_embed(playlist_id):
    """
    Scrapes playlist metadata and tracks from Spotify embed page.
    Requires no OAuth token; may still be rate limited by Spotify.
    """
    pid = extract_playlist_id(playlist_id)
    if not pid:
        return None
    url = f"https://open.spotify.com/embed/playlist/{pid}"
    req = urllib.request.Request(url, headers={
        "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
    })
    try:
        with urllib.request.urlopen(req, timeout=10, context=pc.get_ssl_context()) as r:
            html = r.read().decode("utf-8", errors="ignore")
        m = re.search(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', html)
        if not m:
            return None
        data = json.loads(m.group(1))
        entity = data.get("props", {}).get("pageProps", {}).get("state", {}).get("data", {}).get("entity", {})
        if not entity:
            return None

        tracks = []
        for item in entity.get("trackList", []):
            tracks.append({
                "name": item.get("title", ""),
                "artist": item.get("subtitle", ""),
                "album": entity.get("name", ""),
                "duration_ms": item.get("duration", 0),
                "image": "",
                "isrc": item.get("uri", "")
            })

        cover_sources = entity.get("coverArt", {}).get("sources", [])
        cover_url = cover_sources[0].get("url", "") if cover_sources else ""

        source_total = None
        incomplete = False
        if len(tracks) >= 100:
            source_total = _public_playlist_total(pid)
            incomplete = source_total is None or source_total != len(tracks)

        res = {
            "success": True,
            "id": pid,
            "title": entity.get("name", "Spotify Playlist"),
            "description": entity.get("subtitle", ""),
            "image": cover_url,
            "trackCount": source_total if source_total is not None else len(tracks),
            "availableCount": len(tracks),
            "sourceTotal": source_total,
            "incomplete": incomplete,
            "owner": entity.get("subtitle", ""),
            "tracks": tracks
        }
        return res
    except Exception as e:
        sys.stderr.write(f"[spotify_importer] Embed scrape note for {pid}: {e}\n")
        return None


def fetch_spotify_playlist_from_pathfinder(playlist_id, token=None, spdc=None):
    """
    Fetches Spotify playlist metadata and ALL tracks using Spotify Web Partner Pathfinder GraphQL API.
    Supports automatic pagination beyond 100 tracks; may still be rate limited.
    """
    pid = extract_playlist_id(playlist_id)
    if not pid:
        return None

    if not token:
        if not spdc:
            spdc = lyrics_helper.get_spotify_spdc()
        token = lyrics_helper.get_spotify_access_token(spdc) if spdc else ""

    if not token:
        return None
    client_token = lyrics_helper._spotify_get_client_token()
    if not client_token:
        return None

    headers = {
        "authorization": f"Bearer {token}",
        "client-token": client_token,
        "content-type": "application/json",
        "origin": "https://open.spotify.com",
        "referer": "https://open.spotify.com/",
        "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    }
    sha256 = "7982b11e21535cd2594badc40030b745671b61a1fa66766e569d45e6364f3422"

    tracks = []
    offset = 0
    batch_size = 100
    total_count = None
    title = ""
    description = ""
    cover_url = ""
    owner_name = ""

    while True:
        payload = json.dumps({
            "variables": {
                "uri": f"spotify:playlist:{pid}",
                "offset": offset,
                "limit": batch_size,
                "enableWatchFeedEntrypoint": False
            },
            "operationName": "fetchPlaylist",
            "extensions": {
                "persistedQuery": {
                    "version": 1,
                    "sha256Hash": sha256
                }
            }
        }).encode("utf-8")

        req = urllib.request.Request(
            "https://api-partner.spotify.com/pathfinder/v1/query",
            data=payload,
            headers=headers,
            method="POST"
        )
        try:
            with urllib.request.urlopen(req, timeout=12, context=pc.get_ssl_context()) as resp:
                res = json.loads(resp.read().decode("utf-8"))
            pl = res.get("data", {}).get("playlistV2")
            if not pl:
                break

            if total_count is None:
                title = pl.get("name") or "Spotify Playlist"
                description = pl.get("description") or ""
                images = pl.get("images", {}).get("items", [])
                if images and images[0].get("sources"):
                    cover_url = images[0]["sources"][0].get("url", "")
                owner_name = pl.get("ownerV2", {}).get("data", {}).get("name", "")
                total_count = pl.get("content", {}).get("totalCount", 0)

            items = pl.get("content", {}).get("items", [])
            if not items:
                break

            for itm in items:
                track_data = itm.get("itemV2", {}).get("data") or itm.get("track")
                if not track_data or not track_data.get("name"):
                    continue
                artists_list = []
                for a in track_data.get("artists", {}).get("items", []):
                    art_name = a.get("profile", {}).get("name") or a.get("name")
                    if art_name:
                        artists_list.append(art_name)
                artist_str = ", ".join(artists_list)

                album_data = track_data.get("albumOfTrack") or track_data.get("album", {})
                album_name = album_data.get("name", "") if isinstance(album_data, dict) else ""
                album_sources = album_data.get("coverArt", {}).get("sources", []) if isinstance(album_data, dict) else []
                img_url = album_sources[0].get("url", "") if album_sources else ""
                dur_ms = track_data.get("trackDuration", {}).get("totalMilliseconds") or track_data.get("duration_ms", 0)

                tracks.append({
                    "name": track_data.get("name"),
                    "artist": artist_str,
                    "album": album_name,
                    "duration_ms": dur_ms,
                    "image": img_url,
                    "isrc": track_data.get("uri", "")
                })

            offset += len(items)
            if total_count and offset >= total_count:
                break
            if len(items) < batch_size:
                break
        except Exception as e:
            sys.stderr.write(f"[spotify_importer] Pathfinder fetch error at offset {offset}: {e}\n")
            break

    if tracks:
        return {
            "success": True,
            "id": pid,
            "title": title or "Spotify Playlist",
            "description": description,
            "image": cover_url,
            "trackCount": total_count if (total_count and total_count > len(tracks)) else len(tracks),
            "owner": owner_name,
            "tracks": tracks
        }
    return None


def fetch_spotify_playlist_details(playlist_id, token=None, spdc=None):
    """
    Fetches Spotify playlist metadata (title, description, image, trackCount).
    Tries Pathfinder GraphQL API first (supporting >100 tracks; may be rate limited),
    then falls back to embed scraper, and finally to Web API.
    """
    pid = extract_playlist_id(playlist_id)
    if not pid:
        pid = _resolve_spotify_short_link(playlist_id)
    if not pid:
        return {"success": False, "error": "ID playlist không hợp lệ."}

    # Primary Path: Pathfinder GraphQL API (supports > 100 tracks, auto-paginated)
    pathfinder_res = fetch_spotify_playlist_from_pathfinder(pid, token=token, spdc=spdc)
    if pathfinder_res and pathfinder_res.get("success"):
        return pathfinder_res

    # Secondary Path: Embed scraper (no auth, first 100 tracks; total verified separately)
    embed_res = fetch_spotify_playlist_from_embed(pid)
    if embed_res and embed_res.get("success"):
        if embed_res.get("incomplete"):
            total = embed_res.get("sourceTotal")
            api_tracks = _public_api_tracks(pid, total)
            if api_tracks and (total is None or len(api_tracks) == total):
                embed_res.update({
                    "tracks": api_tracks,
                    "trackCount": len(api_tracks),
                    "availableCount": len(api_tracks),
                    "sourceTotal": len(api_tracks),
                    "incomplete": False,
                })
        return embed_res

    if not token:
        if not spdc:
            spdc = lyrics_helper.get_spotify_spdc()
        token = lyrics_helper.get_spotify_access_token(spdc) if spdc else None

    if not token:
        return {"success": False, "error": "Không có token xác thực Spotify."}

    url = f"https://api.spotify.com/v1/playlists/{pid}"
    req = urllib.request.Request(url, headers={
        "Authorization": f"Bearer {token}",
        "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
    })
    try:
        with urllib.request.urlopen(req, timeout=10, context=pc.get_ssl_context()) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            images = data.get("images") or []
            cover_url = images[0].get("url") if images else ""
            tracks = fetch_spotify_playlist_tracks(pid, token, spdc=spdc)
            return {
                "success": True,
                "id": data.get("id"),
                "title": data.get("name"),
                "description": data.get("description", ""),
                "image": cover_url,
                "trackCount": data.get("tracks", {}).get("total", 0),
                "owner": data.get("owner", {}).get("display_name", ""),
                "tracks": tracks
            }
    except Exception as e:
        return {"success": False, "error": f"Không thể lấy thông tin playlist: {str(e)}"}


def fetch_spotify_playlist_tracks(playlist_id, token=None, spdc=None):
    """
    Fetches all tracks from a Spotify playlist, handling pagination without any 100-track cap.
    """
    pid = extract_playlist_id(playlist_id)
    if not pid:
        return []

    # 1. Try Pathfinder GraphQL (complete paginated tracks > 100)
    pf_res = fetch_spotify_playlist_from_pathfinder(pid, token=token, spdc=spdc)
    if pf_res and pf_res.get("tracks"):
        return pf_res["tracks"]

    # 2. Fallback to embed
    embed_res = fetch_spotify_playlist_from_embed(pid)
    if embed_res and embed_res.get("tracks"):
        return embed_res["tracks"]

    tracks = []
    offset = 0
    limit = 100

    if not token:
        if not spdc:
            spdc = lyrics_helper.get_spotify_spdc()
        token = lyrics_helper.get_spotify_access_token(spdc) if spdc else None

    if not token:
        return tracks

    while True:
        url = f"https://api.spotify.com/v1/playlists/{pid}/tracks?limit={limit}&offset={offset}"
        req = urllib.request.Request(url, headers={
            "Authorization": f"Bearer {token}",
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        })
        try:
            with urllib.request.urlopen(req, timeout=12, context=pc.get_ssl_context()) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                items = data.get("items", [])
                if not items:
                    break

                for item in items:
                    t = item.get("track")
                    if not t or not t.get("name"):
                        continue
                    artists = ", ".join([a.get("name", "") for a in t.get("artists", []) if a.get("name")])
                    album = t.get("album", {})
                    album_images = album.get("images") or []
                    cover_url = album_images[0].get("url") if album_images else ""
                    tracks.append({
                        "name": t.get("name"),
                        "artist": artists,
                        "album": album.get("name", ""),
                        "duration_ms": t.get("duration_ms", 0),
                        "image": cover_url,
                        "isrc": t.get("external_ids", {}).get("isrc", "")
                    })

                offset += len(items)
                if offset >= data.get("total", 0):
                    break
        except Exception as e:
            sys.stderr.write(f"[spotify_importer] Error fetching tracks at offset {offset}: {e}\n")
            break

    return tracks


def match_spotify_track_to_ytmusic(sp_track, strict=False):
    """
    Searches YouTube Music for the best matching videoId corresponding to the Spotify track.
    Uses ytmusic_helper.filter_search and score evaluation. strict: a failed search raises.
    """
    name = sp_track.get("name", "")
    artist = sp_track.get("artist", "").replace("\xa0", " ")
    query = f"{name} {artist}".strip()
    if not query:
        return None

    try:
        search_res = ytmusic_helper.filter_search(query, "songs", limit=5, **({"strict": True} if strict else {}))
        candidates = search_res if isinstance(search_res, list) else (search_res.get("items", []) if isinstance(search_res, dict) else [])
        if not candidates:
            # Fallback to general search without filter
            search_res = ytmusic_helper.filter_search(query, "videos", limit=5, **({"strict": True} if strict else {}))
            candidates = search_res if isinstance(search_res, list) else (search_res.get("items", []) if isinstance(search_res, dict) else [])

        if not candidates:
            return None

        # Score candidates
        best_candidate = None
        best_score = -9999.0
        for cand in candidates:
            score = calculate_track_match_score(sp_track, cand)
            if score > best_score:
                best_score = score
                best_candidate = cand

        if best_candidate and best_score >= 50.0 and best_candidate.get("videoId"):
            vid = best_candidate["videoId"]
            if best_candidate.get("durationMs"):
                cand_dur = int(best_candidate["durationMs"] // 1000)
            else:
                cand_dur = int(parse_duration_to_seconds(best_candidate.get("duration", 0)))
            if not cand_dur:
                cand_dur = int(sp_track.get("duration_ms", 0) // 1000)

            cand_image = best_candidate.get("image") or sp_track.get("image", "")

            return {
                "title": sp_track.get("name") or best_candidate.get("title"),
                "artist": sp_track.get("artist") or best_candidate.get("artist"),
                "album": sp_track.get("album") or best_candidate.get("album", ""),
                "duration": cand_dur,
                "videoId": vid,
                "path": f"ytdl://{vid}",
                "image": cand_image,
                "source": "spotify_import",
                "spotifyId": sp_track.get("spotifyId") or sp_track.get("id") or "",
            }
    except Exception as e:
        if strict:  # sync retries next cycle instead of caching "no match" for 3 days
            raise
        sys.stderr.write(f"[spotify_importer] Track match error for '{query}': {e}\n")

    return None


class SpotifyImportManager:
    """
    Thread-safe background worker manager for importing Spotify playlists.
    Tracks live progress (current, total, percent, current_track, completed, error).
    """
    _instance = None
    _lock = threading.Lock()

    def __new__(cls):
        with cls._lock:
            if cls._instance is None:
                cls._instance = super().__new__(cls)
                cls._instance._init_state()
            return cls._instance

    def _init_state(self):
        self.active = False
        self.cancel_requested = False
        self.playlist_id = ""
        self.playlist_title = ""
        self.playlist_image = ""
        self.current = 0
        self.total = 0
        self.percent = 0
        self.current_track = ""
        self.upcoming_tracks = []
        self.completed = False
        self.error = None
        self.imported_playlist_id = None
        self._thread = None
        self.profile = ""
        self.job_id = ""
        self.saving = False
        self.unmatched = []
        self.imported = 0
        self.reading_guest = False
        self.guest_count = 0

    def get_status(self, profile=None):
        with self._lock:
            if profile is not None and profile != self.profile:
                return {"active": False, "completed": False}
            return {
                "jobId": self.job_id,
                "unmatched": list(self.unmatched),
                "imported": self.imported,
                "active": self.active,
                "playlistId": self.playlist_id,
                "playlistTitle": self.playlist_title,
                "image": self.playlist_image,
                "current": self.current,
                "total": self.total,
                "percent": self.percent,
                "currentTrack": self.current_track,
                "upcomingTracks": list(self.upcoming_tracks),
                "readingGuest": bool(self.reading_guest),
                "guestCount": self.guest_count,
                "completed": self.completed,
                "error": self.error,
                "importedPlaylistId": self.imported_playlist_id
            }

    def cancel(self, job_id=None, profile=None):
        with self._lock:
            if (not self.active or self.saving or (job_id is not None and job_id != self.job_id)
                    or (profile is not None and profile != self.profile)):
                return False
            self.cancel_requested = True
            return True

    def _stop_if_cancelled(self):
        with self._lock:
            if not self.cancel_requested:
                return False
            self.active = False
            self.error = "cancelled"
            return True

    def start_import(self, playlist_id, playlist_title=None, spdc=None, cover_url=None, profile=None,
                     guest_read=False):
        with self._lock:
            if self.active:
                return {"success": False, "error": "busy"}

            pid = extract_playlist_id(playlist_id)
            if not pid:
                return {"success": False, "error": "invalid_link"}

            self.job_id = uuid.uuid4().hex
            self.profile = playlist_manager.PROFILE_NAME if profile is None else profile
            self.unmatched = []
            self.imported = 0
            self.reading_guest = False
            self.guest_count = 0
            self.saving = False
            self.active = True
            self.cancel_requested = False
            self.playlist_id = pid
            self.playlist_title = playlist_title or "Spotify Playlist"
            self.playlist_image = cover_url or ""
            self.current = 0
            self.total = 0
            self.percent = 0
            self.current_track = "Đang kết nối Spotify..."
            self.upcoming_tracks = []
            self.completed = False
            self.error = None
            self.imported_playlist_id = None

            self._thread = threading.Thread(
                target=self._run_import,
                args=(pid, self.playlist_title, spdc, cover_url, guest_read is True),
                daemon=True
            )
            self._thread.start()
            return {"success": True, "jobId": self.job_id, "message": "Đã bắt đầu chuyển giao playlist."}

    def _run_import(self, pid, fallback_title, spdc, fallback_cover=None, guest_read=False):
        try:
            if not spdc:
                spdc = lyrics_helper.get_spotify_spdc()
            token = lyrics_helper.get_spotify_access_token(spdc) if spdc else None

            # Fetch details (embed scraper works seamlessly even with zero token)
            details = fetch_spotify_playlist_details(pid, token=token, spdc=spdc) or {}
            title = details.get("title") or fallback_title or "Spotify Playlist"
            cover_image = details.get("image") or fallback_cover or ""
            desc = details.get("description") or f"Chuyển giao từ Spotify ({time.strftime('%d/%m/%Y')})"

            if self._stop_if_cancelled():
                return
            if details.get("success") is False:
                with self._lock:
                    self.active = False
                    self.error = "cancelled" if self.cancel_requested else "failed"
                return
            if details.get("incomplete") and guest_read is True:
                try:
                    from . import spotify_guest
                except ImportError:
                    import spotify_guest

                def _guest_progress(count, total):
                    with self._lock:
                        self.guest_count = count
                        if total:
                            self.total = total

                with self._lock:
                    self.reading_guest = True
                    self.guest_count = 0
                guest_tracks = None
                try:
                    guest_tracks = spotify_guest.read_public_playlist(
                        pid, details.get("sourceTotal"), lambda: self.cancel_requested, _guest_progress)
                except Exception:
                    guest_tracks = None
                finally:
                    with self._lock:
                        self.reading_guest = False
                if self._stop_if_cancelled():
                    return
                ok = isinstance(guest_tracks, list) and len(guest_tracks) > 0
                src_total = details.get("sourceTotal")
                preview = details.get("tracks")
                if not isinstance(preview, list):
                    preview = []
                if ok and isinstance(src_total, int) and not isinstance(src_total, bool) and src_total > 0:
                    ok = len(guest_tracks) == src_total
                elif ok and len(guest_tracks) < len(preview):
                    ok = False
                if ok:
                    prefix = "spotify:track:"
                    for i, t in enumerate(preview):
                        isrc = str(t.get("isrc") or "") if isinstance(t, dict) else ""
                        preview_id = isrc[len(prefix):] if isrc.startswith(prefix) else ""
                        if not preview_id:
                            continue
                        g = guest_tracks[i] if i < len(guest_tracks) else None
                        if not isinstance(g, dict) or str(g.get("spotifyId") or "") != preview_id:
                            ok = False
                            break
                if not ok:
                    with self._lock:
                        self.active = False
                        self.error = "cancelled" if self.cancel_requested else "incomplete"
                    return
                details = dict(details)
                details["tracks"] = guest_tracks
                details["trackCount"] = len(guest_tracks)
                details.pop("incomplete", None)
            if details.get("incomplete"):
                with self._lock:
                    self.active = False
                    self.error = "incomplete"
                return
            with self._lock:
                self.playlist_title = title
                self.playlist_image = cover_image
                self.current_track = "Đang tải danh sách bài hát..."

            # Fetch tracks
            sp_tracks = details.get("tracks") or fetch_spotify_playlist_tracks(pid, token=token, spdc=spdc)
            total_tracks = len(sp_tracks)
            if self._stop_if_cancelled():
                return
            expected_count = details.get("trackCount")
            if isinstance(expected_count, bool):
                expected_count = None
            try:
                expected_count = int(expected_count) if expected_count is not None else None
            except (TypeError, ValueError):
                expected_count = None
            if expected_count is not None and expected_count > total_tracks:
                with self._lock:
                    self.active = False
                    self.error = "cancelled" if self.cancel_requested else "incomplete"
                return
            if total_tracks == 0:
                with self._lock:
                    self.active = False
                    self.error = "cancelled" if self.cancel_requested else "empty"
                return

            with self._lock:
                self.total = total_tracks
                self.upcoming_tracks = [
                    f"{t.get('name', '')} - {t.get('artist', '')}".strip(" -")
                    for t in sp_tracks[:6]
                ]

            resolved_tracks = []
            for idx, sp_t in enumerate(sp_tracks):
                if self._stop_if_cancelled():
                    return

                track_label = f"{sp_t.get('name', '')} - {sp_t.get('artist', '')}".strip(" -")
                upcoming = [
                    f"{t.get('name', '')} - {t.get('artist', '')}".strip(" -")
                    for t in sp_tracks[idx:idx+6]
                ]
                with self._lock:
                    self.current = idx + 1
                    self.current_track = track_label
                    self.percent = int((self.current / total_tracks) * 100)
                    self.upcoming_tracks = upcoming

                try:
                    matched = match_spotify_track_to_ytmusic(sp_t, strict=True)
                    reason = "not_found"
                except Exception:
                    matched, reason = None, "network"
                if matched:
                    resolved_tracks.append(matched)
                else:
                    with self._lock:
                        self.unmatched.append({"title": sp_t.get("name", ""), "reason": reason})

                # Gentle pacing to avoid YouTube Music rate limits
                time.sleep(0.06)

            with self._lock:
                if self.cancel_requested:
                    self.active = False
                    self.error = "cancelled"
                    return
                if not resolved_tracks:
                    self.active = False
                    self.error = "network" if all(x["reason"] == "network" for x in self.unmatched) else "nothing_found"
                    return
                self.saving = True

            with playlist_manager.profile_scope(self.profile), playlist_manager.locked():
                existing_playlists = playlist_manager.load_playlists(strict=True)
                new_id = f"custom_pl_spotify_{pid}_{uuid.uuid4().hex}"
                final_cover = cover_image or (resolved_tracks[0].get("image") if resolved_tracks else "")
                new_playlist = {
                    "id": new_id,
                    "playlistId": new_id,
                    "title": title,
                    "name": title,
                    "description": desc,
                    "image": final_cover,
                    "customCover": final_cover,
                    "trackCount": len(resolved_tracks),
                    "tracks": resolved_tracks,
                    "source": "spotify_import",
                    "spotifyId": pid,
                    "isCustom": True,
                    "isLocal": True,
                    "type": "custom",
                    "createdAt": int(time.time() * 1000)
                }
                existing_playlists.insert(0, new_playlist)
                if not playlist_manager.save_playlists(existing_playlists):
                    raise OSError("save_failed")

            with self._lock:
                self.active = False
                self.saving = False
                self.imported = len(resolved_tracks)
                self.completed = True
                self.percent = 100
                self.imported_playlist_id = new_id
                self.current_track = f"Đã chuyển thành công {len(resolved_tracks)}/{total_tracks} bài hát!"
        except Exception:
            with self._lock:
                self.active = False
                self.error = "save_failed" if self.saving else ("cancelled" if self.cancel_requested else "failed")
                self.saving = False


# Singleton instance
importer = SpotifyImportManager()
