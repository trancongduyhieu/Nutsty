#!/usr/bin/env python3
"""
Keep the Windows shortcuts to Nutsty pointing at the Nutsty.exe that is running now.

The Windows build is a portable zip: a new version is often unzipped into a new folder and the
old one deleted, which leaves "Nutsty.lnk" in the Start Menu or on the Desktop pointing at an exe
in the Recycle Bin. On the first start from a new place this:
  - creates Start Menu\\Programs\\Nutsty.lnk when there is none (so Nutsty shows up in Start search);
  - repoints Start Menu or Desktop "Nutsty.lnk" whose target no longer exists.
A shortcut whose target still exists (another copy the user keeps on purpose) or that points at
something other than Nutsty.exe is left alone. It runs once per exe path, so a shortcut the user
deleted is not recreated on every start.
"""
import os
import subprocess

MARKER_NAME = "shortcuts_exe_path.txt"

# Paths go through environment variables, so quotes or Vietnamese letters in a folder name are safe
_PS_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$sh = New-Object -ComObject WScript.Shell
$exe = $env:NUTSTY_SHORTCUT_EXE
$dir = Split-Path -Parent $exe
function Fix-Link([string]$folder, [bool]$create) {
    if (-not $folder) { return }
    $lnk = Join-Path $folder 'Nutsty.lnk'
    if (Test-Path -LiteralPath $lnk) {
        $s = $sh.CreateShortcut($lnk)
        $t = $s.TargetPath
        if ($t -and (Test-Path -LiteralPath $t)) { return }
        if ($t -and ([IO.Path]::GetFileName($t) -ne 'Nutsty.exe')) { return }
    } elseif ($create) {
        $s = $sh.CreateShortcut($lnk)
    } else { return }
    $s.TargetPath = $exe
    $s.WorkingDirectory = $dir
    $s.IconLocation = "$exe,0"
    $s.Description = 'Nutsty'
    $s.Save()
    Write-Output "fixed $lnk"
}
Fix-Link ([Environment]::GetFolderPath('Programs')) $true
Fix-Link ([Environment]::GetFolderPath('Desktop')) $false
"""


def inside_source_checkout(exe_path):
    """A build run from inside the repo (dist_*, a test copy) must not take over the user's shortcuts."""
    d = os.path.dirname(os.path.abspath(exe_path))
    for _ in range(6):
        if os.path.exists(os.path.join(d, ".git")):
            return True
        parent = os.path.dirname(d)
        if parent == d:
            break
        d = parent
    return False


def needs_check(exe_path, config_dir):
    try:
        with open(os.path.join(config_dir, MARKER_NAME), encoding="utf-8") as f:
            return f.read().strip() != os.path.abspath(exe_path)
    except OSError:
        return True


def running_packaged():
    """The Microsoft Store (MSIX) build: Windows makes its Start entry, and the exe path under
    WindowsApps changes with every version, so a .lnk to it would break on the next update."""
    try:
        import platform_compat as pc
        return bool(pc.IS_MSIX)
    except Exception:
        return False


def heal_shortcuts(exe_path, config_dir, run=subprocess.run):
    """Returns the "fixed <path>" lines PowerShell printed, or None when nothing ran."""
    exe_path = os.path.abspath(exe_path)
    if running_packaged() or inside_source_checkout(exe_path) or not needs_check(exe_path, config_dir):
        return None
    env = dict(os.environ, NUTSTY_SHORTCUT_EXE=exe_path)
    res = run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", _PS_SCRIPT],
        env=env, capture_output=True, text=True, timeout=30,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    if res.returncode != 0:
        # Try again on the next start; the marker is only written once the shortcuts are right
        raise RuntimeError((res.stderr or "").strip()[:400] or f"powershell exited {res.returncode}")
    os.makedirs(config_dir, exist_ok=True)
    with open(os.path.join(config_dir, MARKER_NAME), "w", encoding="utf-8") as f:
        f.write(exe_path)
    return [l for l in (res.stdout or "").splitlines() if l.strip()]
