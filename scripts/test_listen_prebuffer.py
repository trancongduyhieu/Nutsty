"""Exercise the same prefix and continuation ranges mpv reads, without the network."""
import io
import sys
import unittest
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from listen_buffer import Prefix, BufferServer


class PrefixTest(unittest.TestCase):
    def test_partial_range_and_seek(self):
        audio = bytes(range(250)) * 8000
        reads = []

        def fetch(first, last):
            reads.append((first, last))
            return io.BytesIO(audio[first:last + 1])

        track = Prefix("abcdefghijk", len(audio), 200, fetch)
        track.prepare()
        self.assertEqual(reads, [(0, 119999)])
        server = BufferServer()
        self.addCleanup(server.close)
        url = server.publish(track)
        self.assertEqual(len(reads), 1)
        for start, end in [(0, 8000), (118000, 129000), (1200000, len(audio)-1)]:
            req = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}"})
            with urllib.request.urlopen(req) as resp:
                self.assertEqual(resp.status, 206)
                self.assertEqual(resp.read(), audio[start:end+1])
        self.assertEqual(reads[1], (120000,129000))
        self.assertEqual(reads[2][0], 1200000)
        with urllib.request.urlopen(url) as response:
            self.assertEqual(response.read(), audio)

    def test_active_track_remains_seekable_when_queue_changes(self):
        server = BufferServer()
        self.addCleanup(server.close)

        def publish(vid):
            track = Prefix(vid, 100000, 100, lambda first, last: io.BytesIO(b"x" * (last - first + 1)))
            track.prepare()
            return server.publish(track)

        def read(url, value):
            req = urllib.request.Request(url, headers={"Range": value})
            with urllib.request.urlopen(req) as response:
                return response.read()

        active = publish("abcdefghijk")
        self.assertEqual(read(active, "bytes=0-1"), b"xx")
        obsolete = publish("bcdefghijkl")
        publish("cdefghijklm")
        self.assertEqual(read(active, "bytes=99997-"), b"xxx")
        for url, header, status in [(active, "bytes=100000-", 416), (obsolete, "bytes=0-1", 404)]:
            with self.assertRaises(urllib.error.HTTPError) as error:
                read(url, header)
            self.assertEqual(error.exception.code, status)
            error.exception.close()

    def test_no_full_download(self):
        for duration in [0, 10, 12]:
            with self.assertRaises(ValueError):
                Prefix("abcdefghijk", 1000000, duration, None)
        with self.assertRaises(IOError):
            Prefix("abcdefghijk", 1000000, 200, lambda *_:io.BytesIO(b'bad')).prepare()


if __name__ == "__main__":
    unittest.main()
