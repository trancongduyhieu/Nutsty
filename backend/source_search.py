"""Search one music source for the notch search (components/NotchSearchPanel.qml).

search(q, source) -> {"query", "source", "songs": [...], "artists": [...], "error": ""}

Sources:
  ytmusic     YouTube Music (songs + artists), playable as is (videoId)
  soundcloud  yt-dlp "scsearchN:" (flat), played straight from the SoundCloud URL through mpv's ytdl hook
  apple       iTunes Search API (public, no key); played by matching on YouTube Music
  spotify     the user's own Spotify web session (sp_dc cookie); played by matching on YouTube Music
  tidal       the user's own Tidal session; played by matching on YouTube Music (Lossless upgrades it)

Songs share one shape: title, artist, album, image, durationMs, source, plus videoId/path when the
song plays as is. A song without them goes through playOnlineTrack's title search.
error: "" | "spotify_login" | "tidal_login" | "failed".
"""
import json
import re
import sys
import threading
import time
import urllib.parse
import urllib.request

SONG_LIMIT = 10
ARTIST_LIMIT = 8
CACHE_TTL = 300.0
ITUNES_URL = "https://itunes.apple.com/search"
SOURCES = ("ytmusic", "soundcloud", "apple", "spotify", "tidal")

_cache = {}
_cache_lock = threading.Lock()


def _log(msg):
    sys.stderr.write(f"[source_search] {msg}\n")


def _result(q, source, songs=None, artists=None, error=""):
    return {"query": q, "source": source, "songs": songs or [], "artists": artists or [], "error": error}


