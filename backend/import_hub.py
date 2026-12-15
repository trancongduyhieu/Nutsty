#!/usr/bin/env python3
"""
Import a playlist, album or song from a share link of another service into a Nutsty playlist.
Research and decisions: docs/superpowers/specs/2026-12-15-multi-platform-import-research.md.

Sources (each only reads; matching and saving live here):
  soundcloud  import_soundcloud.py  plays from SoundCloud; preview-only (Go+) tracks matched on YouTube Music
  apple       import_apple.py       every track matched on YouTube Music (import_matcher.py)
  youtube     import_youtube.py     YouTube / YouTube Music: already videoIds, nothing to match
  deezer      import_deezer.py      matched on YouTube Music (playlists carry ISRC)
  tidal       import_tidal.py       matched on YouTube Music; needs the TIDAL sign-in from Settings
  csv         import_csv.py         a file picked in the UI (Exportify, TuneMyMusic, Apple's text export)
Spotify links keep their own flow (spotify_importer.py, /api/spotify/*): detect() only names them.

HTTP (route_dispatcher.py and auth_server.py):
  POST /api/import/resolve {url, profile}          -> preview {success, source, kind, title, owner, image, trackCount, tracks[:50], warnings}
  POST /api/import/start   {url, profile}   -> {success, jobId, total} | {success: false, error: <code>}
                                               codes: busy, save_failed (status file not writable), failed, read_link codes
  GET  /api/import/status                   -> the job (below); heartbeat refreshed even while one match is slow
  POST /api/import/cancel  {jobId, profile} -> {success} (false once saving, or for another job/profile)

Every answer carries codes, never sentences: the UI words them through I18n.tr in both languages.

Workers: nutsty-daemon may answer each request from another Python process, so nothing here lives
only in RAM. The job writes its state to a file in the temp dir (heartbeat every write), cancel is a
flag file, and the resolved link is cached on disk so start does not read the service again.
Nothing is written to the playlists until every track is done: cancelling leaves them as they were.
"""
import hashlib
import json
import os
import re
import sys
import tempfile
import threading
import time
import urllib.request
import urllib.parse
import uuid
import contextlib
from concurrent.futures import ThreadPoolExecutor

try:
    from . import platform_compat as pc, playlist_manager as pm
except (ImportError, ValueError):
    import platform_compat as pc
    import playlist_manager as pm

TMP = tempfile.gettempdir()
STATUS_FILE = os.path.join(TMP, "nutsty_import_status.json")
CANCEL_FILE = os.path.join(TMP, "nutsty_import_cancel")
CACHE_DIR = os.path.join(TMP, "nutsty_import_cache")
CACHE_TTL = 1800.0
STALE_SEC = 90.0          # an "active" job with no write for this long died with its worker
MATCH_WORKERS = 3
PREVIEW_TRACKS = 50
SHORT_HOSTS = ("on.soundcloud.com", "apple.co", "spoti.fi", "link.deezer.com", "deezer.page.link", "tidal.link",
               "dzr.page.link")
SOURCE_NAMES = {"soundcloud": "SoundCloud", "apple": "Apple Music", "youtube": "YouTube Music",
                "deezer": "Deezer", "tidal": "TIDAL", "csv": "CSV"}
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
URL_RE = re.compile(r"(https?://[^\s<>\"']+|spotify:[A-Za-z]+:[A-Za-z0-9]+)", re.I)


def _log(msg):
    sys.stderr.write(f"[import_hub] {msg}\n")


# --- links ------------------------------------------------------------------------------

def extract_url(text):
    """Share sheets paste "listen to this! https://..." : keep the link."""
    m = URL_RE.search(str(text or ""))
    return m.group(1).rstrip(".,;)") if m else ""


def _host(url):
    try:
        return (urllib.parse.urlsplit(str(url or "").strip()).hostname or "").lower().rstrip(".")
    except ValueError:
        return ""


def _on(host, *domains):
    return bool(host) and any(host == d or host.endswith("." + d) for d in domains)


