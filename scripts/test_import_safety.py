"""Offline regression tests for playlist transfers. All writes go to a temporary directory."""
import base64
import json
import os
import sys
import tempfile
import threading
import unittest
from unittest.mock import MagicMock, Mock, patch

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "backend"))
import import_csv as csv
import import_hub as hub
import import_matcher
import import_tidal
import playlist_manager as pm
import spotify_guest
import spotify_importer as sp


class TransferTests(unittest.TestCase):
    def setUp(self):
        self.enterContext(pm.profile_scope(""))
        self.enterContext(patch.object(pm, "PROFILE_NAME", ""))
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        for mod, key, name in [(pm, "CONFIG_DIR", ""), (hub, "STATUS_FILE", "status"),
                               (hub, "CANCEL_FILE", "cancel"), (hub, "CACHE_DIR", "cache")]:
            self.enterContext(patch.object(mod, key, os.path.join(tmp.name, name)))
        self.data = dict(source="youtube", link="url", tracks=[dict(title="Song", path="ytdl://abcdefghijk")])

    def test_csv(self):
        p = csv.parse_text("Title;Artist;Time\nA;B;NaN\nBroken\nC;D;1:inf\n")
        self.assertEqual([(t["title"], t["durationMs"]) for t in p["tracks"]], [("A", 0), ("C", 0)])
        self.assertIn("malformed_rows", p["warnings"])

    def test_tidal_session(self):
        url = "https://tidal.com/browse/album/123"
        with patch.object(import_tidal, "fetch", side_effect=[{}, import_tidal.TidalError("tidal_login"),
                                                              import_tidal.TidalError("tidal_login")]):
            self.assertIsNone(hub.read_link(url, profile="a")[1])
            for name in ("b", "a"):
                self.assertEqual(hub.read_link(url, profile=name)[1], "tidal_login")

    def test_malformed_existing_not_overwritten(self):
        os.makedirs(pm.CONFIG_DIR, exist_ok=True)
        path = pm._playlists_file()
        for bad in ("{broken", '{"a": 1}'):
            with open(path, "w", encoding="utf-8") as f:
                f.write(bad)
            self.assertEqual(pm.load_playlists(), [])
            hub.ImportJob(self.data).start(background=False)
            self.assertEqual(hub.read_status()["error"], "save_failed")
            with open(path, encoding="utf-8") as f:
                self.assertEqual(f.read(), bad)

    def test_hub_cache_per_profile(self):
        url = "https://www.youtube.com/playlist?list=PLabc"
        fetch = Mock(side_effect=[dict(self.data, name="A"), dict(self.data, name="B")])
        with patch("import_youtube.fetch", fetch):
            a, b = (hub.read_link(url, profile=p)[0] for p in ("a", "b"))
        self.assertEqual(fetch.call_count, 2)
        self.assertEqual((a["name"], b["name"]), ("A", "B"))

    def test_hub_cache_yt_logout(self):
        url = "https://www.youtube.com/playlist?list=PLxyz"
        auth = os.path.join(pm.CONFIG_DIR, "ytmusic_auth_p.json")
        with open(auth, "w", encoding="utf-8") as f:
            f.write("{}")
        fetch = Mock(side_effect=[dict(self.data, name="A"), dict(self.data, name="B")])
        with patch.object(hub.pc, "get_config_dir", return_value=pm.CONFIG_DIR), \
                patch("import_youtube.fetch", fetch):
            a = hub.read_link(url, profile=" P ")[0]
            os.remove(auth)
            b = hub.read_link(url, profile="P")[0]
        self.assertEqual(fetch.call_count, 2)
        self.assertEqual((a["name"], b["name"]), ("A", "B"))
        self.assertEqual(hub.read_link(url, profile="../x"), (None, "invalid_profile"))

    def test_csv_preview_changed(self):
        path = os.path.join(pm.CONFIG_DIR, "list.csv")
        with open(path, "w", encoding="utf-8") as f:
            f.write("Title;Artist\nA;B\n")
        parsed, err = hub.read_link(path, profile="p")
        self.assertIsNone(err)
        token = hub.preview(parsed).get("previewToken")
        self.assertTrue(token)
        with open(path, "a", encoding="utf-8") as f:
            f.write("C;D\n")
        handler = Mock()
        with patch.object(hub.ImportJob, "start") as start:
            body = {"url": path, "profile": "p", "previewToken": token}
            self.assertTrue(hub.handle_http(handler, "POST", "/api/import/start", body, "p"))
        start.assert_not_called()
        res = handler._send_json.call_args[0][0]
        self.assertFalse(res.get("success"))
        self.assertEqual(res.get("error"), "preview_changed")

    def test_lookalike_host_rejected(self):
        with patch("import_youtube.fetch") as fetch:
            for url in ("https://notyoutube.com/playlist?list=PLabc",
                        "https://youtube.com.evil.example/playlist?list=PLabc"):
                self.assertNotEqual(hub.detect(url), "youtube")
                self.assertIsNotNone(hub.read_link(url, profile="")[1])
        fetch.assert_not_called()

    def test_spotify_ids(self):
        pid = "37i9dQZF1DXcBWIGoYBM5M"
        good = [pid, f"spotify:playlist:{pid}", f"https://open.spotify.com/playlist/{pid}?si=x",
                f"Listen: https://open.spotify.com/intl-de/playlist/{pid} now"]
        bad = ["37i9dQZF1DX!!", f"https://open.spotify.com.evil.example/playlist/{pid}",
               f"https://notspotify.com/playlist/{pid}"]
        details = Mock(return_value={"tracks": [{"name": "A"}]})
        self.enterContext(patch.object(sp.lyrics_helper, "get_spotify_spdc", return_value=None))
        self.enterContext(patch.object(sp, "fetch_spotify_playlist_details", details))
        self.enterContext(patch.object(sp, "match_spotify_track_to_ytmusic", Mock(return_value={"title": "A"})))
        for value in good:
            sp.importer._init_state()
            details.reset_mock()
            sp.importer.start_import(value)
            self.finish()
            self.assertIn(pid, str(details.call_args), value)
        for value in bad:
            sp.importer._init_state()
            details.reset_mock()
            self.assertTrue(sp.importer.start_import(value).get("error"), value)
            details.assert_not_called()

    def test_spotify_failed_details_no_stale(self):
        match = Mock(return_value={"title": "A"})
        self.start_spotify(match)
        self.finish()
        before = pm.load_playlists()
        match.reset_mock()
        failed = Mock(return_value={"success": False, "error": "spotify_failed",
                                    "tracks": [{"name": "Stale"}]})
        self.start_spotify(match, details=failed)
        st = self.finish()
        self.assertTrue(st["error"])
        self.assertFalse(st["completed"])
        match.assert_not_called()
        self.assertEqual(pm.load_playlists(), before)

    def _urlopen(self, body):
        resp = MagicMock()
        resp.read.return_value = body.encode()
        resp.__enter__.return_value = resp
        resp.status = 200
        resp.getcode.return_value = 200
        return patch("urllib.request.urlopen", return_value=resp)

    def _embed_html(self, n):
        rows = [dict(uri=f"spotify:track:{i:022d}", title=f"T{i}", subtitle="Artist", duration=1000) for i in range(n)]
        entity = {"type": "playlist", "name": "P", "trackList": rows}
        data = {"props": {"pageProps": {"state": {"data": {"entity": entity}}}}}
        return '<html><script id="__NEXT_DATA__" type="application/json">' + json.dumps(data) + "</script></html>"

    def test_spotify_embed_reported_total(self):
        pid, html = "37i9dQZF1DXcBWIGoYBM5M", self._embed_html(100)
        for reported, incomplete in ((100, False), (200, True), (None, True)):
            with self.subTest(reported=reported), self._urlopen(html), patch.object(
                sp, "_public_playlist_total", return_value=reported
            ) as total:
                res = sp.fetch_spotify_playlist_from_embed(pid)
                total.assert_called_with(pid)
                self.assertEqual(len(res["tracks"]), 100)
                self.assertEqual(res["availableCount"], 100)
                self.assertIs(res["incomplete"], incomplete)

    @staticmethod
    def snap(total, *rows, top=0):
        return {"total": total, "top": top, "max": 100, "view": 50,
                "rows": [{"i": i, "id": c * 22, "name": f"n{i}", "artist": "x", "dur": "3:05", "vis": True}
                         for i, c in rows]}

    def run_collect(self, snap_fn, expected=None):
        self.enterContext(patch.object(spotify_guest, "SETTLE_S", 0))
        self.enterContext(patch.object(spotify_guest, "STALL_LIMIT", 2))
        ev = Mock(side_effect=lambda js: snap_fn() if js == spotify_guest.SNAP_JS else None)
        return spotify_guest.collect_rows(ev, expected, lambda: False, Mock()), ev

    def test_collect_rows_scrolls_with_repeated_id(self):
        snaps = [self.snap(3, (1, "A"), (2, "B")), self.snap(3, (2, "B"), (3, "A"), top=50)]
        rows, ev = self.run_collect(lambda: snaps.pop(0))
        self.assertEqual([r["spotifyId"] for r in rows], ["A" * 22, "B" * 22, "A" * 22])
        self.assertEqual(rows[2]["duration_ms"], 185000)
        self.assertEqual(ev.call_count, 3)  # snap, scroll, snap

    def test_collect_rows_rejects_position_conflict(self):
        snaps = [self.snap(2, (1, "A")), self.snap(2, (1, "B"))]
        rows, _ = self.run_collect(lambda: snaps.pop(0))
        self.assertIsNone(rows)

    def test_collect_rows_rejects_expected_count_mismatch(self):
        rows, ev = self.run_collect(lambda: self.snap(4, (1, "A")), expected=3)
        self.assertIsNone(rows)
        self.assertEqual(ev.call_count, 1)

    def test_collect_rows_stalls_with_holes(self):
        rows, ev = self.run_collect(lambda: self.snap(3, (1, "A"), (3, "C")))
        self.assertIsNone(rows)
        self.assertEqual(ev.call_count, 4)

    def guest_details(self, ids=("a", "b"), total=4):
        return Mock(return_value={"incomplete": True, "sourceTotal": total, "total": total, "trackCount": total,
                                  "tracks": [{"name": i, "isrc": f"spotify:track:{i}"} for i in ids]})

    @staticmethod
    def guest_tracks(ids):
        return [{"name": f"{i}{n}", "artist": "X", "spotifyId": i, "duration_ms": 1000 + n}
                for n, i in enumerate(ids)]

    def test_spotify_guest_read_repeated_ids(self):
        ids = ["a", "b", "a", "c"]
        seen = {}

        def read(pid, expected, cancelled, progress):
            seen.update(pid=pid, expected=expected, cancelled=cancelled())
            self.assertTrue(callable(progress))
            progress(2, expected)
            progress(4, expected)
            return self.guest_tracks(ids)
        guest = Mock(side_effect=read)
        match = Mock(side_effect=lambda t, *a, **k: {"title": t["name"], "videoId": t["name"]})
        self.start_spotify(match, details=self.guest_details(), guest=guest, guest_read=True)
        st = self.finish()
        guest.assert_called_once()
        self.assertEqual(seen, {"pid": "37i9dQZF1DXcBWIGoYBM5M", "expected": 4, "cancelled": False})
        self.assertFalse(st["error"])
        self.assertTrue(st["completed"])
        self.assertEqual([c.args[0]["spotifyId"] for c in match.call_args_list], ids)
        self.assertEqual([c.args[0]["name"] for c in match.call_args_list], ["a0", "b1", "a2", "c3"])
        self.assertEqual(len(pm.load_playlists()), 1)

    def test_spotify_guest_read_incomplete_not_saved(self):
        guest = Mock(return_value=self.guest_tracks(["a", "b", "a"]))
        self.start_spotify(Mock(return_value={"title": "A"}), details=self.guest_details(), guest=guest, guest_read=True)
        st = self.finish()
        guest.assert_called_once()
        self.assertTrue(st["error"])
        self.assertFalse(st["completed"])
        self.assertFalse(pm.load_playlists())

    def test_spotify_guest_read_preview_id_mismatch(self):
        guest = Mock(return_value=self.guest_tracks(["b", "a", "a", "c"]))
        match = Mock(return_value={"title": "A"})
        self.start_spotify(match, details=self.guest_details(), guest=guest, guest_read=True)
        st = self.finish()
        guest.assert_called_once()
        self.assertTrue(st["error"])
        self.assertFalse(st["completed"])
        self.assertFalse(pm.load_playlists())

    def test_spotify_guest_read_cancel(self):
        state = {}

        def read(pid, expected, cancelled, progress):
            sp.importer.cancel()
            state["cancelled"] = cancelled()
            return self.guest_tracks(["a", "b", "a", "c"])
        match = Mock(return_value={"title": "A"})
        self.start_spotify(match, details=self.guest_details(), guest=Mock(side_effect=read), guest_read=True)
        st = self.finish()
        self.assertTrue(state["cancelled"])
        self.assert_cancelled(st)

    def test_spotify_incomplete_flag_fails(self):
        tracks = [{"name": str(i)} for i in range(100)]
        details = Mock(return_value={"incomplete": True, "total": 100, "trackCount": 100, "tracks": tracks})
        guest = Mock()
        self.start_spotify(Mock(return_value={"title": "A"}), details=details, guest=guest)
        st = self.finish()
        guest.assert_not_called()
        self.assertTrue(st["error"])
        self.assertFalse(st["completed"])
        self.assertFalse(pm.load_playlists())

    def test_spotify_details_public_api_fallback(self):
        pid = "37i9dQZF1DXcBWIGoYBM5M"
        embed = {"success": True, "sourceTotal": 201, "name": "P", "incomplete": True, "availableCount": 100, "total": 201, "trackCount": 201,
                 "tracks": [{"name": str(i)} for i in range(100)]}
        full = [{"name": str(i), "artists": ["A"], "id": str(i)} for i in range(201)]
        self.enterContext(patch.object(sp.lyrics_helper, "get_spotify_spdc", return_value=None))
        self.enterContext(patch.object(sp, "fetch_spotify_playlist_from_pathfinder", return_value=None))
        self.enterContext(patch.object(sp, "fetch_spotify_playlist_from_embed", side_effect=lambda *a, **k: dict(embed)))
        api = self.enterContext(patch.object(sp, "_public_api_tracks", side_effect=[full, None]))
        res = sp.fetch_spotify_playlist_details(pid)
        self.assertEqual(len(res["tracks"]), 201)
        self.assertFalse(res.get("incomplete"))
        res = sp.fetch_spotify_playlist_details(pid)
        self.assertTrue(res["incomplete"])
        self.assertEqual(len(res["tracks"]), 100)
        self.assertEqual(api.call_count, 2)

    def test_public_playlist_total_initial_state(self):
        pid = "37i9dQZF1DXcBWIGoYBM5M"
        state = {"entities": {"items": {"spotify:playlist:" + pid: {"content": {"totalCount": 200}}}}}
        b64 = base64.b64encode(json.dumps(state).encode()).decode()
        html = f'<html><body><script id="initialState" type="text/plain">{b64}</script></body></html>'
        with self._urlopen(html) as opener:
            self.assertEqual(sp._public_playlist_total(pid), 200)
        opener.assert_called()

    def test_spotify_incomplete_total(self):
        details = Mock(return_value={"total": 3, "trackCount": 3, "tracks": [{"name": "A"}]})
        self.start_spotify(Mock(return_value={"title": "A"}), details=details)
        st = self.finish()
        self.assertTrue(st["error"])
        self.assertFalse(st["completed"])
        self.assertFalse(pm.load_playlists())

    def _sp_track(self, i):
        tr = {"type": "track", "name": f"n{i}", "id": f"id{i}", "duration_ms": 1000,
              "artists": [{"name": "a"}], "album": {"name": "al", "images": [{"url": "u"}]}}
        return {"item": tr} if i % 2 else {"track": tr}

    def _sp_page(self, off, n, total=201, status=200):
        return status, {"items": [self._sp_track(i) for i in range(off, off + n)],
                        "total": total, "offset": off}

    def _sp_run(self, pages, token="fake-token"):
        it = iter(pages)

        def open_(req, *a, **k):
            status, body = next(it)
            resp = Mock(status=status)
            resp.geturl = Mock(return_value=req.full_url)
            resp.read = Mock(return_value=json.dumps(body).encode())
            resp.__enter__ = Mock(return_value=resp)
            resp.__exit__ = Mock(return_value=False)
            return resp
        opener = Mock()
        opener.open = Mock(side_effect=open_)
        env = {"NUTSTY_SPOTIFY_APP_TOKEN": token} if token else {}
        with patch.dict(os.environ, env, clear=not token), \
                patch.object(sp.urllib.request, "build_opener", return_value=opener):
            return sp._public_api_tracks("pid", 201), opener.open

    def test_public_api_paginates(self):
        sizes = [(0, 50), (50, 50), (100, 50), (150, 50), (200, 1)]
        tracks, op = self._sp_run([self._sp_page(o, n) for o, n in sizes])
        self.assertEqual(op.call_count, 5)
        self.assertEqual([t["spotifyId"] for t in tracks], [f"id{i}" for i in range(201)])

    def test_public_api_wrong_offset(self):
        pages = [self._sp_page(0, 50), self._sp_page(49, 50)]
        self.assertIsNone(self._sp_run(pages)[0])

    def test_public_api_missing_page(self):
        pages = [self._sp_page(0, 50), self._sp_page(50, 0)]
        self.assertIsNone(self._sp_run(pages)[0])

    def test_public_api_rate_limited(self):
        pages = [self._sp_page(0, 50), self._sp_page(50, 50, status=429)]
        self.assertIsNone(self._sp_run(pages)[0])

    def test_public_api_changed_total(self):
        pages = [self._sp_page(0, 50), self._sp_page(50, 50, total=202)]
        self.assertIsNone(self._sp_run(pages)[0])

    def test_public_api_no_app_token(self):
        tracks, op = self._sp_run([self._sp_page(0, 50)], token=None)
        self.assertIsNone(tracks)
        op.assert_not_called()

    def test_write_failure(self):
        with patch.object(pm, "save_playlists", return_value=False):
            hub.ImportJob(self.data).start(background=False)
        self.assertEqual(hub.read_status()["error"], "save_failed")
        self.assertFalse(hub.read_status()["completed"])

    def test_ids_and_order(self):
        with patch("time.time", return_value=12345):
            for n in (1, 50, 182, 1000, 5000):
                tracks = [dict(title=str(i), path=str(i)) for i in range(n)]
                hub.ImportJob(dict(self.data, tracks=tracks), "qa").start(background=False)
                with pm.profile_scope("qa"):
                    saved = pm.load_playlists()
                    self.assertEqual([t["title"] for t in saved[0]["tracks"]], list(map(str, range(n))))
        self.assertEqual(len({p["id"] for p in saved}), 5)
        self.assertFalse(pm.load_playlists())

    def start_spotify(self, match, details=None, names=("A",), guest=None, guest_read=None):
        sp.importer._init_state()
        details = details or Mock(return_value={"tracks": [{"name": n} for n in names]})
        self.enterContext(patch.object(sp.lyrics_helper, "get_spotify_spdc", return_value=None))
        self.enterContext(patch.object(sp, "fetch_spotify_playlist_details", details))
        self.enterContext(patch.object(sp, "match_spotify_track_to_ytmusic", match))
        self.enterContext(patch.object(spotify_guest, "read_public_playlist",
                                       guest or Mock(side_effect=AssertionError("browser launched"))))
        if guest_read is None:
            return sp.importer.start_import("37i9dQZF1DXcBWIGoYBM5M")
        return sp.importer.start_import("37i9dQZF1DXcBWIGoYBM5M", guest_read=guest_read)

    def blocker(self, result):
        entered, release = threading.Event(), threading.Event()
        self.addCleanup(release.set)

        def wait(*args, **kwargs):
            entered.set()
            release.wait(3)
            return result
        return entered, release, Mock(side_effect=wait)

    def finish(self):
        sp.importer._thread.join(4)
        self.assertFalse(sp.importer._thread.is_alive())
        return sp.importer.get_status()

    def assert_cancelled(self, status):
        self.assertEqual(status["error"], "cancelled")
        self.assertFalse(status["completed"])
        self.assertFalse(pm.load_playlists())

    def test_spotify_cancel(self):
        entered, release, match = self.blocker({"title": "A"})
        job = self.start_spotify(match, names=("A", "B"))
        self.assertTrue(entered.wait(2))
        self.assertTrue(sp.importer.cancel(job_id=job["jobId"]))
        release.set()
        self.assert_cancelled(self.finish())
        self.assertEqual(match.call_count, 1)

    def test_spotify_cancel_during_fetch(self):
        entered, release, details = self.blocker({"tracks": [{"name": "A"}]})
        match = Mock()
        self.start_spotify(match, details)
        self.assertTrue(entered.wait(2))
        self.assertTrue(sp.importer.cancel())
        release.set()
        self.assert_cancelled(self.finish())
        match.assert_not_called()

    def test_spotify_cancel_rejects_stale_job_and_profile(self):
        entered, release, match = self.blocker({"title": "A"})
        job = self.start_spotify(match)
        self.assertTrue(entered.wait(2))
        self.assertEqual(sp.importer.start_import("37i9dQZF1DXcBWIGoYBM5M")["error"], "busy")
        self.assertFalse(sp.importer.cancel(job_id="old"))
        self.assertFalse(sp.importer.cancel(job_id=job["jobId"], profile="other"))
        self.assertFalse(sp.importer.cancel_requested)
        release.set()
        status = self.finish()
        self.assertTrue(status["completed"])
        self.assertEqual(status["imported"], 1)
        self.assertEqual(sp.importer.start_import("")["error"], "invalid_link")

    def test_spotify_write_failure(self):
        self.enterContext(patch.object(pm, "save_playlists", return_value=False))
        self.start_spotify(Mock(return_value={"title": "A"}))
        status = self.finish()
        self.assertEqual(status["error"], "save_failed")
        self.assertFalse(status["completed"])
        self.assertFalse(pm.load_playlists())

    def test_spotify_partial_network_failure(self):
        match = Mock(side_effect=[{"title": "A"}, OSError("net"), {"title": "C"}])
        self.start_spotify(match, names=("A", "B", "C"))
        status = self.finish()
        self.assertTrue(status["completed"])
        self.assertEqual(status["imported"], 2)
        self.assertEqual(status["unmatched"], [{"title": "B", "reason": "network"}])
        self.assertEqual([t["title"] for t in pm.load_playlists()[0]["tracks"]], ["A", "C"])

    def _join_new(self, before):
        for t in set(threading.enumerate()) - before:
            t.join(5)
            self.assertFalse(t.is_alive(), t.name)

    def test_concurrent_start(self):
        barrier = threading.Barrier(2, timeout=5)
        saving, release = threading.Event(), threading.Event()
        self.addCleanup(release.set)
        results = []

        def read_link(text, profile=""):
            barrier.wait()
            return dict(self.data, tracks=list(self.data["tracks"])), None

        def save(*args, **kwargs):
            saving.set()
            release.wait(5)
            return "playlist-id"

        before = set(threading.enumerate())
        with patch.object(hub, "read_link", read_link), patch.object(hub, "save_playlist", save), \
             patch.object(hub, "job", None):
            callers = [threading.Thread(target=lambda: results.append(hub.start("url", "p"))) for _ in "ab"]
            for t in callers:
                t.start()
            for t in callers:
                t.join(5)
            self.assertTrue(saving.wait(5))
            self.assertEqual(sorted((r["success"], r.get("error", "")) for r in results),
                             [(False, "busy"), (True, "")])
            release.set()
            self._join_new(before)
        self.assertTrue(hub.read_status()["completed"])

    def test_cancel_wrong_job_or_profile(self):
        entered, release = threading.Event(), threading.Event()
        self.addCleanup(release.set)

        class Blocking:
            def match(self, t):
                entered.set()
                release.wait(5)
                return None

        data = dict(self.data, tracks=[dict(title="Need", artist="X", needsMatch=True)])
        before = set(threading.enumerate())
        with patch.object(hub.ImportJob, "_matcher_obj", lambda self: Blocking()), \
             patch.object(pm, "save_playlists", return_value=True):
            job = hub.ImportJob(data, "p")
            job.start()
            self.assertTrue(entered.wait(5))
            self.assertEqual(hub.read_status()["jobId"], job.id)
            self.assertFalse(hub.cancel("wrong", "p")["success"])
            self.assertFalse(hub.cancel(job.id, "other")["success"])
            self.assertFalse(os.path.exists(hub.CANCEL_FILE))
            self.assertTrue(hub.cancel(job.id, "p")["success"])
            release.set()
            self._join_new(before)
        self.assertFalse(hub.read_status()["active"])

    def test_status_profile_isolated(self):
        hub.ImportJob(self.data, "a").start(background=False)
        sent = []
        handler = type("H", (), {"_send_json": lambda self, d, code: sent.append((d, code))})()
        for profile in ("b", "a"):
            self.assertTrue(hub.handle_http(handler, "GET", "/api/import/status", profile=profile))
        self.assertEqual(sent[0], ({"active": False, "completed": False}, 200))
        self.assertEqual(sent[1][0].get("profile"), "a")
        self.assertTrue(sent[1][0]["completed"])

    def test_network_failure_keeps_direct(self):
        class Offline:
            def match(self, t):
                raise import_matcher.MatchNetworkError("offline")

        tracks = [dict(title="D1", path="ytdl://aaaaaaaaaaa"),
                  dict(title="Need", artist="X", needsMatch=True),
                  dict(title="D2", path="ytdl://bbbbbbbbbbb")]
        with patch.object(hub.ImportJob, "_matcher_obj", lambda self: Offline()):
            hub.ImportJob(dict(self.data, tracks=tracks), "qa").start(background=False)
        st = hub.read_status()
        self.assertEqual(st["direct"], 2)
        self.assertEqual([u["reason"] for u in st["unmatched"]], ["network"])
        with pm.profile_scope("qa"):
            self.assertEqual([t["title"] for t in pm.load_playlists()[0]["tracks"]], ["D1", "D2"])


if __name__ == "__main__":
    unittest.main()