def _song(title, artist, image="", duration_ms=0, source="", album="", **extra):
    out = {"title": title or "", "name": title or "", "artist": artist or "", "album": album or "",
           "image": image or "", "durationMs": int(duration_ms or 0),
           "duration": int((duration_ms or 0) // 1000), "source": source}
    out.update({k: v for k, v in extra.items() if v})
    return out


# --- YouTube Music ---------------------------------------------------------------------

def _ytmusic(q):
    try:
        from . import ytmusic_helper
    except (ImportError, ValueError):
        import ytmusic_helper
    found = {}

    def run(kind, limit):
        try:
            found[kind] = ytmusic_helper.filter_search(q, kind, limit=limit) or []
        except Exception as e:
            _log(f"ytmusic {kind}: {type(e).__name__}")
            found[kind] = None

    threads = [threading.Thread(target=run, args=("songs", 20)), threading.Thread(target=run, args=("artists", 10))]
    for t in threads:
        t.start()
    for t in threads:
        t.join(20)
    if found.get("songs") is None and found.get("artists") is None:
        return _result(q, "ytmusic", error="failed")
    songs = [s for s in (found.get("songs") or []) if s.get("videoId")][:SONG_LIMIT]
    artists = [{"name": a.get("name") or a.get("artist") or "", "browseId": a.get("browseId", ""),
                "image": a.get("image", "")}
               # channels without a picture are mostly uploads named after the query, not artists
               for a in (found.get("artists") or []) if (a.get("name") or a.get("artist")) and a.get("image")][:ARTIST_LIMIT]
    return _result(q, "ytmusic", songs, artists)


# Mixtapes need a broader catalogue: personal search can bury a popular original
# under same-title uploads, and official music videos are playable too.
def _play_count(value):
    match = re.search(r"(\d[\d.,]*)\s*([kmb])?", str(value or ""), re.I)
    if not match:
        return 0
    number, unit = match.groups()
    if not unit:
        return int(re.sub(r"[^0-9]", "", number))
    try:
        return int(float(number.replace(",", ".")) * {"k": 1000, "m": 1000000, "b": 1000000000}[unit.lower()])
    except ValueError:
        return 0


def _ytmusic_mixtape(q):
    try:
        from . import import_matcher, ytmusic_helper
    except (ImportError, ValueError):
        import import_matcher
        import ytmusic_helper
    found = {}

    def run(kind):
        try:
            found[kind] = ytmusic_helper.filter_search(q, kind, limit=30, strict=True, public=True)
        except Exception as e:
            _log(f"mixtape {kind}: {type(e).__name__}")
            found[kind] = None

    threads = [threading.Thread(target=run, args=(kind,), daemon=True) for kind in ("songs", "videos")]
    for thread in threads:
        thread.start()
    deadline = time.monotonic() + 15
    for thread in threads:
        thread.join(max(0, deadline - time.monotonic()))
    if all(found.get(kind) is None for kind in ("songs", "videos")):
        return _result(q, "ytmusic", error="failed")

    query = import_matcher.normalize_text(q)
    words = set(query.split())
    seen = set()
    songs = []
    for kind in ("songs", "videos"):
        for song in found.get(kind) or []:
            vid = song.get("videoId")
            if not vid or vid in seen:
                continue
            seen.add(vid)
            songs.append(song)

    def rank(song):
        title = import_matcher.normalize_title(song.get("title"))
        artist = import_matcher.normalize_text(song.get("artist"))
        raw_title = set(import_matcher.normalize_text(song.get("title")).split())
        coverage = len(words & set((title + " " + artist).split()))
        original = not ((raw_title & import_matcher.HARD_VERSION_WORDS) - words)
        exact = query == title
        return coverage, exact, original if coverage else False, _play_count(song.get("views")) if coverage else 0

    songs.sort(key=rank, reverse=True)
    return _result(q, "ytmusic", songs[:30])


# --- SoundCloud (yt-dlp) ---------------------------------------------------------------

def _sc_image(entry):
    thumbs = entry.get("thumbnails") or []
    by_id = {t.get("id"): t.get("url") for t in thumbs if t.get("url")}
    for key in ("t500x500", "crop", "large", "original"):
        if by_id.get(key):
            return by_id[key]
    url = thumbs[-1].get("url", "") if thumbs else (entry.get("thumbnail") or "")
    # artwork urls end in -<size>.jpg; t500x500 is the largest square SoundCloud serves for every track
    return re.sub(r"-(mini|tiny|small|badge|t67x67|large|t300x300)\.jpg$", "-t500x500.jpg", url or "")


def parse_soundcloud(info):
    songs = []
    for e in (info or {}).get("entries") or []:
        url = e.get("url") or e.get("webpage_url") or ""
        if not url.startswith("http"):
            continue
        songs.append(_song(e.get("title"), e.get("uploader") or e.get("artist") or "", _sc_image(e),
                           int((e.get("duration") or 0) * 1000), "soundcloud", path=url))
    return songs[:SONG_LIMIT]


def _soundcloud(q):
    try:
        import yt_dlp
    except Exception:
        return _result(q, "soundcloud", error="failed")
    try:
        with yt_dlp.YoutubeDL({"quiet": True, "no_warnings": True, "extract_flat": True,
                               "skip_download": True, "socket_timeout": 15}) as ydl:
            info = ydl.extract_info(f"scsearch{SONG_LIMIT}:{q}", download=False)
    except Exception as e:
        _log(f"soundcloud: {type(e).__name__}")
        return _result(q, "soundcloud", error="failed")
    return _result(q, "soundcloud", parse_soundcloud(info))


# --- Apple Music (iTunes Search API) ---------------------------------------------------

def parse_itunes(data):
    songs = []
    for r in (data or {}).get("results") or []:
        if r.get("kind") != "song":
            continue
        art = r.get("artworkUrl100") or r.get("artworkUrl60") or ""
        art = re.sub(r"/\d+x\d+bb\.(jpg|png)$", r"/600x600bb.\1", art)
        songs.append(_song(r.get("trackName"), r.get("artistName"), art, r.get("trackTimeMillis") or 0,
                           "apple", r.get("collectionName") or ""))
    return songs[:SONG_LIMIT]


def _apple(q, country="VN"):
    params = urllib.parse.urlencode({"term": q, "media": "music", "entity": "song",
                                     "limit": SONG_LIMIT, "country": country})
    try:
        req = urllib.request.Request(f"{ITUNES_URL}?{params}", headers={"User-Agent": "Nutsty"})
        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode("utf-8", "replace"))
    except Exception as e:
        _log(f"apple: {type(e).__name__}")
        return _result(q, "apple", error="failed")
    return _result(q, "apple", parse_itunes(data))


# --- Spotify (the user's own web session) ----------------------------------------------

def _spotify(q, profile=None):
    try:
        from . import lyrics_helper, spotify_web
        from . import playlist_manager as pm
    except (ImportError, ValueError):
        import lyrics_helper
        import spotify_web
        import playlist_manager as pm
    try:
        if profile is not None:
            with pm.profile_scope(profile):
                spdc = lyrics_helper.get_spotify_spdc(suffix=pm._ACTIVE_SUFFIX.get())
        else:
            spdc = lyrics_helper.get_spotify_spdc(suffix=pm._ACTIVE_SUFFIX.get())
    except Exception:
        spdc = ""
    if not spdc:
        return _result(q, "spotify", error="spotify_login")
    try:
        rows = spotify_web.SpotifyWebClient(spdc).search_tracks(q, "", limit=SONG_LIMIT)
    except spotify_web.SpotifyAuthError:
        return _result(q, "spotify", error="spotify_login")
    except Exception as e:
        _log(f"spotify: {type(e).__name__}")
        return _result(q, "spotify", error="failed")
    songs = [_song(r.get("name"), r.get("artist"), r.get("image"), r.get("duration_ms"), "spotify",
                   r.get("album"), spotifyId=r.get("spotifyId")) for r in rows if r.get("name")]
    return _result(q, "spotify", songs[:SONG_LIMIT])


# --- Tidal (the user's own session) ----------------------------------------------------

def _tidal_image(track):
    try:
        return track.album.image(640)
    except Exception:
        return ""


def _tidal(q, profile=None):
    try:
        from . import tidal_source
    except (ImportError, ValueError):
        import tidal_source

    def run():
        sess = tidal_source._get_session()
        if sess is None:
            return _result(q, "tidal", error="tidal_login")
        try:
            import tidalapi
            models = [tidalapi.Track]
        except Exception:
            models = None
        res = sess.search(q, models=models, limit=SONG_LIMIT)
        tracks = res.get("tracks", []) if isinstance(res, dict) else getattr(res, "tracks", [])
        songs = []
        for tr in tracks or []:
            artists = ", ".join(getattr(a, "name", "") for a in (getattr(tr, "artists", None) or []))
            album = getattr(getattr(tr, "album", None), "name", "") or ""
            songs.append(_song(tidal_source._track_title(tr), artists, _tidal_image(tr),
                               int(getattr(tr, "duration", 0) or 0) * 1000, "tidal", album))
        return _result(q, "tidal", songs[:SONG_LIMIT])

    try:
        if profile is not None:
            with tidal_source.using_profile(profile):
                return run()
        return run()
    except Exception as e:
        _log(f"tidal: {type(e).__name__}")
        return _result(q, "tidal", error="failed")


# --- playing a song found elsewhere ---------------------------------------------------

def match(title, artist, duration_ms=0, image="", album=""):
    """Spotify / Apple / Tidal song -> the scored YouTube Music match (spotify_importer), shown
    with the source's own title, artist and cover. None when nothing scores high enough."""
    try:
        from . import spotify_importer
    except (ImportError, ValueError):
        import spotify_importer
    if not str(title or "").strip():
        return None
    try:
        return spotify_importer.match_spotify_track_to_ytmusic(
            {"name": title, "artist": artist or "", "duration_ms": int(duration_ms or 0),
             "image": image or "", "album": album or ""})
    except Exception as e:
        _log(f"match: {type(e).__name__}")
        return None


# --- entry -----------------------------------------------------------------------------

_RUNNERS = {"ytmusic": _ytmusic, "soundcloud": _soundcloud, "apple": _apple}


def search(q, source="ytmusic", profile=None, now=None, purpose=""):
    q = str(q or "").strip()
    source = source if source in SOURCES else "ytmusic"
    if not q:
        return _result(q, source)
    now = time.time() if now is None else now
    mixtape = source == "ytmusic" and purpose == "mixtape"
    key = (source, q.lower(), profile or "", mixtape)
    with _cache_lock:
        hit = _cache.get(key)
        if hit and now - hit[0] < CACHE_TTL:
            return hit[1]
    if mixtape:
        out = _ytmusic_mixtape(q)
    elif source == "spotify":
        out = _spotify(q, profile)
    elif source == "tidal":
        out = _tidal(q, profile)
    else:
        out = _RUNNERS[source](q)
    # a failed or signed-out search is asked again next time
    if not out.get("error"):
        with _cache_lock:
            if len(_cache) > 200:
                _cache.clear()
            _cache[key] = (now, out)
    return out


if __name__ == "__main__":
    print(json.dumps(search(sys.argv[1] if len(sys.argv) > 1 else "", sys.argv[2] if len(sys.argv) > 2 else "ytmusic"),
                     ensure_ascii=False))
