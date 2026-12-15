#!/usr/bin/env python3
"""backend/win_shortcuts.py & backend/app_icons.py: shortcut repair, icon sync, and .ico generation."""
import os
import subprocess
import sys
import tempfile
import types
from pathlib import Path

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "backend"))

import app_icons  # noqa: E402
import win_shortcuts as ws  # noqa: E402


def fake_run(code=0, out="fixed C:\\Users\\a\\Start Menu\\Programs\\Nutsty.lnk\n"):
    calls = []

    def run(cmd, env=None, **kw):
        calls.append((cmd, env))
        return types.SimpleNamespace(returncode=code, stdout=out, stderr="boom" if code else "")
    return run, calls


def test_app_icons(tmp_path: Path):
    root = Path(ROOT)
    cfg = tmp_path / "cfg_icons"

    default_ico = app_icons.windows_ico_path(root, cfg, "default")
    assert default_ico.is_file() and default_ico.suffix == ".ico", default_ico

    sleepy_ico = app_icons.windows_ico_path(root, cfg, "sleepy")
    assert sleepy_ico.is_file() and sleepy_ico.parent == cfg / "app-icons"

    for custom in ("honey@deb06c", "sleepy@none"):
        png = app_icons.prepare_windows_icon(root, cfg, custom)
        ico = app_icons.windows_ico_path(root, cfg, custom)
        assert png.is_file() and ico.is_file(), (png, ico)
        assert ico.read_bytes()[:4] == b"\x00\x00\x01\x00", f"{custom} is not a valid ICO header"

    loc_default = app_icons.windows_shortcut_icon(root, cfg, "default", r"C:\Apps\Nutsty\Nutsty.exe")
    assert loc_default.lower().endswith(r"nutsty.exe,0"), loc_default

    loc_sleepy = app_icons.windows_shortcut_icon(root, cfg, "sleepy", r"C:\Apps\Nutsty\Nutsty.exe")
    assert loc_sleepy.endswith("sleepy.ico,0") and str(cfg) in loc_sleepy, loc_sleepy


def test_real_windows_lnk_roundtrip(tmp_path: Path):
    if sys.platform != "win32":
        return
    install = tmp_path / "Install"
    install.mkdir()
    exe = install / "Nutsty.exe"
    exe.write_bytes(b"stub")
    other_exe = install / "Other.exe"
    other_exe.write_bytes(b"stub")

    lnk_root = tmp_path / "Shortcuts"
    (lnk_root / "StartMenu" / "Programs").mkdir(parents=True)
    (lnk_root / "TaskBar").mkdir(parents=True)

    desktop_lnk = lnk_root / "Nutsty Player.lnk"
    start_lnk = lnk_root / "StartMenu" / "Programs" / "Nutsty.lnk"
    taskbar_lnk = lnk_root / "TaskBar" / "Nutsty.lnk"
    unrelated_lnk = lnk_root / "Other.lnk"

    create_ps = r"""
$ErrorActionPreference = 'Stop'
$sh = New-Object -ComObject WScript.Shell
foreach ($pair in @(
    @($env:L1, $env:EXE),
    @($env:L2, $env:EXE),
    @($env:L3, $env:EXE),
    @($env:L4, $env:OTHER)
)) {
    $s = $sh.CreateShortcut($pair[0])
    $s.TargetPath = $pair[1]
    $s.IconLocation = "$($pair[1]),0"
    $s.Save()
}
"""
    env = dict(
        os.environ,
        EXE=str(exe), OTHER=str(other_exe),
        L1=str(desktop_lnk), L2=str(start_lnk), L3=str(taskbar_lnk), L4=str(unrelated_lnk),
    )
    res = subprocess.run(["powershell.exe", "-NoProfile", "-Command", create_ps], env=env, capture_output=True, text=True)
    assert res.returncode == 0, res.stderr

    cfg = tmp_path / "cfg_real"
    sleepy_loc = app_icons.windows_shortcut_icon(Path(ROOT), cfg, "sleepy", str(exe))
    custom_loc = app_icons.windows_shortcut_icon(Path(ROOT), cfg, "honey@deb06c", str(exe))

    def test_run(cmd, env=None, **kw):
        env = dict(env or {}, NUTSTY_SHORTCUT_TEST_DIR=str(lnk_root))
        return subprocess.run(cmd, env=env, **kw)

    notified = []
    updated = ws.apply_shortcut_icon(str(exe), sleepy_loc, config_dir=str(cfg), run=test_run, notify=notified.append)
    assert len(updated) == 3, updated
    assert len(notified) == 1 and len(notified[0]) == 3

    # Second run with the same icon must be a no-op
    updated_again = ws.apply_shortcut_icon(str(exe), sleepy_loc, config_dir=str(cfg), run=test_run, notify=notified.append)
    assert updated_again == [], updated_again
    assert len(notified) == 1

    # Switch to custom @ color and verify IconLocation on disk
    updated_custom = ws.apply_shortcut_icon(str(exe), custom_loc, config_dir=str(cfg), run=test_run, notify=notified.append)
    assert len(updated_custom) == 3, updated_custom

    read_ps = r"""
$sh = New-Object -ComObject WScript.Shell
foreach ($p in @($env:L1, $env:L2, $env:L3, $env:L4)) {
    Write-Output ($sh.CreateShortcut($p)).IconLocation
}
"""
    r2 = subprocess.run(["powershell.exe", "-NoProfile", "-Command", read_ps], env=env, capture_output=True, text=True)
    assert r2.returncode == 0, r2.stderr
    locs = [line.strip() for line in r2.stdout.splitlines() if line.strip()]
    assert locs[:3] == [custom_loc, custom_loc, custom_loc], locs
    assert locs[3].lower().endswith("other.exe,0"), locs[3]