def detect(text):
    raw = str(text or "").strip()
    url = extract_url(raw) or raw
    if url.lower().startswith("spotify:"):
        return "spotify"
    host = _host(url if "://" in url else "https://" + url)
    if _on(host, "soundcloud.com"):
        return "soundcloud"
    if _on(host, "music.apple.com", "itunes.apple.com") or host == "apple.co":
        return "apple"
    if _on(host, "spotify.com") or host == "spoti.fi":
        return "spotify"
    if _on(host, "youtube.com", "youtu.be"):
        return "youtube"
    if _on(host, "deezer.com") or host in ("deezer.page.link", "dzr.page.link"):
        return "deezer"
    if _on(host, "tidal.com") or host == "tidal.link":
        return "tidal"
    return None


def resolve_short_link(url):
    if _host(url) not in SHORT_HOSTS:
        return url
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=10, context=pc.get_ssl_context()) as r:
            return r.geturl() or url
    except Exception as e:
        _log(f"short link: {type(e).__name__}")
        return url


def _reader(source):
    if source == "soundcloud":
        try:
            from . import import_soundcloud as mod
        except (ImportError, ValueError):
            import import_soundcloud as mod
        return mod.fetch, mod.SoundCloudError
    if source == "apple":
        try:
            from . import import_apple as mod
        except (ImportError, ValueError):
            import import_apple as mod
        return mod.fetch, mod.AppleError
    if source == "youtube":
        try:
            from . import import_youtube as mod
        except (ImportError, ValueError):
            import import_youtube as mod
        return mod.fetch, mod.YouTubeError
    if source == "deezer":
        try:
            from . import import_deezer as mod
        except (ImportError, ValueError):
            import import_deezer as mod
        return mod.fetch, mod.DeezerError
    if source == "tidal":
        try:
            from . import import_tidal as mod
        except (ImportError, ValueError):
            import import_tidal as mod
        return mod.fetch, mod.TidalError
    if source == "csv":
        try:
            from . import import_csv as mod
        except (ImportError, ValueError):
            import import_csv as mod
        return mod.fetch, mod.CsvImportError
    return None, None


def _is_file_ref(text):
    try:
        from . import import_csv as mod
    except (ImportError, ValueError):
        import import_csv as mod
    return mod.is_file_ref(text)


def _norm_profile(profile):
    return str(profile or "").strip()


def _yt_auth_state(profile=""):
    # snapshot of the profile's YouTube auth file; a login/logout changes the cache key
    name = _norm_profile(profile).lower()
    path = os.path.join(pc.get_config_dir(), "ytmusic_auth" + ("_" + name if name else "") + ".json")
    try:
        st = os.stat(path)
        return ["yt", st.st_mtime_ns, st.st_size]
    except OSError:
        return ["yt", None]


def _cache_path(url, profile="", auth=None):
    # v2 keys include the profile, so legacy url-only (global) entries are never hit
    parts = ["v2", _norm_profile(profile), url]
    if auth is not None:
        parts.append(auth)
    key = json.dumps(parts, ensure_ascii=False)
    return os.path.join(CACHE_DIR, hashlib.sha256(key.encode("utf-8")).hexdigest()[:32] + ".json")


def _cache_get(url, now, profile="", path=None):
    try:
        with open(path or _cache_path(url, profile), "r", encoding="utf-8") as f:
            data = json.load(f)
        if data.get("profile") != _norm_profile(profile) or data.get("url") != url:
            return None
        if now - float(data.get("at", 0)) < CACHE_TTL:
            return data.get("parsed")
    except Exception:
        pass
    return None


def _cache_put(url, parsed, now, profile="", path=None):
    tmp = None
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        path = path or _cache_path(url, profile)
        fd, tmp = tempfile.mkstemp(prefix=os.path.basename(path) + ".", suffix=".tmp", dir=CACHE_DIR)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump({"at": now, "profile": _norm_profile(profile), "url": url, "parsed": parsed},
                      f, ensure_ascii=False)
        os.replace(tmp, path)
        tmp = None
    except Exception as e:
        _log(f"cache write: {type(e).__name__}")
    finally:
        if tmp:
            with contextlib.suppress(OSError):
                os.remove(tmp)


