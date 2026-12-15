#!/usr/bin/env python3
"""
Read a playlist from a CSV (or TSV / plain text) file exported by another tool:
Exportify (Spotify), TuneMyMusic, Soundiiz, Mochy, Apple Music's "Export Playlist" text file, or a
hand-written list. The columns are found by their header names, in any language-free spelling the
common exporters use; a file with no header is read as "title, artist" per line.

Every row is matched on YouTube Music (ISRC first when the file has one).
The UI sends the file it picked as a file:// URL or a plain path on this machine.
"""
import csv
import io
import math
import os
import re
import sys
import urllib.parse
import urllib.request

MAX_TRACKS = 5000
MAX_BYTES = 20 * 1024 * 1024

# header name (normalised: lower case, letters and digits only) -> field
COLUMNS = {
    "title": ("trackname", "track", "title", "name", "songname", "song", "tracktitle", "songtitle"),
    "artist": ("artistnames", "artistname", "artists", "artist", "trackartist", "albumartist", "artistnamess"),
    "album": ("albumname", "album", "albumtitle"),
    "duration": ("durationms", "duration", "time", "length", "durationseconds", "totaltime"),
    "isrc": ("isrc", "trackisrc"),
    "playlist": ("playlistname", "playlist"),
}


class CsvImportError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(detail or code)
        self.code = code  # "invalid_link" | "not_found" | "empty" | "unreadable"


def _log(msg):
    sys.stderr.write(f"[import_csv] {msg}\n")


def local_path(ref):
    """file:///C:/x.csv, file:///home/a/x.csv or a plain path -> a path on this machine."""
    ref = str(ref or "").strip()
    if ref.lower().startswith("file:"):
        path = urllib.request.url2pathname(urllib.parse.urlsplit(ref).path)
        # url2pathname keeps "/C:/..." on Windows only with a netloc-less URL; strip the stray slash
        if os.name == "nt" and re.match(r"^[\\/][A-Za-z]:", path):
            path = path[1:]
        return path
    return os.path.expanduser(ref)


def is_file_ref(text):
    t = str(text or "").strip()
    return t.lower().startswith("file:") or (bool(re.search(r"\.(csv|tsv|txt)$", t, re.I)) and not t.lower().startswith("http"))


def _norm(h):
    return re.sub(r"[^a-z0-9]", "", str(h or "").lower())


def _decode(raw):
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        return raw.decode("utf-16")   # Apple Music's exported text file
    for enc in ("utf-8-sig", "cp1258", "latin-1"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", "replace")


def _duration_ms(value, header):
    v = str(value or "").strip()
    if not v:
        return 0
    if ":" in v:
        total = 0
        for part in v.split(":"):
            try:
                n = float(part)
                if not math.isfinite(n) or n < 0:
                    return 0
                total = total * 60 + int(n)
            except ValueError:
                return 0
        return total * 1000
    try:
        n = float(v)
    except ValueError:
        return 0
    if not math.isfinite(n) or n < 0:
        return 0
    if "ms" in header or n > 10000:
        return int(n)
    return int(n * 1000)


def _first_artist_list(value):
    # Exportify joins artists with ";", others with ","
    return ", ".join(a.strip() for a in re.split(r"\s*;\s*", str(value or "")) if a.strip())


def parse_text(text, name="Playlist"):
    sample = text[:4096]
    first = next((line for line in sample.splitlines() if line.strip()), "")
    unquoted = re.sub(r'"[^"]*"', "", first)
    delimiter = max(",;\t|", key=unquoted.count)
    reader = csv.reader(io.StringIO(text), delimiter=delimiter, strict=True)
    rows, malformed = [], False
    while len(rows) <= MAX_TRACKS + 1:
        try:
            row = next(reader)
        except StopIteration:
            break
        except csv.Error:
            malformed = True
            continue
        if any(c.strip() for c in row):
            rows.append(row)
    if not rows:
        raise CsvImportError("empty")
    header = [_norm(h) for h in rows[0]]
    cols = {}
    for field, names in COLUMNS.items():
        for n in names:
            if n in header:
                cols[field] = header.index(n)
                break
    if "title" in cols:
        body = rows[1:]
    else:
        # no header we know: "title, artist" (or "artist - title" on one column)
        cols = {"title": 0, "artist": 1}
        body = rows
    dur_header = header[cols["duration"]] if "duration" in cols and body is not rows else ""
    playlist_title = ""
    tracks = []
    for r in body[:MAX_TRACKS]:
        if body is not rows and len(r) != len(header):
            malformed = True
            continue

        def cell(field):
            i = cols.get(field)
            return r[i].strip() if i is not None and i < len(r) else ""
        title, artist = cell("title"), _first_artist_list(cell("artist"))
        if not artist and " - " in title:
            artist, title = [s.strip() for s in title.split(" - ", 1)]
        if not title:
            malformed = True
            continue
        t = {"title": title, "artist": artist, "album": cell("album"),
             "durationMs": _duration_ms(cell("duration"), dur_header),
             "image": "", "needsMatch": True}
        isrc = cell("isrc").upper()
        if re.match(r"^[A-Z]{2}[A-Z0-9]{3}\d{7}$", isrc):
            t["isrc"] = isrc
        tracks.append(t)
        playlist_title = playlist_title or cell("playlist")
    if not tracks:
        raise CsvImportError("empty")
    warnings = ["truncated"] if len(body) > MAX_TRACKS else []
    if malformed:
        warnings.append("malformed_rows")
    return {"kind": "playlist", "title": playlist_title or name, "owner": "", "image": "",
            "tracks": tracks, "warnings": warnings}


def fetch(ref):
    path = local_path(ref)
    if not path or not os.path.isfile(path):
        raise CsvImportError("not_found")
    try:
        if os.path.getsize(path) > MAX_BYTES:
            raise CsvImportError("unreadable")
        with open(path, "rb") as f:
            raw = f.read()
    except CsvImportError:
        raise
    except OSError as e:
        raise CsvImportError("unreadable", str(e))
    name = os.path.splitext(os.path.basename(path))[0].replace("_", " ").strip() or "Playlist"
    out = parse_text(_decode(raw), name=name)
    out["url"] = path
    return out
