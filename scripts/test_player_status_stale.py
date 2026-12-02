#!/usr/bin/env python3
"""player_daemon.get_status_dict while a new song resolves (Windows serves /api/player/status from it).
mpv still holds the previous song, paused by `play`: status must stay "loading" and must not un-pause
that song (footgun stale-player-status-after-switch, the Python twin of nutsty_bridge::loading_verdict).
No real mpv: properties and commands are faked. Run: python scripts/test_player_status_stale.py"""
import json
import os
import sys
import tempfile
import time
import unittest
from unittest import mock

BACKEND = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend"))
if BACKEND not in sys.path:
    sys.path.insert(0, BACKEND)

import player_daemon as pd

OLD = "https://rr1.googlevideo.com/videoplayback?id=A"
NEW = "https://rr2.googlevideo.com/videoplayback?id=B"


class StaleStatusTest(unittest.TestCase):
    def setUp(self):
        fd, self.state_path = tempfile.mkstemp(prefix="nutsty_state_", suffix=".json")
        os.close(fd)
        self.sent = []
        self.mpv = {}
        patches = [
            mock.patch.object(pd, "PLAYBACK_STATE_FILE", self.state_path),
            mock.patch.object(pd, "get_mpv_properties_batch", lambda props: dict(self.mpv)),
            mock.patch.object(pd, "send_mpv_cmd", lambda cmd: self.sent.append(cmd)),
            mock.patch.object(pd, "get_audio_specs_dict", lambda: {}),
            mock.patch.object(pd, "_CURRENT_PLAYING_VID", "AAAAAAAAAAA"),
            mock.patch.object(pd, "_CURRENT_PLAYING_PATH", "ytdl://AAAAAAAAAAA"),
        ]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def tearDown(self):
        os.unlink(self.state_path)

    def write_state(self, age, prev=OLD, state="loading"):
        st = {"state": state, "path": "ytdl://BBBBBBBBBBB", "target_vid": "BBBBBBBBBBB",
              "timestamp": time.time() - age, "epoch": 7}
        if prev is not None:
            st["prev_mpv_path"] = prev
        with open(self.state_path, "w") as f:
            json.dump(st, f)

    def read_state(self):
        with open(self.state_path) as f:
            return json.load(f)

    def mpv_holds(self, path, pause, time_pos=120.0, duration=260.0):
        self.mpv = {"pause": pause, "time-pos": time_pos, "duration": duration, "filename": "videoplayback",
                    "path": path, "volume": 100, "idle-active": False}

    def unpaused(self):
        return any(c == ["set_property", "pause", False] for c in self.sent)

    def test_previous_song_is_not_unpaused_while_new_one_resolves(self):
        self.write_state(age=1.0)
        self.mpv_holds(OLD, pause=True)
        st = pd.get_status_dict()
        self.assertFalse(self.unpaused(), "status un-paused the previous song")
        self.assertTrue(st["is_loading"])
        self.assertFalse(st["is_playing"])
        self.assertEqual(self.read_state()["state"], "loading")
        self.assertEqual(self.read_state().get("prev_mpv_path"), OLD)

    def test_still_loading_past_eight_seconds_on_slow_resolve(self):
        self.write_state(age=12.0)
        self.mpv_holds(OLD, pause=True)
        st = pd.get_status_dict()
        self.assertTrue(st["is_loading"])
        self.assertFalse(self.unpaused())

    def test_new_file_opened_finishes_loading(self):
        self.write_state(age=2.0)
        self.mpv_holds(NEW, pause=False, time_pos=0.4)
        st = pd.get_status_dict()
        self.assertFalse(st["is_loading"])
        self.assertTrue(st["is_playing"])
        self.assertEqual(self.read_state()["state"], "playing")

    def test_song_that_never_opens_times_out(self):
        self.write_state(age=30.0)
        self.mpv_holds(OLD, pause=True)
        st = pd.get_status_dict()
        self.assertFalse(st["is_loading"])

    def test_old_daemon_state_without_prev_path_still_resumes(self):
        # state written by a build without prev_mpv_path: the old behaviour (un-pause once audio flows)
        self.write_state(age=1.0, prev=None)
        self.mpv_holds(NEW, pause=True, time_pos=0.6)
        pd.get_status_dict()
        self.assertTrue(self.unpaused())


if __name__ == "__main__":
    unittest.main(verbosity=2)
