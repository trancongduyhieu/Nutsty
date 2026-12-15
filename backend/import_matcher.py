#!/usr/bin/env python3
"""
Find the YouTube Music recording for a song read from another service (Apple Music, a SoundCloud
preview-only track...). Shared by every import source (import_hub.py).

Order (after Mochy's TrackMatcher): songs search -> ISRC search -> looser query -> videos -> best
song above the fallback line. Scored on title 0.5 / artist 0.25 / length 0.25 plus album and upload
kind, with SimpMusic's hard rule on top: a remix, live, sped-up... take the source did not ask for
is another recording and scores 0. A wrong song in an imported playlist is worse than a missing one.

Input track: {"title", "artist", "album", "durationMs", "isrc"}.
match() -> the YouTube Music candidate (raw ytmusicapi result) or None.
Raises MatchNetworkError when no search could be made at all (offline), so the caller can tell
"offline" from "not on YouTube Music".
"""
import re
import sys
import threading
import time
import unicodedata

SONG_ACCEPT = 0.62
VIDEO_ACCEPT = 0.70
FALLBACK_ACCEPT = 0.50
MIN_TITLE = 0.45
CLOSE_SECONDS = 3.0
VERSION_PENALTY = 0.3
RESULTS_PER_SEARCH = 10

# a take whose title names one of these and the source's does not (or the reverse) is another recording
HARD_VERSION_WORDS = {
    "remix", "remixed", "live", "acoustic", "unplugged", "instrumental", "karaoke", "cover",
    "slowed", "sped", "nightcore", "reverb", "extended", "demo", "8d",
}
# softer: usually another take, but titles carry them loosely
SOFT_VERSION_WORDS = {
    "inst", "stage", "practice", "performance", "fancam", "concert", "rehearsal", "reaction",
    "hour", "loop", "edit", "vip", "bootleg", "rework", "flip",
}
LIVE_ALBUM_WORDS = {"live", "tour", "concert", "unplugged", "session", "sessions"}

_NOISE_IN_BRACKETS = re.compile(
    r"[(\[][^)\]]*\b(feat|ft|with|remaster|remastered|version|mono|stereo|deluxe|explicit|clean|bonus|"
    r"from|official|audio|video|lyrics?|visuali[sz]er|hd|hq|4k|mv)\b[^)\]]*[)\]]", re.I)
_DASH_SUFFIX = re.compile(r"\s[-–—]\s.*(remaster|version|mono|stereo|from |bonus).*$", re.I)
_FEAT_TAIL = re.compile(r"\s(feat\.?|ft\.?|featuring)\s.*$", re.I)
_ARTIST_SPLIT = re.compile(r"\s*(?:,|&|;|/|\sx\s|\sand\s|\sfeat\.?\s|\sft\.?\s|\sfeaturing\s|\swith\s)\s*", re.I)
_NON_WORD = re.compile(r"[^\w]+", re.U)

ATV = "MUSIC_VIDEO_TYPE_ATV"
UGC = "MUSIC_VIDEO_TYPE_UGC"


class MatchNetworkError(Exception):
    """Every search for a track failed: offline or YouTube Music unreachable."""


def _log(msg):
    sys.stderr.write(f"[import_matcher] {msg}\n")


# --- text --------------------------------------------------------------------------------

def normalize_text(text):
    s = unicodedata.normalize("NFKD", str(text or "").lower().replace("đ", "d"))
    s = "".join(c for c in s if not unicodedata.category(c).startswith("M"))
    return _NON_WORD.sub(" ", s).replace("_", " ").strip()


def clean_title(title):
    t = str(title or "")
    out = _FEAT_TAIL.sub("", _DASH_SUFFIX.sub("", _NOISE_IN_BRACKETS.sub(" ", t)))
    out = re.sub(r"\s+", " ", out).strip()
    return out or t.strip()


def normalize_title(title):
    return normalize_text(clean_title(title))


def split_artists(artist):
    return [a.strip() for a in _ARTIST_SPLIT.split(str(artist or "").replace("\xa0", " ")) if a and a.strip()]


def _words(text):
    return set(normalize_text(text).split())


def _levenshtein(a, b):
    if len(a) > 200 or len(b) > 200:
        return abs(len(a) - len(b))
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i] + [0] * len(b)
        for j, cb in enumerate(b, 1):
            cur[j] = min(cur[j - 1] + 1, prev[j] + 1, prev[j - 1] + (ca != cb))
        prev = cur
    return prev[-1]


def similarity(a, b):
    """Best of word overlap, character edit distance (scripts without spaces) and containment."""
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0
    ta, tb = set(a.split()), set(b.split())
    inter = len(ta & tb)
    jaccard = inter / (len(ta) + len(tb) - inter) if (ta or tb) else 0.0
    ca, cb = a.replace(" ", ""), b.replace(" ", "")
    edit = 1.0 - _levenshtein(ca, cb) / max(len(ca), len(cb), 1)
    contain = 0.8 if len(ca) >= 3 and len(cb) >= 3 and (ca in cb or cb in ca) else 0.0
    return max(jaccard, edit, contain)


