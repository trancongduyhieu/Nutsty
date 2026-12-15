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
import ctypes
import os
import subprocess
import sys

MARKER_NAME = "shortcuts_exe_path.txt"
ICON_MARKER_NAME = "shortcuts_app_icon.txt"

# Paths go through environment variables, so quotes or Vietnamese letters in a folder name are safe
_PS_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$sh = New-Object -ComObject WScript.Shell
$exe = $env:NUTSTY_SHORTCUT_EXE
$dir = Split-Path -Parent $exe
$iconLoc = if ($env:NUTSTY_SHORTCUT_ICON) { $env:NUTSTY_SHORTCUT_ICON } else { "$exe,0" }
function Set-Link([string]$lnk) {
    $s = $sh.CreateShortcut($lnk)
    $s.TargetPath = $exe
    $s.WorkingDirectory = $dir
    $s.IconLocation = $iconLoc
    $s.Description = 'Nutsty'
    $s.Save()
    Write-Output "fixed $lnk"
}
function Fix-Link([string]$folder, [bool]$create, [bool]$recurse) {
    if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { return }
    $primary = Join-Path $folder 'Nutsty.lnk'
    if (Test-Path -LiteralPath $primary) {
        $s = $sh.CreateShortcut($primary)
        $t = $s.TargetPath
        $missing = -not ($t -and (Test-Path -LiteralPath $t))
        $isNutsty = (-not $t) -or ([IO.Path]::GetFileName($t) -ieq 'Nutsty.exe')
        if ($missing -and $isNutsty) { Set-Link $primary }
    } elseif ($create) {
        Set-Link $primary
    }
    $items = if ($recurse) { Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue } else { Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -ErrorAction SilentlyContinue }
    foreach ($item in $items) {
        if ($item.FullName -ieq $primary) { continue }
        try {
            $s = $sh.CreateShortcut($item.FullName)
            $t = $s.TargetPath
            if ($t -and ([IO.Path]::GetFileName($t) -ieq 'Nutsty.exe') -and -not (Test-Path -LiteralPath $t)) {
                Set-Link $item.FullName
            }
        } catch {}
    }
}
Fix-Link ([Environment]::GetFolderPath('Programs')) $true $true
Fix-Link ([Environment]::GetFolderPath('Desktop')) $false $false
"""

_ICON_PS_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$sh = New-Object -ComObject WScript.Shell
$exe = [IO.Path]::GetFullPath($env:NUTSTY_SHORTCUT_EXE)
$iconLoc = $env:NUTSTY_SHORTCUT_ICON
if (-not $iconLoc) { return }
$appData = [Environment]::GetFolderPath('ApplicationData')
$targets = if ($env:NUTSTY_SHORTCUT_TEST_DIR) {
    @(@{ Path = $env:NUTSTY_SHORTCUT_TEST_DIR; Recurse = $true })
} else {
    @(
        @{ Path = [Environment]::GetFolderPath('Desktop'); Recurse = $false },
        @{ Path = [Environment]::GetFolderPath('Programs'); Recurse = $true },
        @{ Path = [Environment]::GetFolderPath('StartMenu'); Recurse = $false },
        @{ Path = (Join-Path $appData 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'); Recurse = $false },
        @{ Path = (Join-Path $appData 'Microsoft\Internet Explorer\Quick Launch\User Pinned\StartMenu'); Recurse = $false }
    )
}
foreach ($entry in $targets) {
    $folder = $entry.Path
    if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { continue }
    $items = if ($entry.Recurse) {
        Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue
    } else {
        Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -ErrorAction SilentlyContinue
    }
    foreach ($item in $items) {
        try {
            $s = $sh.CreateShortcut($item.FullName)
            $t = $s.TargetPath
            if (-not $t) { continue }
            $fullTarget = [IO.Path]::GetFullPath($t)
            if ($fullTarget -ine $exe) { continue }
            if ($s.IconLocation -ine $iconLoc) {
                $s.IconLocation = $iconLoc
                $s.Save()
                Write-Output $item.FullName
            }
        } catch {}
    }
}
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


def _run_powershell(script: str, env: dict, run=subprocess.run) -> list[str]:
    res = run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", script],
        env=env, capture_output=True, text=True, timeout=30,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    if res.returncode != 0:
        raise RuntimeError((res.stderr or "").strip()[:400] or f"powershell exited {res.returncode}")
    return [line for line in (res.stdout or "").splitlines() if line.strip()]


def _notify_shell_icons(paths: list[str]) -> None:
    """Tell Windows Explorer to reload Desktop, Start Menu, and Taskbar shortcut icons."""
    if sys.platform != "win32" or not paths:
        return
    try:
        shell32 = ctypes.windll.shell32
        SHCNE_UPDATEITEM = 0x00002000
        SHCNE_ASSOCCHANGED = 0x08000000
        SHCNF_PATHW = 0x0005
        SHCNF_IDLIST = 0x0000
        SHCNF_FLUSH = 0x1000
        for lnk in paths:
            shell32.SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSH, ctypes.c_wchar_p(lnk), None)
        shell32.SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST | SHCNF_FLUSH, None, None)
    except Exception:
        pass


def heal_shortcuts(exe_path, config_dir, icon_location=None, run=subprocess.run):
    """Returns the "fixed <path>" lines PowerShell printed, or None when nothing ran."""
    exe_path = os.path.abspath(exe_path)
    if running_packaged() or inside_source_checkout(exe_path) or not needs_check(exe_path, config_dir):
        return None
    env = dict(os.environ, NUTSTY_SHORTCUT_EXE=exe_path, NUTSTY_SHORTCUT_ICON=icon_location or f"{exe_path},0")
    lines = _run_powershell(_PS_SCRIPT, env, run=run)
    os.makedirs(config_dir, exist_ok=True)
    with open(os.path.join(config_dir, MARKER_NAME), "w", encoding="utf-8") as f:
        f.write(exe_path)
    return lines


def apply_shortcut_icon(exe_path, icon_location, config_dir=None, run=subprocess.run, notify=None):
    """Update Desktop, Start Menu, and pinned Taskbar shortcuts pointing at `exe_path`."""
    exe_path = os.path.abspath(exe_path)
    if (running_packaged() or inside_source_checkout(exe_path)
            or os.path.basename(exe_path).lower() != "nutsty.exe" or not icon_location):
        return None
    env = dict(os.environ, NUTSTY_SHORTCUT_EXE=exe_path, NUTSTY_SHORTCUT_ICON=icon_location)
    updated = _run_powershell(_ICON_PS_SCRIPT, env, run=run)
    if updated:
        (notify or _notify_shell_icons)(updated)
    if config_dir:
        os.makedirs(config_dir, exist_ok=True)
        with open(os.path.join(config_dir, ICON_MARKER_NAME), "w", encoding="utf-8") as f:
            f.write(f"{exe_path}|{icon_location}")
    return updated


def needs_icon_sync(exe_path, icon_location, config_dir) -> bool:
    try:
        with open(os.path.join(config_dir, ICON_MARKER_NAME), encoding="utf-8") as f:
            return f.read().strip() != f"{os.path.abspath(exe_path)}|{icon_location}"
    except OSError:
        return True


_OWNED_WINDOW_HICONS: dict[int, tuple[int, int]] = {}
_APPLIED_TASKBAR_STATE: dict[int, tuple[str, bool]] = {}


def _refresh_taskbar_tab(hwnd: int, user32) -> None:
    """Force Windows 11 XAML taskbar to drop its cached icon for `hwnd` and re-read WM_SETICON."""
    from ctypes import wintypes

    class _GUID(ctypes.Structure):
        _fields_ = [
            ("Data1", ctypes.c_uint32),
            ("Data2", ctypes.c_uint16),
            ("Data3", ctypes.c_uint16),
            ("Data4", ctypes.c_uint8 * 8),
        ]

    clsid = _GUID(0x56FDF344, 0xFD6D, 0x11D0, (0x95, 0x8A, 0x00, 0x60, 0x97, 0xC9, 0xA0, 0x90))
    iid = _GUID(0x56FDF342, 0xFD6D, 0x11D0, (0x95, 0x8A, 0x00, 0x60, 0x97, 0xC9, 0xA0, 0x90))
    ole32 = ctypes.windll.ole32
    co_hr = ole32.CoInitialize(None)
    ptr = ctypes.c_void_p()
    try:
        hr = ole32.CoCreateInstance(ctypes.byref(clsid), None, 1, ctypes.byref(iid), ctypes.byref(ptr))
        if hr != 0 or not ptr.value:
            return
        vtable = ctypes.cast(
            ctypes.cast(ptr, ctypes.POINTER(ctypes.c_void_p)).contents,
            ctypes.POINTER(ctypes.c_void_p),
        )
        release = ctypes.WINFUNCTYPE(ctypes.c_ulong, ctypes.c_void_p)(vtable[2])
        hr_init = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p)(vtable[3])
        add_tab = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p, wintypes.HWND)(vtable[4])
        delete_tab = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p, wintypes.HWND)(vtable[5])
        activate_tab = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p, wintypes.HWND)(vtable[6])
        try:
            hr_init(ptr)
            was_active = user32.GetForegroundWindow() == hwnd
            delete_tab(ptr, hwnd)
            add_tab(ptr, hwnd)
            if was_active:
                activate_tab(ptr, hwnd)
        finally:
            release(ptr)
    finally:
        if co_hr in (0, 1):
            ole32.CoUninitialize()


def refresh_window_taskbar_tab(hwnd: int) -> bool:
    """Re-register a visible non-tool `hwnd` with Windows Taskbar so it reloads its icon."""
    if sys.platform != "win32" or not hwnd:
        return False
    from ctypes import wintypes

    user32 = ctypes.windll.user32
    user32.GetForegroundWindow.restype = wintypes.HWND
    GWL_EXSTYLE = -20
    WS_EX_TOOLWINDOW = 0x00000080
    ex_style = int(user32.GetWindowLongW(hwnd, GWL_EXSTYLE))
    if not user32.IsWindowVisible(hwnd) or (ex_style & WS_EX_TOOLWINDOW):
        return False
    _refresh_taskbar_tab(hwnd, user32)
    return True


def apply_window_taskbar_icon(hwnd: int, ico_path: str | None, refresh_tab: bool = True) -> bool:
    """Update WM_SETICON, window class HICON, and optionally refresh the Windows taskbar tab."""
    if sys.platform != "win32" or not hwnd or not ico_path:
        return False
    ico_abs = os.path.abspath(str(ico_path))
    if not os.path.isfile(ico_abs):
        return False

    from ctypes import wintypes

    user32 = ctypes.windll.user32
    user32.LoadImageW.restype = wintypes.HANDLE
    user32.LoadImageW.argtypes = [
        wintypes.HINSTANCE, wintypes.LPCWSTR, wintypes.UINT, ctypes.c_int, ctypes.c_int, wintypes.UINT
    ]
    user32.DestroyIcon.restype = wintypes.BOOL
    user32.DestroyIcon.argtypes = [wintypes.HICON]
    user32.SendMessageW.restype = ctypes.c_ssize_t
    user32.SendMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
    set_class_long = getattr(user32, "SetClassLongPtrW", user32.SetClassLongW)
    set_class_long.restype = ctypes.c_ssize_t
    set_class_long.argtypes = [wintypes.HWND, ctypes.c_int, ctypes.c_ssize_t]
    user32.GetForegroundWindow.restype = wintypes.HWND

    is_visible = bool(user32.IsWindowVisible(hwnd))
    if _APPLIED_TASKBAR_STATE.get(hwnd) == (ico_abs, is_visible):
        if refresh_tab and is_visible:
            refresh_window_taskbar_tab(hwnd)
        return True

    IMAGE_ICON = 1
    LR_LOADFROMFILE = 0x00000010
    WM_SETICON = 0x0080
    ICON_SMALL = 0
    ICON_BIG = 1
    GCLP_HICON = -14
    GCLP_HICONSM = -34
    GWL_EXSTYLE = -20
    WS_EX_TOOLWINDOW = 0x00000080
    SWP_FRAMECHANGED = 0x0020
    SWP_NOMOVE = 0x0002
    SWP_NOSIZE = 0x0001
    SWP_NOZORDER = 0x0004
    SWP_NOACTIVATE = 0x0010

    h_big = int(user32.LoadImageW(
        None, ico_abs, IMAGE_ICON, user32.GetSystemMetrics(11), user32.GetSystemMetrics(12), LR_LOADFROMFILE
    ) or 0)
    h_sm = int(user32.LoadImageW(
        None, ico_abs, IMAGE_ICON, user32.GetSystemMetrics(49), user32.GetSystemMetrics(50), LR_LOADFROMFILE
    ) or 0)
    if not h_big and not h_sm:
        return False

    if h_big:
        user32.SendMessageW(hwnd, WM_SETICON, ICON_BIG, h_big)
        set_class_long(hwnd, GCLP_HICON, h_big)
    if h_sm:
        user32.SendMessageW(hwnd, WM_SETICON, ICON_SMALL, h_sm)
        set_class_long(hwnd, GCLP_HICONSM, h_sm)

    old_big, old_sm = _OWNED_WINDOW_HICONS.get(hwnd, (0, 0))
    _OWNED_WINDOW_HICONS[hwnd] = (h_big, h_sm)
    if old_big and old_big != h_big:
        user32.DestroyIcon(old_big)
    if old_sm and old_sm != h_sm:
        user32.DestroyIcon(old_sm)

    user32.SetWindowPos(
        hwnd, 0, 0, 0, 0, 0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED,
    )
    ex_style = int(user32.GetWindowLongW(hwnd, GWL_EXSTYLE))
    if refresh_tab and is_visible and not (ex_style & WS_EX_TOOLWINDOW):
        _refresh_taskbar_tab(hwnd, user32)

    _APPLIED_TASKBAR_STATE[hwnd] = (ico_abs, is_visible)
    return True
