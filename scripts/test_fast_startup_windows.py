#!/usr/bin/env python3
"""Tests for the fast-startup path on Windows: --background launch, launch-at-login registry
entry (default on once), and the single-instance branch a background launch must take."""
import io
import os
import shutil
import sys
import tempfile
import types
from unittest.mock import patch

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "backend"))

import launcher_win  # noqa: E402


class FakeWinreg:
    """In-memory stand-in for the winreg calls the launcher uses."""
    HKEY_CURRENT_USER = "HKCU"
    KEY_READ = 1
    KEY_SET_VALUE = 2
    REG_SZ = 1

    def __init__(self, values=None):
        self.values = dict(values or {})

    class _Key:
        def __enter__(self):
            return self

        def __exit__(self, *a):
            return False

    def OpenKey(self, _root, _path, _res=0, _access=0):
        return self._Key()

    def CreateKey(self, _root, _path):
        return self._Key()

    def QueryValueEx(self, _key, name):
        if name not in self.values:
            raise FileNotFoundError(name)
        return self.values[name], self.REG_SZ

    def SetValueEx(self, _key, name, _res, _typ, value):
        self.values[name] = value

    def DeleteValue(self, _key, name):
        if name not in self.values:
            raise FileNotFoundError(name)
        del self.values[name]


def test_parse_launch_flags():
    hidden, argv = launcher_win._parse_launch_flags(["Nutsty.exe", "--background"])
    assert hidden is True and argv == ["Nutsty.exe"]
    hidden, argv = launcher_win._parse_launch_flags(["Nutsty.exe"])
    assert hidden is False and argv == ["Nutsty.exe"]
    hidden, argv = launcher_win._parse_launch_flags(["Nutsty.exe", "--foo", "--background"])
    assert hidden is True and argv == ["Nutsty.exe", "--foo"]


def test_autostart_command_frozen_and_source():
    with patch.object(sys, "frozen", True, create=True), \
         patch.object(sys, "executable", r"C:\Apps\Nutsty\Nutsty.exe"):
        assert launcher_win._autostart_command() == r'"C:\Apps\Nutsty\Nutsty.exe" --background'
    with patch.object(sys, "frozen", False, create=True), \
         patch.object(sys, "executable", r"C:\repo\venv\Scripts\python.exe"), \
         patch.object(launcher_win.os.path, "isfile", lambda p: p.endswith("pythonw.exe")):
        cmd = launcher_win._autostart_command()
        assert cmd.startswith(r'"C:\repo\venv\Scripts\pythonw.exe" "')
        assert cmd.endswith('launcher_win.py" --background')


def test_launch_at_login_roundtrip():
    reg = FakeWinreg()
    with patch.object(launcher_win, "_autostart_command", return_value='"X.exe" --background'):
        assert launcher_win._get_launch_at_login(reg) is False
        assert launcher_win._set_launch_at_login(True, reg) is True
        assert reg.values["Nutsty"] == '"X.exe" --background'
        assert launcher_win._get_launch_at_login(reg) is True
        assert launcher_win._set_launch_at_login(False, reg) is True
        assert "Nutsty" not in reg.values
        # turning off twice is not an error
        assert launcher_win._set_launch_at_login(False, reg) is True


def test_autostart_default_applies_once_and_refreshes_path():
    tmp = tempfile.mkdtemp(prefix="nutsty-autostart-test-")
    try:
        reg = FakeWinreg()
        with patch.object(launcher_win, "_autostart_command", return_value='"A.exe" --background'):
            launcher_win._apply_autostart_default(tmp, reg)
        assert reg.values["Nutsty"] == '"A.exe" --background', "first run turns launch-at-login on"

        # user turned it off in Settings: a later start must not turn it back on
        del reg.values["Nutsty"]
        with patch.object(launcher_win, "_autostart_command", return_value='"A.exe" --background'):
            launcher_win._apply_autostart_default(tmp, reg)
        assert "Nutsty" not in reg.values

        # still on but the install moved: the entry follows the new exe
        reg.values["Nutsty"] = '"A.exe" --background'
        with patch.object(launcher_win, "_autostart_command", return_value='"B.exe" --background'):
            launcher_win._apply_autostart_default(tmp, reg)
        assert reg.values["Nutsty"] == '"B.exe" --background'
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def test_background_launch_never_pulls_primary_window_forward():
    state = {"err": 183}

    class FakeK32:
        def CreateMutexW(self, *_a):
            return 0x1234

        def GetLastError(self):
            return state["err"]

        def ReleaseMutex(self, _h):
            return 1

        def CloseHandle(self, _h):
            return 1

    fake_ctypes = types.SimpleNamespace(windll=types.SimpleNamespace(kernel32=FakeK32()))
    shows, boxes = [], []
    with patch.object(sys, "platform", "win32"), \
         patch.object(launcher_win, "ctypes", fake_ctypes), \
         patch.object(launcher_win, "_send_show_to_ipc", side_effect=lambda *a, **k: shows.append(a) or True), \
         patch.object(launcher_win, "_show_win_messagebox", side_effect=lambda *a: boxes.append(a) or 1), \
         patch.object(sys, "stderr", io.StringIO()):
        assert launcher_win._check_single_instance_or_activate(background=True) is False
    assert shows == [] and boxes == []
    launcher_win._single_instance_mutex = None


def test_splash_geometry_matches_main_window():
    # 1920x1040 work area: the main window keeps its 1280x820 size, centered
    assert launcher_win._main_window_geometry(0, 0, 1920, 1040) == (320, 110, 1280, 820)
    # small screen: clamped like compat FloatingWindow (width - 16, height - 30)
    assert launcher_win._main_window_geometry(0, 0, 1024, 738) == (8, 15, 1008, 708)
    # work area offset by a left/top taskbar
    assert launcher_win._main_window_geometry(48, 0, 1872, 1080) == (48 + 296, 130, 1280, 820)


def main():
    test_parse_launch_flags()
    test_autostart_command_frozen_and_source()
    test_launch_at_login_roundtrip()
    test_autostart_default_applies_once_and_refreshes_path()
    test_background_launch_never_pulls_primary_window_forward()
    test_splash_geometry_matches_main_window()
    print("test_fast_startup_windows: OK")


if __name__ == "__main__":
    main()