# --- candidates -------------------------------------------------------------------------

def cand_title(c):
    return str(c.get("title") or "")


def cand_artists(c):
    arts = c.get("artists")
    if isinstance(arts, list):
        names = [a.get("name", "") for a in arts if isinstance(a, dict) and a.get("name")]
        if names:
            return names
    return split_artists(c.get("artist") or "")


def cand_seconds(c):
    sec = c.get("duration_seconds")
    if sec:
        return float(sec)
    if c.get("durationMs"):
        return float(c["durationMs"]) / 1000.0
    dur = str(c.get("duration") or "")
    if ":" in dur:
        try:
            parts = [int(p) for p in dur.split(":")]
        except ValueError:
            return 0.0
        total = 0
        for p in parts:
            total = total * 60 + p
        return float(total)
    return 0.0


def cand_album(c):
    alb = c.get("album")
    if isinstance(alb, dict):
        return alb.get("name") or ""
    return str(alb or "")


def _duration_score(source_ms, cand_sec):
    if not source_ms or source_ms <= 0 or not cand_sec or cand_sec <= 0:
        return 0.5
    diff = abs(source_ms / 1000.0 - cand_sec)
    if diff <= CLOSE_SECONDS:
        return 1.0
    if diff <= 8:
        return 0.6
    if diff <= 20:
        return 0.1
    if diff <= 60:
        return -0.3
    return -1.0


def _version_words(text, vocab):
    return set(normalize_text(text).split()) & vocab


def score(track, cand):
    target_title = normalize_title(track.get("title"))
    c_title_raw = cand_title(cand)
    c_title = normalize_title(c_title_raw)
    if not target_title or not c_title:
        return 0.0

    # SimpMusic rule: the words naming a recording must be the same on both sides
    if _version_words(track.get("title"), HARD_VERSION_WORDS) != _version_words(c_title_raw, HARD_VERSION_WORDS):
        return 0.0

    title_score = similarity(target_title, c_title)
    targets = [normalize_text(a) for a in split_artists(track.get("artist"))]
    targets = [a for a in targets if a]
    cands = [normalize_text(a) for a in cand_artists(cand)]
    cands = [a for a in cands if a]
    if not targets:
        artist_score = 0.5
    else:
        artist_score = max((max((similarity(t, c) for c in cands), default=0.0) for t in targets), default=0.0)

    # videos are often titled "artist - title (official video)"
    if artist_score < 0.6 and any(t and t in c_title for t in targets):
        artist_score = 0.8
        stripped = c_title
        for t in targets:
            stripped = stripped.replace(t, " ")
        title_score = max(title_score, similarity(target_title, " ".join(stripped.split())))

    if title_score < MIN_TITLE:
        return 0.0

    soft_diff = _version_words(track.get("title"), SOFT_VERSION_WORDS) ^ _version_words(c_title_raw, SOFT_VERSION_WORDS)
    penalty = len(soft_diff) * VERSION_PENALTY
    if targets and cands and artist_score < 0.2:
        penalty += 0.45  # homonymous songs must not pass on title and length alone

    total = title_score * 0.5 + artist_score * 0.25 + _duration_score(track.get("durationMs"), cand_seconds(cand)) * 0.25
    total += _album_score(track.get("album"), cand_album(cand)) + _upload_score(cand) - penalty
    return total


def _album_score(source_album, cand_album_name):
    if not cand_album_name:
        return 0.0
    cand_words = _words(cand_album_name)
    src_words = _words(source_album)
    if (cand_words & LIVE_ALBUM_WORDS) - src_words:
        return -VERSION_PENALTY
    if not source_album:
        return 0.0
    return 0.05 if similarity(normalize_text(source_album), normalize_text(cand_album_name)) >= 0.8 else 0.0


def _upload_score(cand):
    vt = cand.get("videoType")
    if vt == ATV:
        return 0.05
    if vt == UGC:
        return -0.08
    if not vt and cand_album(cand):
        return 0.05
    return 0.0


def pick(track, scored, accept):
    """Best at or above accept, first among takes within a few seconds of the source's length."""
    src_ms = track.get("durationMs") or 0
    if src_ms > 0:
        close = [(c, s) for c, s in scored if cand_seconds(c) and abs(cand_seconds(c) - src_ms / 1000.0) <= CLOSE_SECONDS]
        if close:
            best = max(close, key=lambda x: x[1])
            if best[1] >= accept:
                return best[0]
    if not scored:
        return None
    best = max(scored, key=lambda x: x[1])
    return best[0] if best[1] >= accept else None


# --- search -----------------------------------------------------------------------------

