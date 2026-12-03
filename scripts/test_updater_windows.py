#!/usr/bin/env python3
"""Tests for Windows updater script safety and launcher single-instance recovery."""
import io
import os
import shutil
import subprocess
import sys
import tempfile
import types
from unittest.mock import patch

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "backend"))

import updater  # noqa: E402
import launcher_win  # noqa: E402


def test_update_script_guards():
    script = updater._build_windows_update_script(
        staged=r"C:\tmp\staged",
        app_dir=r"C:\tmp\app",
        exe_name="Nutsty.exe",
        log_path=r"C:\tmp\apply_update.log",
    )
    assert 'tasklist /FI "IMAGENAME eq Nutsty.exe"' in script
    assert "/R:15 /W:1" in script
    assert "if errorlevel 8 (" in script
    assert script.index("if errorlevel 8 (") < script.index('rd /s /q "C:\\tmp\\staged"')
    assert 'pause' in script
    assert r'C:\tmp\apply_update.log' in script


def test_real_robocopy_preserves_staged_when_locked():
    if sys.platform != "win32":
        return
    tmp = tempfile.mkdtemp(prefix="nutsty-upd-test-")
    try:
        staged = os.path.join(tmp, "staged")
        app_dir = os.path.join(tmp, "app")
        log_path = os.path.join(tmp, "apply.log")
        os.makedirs(staged)
        os.makedirs(app_dir)
        new_exe = os.path.join(staged, "Nutsty.exe")
        old_exe = os.path.join(app_dir, "Nutsty.exe")
        with open(new_exe, "wb") as f:
            f.write(b"new-binary-content")
        with open(old_exe, "wb") as f:
            f.write(b"old-binary-content")

        # Hold an exclusive lock via a child Python process so robocopy fails with exit >= 8
        locker = subprocess.Popen(
            [
                sys.executable,
                "-c",
                "import sys, time, msvcrt, os; "
                "fd = os.open(sys.argv[1], os.O_RDWR | os.O_BINARY); "
                "msvcrt.locking(fd, msvcrt.LK_NBLCK, 1); "
                "print('LOCKED', flush=True); "
                "time.sleep(8)",
                old_exe,
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            assert locker.stdout.readline().strip() == "LOCKED"
            bat = os.path.join(tmp, "test_fail.bat")
            with open(bat, "w", encoding="utf-8") as f:
                f.write(
                    f'@echo off\n'
                    f'robocopy "{staged}" "{app_dir}" /E /IS /IT /NP /R:1 /W:1 > "{log_path}" 2>&1\n'
                    f'if errorlevel 8 exit /b 8\n'
                    f'rd /s /q "{staged}"\n'
                    f'exit /b 0\n'
                )
            res = subprocess.run(["cmd.exe", "/c", bat], capture_output=True, text=True, timeout=15)
            assert res.returncode == 8, f"expected robocopy failure code 8, got {res.returncode}"
            assert os.path.exists(new_exe), "staged Nutsty.exe must be preserved when robocopy fails"
        finally:
            locker.terminate()
            locker.wait(timeout=5)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _fake_kernel32(err_seq):
    it = iter(err_seq)
    state = {"err": 0, "closed": 0, "released": 0}

    class FakeK32:
        def CreateMutexW(self, _sec, _init, _name):
            state["err"] = next(it)
            return 0x1234

        def GetLastError(self):
            return state["err"]

        def ReleaseMutex(self, _h):
            state["released"] += 1
            return 1

        def CloseHandle(self, _h):
            state["closed"] += 1
            return 1

    return FakeK32(), state


def test_single_instance_branches():
    # 1. Primary instance succeeds immediately
    k32, st = _fake_kernel32([0])
    fake_ctypes = types.SimpleNamespace(windll=types.SimpleNamespace(kernel32=k32))
    launcher_win._single_instance_mutex = None
    with patch.object(sys, "platform", "win32"), patch.object(launcher_win, "ctypes", fake_ctypes):
        assert launcher_win._check_single_instance_or_activate() is True
    assert launcher_win._single_instance_mutex == 0x1234

    # 2. Secondary instance activates healthy primary without showing any dialog
    k32, st = _fake_kernel32([183])
    fake_ctypes = types.SimpleNamespace(windll=types.SimpleNamespace(kernel32=k32))
    boxes = []
    stderr_buf = io.StringIO()
    with (
        patch.object(sys, "platform", "win32"),
        patch.object(launcher_win, "ctypes", fake_ctypes),
        patch.object(launcher_win, "_send_show_to_ipc", return_value=True),
        patch.object(launcher_win, "_show_win_messagebox", side_effect=lambda *a: boxes.append(a) or 1),
        patch.object(sys, "stderr", stderr_buf),
    ):
        assert launcher_win._check_single_instance_or_activate() is False
    assert boxes == []
    assert "activated primary window" in stderr_buf.getvalue()

    # 3. Hung live PID: user accepts force-close -> terminates and takes over mutex
    k32, st = _fake_kernel32([183, 0])
    fake_ctypes = types.SimpleNamespace(windll=types.SimpleNamespace(kernel32=k32))
    terminated = []
    boxes = []
    with (
        patch.object(sys, "platform", "win32"),
        patch.object(launcher_win, "ctypes", fake_ctypes),
        patch.object(launcher_win, "_send_show_to_ipc", return_value=False),
        patch.object(launcher_win, "_find_other_nutsty_pids", return_value=[(9999, True)]),
        patch.object(launcher_win, "_terminate_pid", side_effect=lambda p: terminated.append(p) or True),
        patch.object(launcher_win, "_show_win_messagebox", side_effect=lambda *a: boxes.append(a) or 6),
        patch.object(launcher_win.time, "sleep", lambda _s: None),
    ):
        assert launcher_win._check_single_instance_or_activate() is True
    assert terminated == [9999]
    assert len(boxes) == 1

    # 4. Kernel-wedged zombie PID (is_still_active=False): shows error dialog instead of silent exit
    k32, st = _fake_kernel32([183, 183])
    fake_ctypes = types.SimpleNamespace(windll=types.SimpleNamespace(kernel32=k32))
    boxes = []
    stderr_buf = io.StringIO()
    with (
        patch.object(sys, "platform", "win32"),
        patch.object(launcher_win, "ctypes", fake_ctypes),
        patch.object(launcher_win, "_send_show_to_ipc", return_value=False),
        patch.object(launcher_win, "_find_other_nutsty_pids", return_value=[(12184, False)]),
        patch.object(launcher_win, "_read_ui_locale", return_value="vi"),
        patch.object(launcher_win, "_show_win_messagebox", side_effect=lambda *a: boxes.append(a) or 1),
        patch.object(launcher_win.time, "sleep", lambda _s: None),
        patch.object(sys, "stderr", stderr_buf),
    ):
        assert launcher_win._check_single_instance_or_activate() is False
    assert len(boxes) == 1
    assert "khởi động lại" in boxes[0][0]
    assert "activated primary window" not in stderr_buf.getvalue()
    launcher_win._single_instance_mutex = None


def main():
    test_update_script_guards()
    test_real_robocopy_preserves_staged_when_locked()
    test_single_instance_branches()
    print("test_updater_windows: OK")


if __name__ == "__main__":
    main()
