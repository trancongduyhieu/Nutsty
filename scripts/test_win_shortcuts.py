#!/usr/bin/env python3
"""backend/win_shortcuts.py: runs once per exe path, skips repo builds, retries after a failure."""
import os
import sys
import tempfile
import types

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "backend"))

import win_shortcuts as ws  # noqa: E402


def fake_run(code=0, out="fixed C:\\Users\\a\\Start Menu\\Programs\\Nutsty.lnk\n"):
    calls = []

    def run(cmd, env=None, **kw):
        calls.append((cmd, env))
        return types.SimpleNamespace(returncode=code, stdout=out, stderr="boom" if code else "")
    return run, calls


def main():
    tmp = tempfile.mkdtemp()
    install = os.path.join(tmp, "Apps", "Nutsty mới")
    os.makedirs(install)
    exe = os.path.join(install, "Nutsty.exe")
    cfg = os.path.join(tmp, "cfg")

    run, calls = fake_run()
    fixed = ws.heal_shortcuts(exe, cfg, run=run)
    assert fixed == ["fixed C:\\Users\\a\\Start Menu\\Programs\\Nutsty.lnk"], fixed
    assert calls[0][0][0] == "powershell.exe"
    assert calls[0][1]["NUTSTY_SHORTCUT_EXE"] == exe, "exe path goes through the environment"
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
    print("win_shortcuts: all checks passed")


if __name__ == "__main__":
    main()
