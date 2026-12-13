"""Profile-scoped player owners keep mpv alive until the last UI pipe closes."""
import os
import subprocess
import sys
import time
import tempfile
import unittest
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

import player_daemon as pd


CHILD = r'''
import sys
import player_daemon as pd
owner_dir, marker = sys.argv[1:]
path, handle = pd._register_player_owner(owner_dir)
print("ready", flush=True)
try:
    sys.stdin.buffer.read()
finally:
    pd._release_player_owner(path, handle, owner_dir,
        lambda: open(marker, "a", encoding="utf-8").close())
'''


class PlayerOwnerLifecycleTests(unittest.TestCase):
    def test_last_same_profile_owner_closing_requests_mpv_quit_once(self):
        with tempfile.TemporaryDirectory() as temp:
            owner_dir = os.path.join(temp, "owners")
            marker = os.path.join(temp, "quit")
            env = os.environ.copy()
            env["PYTHONPATH"] = str(BACKEND_DIR)
            first = subprocess.Popen([sys.executable, "-u", "-c", CHILD, owner_dir, marker],
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     text=True, env=env)
            second = subprocess.Popen([sys.executable, "-u", "-c", CHILD, owner_dir, marker],
                                      stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                      text=True, env=env)
            try:
                self.assertEqual(first.stdout.readline().strip(), "ready")
                self.assertEqual(second.stdout.readline().strip(), "ready")
                first.stdin.close()
                self.assertEqual(first.wait(timeout=3), 0)
                self.assertFalse(os.path.exists(marker))
                second.stdin.close()
                self.assertEqual(second.wait(timeout=3), 0)
                self.assertTrue(os.path.exists(marker))
            finally:
                for proc in (first, second):
                    if proc.poll() is None:
                        proc.kill()
                        proc.wait(timeout=3)
                    if proc.stdout:
                        proc.stdout.close()

    @unittest.skipIf(os.name == "nt", "POSIX process group termination")
    def test_terminated_helper_releases_its_player(self):
        with tempfile.TemporaryDirectory() as temp:
            code = """
import pathlib, sys
import player_daemon as pd
pd.PLAYER_OWNERS_DIR = sys.argv[1]
pd._request_mpv_quit = lambda: pathlib.Path(sys.argv[1], 'quit').touch()
pd.run_player_owner()
"""
            with subprocess.Popen([sys.executable, "-c", code, temp], stdin=subprocess.PIPE,
                                  env={**os.environ, "PYTHONPATH": str(BACKEND_DIR)}) as child:
                for _ in range(150):
                    if list(Path(temp).glob("*.lock")):
                        break
                    time.sleep(0.02)
                child.terminate()
                child.wait(timeout=3)
            self.assertTrue(Path(temp, "quit").exists())

    def test_stale_unlocked_owner_file_does_not_keep_player_alive(self):
        with tempfile.TemporaryDirectory() as owner_dir:
            os.makedirs(owner_dir, exist_ok=True)
            Path(owner_dir, "stale.lock").write_bytes(b"\0")
            self.assertEqual(pd._live_player_owner_count(owner_dir), 0)


if __name__ == "__main__":
    unittest.main()