def test_real_window_taskbar_icon():
    if sys.platform != "win32" or os.environ.get("QT_QPA_PLATFORM") == "offscreen":
        return
    import ctypes
    from PySide6.QtGui import QGuiApplication, QWindow

    app = QGuiApplication.instance() or QGuiApplication([])
    w = QWindow()
    w.resize(200, 120)
    w.show()
    app.processEvents()
    hwnd = int(w.winId())
    assert hwnd > 0
    ico1 = os.path.join(ROOT, "assets", "icons", "nutsty.ico")
    ico2 = os.path.join(ROOT, "assets", "app-icons", "sleepy.ico")
    assert ws.apply_window_taskbar_icon(hwnd, ico1)
    h1_big = ctypes.windll.user32.SendMessageW(hwnd, 0x007F, 1, 0)
    h1_sm = ctypes.windll.user32.SendMessageW(hwnd, 0x007F, 0, 0)
    assert h1_big and h1_sm, (h1_big, h1_sm)

    assert ws.apply_window_taskbar_icon(hwnd, ico2, refresh_tab=False)
    assert ws.refresh_window_taskbar_tab(hwnd)
    h2_big = ctypes.windll.user32.SendMessageW(hwnd, 0x007F, 1, 0)
    h2_sm = ctypes.windll.user32.SendMessageW(hwnd, 0x007F, 0, 0)
    assert h2_big and h2_sm and h2_big != h1_big and h2_sm != h1_sm, (h1_big, h2_big, h1_sm, h2_sm)
    w.close()


def main():
    tmp = tempfile.mkdtemp()
    install = os.path.join(tmp, "Apps", "Nutsty mới")
    os.makedirs(install)
    exe = os.path.join(install, "Nutsty.exe")
    cfg = os.path.join(tmp, "cfg")

    run, calls = fake_run()
    fixed = ws.heal_shortcuts(exe, cfg, icon_location="C:\\Icons\\sleepy.ico,0", run=run)
    assert fixed == ["fixed C:\\Users\\a\\Start Menu\\Programs\\Nutsty.lnk"], fixed
    assert calls[0][0][0] == "powershell.exe"
    assert calls[0][1]["NUTSTY_SHORTCUT_EXE"] == exe, "exe path goes through the environment"
    assert calls[0][1]["NUTSTY_SHORTCUT_ICON"] == "C:\\Icons\\sleepy.ico,0"
    assert exe not in " ".join(calls[0][0]), "exe path is never spliced into the command"

    run, calls = fake_run()
    assert ws.heal_shortcuts(exe, cfg, run=run) is None and not calls, "same exe: no second run"

    moved = os.path.join(tmp, "Downloads", "Nutsty", "Nutsty.exe")
    os.makedirs(os.path.dirname(moved))
    run, calls = fake_run()
    ws.heal_shortcuts(moved, cfg, run=run)
    assert len(calls) == 1, "exe moved: shortcuts checked again"

    other = os.path.join(tmp, "Other", "Nutsty.exe")
    run, calls = fake_run(code=1)
    try:
        ws.heal_shortcuts(other, cfg, run=run)
        raise AssertionError("failure must raise")
    except RuntimeError:
        pass
    run, calls = fake_run()
    ws.heal_shortcuts(other, cfg, run=run)
    assert len(calls) == 1, "after a failure the next start tries again"

    repo = os.path.join(tmp, "repo")
    os.makedirs(os.path.join(repo, ".git"))
    os.makedirs(os.path.join(repo, "dist", "Nutsty"))
    run, calls = fake_run()
    assert ws.heal_shortcuts(os.path.join(repo, "dist", "Nutsty", "Nutsty.exe"), cfg, run=run) is None
    assert not calls, "a build inside the repo leaves the user's shortcuts alone"

    assert ws.needs_icon_sync(exe, "C:\\Icons\\sleepy.ico,0", cfg)
    notified = []
    run, calls = fake_run(out="C:\\Users\\a\\Desktop\\Nutsty Player.lnk\n")
    updated = ws.apply_shortcut_icon(exe, "C:\\Icons\\sleepy.ico,0", config_dir=cfg, run=run, notify=notified.append)
    assert updated == ["C:\\Users\\a\\Desktop\\Nutsty Player.lnk"], updated
    assert notified == [["C:\\Users\\a\\Desktop\\Nutsty Player.lnk"]], notified
    assert not ws.needs_icon_sync(exe, "C:\\Icons\\sleepy.ico,0", cfg)
    assert ws.needs_icon_sync(exe, "C:\\Icons\\clay.ico,0", cfg)

    test_app_icons(Path(tmp))
    test_real_windows_lnk_roundtrip(Path(tmp))
    test_real_window_taskbar_icon()
    print("win_shortcuts: all checks passed")


if __name__ == "__main__":
    main()