def read_link(text, use_cache=True, now=None, profile=""):
    """-> (parsed, None) or (None, error code)."""
    now = time.time() if now is None else now
    if any(s and s in str(profile or "") for s in ("/", "\\", os.sep, os.altsep)):
        return None, "invalid_profile"
    if _is_file_ref(text):
        # a picked file: read it every time (it may have been edited), never from the cache
        source, url, use_cache = "csv", str(text).strip(), False
    else:
        url = extract_url(text)
        if not url:
            return None, "invalid_link"
        url = resolve_short_link(url)
        source = detect(url)
    if source == "spotify":
        return None, "spotify"
    fetch, err_cls = _reader(source)
    if not fetch:
        return None, "unsupported"
    # A TIDAL session can change even within one profile. Local files can change on disk.
    cacheable = source not in ("tidal", "csv")
    cpath = None
    if cacheable:
        # snapshot once: a logout during fetch must not make old data reusable
        cpath = _cache_path(url, profile, _yt_auth_state(profile) if source == "youtube" else None)
    if use_cache and cacheable:
        hit = _cache_get(url, now, profile, cpath)
        if hit:
            return hit, None
    try:
        parsed = fetch(url, profile=profile) if source in ("tidal", "youtube") else fetch(url)
    except Exception as e:
        code = getattr(e, "code", None) if err_cls and isinstance(e, err_cls) else None
        if not code:
            _log(f"read {source}: {type(e).__name__}: {e}")
            code = "failed"
        return None, code
    parsed["source"] = source
    parsed["link"] = url
    if cacheable:
        _cache_put(url, parsed, now, profile, cpath)
    return parsed, None


def preview_token(parsed):
    """Deterministic fingerprint of the parsed data a preview showed."""
    blob = json.dumps(parsed, sort_keys=True, ensure_ascii=False, separators=(",", ":"), default=str)
    return hashlib.sha256(blob.encode("utf-8")).hexdigest()


def preview(parsed):
    tracks = parsed.get("tracks") or []
    direct = sum(1 for t in tracks if not t.get("needsMatch"))
    out = {
        "success": True,
        "source": parsed.get("source"),
        "kind": parsed.get("kind"),
        "id": parsed.get("link"),
        "url": parsed.get("link"),
        "title": parsed.get("title") or "",
        "owner": parsed.get("owner") or "",
        "image": parsed.get("image") or "",
        "trackCount": len(tracks),
        "directCount": direct,
        "matchCount": len(tracks) - direct,
        "warnings": parsed.get("warnings") or [],
        "tracks": [{"name": t.get("title", ""), "title": t.get("title", ""), "artist": t.get("artist", "")}
                   for t in tracks[:PREVIEW_TRACKS]],
    }
    if parsed.get("source") == "csv":
        out["previewToken"] = preview_token(parsed)
    return out


# --- job state on disk --------------------------------------------------------------------

def _write_json(path, data):
    tmp = f"{path}.{os.getpid()}.tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, path)


def read_status(now=None):
    now = time.time() if now is None else now
    try:
        with open(STATUS_FILE, "r", encoding="utf-8") as f:
            st = json.load(f)
    except Exception:
        return {"active": False, "completed": False, "error": ""}
    if st.get("active") and now - float(st.get("heartbeat", 0)) > STALE_SEC:
        st.update(active=False, error="interrupted", stage="error")
    return st


def _cancel_requested(job_id):
    try:
        with open(CANCEL_FILE, "r", encoding="utf-8") as f:
            return f.read().strip() == job_id
    except Exception:
        return False


def _label(t):
    return f"{t.get('title', '')} - {t.get('artist', '')}".strip(" -")


@contextlib.contextmanager
def _job_lock():
    # The daemon can dispatch successive requests to different Python processes.
    with pm.profile_scope(""), pm.locked():
        yield


class SaveError(Exception):
    pass


