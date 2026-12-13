"""Window-owned, bounded read-ahead for the next Listen Along song."""
import json
import re
import secrets
import threading
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

SECONDS = 12
CHUNK = 1024 * 1024


class Prefix:
    def __init__(self, vid, total, duration, fetch):
        if duration <= SECONDS or total <= 0:
            raise ValueError("Missing length or short track")
        self.vid, self.total, self.fetch = vid, total, fetch
        self.size = int(total * SECONDS / duration)
        if not 0 < self.size <= CHUNK:
            raise ValueError("Unsupported bitrate")
        self.data = b""

    def prepare(self):
        with self.fetch(0, self.size - 1) as src:
            data = src.read(self.size)
            if len(data) != self.size:
                raise IOError("Incomplete prefix")
            self.data = data

    def stream(self, out, start, end):
        if start < len(self.data):
            out.write(self.data[start:end + 1])
            start = len(self.data)
        while start <= end:
            last = min(start + CHUNK - 1, end)
            with self.fetch(start, last) as src:
                while start <= last:
                    block = src.read(min(16384, last + 1 - start))
                    if not block:
                        raise IOError("Incomplete continuation")
                    out.write(block)
                    start += len(block)


class _Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        track = self.server.lookup(self.path)
        if not track:
            return self.send_error(404)
        header = self.headers.get("Range")
        start, end = 0, track.total - 1
        if header:
            match = re.fullmatch(r"bytes=(\d{1,18})-(\d{0,18})", header)
            if match:
                start = int(match[1])
                end = min(end, int(match[2] or end))
            if not match or start > end:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{track.total}")
                self.end_headers()
                return
        self.send_response(206 if header else 200)
        if header:
            self.send_header("Content-Range", f"bytes {start}-{end}/{track.total}")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", "audio/webm")
        self.send_header("Content-Length", str(end - start + 1))
        self.end_headers()
        try:
            track.stream(self.wfile, start, end)
        except OSError:
            self.close_connection = True


class BufferServer:
    def __init__(self):
        self.lock = threading.Lock()
        self.active = self.pending = None
        self.http = ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
        self.http.lookup = self.lookup
        threading.Thread(target=self.http.serve_forever, daemon=True).start()

    def lookup(self, path):
        with self.lock:
            if self.pending and self.pending[0] == path:
                self.active = self.pending
            if self.active and self.active[0] == path:
                return self.active[1]

    def publish(self, track):
        path = f"/{secrets.token_hex(16)}/{track.vid}.webm"
        with self.lock:
            self.pending = (path, track)
        return f"http://127.0.0.1:{self.http.server_port}{path}"

    def close(self):
        self.http.shutdown()
        self.http.server_close()


def prepare_video(vid):
    if __package__:
        from . import stream_resolver as resolver
    else:
        import stream_resolver as resolver
    if resolver.find_audio_disk_cache(vid):
        return None
    result = resolver.resolve_stream_url(vid, cache_audio=False) or {}
    url = result.get("stream_url", "")
    parts = urlsplit(url)
    query = parse_qs(parts.query)
    if (parts.scheme != "https" or not (parts.hostname or "").endswith(".googlevideo.com")
            or "audio/webm" not in query.get("mime", [result.get("codec", "")])[0]):
        return None
    total = int(query["clen"][0])
    duration = float(query.get("dur", [result.get("duration")])[0])

    def fetch(first, last):
        req = urllib.request.Request(url, headers={
            "Range": f"bytes={first}-{last}", "User-Agent": result.get("user_agent") or "Mozilla/5.0",
            "Referer": result.get("referer") or "https://www.youtube.com/", "Origin": "https://www.youtube.com",
        })
        response = urllib.request.urlopen(req, timeout=10)
        if response.status != 206 or response.headers.get("Content-Range") != f"bytes {first}-{last}/{total}":
            response.close()
            raise IOError("Unexpected media range")
        return response

    track = Prefix(vid, total, duration, fetch)
    track.prepare()
    return track


class Prefetcher:
    """One network job at a time. Only publish the latest queue prediction."""
    def __init__(self):
        self.server = BufferServer()
        self.changed = threading.Condition()
        self.target = ""
        threading.Thread(target=self.run, daemon=True).start()

    def request(self, vid):
        with self.changed:
            self.target = vid
            self.changed.notify()

    def run(self):
        previous = ""
        while True:
            with self.changed:
                self.changed.wait_for(lambda: previous != self.target)
                previous = self.target
            if not re.fullmatch(r"[A-Za-z0-9_-]{11}", previous):
                continue
            try:
                track = prepare_video(previous)
                with self.changed:
                    if track and self.target == previous:
                        print(json.dumps(dict(videoId=previous, url=self.server.publish(track),
                                              bytes=len(track.data), seconds=SECONDS)), flush=True)
            except Exception:
                # Speculation must never interrupt normal player ownership or resolution.
                continue
