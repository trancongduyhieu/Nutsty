#!/usr/bin/env python3
"""Regression coverage for cloud identity registration across threads and processes."""
import concurrent.futures
import multiprocessing
import os
from pathlib import Path
import sys
import tempfile
import threading
import time
import unittest
import uuid
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))


class FakeRelay:
    def __init__(self, call_log):
        self.call_log = call_log

    def register(self, username, avatar_url="", **kwargs):
        user_id = "usr_" + uuid.uuid4().hex[:16]
        with open(self.call_log, "a", encoding="utf-8") as log:
            log.write(user_id + "\n")
        # Keep registration in flight long enough for concurrent callers.
        time.sleep(0.15)
        return {
            "success": True,
            "secret_key": "fake-" + user_id,
            "user": {
                "id": user_id, "username": username, "discriminator": "1234",
                "tag": username + "#1234", "avatar_url": avatar_url, "created_at": 12345,
            },
        }


def startup_child(barrier, out, call_log, profile):
    from backend import cloud_relay_client as crc

    with patch.object(crc, "GLOBAL_RELAY_CLIENT", FakeRelay(call_log)):
        barrier.wait(timeout=15)
        ident = crc.ensure_cloud_identity(profile)
        out.put((ident["user_id"], ident["tag"]))


class CloudIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="nutsty-identity-test-")
        self.addCleanup(self.temp.cleanup)
        # Keep Windows migration and the real user's profile out of this fixture.
        self.env = patch.dict(os.environ, {
            "XDG_CONFIG_HOME": self.temp.name,
            "APPDATA": str(Path(self.temp.name) / "legacy"),
            "NUTSTY_PROFILE": "",
        })
        self.env.start()
        self.addCleanup(self.env.stop)
        from backend import cloud_relay_client as crc
        self.crc = crc
        self.call_log = Path(self.temp.name) / "registrations.log"
        self.relay = patch.object(crc, "GLOBAL_RELAY_CLIENT", FakeRelay(self.call_log))
        self.relay.start()
        self.addCleanup(self.relay.stop)

    def registrations(self):
        return self.call_log.read_text().splitlines() if self.call_log.exists() else []

    def simultaneous(self, fn, count=4):
        barrier = threading.Barrier(count)

        def run(_):
            barrier.wait(timeout=5)
            return fn()

        with concurrent.futures.ThreadPoolExecutor(max_workers=count) as pool:
            return list(pool.map(run, range(count)))

    def test_parallel_threads_register_once(self):
        results = self.simultaneous(lambda: self.crc.ensure_cloud_identity(""))
        self.assertEqual(len(self.registrations()), 1)
        self.assertEqual(len({result["user_id"] for result in results}), 1)
        self.assertEqual(self.crc.load_cloud_identity("")["user_id"], results[0]["user_id"])

    def test_parallel_processes_register_once(self):
        ctx = multiprocessing.get_context("spawn")
        barrier = ctx.Barrier(4)
        out = ctx.Queue()
        processes = [
            ctx.Process(target=startup_child, args=(barrier, out, str(self.call_log), "_shared"))
            for _ in range(4)
        ]
        try:
            for child in processes:
                child.start()
            results = [out.get(timeout=30) for _ in processes]
            for child in processes:
                child.join(timeout=15)
                self.assertEqual(child.exitcode, 0)
            self.assertEqual(len(self.registrations()), 1)
            self.assertEqual(len(set(results)), 1)
            self.assertEqual(self.crc.load_cloud_identity("_shared")["user_id"], results[0][0])
        finally:
            for child in processes:
                if child.pid is not None and child.is_alive():
                    child.terminate()
                if child.pid is not None:
                    child.join(timeout=5)
            out.close()

    def test_distinct_profiles_still_register_separately(self):
        a = self.crc.ensure_cloud_identity("_user1")
        b = self.crc.ensure_cloud_identity("_user2")
        self.assertNotEqual(a["user_id"], b["user_id"])
        self.assertEqual(len(self.registrations()), 2)

    def test_parallel_unauthorized_recovery_does_not_discard_replacement(self):
        old = self.crc.ensure_cloud_identity("")
        self.call_log.unlink()
        # The HTTP layer invalidates the rejected ID before returning 401.
        self.crc.invalidate_cloud_identity_by_user_id(old["user_id"])
        results = self.simultaneous(lambda: self.crc.ensure_cloud_identity(
            "", force_recreate=True, rejected_user_id=old["user_id"]))
        self.assertEqual(len(self.registrations()), 1)
        self.assertEqual(len({result["user_id"] for result in results}), 1)
        new_id = results[0]["user_id"]
        self.assertNotEqual(new_id, old["user_id"])
        self.crc.invalidate_cloud_identity_by_user_id(old["user_id"])
        self.assertEqual(self.crc.load_cloud_identity("")["user_id"], new_id)

    def test_lock_failure_does_not_register(self):
        with patch.object(self.crc.pc.InterprocessLock, "__enter__", side_effect=OSError("lock unavailable")):
            with self.assertRaises(OSError):
                self.crc.ensure_cloud_identity("")
        self.assertEqual(self.registrations(), [])

    def test_invalidation_can_reenter_transaction(self):
        old = self.crc.ensure_cloud_identity("")
        with self.crc.cloud_identity_lock():
            self.crc.invalidate_cloud_identity_by_user_id(old["user_id"])
            self.assertIsNone(self.crc.load_cloud_identity(""))
            replacement = self.crc.ensure_cloud_identity("")
        self.assertNotEqual(old["user_id"], replacement["user_id"])
        self.assertEqual(len(self.registrations()), 2)

    def test_atomic_save_retries_temporary_windows_sharing_error(self):
        old = self.crc.ensure_cloud_identity("")
        replace = os.replace
        attempts = []

        def temporarily_busy(src, dst):
            attempts.append(1)
            if len(attempts) == 1:
                raise PermissionError("destination temporarily open")
            return replace(src, dst)

        changed = dict(old, username="Changed")
        with patch.object(self.crc.os, "replace", side_effect=temporarily_busy):
            self.assertTrue(self.crc.save_cloud_identity(changed, ""))
        self.assertEqual(len(attempts), 2)
        self.assertEqual(self.crc.load_cloud_identity(""), changed)

    def test_atomic_save_preserves_previous_identity_when_write_fails(self):
        old = self.crc.ensure_cloud_identity("")
        with patch.object(self.crc.os, "replace", side_effect=OSError("fake disk error")):
            self.crc.save_cloud_identity(dict(old, username="Changed"), "")
        self.assertEqual(self.crc.load_cloud_identity(""), old)


if __name__ == "__main__":
    unittest.main()