_client_lock = threading.Lock()
_client = None


def _ytm():
    global _client
    with _client_lock:
        if _client is None:
            try:
                from . import ytmusic_auth
            except (ImportError, ValueError):
                import ytmusic_auth
            _client = ytmusic_auth.get_ytmusic_client()
        return _client


def default_search(query, kind):
    """ytmusicapi search, songs or videos; raises after three failed tries."""
    last = None
    for attempt in range(3):
        try:
            res = _ytm().search(query, filter=kind, limit=RESULTS_PER_SEARCH) or []
            return [r for r in res if isinstance(r, dict) and r.get("videoId")][:RESULTS_PER_SEARCH]
        except Exception as e:
            last = e
            time.sleep(0.6 * (attempt + 1))
    raise MatchNetworkError(str(last))


class TrackMatcher:
    """One per import: repeats of a song search once."""

    def __init__(self, search=None):
        self._search = search or default_search
        self._cache = {}
        self._lock = threading.Lock()
        self.searches = 0
        self.failed_searches = 0

    def _run(self, query, kind):
        self.searches += 1
        try:
            return self._search(query, kind)
        except MatchNetworkError:
            self.failed_searches += 1
            return None

    def match(self, track):
        key = "|".join([normalize_title(track.get("title")), normalize_text(track.get("artist")),
                        str(int((track.get("durationMs") or 0) // 5000)), str(track.get("isrc") or "")])
        with self._lock:
            if key in self._cache:
                return self._cache[key]
        found = self._find(track)
        with self._lock:
            self._cache[key] = found
        return found

    def _find(self, track):
        first_artist = (split_artists(track.get("artist")) or [""])[0]
        query = f"{clean_title(track.get('title'))} {first_artist}".strip()
        if not query:
            return None
        attempts = 0
        failures = 0

        def scored(q, kind):
            nonlocal attempts, failures
            attempts += 1
            res = self._run(q, kind)
            if res is None:
                failures += 1
                return []
            return [(c, score(track, c)) for c in res]

        songs = scored(query, "songs")
        hit = pick(track, songs, SONG_ACCEPT)
        if hit:
            return hit

        # ISRC finds the official recording across countries and scripts (JP title vs EN title)
        isrc = str(track.get("isrc") or "").strip()
        if len(isrc) >= 10:
            by_isrc = scored(isrc, "songs")
            hit = pick(track, by_isrc, FALLBACK_ACCEPT)
            if hit:
                return hit
            src_ms = track.get("durationMs") or 0
            for c, _s in by_isrc:
                if c.get("videoType") == ATV and (not src_ms or (cand_seconds(c) and abs(cand_seconds(c) - src_ms / 1000.0) <= CLOSE_SECONDS + 2)):
                    if _version_words(track.get("title"), HARD_VERSION_WORDS) == _version_words(cand_title(c), HARD_VERSION_WORDS):
                        return c

        alt = []
        raw = f"{track.get('title') or ''} {first_artist}".strip()
        album = str(track.get("album") or "").strip()
        alt_query = None
        if raw and raw.lower() != query.lower():
            alt_query = raw
        elif album and album.lower() != str(track.get("title") or "").lower():
            alt_query = f"{clean_title(track.get('title'))} {album}".strip()
        if alt_query:
            alt = scored(alt_query, "songs")
            hit = pick(track, alt, SONG_ACCEPT)
            if hit:
                return hit

        # some songs only exist on YouTube as uploads
        videos = scored(query, "videos")
        hit = pick(track, videos, VIDEO_ACCEPT)
        if hit:
            return hit

        hit = pick(track, songs + alt, FALLBACK_ACCEPT)
        if hit:
            return hit
        if attempts and failures == attempts:
            raise MatchNetworkError("every search failed")
        return None


def to_nutsty_track(src, cand, source):
    """The matched YouTube Music song, shown with the source's own title, artist and cover."""
    vid = cand.get("videoId")
    sec = int(cand_seconds(cand) or (src.get("durationMs") or 0) / 1000)
    thumbs = cand.get("thumbnails") or []
    yt_image = ""
    if thumbs:
        yt_image = re.sub(r"=w\d+-h\d+.*", "=w1200-h1200-l90-rj", thumbs[-1].get("url", ""))
    out = {
        "title": src.get("title") or cand_title(cand),
        "name": src.get("title") or cand_title(cand),
        "artist": src.get("artist") or ", ".join(cand_artists(cand)),
        "album": src.get("album") or cand_album(cand),
        "duration": sec,
        "videoId": vid,
        "path": f"ytdl://{vid}",
        "image": src.get("image") or yt_image,
        "source": f"{source}_import",
    }
    for k in ("isrc", "appleId", "scId", "scUrl", "deezerId", "tidalId"):
        if src.get(k):
            out[k] = src[k]
    return out