class ImportJob:
    """One import at a time per machine (the status file is shared by every worker)."""

    def __init__(self, parsed, profile="", matcher=None, save=None, workers=MATCH_WORKERS):
        self.parsed = parsed
        self.profile = profile or ""
        self.id = uuid.uuid4().hex
        self.active = False
        self._matcher = matcher
        self._save = save or save_playlist
        self._workers = workers
        self._lock = threading.Lock()
        self._last_write = 0.0
        tracks = parsed.get("tracks") or []
        self.st = {
            "active": True, "jobId": self.id, "profile": self.profile, "source": parsed.get("source"), "stage": "matching",
            "playlistId": parsed.get("link"), "playlistTitle": parsed.get("title") or "",
            "image": parsed.get("image") or "", "current": 0, "total": len(tracks), "percent": 0,
            "currentTrack": "", "upcomingTracks": [_label(t) for t in tracks[:6]],
            "completed": False, "error": "", "importedPlaylistId": "", "imported": 0,
            "direct": 0, "matched": 0, "unmatched": [], "heartbeat": time.time(),
        }

    def _flush(self, force=False, initial=False):
        now = time.time()
        if not force and now - self._last_write < 0.25:
            return
        self._last_write = now
        self.st["heartbeat"] = now
        try:
            with _job_lock():
                if not initial and read_status().get("jobId") != self.id:
                    return
                _write_json(STATUS_FILE, self.st)
        except Exception as e:
            if initial:
                raise
            _log(f"status write: {type(e).__name__}")

    def start(self, background=True):
        try:
            os.remove(CANCEL_FILE)
        except OSError:
            pass
        try:
            self._flush(force=True, initial=True)
        except Exception as e:
            raise SaveError() from e  # nothing started: active stays False
        self.active = True
        if background:
            try:
                threading.Thread(target=self.run, daemon=True).start()
            except Exception:
                self.active = False
                self.st.update(active=False, stage="error", error="failed")
                self._flush(force=True)
                raise
        else:
            self.run()

    def run(self):
        try:
            self._run()
        except SaveError:
            self.st.update(active=False, stage="error", error="save_failed")
        except Exception as e:
            _log(f"job: {type(e).__name__}: {e}")
            self.st.update(active=False, stage="error", error="failed")
        finally:
            self.active = False
            self._flush(force=True)

    def _matcher_obj(self):
        if self._matcher is None:
            try:
                from . import import_matcher
            except (ImportError, ValueError):
                import import_matcher
            self._matcher = import_matcher.TrackMatcher()
        return self._matcher

    def _resolve_one(self, idx, t, tracks):
        """-> (idx, Nutsty track or None, reason)"""
        if _cancel_requested(self.id):
            return idx, None, "cancelled"
        if not t.get("needsMatch"):
            out = {
                "title": t["title"], "name": t["title"], "artist": t.get("artist", ""),
                "album": t.get("album", ""), "duration": int((t.get("durationMs") or 0) / 1000),
                "durationMs": t.get("durationMs") or 0, "path": t["path"], "image": t.get("image", ""),
                "source": self.parsed.get("source"),
            }
            for k in ("isrc", "scId", "scUrl", "videoId"):
                if t.get(k):
                    out[k] = t[k]
            return idx, out, ""
        try:
            from . import import_matcher
        except (ImportError, ValueError):
            import import_matcher
        try:
            cand = self._matcher_obj().match(t)
        except import_matcher.MatchNetworkError:
            return idx, None, "network"
        if not cand:
            return idx, None, t.get("scReason") or "not_found"
        return idx, import_matcher.to_nutsty_track(t, cand, self.parsed.get("source")), ""

    def _progress(self, idx, t, tracks, result, reason):
        with self._lock:
            st = self.st
            st["current"] += 1
            st["percent"] = int(st["current"] * 100 / max(1, st["total"]))
            st["currentTrack"] = _label(t)
            st["upcomingTracks"] = [_label(x) for x in tracks[idx + 1: idx + 7]]
            if result is not None:
                st["direct" if not t.get("needsMatch") else "matched"] += 1
            elif reason != "cancelled":
                st["unmatched"].append({"title": t.get("title", ""), "artist": t.get("artist", ""), "reason": reason})
            self._flush()

    def _run(self):
        from concurrent.futures import wait
        beat = max(1.0, float(STALE_SEC) / 3)
        tracks = self.parsed.get("tracks") or []
        results = [None] * len(tracks)
        reasons = [""] * len(tracks)
        with ThreadPoolExecutor(max_workers=max(1, self._workers)) as pool:
            futures = [pool.submit(self._resolve_one, i, t, tracks) for i, t in enumerate(tracks)]
            for fut in futures:
                while True:
                    done, _ = wait([fut], timeout=beat)
                    if done:
                        break
                    # a slow match must not make the job look stale to other workers
                    with self._lock:
                        self._flush(force=True)
                idx, res, reason = fut.result()
                results[idx], reasons[idx] = res, reason
                self._progress(idx, tracks[idx], tracks, res, reason)
        if _cancel_requested(self.id):
            self.st.update(active=False, stage="cancelled", error="cancelled")
            return
        found = [r for r in results if r]
        needs = [t for t in tracks if t.get("needsMatch")]
        if not found:
            # every search failing means YouTube Music was unreachable, not that nothing exists there
            offline = needs and all(r == "network" for r, t in zip(reasons, tracks) if t.get("needsMatch"))
            self.st.update(active=False, stage="error", error="network" if offline else "nothing_found")
            return
        with _job_lock():
            if read_status().get("jobId") != self.id or _cancel_requested(self.id):
                self.st.update(active=False, stage="cancelled", error="cancelled")
                return
            self.st["stage"] = "saving"
            _write_json(STATUS_FILE, self.st)
        pid = self._save(self.parsed, found, self.profile)
        self.st.update(active=False, stage="done", completed=True, percent=100,
                       importedPlaylistId=pid, imported=len(found), currentTrack="")


def save_playlist(parsed, tracks, profile=""):
    source = parsed.get("source") or "link"
    key = hashlib.sha1(str(parsed.get("link")).encode("utf-8")).hexdigest()[:10]
    new_id = f"custom_pl_{source}_{key}_{uuid.uuid4().hex}"
    cover = parsed.get("image") or next((t.get("image") for t in tracks if t.get("image")), "")
    title = parsed.get("title") or SOURCE_NAMES.get(source, "Playlist")
    with pm.profile_scope(profile):
        with pm.locked():
            try:
                playlists = pm.load_playlists(strict=True)
            except OSError as e:
                raise SaveError() from e
            playlists.insert(0, {
                "id": new_id, "playlistId": new_id, "title": title, "name": title,
                "description": parsed.get("owner") or "", "image": cover, "customCover": cover,
                "trackCount": len(tracks), "tracks": tracks, "source": f"{source}_import",
                "sourceUrl": "" if source == "csv" else (parsed.get("link") or ""),
                "isCustom": True, "isLocal": True,
                "type": "custom", "createdAt": int(time.time() * 1000),
            })
            if not pm.save_playlists(playlists):
                raise SaveError()
    return new_id


# the job this process runs (route_dispatcher keeps a busy worker alive while it is active)
job = None


def start(text, profile="", token=None):
    global job
    st = read_status()
    if st.get("active"):
        return {"success": False, "error": "busy"}
    parsed, err = read_link(text, profile=profile)
    if err:
        return {"success": False, "error": err}
    if token and token != preview_token(parsed):
        return {"success": False, "error": "preview_changed"}
    with _job_lock():
        if read_status().get("active"):
            return {"success": False, "error": "busy"}
        job = ImportJob(parsed, profile)
        try:
            job.start()
        except SaveError:
            job = None
            return {"success": False, "error": "save_failed"}
        except Exception as e:
            _log(f"start: {type(e).__name__}")
            job = None
            return {"success": False, "error": "failed"}
        return {"success": True, "jobId": job.id, "total": len(parsed.get("tracks") or [])}


def cancel(job_id=None, profile=None):
    with _job_lock():
        st = read_status()
        if (not st.get("active") or st.get("stage") == "saving"
                or (job_id is not None and job_id != st.get("jobId"))
                or (profile is not None and profile != st.get("profile", ""))):
            return {"success": False}
        try:
            with open(CANCEL_FILE, "w", encoding="utf-8") as f:
                f.write(st["jobId"])
        except OSError:
            return {"success": False}
    return {"success": True}


def handle_http(handler, method, path, body=None, profile=""):
    """True when the path was ours."""
    if method == "GET" and path == "/api/import/status":
        st = read_status()
        if st.get("profile", "") != profile:
            st = {"active": False, "completed": False}
        handler._send_json(st, 200)
        return True
    if method != "POST" or not path.startswith("/api/import/"):
        return False
    body = body if isinstance(body, dict) else {}
    if path == "/api/import/resolve":
        parsed, err = read_link(body.get("url", ""), profile=str(body.get("profile") or ""))
        if err:
            handler._send_json({"success": False, "error": err, "source": detect(body.get("url", ""))}, 200)
        else:
            handler._send_json(preview(parsed), 200)
    elif path == "/api/import/start":
        token = body.get("previewToken")
        token = token if isinstance(token, str) and token else None
        handler._send_json(start(body.get("url", ""), str(body.get("profile") or ""), token), 200)
    elif path == "/api/import/cancel":
        handler._send_json(cancel(body.get("jobId", ""), body.get("profile", "")), 200)
    else:
        return False
    return True
