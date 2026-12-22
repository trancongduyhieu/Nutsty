#!/usr/bin/env python3
"""
Nutsty Cross-Platform Launcher (Windows & Desktop Qt Quick)
Launches Nutsty with PySide6 / PyQt6, injects compatibility bridges for Quickshell APIs,
starts background services, and displays the main window.
"""
import os
import sys
import json
import time
import subprocess
import threading
import asyncio
import concurrent.futures
import ctypes
from ctypes import wintypes
from pathlib import Path

def _detect_virtualbox_gpu() -> bool:
    """
    Detect if Oracle VirtualBox is the ACTIVE display adapter attached to desktop.
    VirtualBox WDDM driver has BugCheck 0x10E crash under Qt D3D11 MultiEffect and requires OpenGL.
    Bare metal (Intel/NVIDIA/AMD) and QEMU/KVM/VMware must use Direct3D 11 to avoid 50%+ CPU Software OpenGL.
    """
    if sys.platform != "win32":
        return False
    try:
        import ctypes
        from ctypes import wintypes
        class DISPLAY_DEVICEW(ctypes.Structure):
            _fields_ = [
                ('cb', wintypes.DWORD),
                ('DeviceName', wintypes.WCHAR * 32),
                ('DeviceString', wintypes.WCHAR * 128),
                ('StateFlags', wintypes.DWORD),
                ('DeviceID', wintypes.WCHAR * 128),
                ('DeviceKey', wintypes.WCHAR * 128)
            ]
        user32 = ctypes.windll.user32
        i = 0
        while True:
            dd = DISPLAY_DEVICEW()
            dd.cb = ctypes.sizeof(dd)
            if not user32.EnumDisplayDevicesW(None, i, ctypes.byref(dd), 0):
                break
            i += 1
            if dd.StateFlags & 0x1:  # DISPLAY_DEVICE_ATTACHED_TO_DESKTOP
                s = dd.DeviceString.lower()
                did = dd.DeviceID.lower()
                if "virtualbox" in s or "vbox" in s or "innotek" in s or "ven_80ee" in did:
                    return True
    except Exception:
        pass
    return False


# Select RHI graphics backend:
# Direct3D 11 backend enables Windows DirectComposition and fast hardware/WARP rasterization.
# Only active VirtualBox WDDM adapter falls back to OpenGL.
if sys.platform == "win32" and not os.environ.get("QSG_RHI_BACKEND", "").strip():
    if _detect_virtualbox_gpu():
        os.environ["QSG_RHI_BACKEND"] = "opengl"
    else:
        os.environ["QSG_RHI_BACKEND"] = "d3d11"

# Register active launcher instance in sys.modules so background threads (like auth_server) get the active instance
sys.modules["launcher_win"] = sys.modules[__name__]

# Safe logging for Windows PyInstaller GUI mode (where sys.stdout/stderr are None)
class SafeLogWriter:
    def __init__(self, log_path=None):
        self.log_file = None
        if log_path:
            try:
                os.makedirs(os.path.dirname(log_path), exist_ok=True)
                self.log_file = open(log_path, "a", encoding="utf-8", errors="replace")
            except Exception:
                pass

    def write(self, s):
        if self.log_file:
            try:
                self.log_file.write(str(s))
                self.log_file.flush()
            except Exception:
                pass

    def flush(self):
        if self.log_file:
            try:
                self.log_file.flush()
            except Exception:
                pass

class ThreadLocalStream:
    def __init__(self, default_stream):
        self._local = threading.local()
        self._default = default_stream

    def set_stream(self, stream):
        self._local.stream = stream

    def clear_stream(self):
        if hasattr(self._local, "stream"):
            del self._local.stream

    def write(self, s):
        stream = getattr(self._local, "stream", self._default)
        if stream:
            try:
                return stream.write(s)
            except Exception:
                pass

    def flush(self):
        stream = getattr(self._local, "stream", self._default)
        if stream and hasattr(stream, "flush"):
            try:
                return stream.flush()
            except Exception:
                pass

    def fileno(self):
        # route_dispatcher --serve answers nutsty-daemon on a dup of this descriptor
        return getattr(self._local, "stream", self._default).fileno()

if sys.platform == "win32":
    if sys.stdout and hasattr(sys.stdout, "reconfigure"):
        try:
            sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass
    if sys.stderr and hasattr(sys.stderr, "reconfigure"):
        try:
            sys.stderr.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

log_dir = os.path.join(os.environ.get("TEMP", os.path.expanduser("~")), "nutsty")
log_file_path = os.path.join(log_dir, "launcher.log")
default_out = sys.stdout if sys.stdout is not None else SafeLogWriter(log_file_path)
default_err = sys.stderr if sys.stderr is not None else SafeLogWriter(log_file_path)

sys.stdout = ThreadLocalStream(default_out)
sys.stderr = ThreadLocalStream(default_err)

# Resolve App and Resource Root across source runs and PyInstaller onedir bundles
def resolve_app_root():
    if getattr(sys, "frozen", False):
        meipass = getattr(sys, "_MEIPASS", None)
        if meipass and os.path.exists(os.path.join(meipass, "shell.qml")):
            return meipass
        exe_dir = os.path.dirname(sys.executable)
        # Prioritize root portable directory if shell.qml is present
        if os.path.exists(os.path.join(exe_dir, "shell.qml")):
            return exe_dir
        internal_dir = os.path.join(exe_dir, "_internal")
        if os.path.exists(os.path.join(internal_dir, "shell.qml")):
            return internal_dir
        return meipass or exe_dir
    return os.path.dirname(os.path.abspath(__file__))

APP_ROOT = resolve_app_root()
os.environ["NUTSTY_APP_DIR"] = APP_ROOT
if "HOME" not in os.environ:
    os.environ["HOME"] = os.path.expanduser("~")

bin_dir = os.path.join(APP_ROOT, "bin")
if os.path.exists(bin_dir) and bin_dir not in os.environ.get("PATH", ""):
    os.environ["PATH"] = bin_dir + os.pathsep + os.environ.get("PATH", "")

sys.path.insert(0, os.path.join(APP_ROOT, "backend"))

import platform_compat as pc
import app_icons
import font_store
pc.configure_windows_ssl()

# The backend now runs inside this console-less GUI process, so every console program it
# or a library (yt-dlp -> ffmpeg/node, nutsty-bridge, ffprobe) starts would open a cmd window
# that flashes on each track change. Default to CREATE_NO_WINDOW unless a caller chose flags.
if pc.IS_WINDOWS:
    _CREATE_NO_WINDOW = 0x08000000
    _orig_popen_init = subprocess.Popen.__init__

    def _popen_init_no_console(self, *args, **kwargs):
        if not kwargs.get("creationflags"):
            kwargs["creationflags"] = _CREATE_NO_WINDOW
        _orig_popen_init(self, *args, **kwargs)

    subprocess.Popen.__init__ = _popen_init_no_console

sys_argv_lock = threading.Lock()

BACKEND_MAP = {
    "player_daemon.py": "player_daemon",
    "social_socket.py": "social_socket",
    "auth_server.py": "auth_server",
    "download_manager.py": "download_manager",
    "library.py": "library",
    "palette_extractor.py": "palette_extractor",
    "lyrics_helper.py": "lyrics_helper",
    "playlist_manager.py": "playlist_manager",
    "ytmusic_helper.py": "ytmusic_helper",
    "social_notes.py": "social_notes",
    "browser_login.py": "browser_login",
    "spotify_importer.py": "spotify_importer",
    "updater.py": "updater",
    "cache_manager.py": "cache_manager",
    "stream_resolver.py": "stream_resolver",
    "route_dispatcher.py": "route_dispatcher",
    "nutsty-library": "library",
    "nutsty-library.exe": "library",
}

def _fills_screen(visibility):
    """True for QWindow.Visibility Maximized (4) or FullScreen (5). PySide6 hands
    the enum back as a plain Enum, which never equals an int, so unwrap .value."""
    try:
        return int(getattr(visibility, "value", visibility)) in (4, 5)
    except (TypeError, ValueError):
        return False

def _backend_script_name(arg):
    """BACKEND_MAP key for a script argument. Inside the PyInstaller bundle a
    module's __file__ ends in .pyc, so a module that respawns itself passes that."""
    base = os.path.basename(arg)
    if base.lower().endswith(".pyc"):
        base = base[:-1]
    return base

# Backend CLI Dispatcher: Prevents re-launching GUI when invoked as backend worker
def check_cli_dispatch():
    """
    If Nutsty.exe is invoked with backend script arguments (e.g. from QML Process
    or external scripts), dispatch to that script in headless mode and exit.
    This prevents fork bombs and infinite window popup loops.
    """
    args = sys.argv[1:]
    if not args:
        return
    if args and args[0] == "-c":
        cmd_code = args[1] if len(args) > 1 else ""
        sys.argv = [sys.argv[0]] + list(args[2:])
        try:
            exec(cmd_code, {"__name__": "__main__", "sys": sys, "os": os})
            sys.exit(0)
        except SystemExit as se:
            sys.exit(se.code if isinstance(se.code, int) else 0)
        except Exception as e:
            sys.stderr.write(f"Error executing CLI -c: {e}\n")
            sys.exit(1)
    for i, a in enumerate(args):
        base_a = _backend_script_name(a)
        if base_a in BACKEND_MAP:
            mod_name = BACKEND_MAP[base_a]
            sys.argv = [a] + args[i + 1:]
            try:
                # Windowed PyInstaller omits Python stdio even when startStream
                # provided a pair of pipes. Restore them only for these helpers.
                if sys.platform == "win32" and (mod_name == "social_socket" or
                        (mod_name == "player_daemon" and sys.argv[1:2] == ["owner"])):
                    import _winapi
                    import msvcrt
                    if sys.stdin is None:
                        fd = msvcrt.open_osfhandle(_winapi.GetStdHandle(_winapi.STD_INPUT_HANDLE), os.O_RDONLY)
                        sys.stdin = os.fdopen(fd, "r", encoding="utf-8")
                    elif hasattr(sys.stdin, "reconfigure"):
                        sys.stdin.reconfigure(encoding="utf-8")
                    if isinstance(default_out, SafeLogWriter):
                        fd = msvcrt.open_osfhandle(_winapi.GetStdHandle(_winapi.STD_OUTPUT_HANDLE), os.O_WRONLY)
                        sys.stdout = os.fdopen(fd, "w", encoding="utf-8", buffering=1)
                import importlib
                mod = importlib.import_module(mod_name)
                if hasattr(mod, "handle_cli"):
                    mod.handle_cli(args[i + 1:])
                elif hasattr(mod, "main"):
                    mod.main()
                else:
                    import runpy
                    runpy.run_module(mod_name, run_name="__main__", alter_sys=True)
                sys.exit(0)
            except SystemExit as se:
                sys.exit(se.code if isinstance(se.code, int) else 0)
            except Exception as e:
                sys.stderr.write(f"Error running {base_a}: {e}\n")
                sys.exit(1)
    # A script argument means a worker launch. Falling through would run main(),
    # whose single-instance check sends SHOW and pulls the hidden window over a game.
    for a in args:
        if a.lower().endswith((".py", ".pyc")):
            sys.stderr.write(f"Unknown backend script {os.path.basename(a)}; not opening the GUI.\n")
            sys.exit(2)

# Run CLI dispatch check immediately
check_cli_dispatch()

_MUTEX_NAME = r"Local\Nutsty_Master_SingleInstance_Mutex_Apple"
_SINGLE_INSTANCE_IPC = "Nutsty_Single_Instance_IPC"
BACKGROUND_FLAG = "--background"


def _parse_launch_flags(argv):
    """(start_hidden, argv without the flag). --background is the launch-at-login start:
    Nutsty loads behind the tray icon so a later click only has to show the window."""
    rest = [a for a in argv if a != BACKGROUND_FLAG]
    return len(rest) != len(argv), rest


START_HIDDEN, sys.argv = _parse_launch_flags(sys.argv)
if not START_HIDDEN and pc.IS_MSIX:
    # The Store build's startup task cannot pass --background; it is told apart by activation kind
    from win_package import launched_by_startup_task
    START_HIDDEN = launched_by_startup_task()


def _early_activate_existing_instance(start_hidden: bool):
    """Before importing Qt (~0.5 s): when Nutsty already runs, hand it SHOW over the
    QLocalServer pipe and exit. Any failure falls through to the full check in main()."""
    if sys.platform != "win32":
        return
    try:
        k32 = ctypes.windll.kernel32
        SYNCHRONIZE = 0x00100000
        h = k32.OpenMutexW(SYNCHRONIZE, False, _MUTEX_NAME)
        if not h:
            return
        k32.CloseHandle(h)
    except Exception:
        return
    if start_hidden:
        sys.exit(0)  # a login start finds Nutsty already running: nothing to do
    try:
        with open(r"\\.\pipe" + "\\" + _SINGLE_INSTANCE_IPC, "wb", buffering=0) as pipe:
            pipe.write(b"SHOW")
    except OSError:
        return
    sys.exit(0)


if __name__ == "__main__":
    _early_activate_existing_instance(START_HIDDEN)

# Detect Qt bindings (PySide6 or PyQt6)
try:
    from PySide6.QtCore import QObject, Qt, Signal, Property, Slot, QUrl, QTimer, QThread, QRect, QAbstractNativeEventFilter
    from PySide6.QtGui import QGuiApplication, QIcon, QWindow, QRegion
    from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType, QmlAttached
    from PySide6.QtQuick import QQuickWindow
    IS_PYSIDE = True
except ImportError:
    try:
        from PyQt6.QtCore import QObject, Qt, pyqtSignal as Signal, pyqtProperty as Property, pyqtSlot as Slot, QUrl, QTimer, QThread, QRect, QAbstractNativeEventFilter
        from PyQt6.QtGui import QGuiApplication, QIcon, QWindow, QRegion
        from PyQt6.QtQml import QQmlApplicationEngine, qmlRegisterType
        from PyQt6.QtQuick import QQuickWindow
        IS_PYSIDE = False
    except ImportError:
        sys.stderr.write("Fatal: Neither PySide6 nor PyQt6 is installed.\n")
        sys.stderr.write("Please run: pip install PySide6\n")
        sys.exit(1)

# Animated icons set font.variableAxes, which needs Qt 6.7; older Qt still runs with static icons
try:
    from PySide6.QtCore import qVersion as _qt_version
except ImportError:
    from PyQt6.QtCore import qVersion as _qt_version
if tuple(int(p) for p in _qt_version().split(".")[:2]) < (6, 7):
    sys.stderr.write(f"Warning: Qt {_qt_version()} is older than 6.7; icons stay static. "
                     "Run: pip install --upgrade -r requirements_win.txt\n")

class NativeHitTestFilter(QAbstractNativeEventFilter):
    """
    Win32 WM_NCHITTEST filter for transparent layered windows (DesktopLyricsWidget & PanelWindow).
    Allows interactive areas to receive mouse clicks/dragging while passing through clicks outside
    to the Windows desktop/background without breaking DWM per-pixel alpha or causing white boxes.
    Supports Windows Per-Monitor High-DPI display scaling (125%, 150%, 200%).
    """
    def __init__(self):
        super().__init__()
        self._masks = {}  # hwnd -> (x, y, w, h)
        self._panel_hwnds = set()
        self._lock = threading.RLock()

    def register_panel_hwnd(self, hwnd: int):
        with self._lock:
            self._panel_hwnds.add(hwnd)

    def set_mask(self, hwnd: int, x: int, y: int, w: int, h: int):
        with self._lock:
            self._panel_hwnds.add(hwnd)
            if w <= 0 or h <= 0:
                self._masks[hwnd] = None
            else:
                self._masks[hwnd] = (int(x), int(y), int(w), int(h))

    def clear_mask(self, hwnd: int):
        with self._lock:
            self._masks[hwnd] = None

    def nativeEventFilter(self, eventType, message):
        if eventType == b"windows_generic_MSG" or eventType == "windows_generic_MSG":
            try:
                msg = wintypes.MSG.from_address(int(message))
                if msg.message == 0x0084:  # WM_NCHITTEST
                    target_hwnd = int(msg.hWnd)
                    with self._lock:
                        if target_hwnd in self._panel_hwnds or target_hwnd in self._masks:
                            rect = self._masks.get(target_hwnd)
                            user32 = ctypes.windll.user32
                            if not rect:
                                rc = wintypes.RECT()
                                if hasattr(user32, "GetWindowRect") and user32.GetWindowRect(target_hwnd, ctypes.byref(rc)):
                                    if 0 < (rc.right - rc.left) <= 300 and 0 < (rc.bottom - rc.top) <= 300:
                                        return False, 0
                                return True, -1  # HTTRANSPARENT: clicks pass through to desktop
                            pt = wintypes.POINT()
                            pt.x = ctypes.c_short(msg.lParam & 0xFFFF).value
                            pt.y = ctypes.c_short((msg.lParam >> 16) & 0xFFFF).value
                            user32 = ctypes.windll.user32
                            if hasattr(user32, "ScreenToClient"):
                                user32.ScreenToClient.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.POINT)]
                                user32.ScreenToClient.restype = wintypes.BOOL
                                user32.ScreenToClient(target_hwnd, ctypes.byref(pt))

                            # Handle Windows High-DPI scaling (physical pixels -> DIP logical pixels)
                            dpr = 1.0
                            if hasattr(user32, "GetDpiForWindow"):
                                user32.GetDpiForWindow.argtypes = [wintypes.HWND]
                                user32.GetDpiForWindow.restype = wintypes.UINT
                                dpi = user32.GetDpiForWindow(target_hwnd)
                                if dpi > 0:
                                    dpr = dpi / 96.0

                            px = pt.x / dpr
                            py = pt.y / dpr
                            rx, ry, rw, rh = rect
                            if rx <= px <= (rx + rw) and ry <= py <= (ry + rh):
                                return False, 0  # Inside interactive box: process event
                            return True, -1  # Outside: pass through to desktop/window below
            except Exception:
                pass
        return False, 0

native_filter = NativeHitTestFilter()

# Reusable Thread Pool for background tasks and IPC status queries (prevents 14,400 OS threads/hour)
_WORKER_POOL = concurrent.futures.ThreadPoolExecutor(max_workers=4, thread_name_prefix="NutstyWorker")

def _safe_submit(fn, *args, **kwargs):
    try:
        return _WORKER_POOL.submit(fn, *args, **kwargs)
    except RuntimeError:
        return None
    except Exception as e:
        sys.stderr.write(f"_safe_submit error: {e}\n")
        return None

tray_icon_ref = [None]
bridge_ref = [None]
# Set while desktop lyrics are on: the wallpaper palette watcher waits on it (shell.qml drives it)
WALLPAPER_WATCH = threading.Event()
WALLPAPER_WATCH.set()
main_win_ref = [None]
engine_ref = [None]

def request_open_settings(tab: int = 0, mock_update: bool = False):
    try:
        from PySide6.QtCore import QTimer, QObject
        def _do():
            if bridge_ref[0]:
                try:
                    bridge_ref[0].openSettingsRequested.emit(tab)
                except Exception:
                    pass
            w = main_win_ref[0]
            if not w:
                try:
                    from PySide6.QtGui import QGuiApplication
                    for tw in QGuiApplication.topLevelWindows():
                        if tw.width() >= 500:
                            w = tw
                            main_win_ref[0] = tw
                            break
                except Exception:
                    pass
            if w:
                try:
                    w.setProperty("visible", True)
                    if bridge_ref[0]:
                        bridge_ref[0].restoreWindow(w)
                    search_targets = [w]
                    if hasattr(w, "contentItem") and w.contentItem():
                        search_targets.append(w.contentItem())
                    if engine_ref[0]:
                        search_targets.extend(engine_ref[0].rootObjects())
                    
                    found_modal = False
                    for st in search_targets:
                        if hasattr(st, "findChildren"):
                            for child in st.findChildren(QObject):
                                oname = child.objectName() if hasattr(child, "objectName") else ""
                                if oname == "settingsModal":
                                    child.setProperty("currentTab", tab)
                                    child.setProperty("visible", True)
                                    found_modal = True
                                elif oname == "mainWindow":
                                    child.setProperty("visible", True)
                                    if mock_update:
                                        child.setProperty("hasAppUpdate", True)
                                        child.setProperty("latestVersion", "v2.2.0")
                                        child.setProperty("appVersion", "2.2.0")
                                        child.setProperty("updateUrl", "https://github.com/trancongduyhieu/Nutsty/releases")
                    sys.stderr.write(f"request_open_settings: found_modal={found_modal}\n")
                except Exception as e:
                    sys.stderr.write(f"request_open_settings _do error: {e}\n")
        QTimer.singleShot(0, _do)
    except Exception as e:
        sys.stderr.write(f"request_open_settings error: {e}\n")

def grab_screenshot(save_path: str = "") -> str:
    import tempfile
    if not save_path:
        save_path = os.path.join(tempfile.gettempdir(), "nutsty_rendered.png")
    w = main_win_ref[0]
    if not w:
        try:
            from PySide6.QtGui import QGuiApplication
            for tw in QGuiApplication.topLevelWindows():
                if tw.width() >= 500:
                    w = tw
                    main_win_ref[0] = tw
                    break
        except Exception:
            pass
    if w:
        try:
            if hasattr(w, "grabWindow"):
                img = w.grabWindow()
                img.save(save_path)
                return save_path
        except Exception as e:
            sys.stderr.write(f"grab_screenshot error: {e}\n")
    return ""


def trim_working_set():
    """Flushes unreferenced virtual pages from physical RAM working set.
    Prevents Windows NT memory manager from hoarding idle initialization buffers,
    PyInstaller runtime caches, and stale texture memory.
    """
    if pc.IS_WINDOWS:
        try:
            import gc
            gc.collect()
            kernel32 = ctypes.windll.kernel32
            psapi = ctypes.windll.psapi
            pid = kernel32.GetCurrentProcessId()
            h_proc = kernel32.OpenProcess(0x1F0FFF, False, pid)
            if h_proc:
                psapi.EmptyWorkingSet(h_proc)
                kernel32.CloseHandle(h_proc)
        except Exception:
            pass


def panel_box_covered(hwnd):
    """True when every pixel of `hwnd`'s clip region (or rect) sits under other visible
    windows above it in z-order. DWM keeps composing covered windows, and Qt never learns
    it is hidden, so a bottom-pinned panel otherwise animates for nobody."""
    if not pc.IS_WINDOWS or not hwnd:
        return False
    u32, gdi = ctypes.windll.user32, ctypes.windll.gdi32
    HWND, HRGN = wintypes.HWND, wintypes.HANDLE
    u32.GetWindow.restype = HWND
    u32.GetWindow.argtypes = [HWND, wintypes.UINT]
    u32.GetTopWindow.restype = HWND
    u32.GetTopWindow.argtypes = [HWND]
    u32.GetWindowRgn.argtypes = [HWND, HRGN]
    u32.GetWindowLongPtrW.restype = ctypes.c_ssize_t
    u32.GetWindowLongPtrW.argtypes = [HWND, ctypes.c_int]
    gdi.CreateRectRgn.restype = HRGN
    gdi.CombineRgn.argtypes = [HRGN, HRGN, HRGN, ctypes.c_int]
    gdi.OffsetRgn.argtypes = [HRGN, ctypes.c_int, ctypes.c_int]
    gdi.DeleteObject.argtypes = [HRGN]
    NULLREGION, ERROR, RGN_DIFF = 1, 0, 4
    WS_EX_TRANSPARENT = 0x20
    me = ctypes.c_void_p(hwnd).value

    rect = wintypes.RECT()
    if not u32.GetWindowRect(HWND(me), ctypes.byref(rect)):
        return False
    target = gdi.CreateRectRgn(0, 0, 0, 0)
    try:
        kind = u32.GetWindowRgn(HWND(me), target)
        if kind == ERROR:  # no clip region: the whole window counts
            gdi.DeleteObject(target)
            target = gdi.CreateRectRgn(rect.left, rect.top, rect.right, rect.bottom)
        elif kind == NULLREGION:
            return False
        else:
            gdi.OffsetRgn(target, rect.left, rect.top)

        dwm = ctypes.windll.dwmapi
        h = u32.GetTopWindow(None)
        guard = 0
        while h and ctypes.c_void_p(h).value != me and guard < 4096:
            guard += 1
            hw = HWND(h)
            if u32.IsWindowVisible(hw) and not u32.IsIconic(hw) \
                    and not (u32.GetWindowLongPtrW(hw, -20) & WS_EX_TRANSPARENT):
                cloaked = ctypes.c_int(0)
                dwm.DwmGetWindowAttribute(hw, 14, ctypes.byref(cloaked), 4)  # DWMWA_CLOAKED
                r = wintypes.RECT()
                # Visible frame only; GetWindowRect includes the invisible resize borders.
                if dwm.DwmGetWindowAttribute(hw, 9, ctypes.byref(r), ctypes.sizeof(r)) != 0:
                    u32.GetWindowRect(hw, ctypes.byref(r))
                if not cloaked.value and r.right > r.left and r.bottom > r.top:
                    other = gdi.CreateRectRgn(r.left, r.top, r.right, r.bottom)
                    left = gdi.CombineRgn(target, target, other, RGN_DIFF)
                    gdi.DeleteObject(other)
                    if left == NULLREGION:
                        return True
            h = u32.GetWindow(h, 2)  # GW_HWNDNEXT
        return False
    finally:
        gdi.DeleteObject(target)


def _load_windows_app_icon_bundle(choice: str) -> tuple[QIcon, str]:
    if "@" in choice:
        app_icons.prepare_windows_icon(Path(APP_ROOT), pc.get_config_path(), choice)
    ico_path = app_icons.windows_ico_path(Path(APP_ROOT), pc.get_config_path(), choice)
    ico_str = str(ico_path) if ico_path.suffix.lower() == ".ico" and ico_path.is_file() else ""
    icon = QIcon(str(ico_path))
    if icon.isNull():
        png_path = (app_icons.prepare_windows_icon(Path(APP_ROOT), pc.get_config_path(), choice)
                    if "@" in choice else app_icons.icon_path(Path(APP_ROOT), choice))
        icon = QIcon(str(png_path))
    return icon, ico_str


def _load_windows_app_icon(choice: str) -> QIcon:
    return _load_windows_app_icon_bundle(choice)[0]


_current_app_ico_path = [""]


def _apply_win32_taskbar_icon_to_window(w, ico_path: str, refresh_tab: bool = True) -> None:
    if not pc.IS_WINDOWS or not ico_path or not hasattr(w, "winId"):
        return
    try:
        if bool(w.property("isDesktopBottomPanel")):
            return
        hwnd = int(w.winId())
        if hwnd > 0:
            from win_shortcuts import apply_window_taskbar_icon
            apply_window_taskbar_icon(hwnd, ico_path, refresh_tab=refresh_tab)
    except Exception:
        pass


def _refresh_all_taskbar_tabs() -> None:
    if not pc.IS_WINDOWS:
        return
    app = QGuiApplication.instance()
    if app is None:
        return
    try:
        from win_shortcuts import refresh_window_taskbar_tab
    except Exception:
        return
    for w in app.topLevelWindows():
        try:
            if not _is_bottom_panel_window(w) and hasattr(w, "winId"):
                hwnd = int(w.winId())
                if hwnd > 0:
                    refresh_window_taskbar_tab(hwnd)
        except Exception:
            pass


def _is_bottom_panel_window(w) -> bool:
    try:
        return bool(w.property("isDesktopBottomPanel"))
    except Exception:
        return False


def _apply_icon_to_windows(icon: QIcon, ico_path: str = "", refresh_tab: bool = True) -> None:
    app = QGuiApplication.instance()
    if app is None or icon.isNull():
        return
    if ico_path:
        _current_app_ico_path[0] = ico_path
    app.setWindowIcon(icon)
    for w in app.topLevelWindows():
        try:
            w.setIcon(icon)
            _apply_win32_taskbar_icon_to_window(w, _current_app_ico_path[0], refresh_tab=refresh_tab)
        except Exception:
            pass
    if tray_icon_ref[0] is not None:
        tray_icon_ref[0].setIcon(icon)


_shortcut_icon_lock = threading.Lock()
_shortcut_icon_pending = [None]
_shortcut_icon_running = [False]


def _sync_shortcut_icon_in_background(choice: str) -> bool:
    if not (pc.IS_WINDOWS and getattr(sys, "frozen", False) and not os.environ.get("NUTSTY_PROFILE")):
        return False
    with _shortcut_icon_lock:
        _shortcut_icon_pending[0] = choice
        if _shortcut_icon_running[0]:
            return True
        _shortcut_icon_running[0] = True

    def work():
        while True:
            with _shortcut_icon_lock:
                next_choice = _shortcut_icon_pending[0]
                _shortcut_icon_pending[0] = None
                if next_choice is None:
                    _shortcut_icon_running[0] = False
                    if bridge_ref[0] is not None:
                        bridge_ref[0].shortcutIconsSynced.emit()
                    return
            try:
                from win_shortcuts import apply_shortcut_icon
                icon_loc = app_icons.windows_shortcut_icon(
                    Path(APP_ROOT), pc.get_config_path(), next_choice, sys.executable
                )
                updated = apply_shortcut_icon(
                    sys.executable, icon_loc, config_dir=pc.get_config_path()
                )
                if updated:
                    sys.stderr.write("shortcut icons: " + "; ".join(updated) + "\n")
            except Exception as e:
                sys.stderr.write(f"shortcut icon update skipped: {e}\n")

    threading.Thread(target=work, name="nutsty-shortcut-icon", daemon=True).start()
    return True


class NutstyBridge(QObject):
    processFinished = Signal(int, str, str, int)
    # Long-lived helpers QML talks to over stdin (compat Process with stdinEnabled)
    streamLine = Signal(int, str)
    streamExited = Signal(int, int)
    openSettingsRequested = Signal(int)
    taskbarLyricsToggled = Signal(bool)
    # A backend thread wrote this file (palette): compat FileView reloads it at once
    fileWritten = Signal(str)
    # Headset / media key from the Windows media session: "play", "pause", "next", "previous"
    mediaCommand = Signal(str)
    # Emitted once shortcut .lnk updates + SHChangeNotify settle so Taskbar refreshes on click 1
    shortcutIconsSynced = Signal()

    def startMediaSession(self):
        """Registers Nutsty with SystemMediaTransportControls (headset buttons, media keys)."""
        if getattr(self, "_media_session", None) is not None:
            return
        try:
            from win_media_session import WinMediaSession
            self._media_session = WinMediaSession(self.mediaCommand.emit)
        except Exception as e:
            self._media_session = False
            sys.stderr.write(f"media session not started: {e}\n")

    @Slot(str, str, str, str)
    def updateMediaSession(self, title: str, artist: str, art_url: str, status: str):
        """QML reports the song and "playing" / "paused" / "stopped" for the media flyout."""
        session = getattr(self, "_media_session", None)
        if session:
            session.update(title, artist, art_url, status)

    @Slot(bool)
    def setWallpaperWatch(self, on: bool):
        """Desktop lyrics off: stop watching the wallpaper (nothing on screen uses it)."""
        if on:
            WALLPAPER_WATCH.set()
        else:
            WALLPAPER_WATCH.clear()

    @Slot(str, result=str)
    def storeFont(self, url: str) -> str:
        try:
            return font_store.store_font(Path(QUrl(url).toLocalFile()), pc.get_config_path())
        except (ValueError, OSError):
            return ""

    @Slot(result=str)
    def appIconChoice(self) -> str:
        try:
            return app_icons.read_windows_choice(Path(APP_ROOT), pc.get_config_path())
        except OSError:
            return app_icons.DEFAULT

    @Slot(str, result=str)
    def appIconCustomSource(self, choice: str) -> str:
        try:
            return app_icons.custom_icon_url(pc.get_config_path(), choice)
        except OSError:
            return ""

    @Slot(str, result=bool)
    def selectAppIcon(self, choice: str) -> bool:
        try:
            icon, ico_path = _load_windows_app_icon_bundle(choice)
            if icon.isNull():
                return False
            app_icons.save_windows_choice(pc.get_config_path(), choice)
        except (OSError, ValueError, ImportError) as error:
            sys.stderr.write(f"Application icon could not be saved: {error}\n")
            return False

        will_sync_shortcuts = _sync_shortcut_icon_in_background(choice)
        _apply_icon_to_windows(icon, ico_path, refresh_tab=not will_sync_shortcuts)
        return True

    @Slot(int)
    def openSettings(self, tab: int = 0):
        self.openSettingsRequested.emit(tab)

    @Slot()
    def trimMemory(self):
        """Allows QML to request working set flush after large operations."""
        trim_working_set()

    @Slot()
    def purge_working_set(self):
        """Allows QML to request working set flush."""
        trim_working_set()

    @Slot(bool)
    def notifyTaskbarLyricsState(self, enabled: bool):
        pass

    @Slot(str)
    def setTaskbarLyricsPlacement(self, placement: str):
        pass

    @Slot(str)
    def setTaskbarLyricsAlign(self, align: str):
        pass

    @Slot(bool, float, float, "QJSValue", "QJSValue")
    def updateTaskbarPlayback(self, playing: bool, position: float, duration: float, track, lyrics):
        pass

    @Slot("QJSValue")
    def updateTaskbarLyrics(self, lyrics):
        pass

    @Slot(result=str)
    def getTaskbarGeometry(self) -> str:
        """Returns JSON string containing taskbar bounding box and work area in DIPs."""
        try:
            from PySide6.QtGui import QGuiApplication
            s = QGuiApplication.primaryScreen()
            if not s:
                return "{}"
            geom = s.geometry()
            avail = s.availableGeometry()

            gx, gy, gw, gh = geom.x(), geom.y(), geom.width(), geom.height()
            ax, ay, aw, ah = avail.x(), avail.y(), avail.width(), avail.height()

            edge = "bottom"
            tx, ty, tw, th = ax, ay + ah, aw, gh - ah
            if ay > gy:
                edge = "top"
                tx, ty, tw, th = gx, gy, gw, ay - gy
            elif ax > gx:
                edge = "left"
                tx, ty, tw, th = gx, gy, ax - gx, gh
            elif aw < gw:
                edge = "right"
                tx, ty, tw, th = ax + aw, gy, gw - aw, gh

            return json.dumps({
                "edge": edge,
                "taskbarX": tx,
                "taskbarY": ty,
                "taskbarW": tw,
                "taskbarH": max(th, 40),
                "workX": ax,
                "workY": ay,
                "workW": aw,
                "workH": ah,
                "screenX": gx,
                "screenY": gy,
                "screenW": gw,
                "screenH": gh,
                "dpr": float(s.devicePixelRatio())
            })
        except Exception as e:
            sys.stderr.write(f"getTaskbarGeometry error: {e}\n")
            return "{}"

    @Slot(QObject)
    def setupTaskbarWindow(self, win_obj):
        """Configure Taskbar Lyrics Window for Windows: 100% click-through, non-activating, topmost."""
        if not win_obj:
            return
        try:
            if pc.IS_WINDOWS and hasattr(win_obj, "winId"):
                import ctypes
                from ctypes import wintypes
                hwnd = int(win_obj.winId())
                if hwnd <= 0:
                    return

                user32 = ctypes.windll.user32
                GWL_EXSTYLE = -20
                WS_EX_TRANSPARENT = 0x00000020
                WS_EX_TOOLWINDOW = 0x00000080
                WS_EX_NOACTIVATE = 0x08000000
                WS_EX_APPWINDOW = 0x00040000

                if hasattr(user32, "GetWindowLongPtrW"):
                    user32.GetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int]
                    user32.GetWindowLongPtrW.restype = ctypes.c_ssize_t
                    ex_style = user32.GetWindowLongPtrW(hwnd, GWL_EXSTYLE)
                else:
                    user32.GetWindowLongW.argtypes = [wintypes.HWND, ctypes.c_int]
                    user32.GetWindowLongW.restype = wintypes.LONG
                    ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)

                target_ex = (ex_style | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) & ~WS_EX_APPWINDOW
                if ex_style != target_ex:
                    if hasattr(user32, "SetWindowLongPtrW"):
                        user32.SetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int, ctypes.c_ssize_t]
                        user32.SetWindowLongPtrW.restype = ctypes.c_ssize_t
                        user32.SetWindowLongPtrW(hwnd, GWL_EXSTYLE, target_ex)
                    else:
                        user32.SetWindowLongW.argtypes = [wintypes.HWND, ctypes.c_int, wintypes.LONG]
                        user32.SetWindowLongW.restype = wintypes.LONG
                        user32.SetWindowLongW(hwnd, GWL_EXSTYLE, target_ex)

                # Skip DWM frame extension inside VirtualBox to prevent VBoxDxVk SEGV
                if not _detect_virtualbox_gpu():
                    try:
                        class MARGINS(ctypes.Structure):
                            _fields_ = [
                                ("cxLeftWidth", ctypes.c_int),
                                ("cxRightWidth", ctypes.c_int),
                                ("cyTopHeight", ctypes.c_int),
                                ("cyBottomHeight", ctypes.c_int),
                            ]
                        margins = MARGINS(-1, -1, -1, -1)
                        ctypes.windll.dwmapi.DwmExtendFrameIntoClientArea(hwnd, ctypes.byref(margins))
                    except Exception:
                        pass

                HWND_TOPMOST = -1
                SWP_NOSIZE = 0x0001
                SWP_NOMOVE = 0x0002
                SWP_NOACTIVATE = 0x0010
                SWP_SHOWWINDOW = 0x0040
                user32.SetWindowPos.argtypes = [wintypes.HWND, wintypes.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wintypes.UINT]
                user32.SetWindowPos.restype = wintypes.BOOL
                user32.SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE | SWP_SHOWWINDOW)

                if hasattr(win_obj, "show") and not getattr(win_obj, "isVisible", lambda: False)():
                    win_obj.show()
        except Exception as e:
            sys.stderr.write(f"setupTaskbarWindow error: {e}\n")

    def __init__(self, parent=None):
        super().__init__(parent)
        self._callbacks = {}
        self._cb_id = 0
        self._cb_lock = threading.Lock()
        self.processFinished.connect(self._onProcessFinished)
        self._streams = {}
        self._stream_id = 0
        # frameSwapped fires on the scene-graph render thread; hop to the GUI thread.
        self._panelFirstFrame.connect(self._onPanelFirstFrame, Qt.ConnectionType.QueuedConnection)
        # Desktop panels sit at the bottom of the z-order; DWM composes them even when
        # every pixel is behind other apps, so we poll coverage and let QML pause.
        self._occlusionWatched = []  # [win_obj, covered_streak]
        self._occlusionTimer = QTimer(self)
        self._occlusionTimer.setInterval(500)
        self._occlusionTimer.timeout.connect(self._pollOcclusion)

    @Slot(int, str, str, int)
    def _onProcessFinished(self, cb_id, out, err, code):
        cb = None
        with self._cb_lock:
            entry = self._callbacks.pop(cb_id, None)
            if entry:
                cb = entry[0] if isinstance(entry, tuple) else entry
            # Auto prune any orphaned callbacks older than 180s to prevent memory leaks
            now = time.time()
            stale_ids = [cid for cid, val in self._callbacks.items() if isinstance(val, tuple) and (now - val[1] > 180)]
            for sid in stale_ids:
                self._callbacks.pop(sid, None)
        if cb:
            try:
                if hasattr(cb, "call"):
                    if IS_PYSIDE:
                        from PySide6.QtQml import QJSValue
                        cb.call([QJSValue(str(out or "")), QJSValue(str(err or "")), QJSValue(int(code or 0))])
                    else:
                        cb.call([str(out or ""), str(err or ""), int(code or 0)])
                elif callable(cb):
                    cb(str(out or ""), str(err or ""), int(code or 0))
            except Exception as e:
                sys.stderr.write(f"Process callback execution error: {e}\n")

    @Slot(str, result=str)
    def getEnv(self, key: str) -> str:
        if key == "HOME":
            return os.path.expanduser("~")
        elif key == "NUTSTY_APP_DIR":
            return APP_ROOT
        return os.environ.get(key, "")

    @Slot(result=str)
    def getAppDir(self) -> str:
        if getattr(sys, "frozen", False):
            return os.path.dirname(os.path.abspath(sys.executable))
        return os.path.abspath(os.path.dirname(__file__))

    @Slot(list, result=int)
    def startStream(self, args: list) -> int:
        """Start a helper that stays up and reads stdin (Quickshell Process with stdinEnabled).
        Each stdout line comes back as streamLine; when it ends, streamExited."""
        if not args:
            return -1
        cmd = [str(a) for a in args]
        # Quickshell's Windows compat uses startStream for stdinEnabled helpers. Backend .py
        # arguments must go through this interpreter: in packaged builds sys.executable is
        # Nutsty.exe, whose CLI dispatcher routes the script name to its bundled module.
        if cmd[0].lower().endswith(".py"):
            cmd = [sys.executable, *cmd]
        if not cmd[0].lower().endswith((".exe", ".bat", ".cmd")) and os.path.isfile(cmd[0] + ".exe"):
            cmd[0] = cmd[0] + ".exe"
        try:
            proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                    stderr=subprocess.DEVNULL, **pc.get_daemon_popen_kwargs())
        except Exception as e:
            sys.stderr.write(f"startStream failed: {e}\n")
            return -1
        self._stream_id += 1
        sid = self._stream_id
        self._streams[sid] = proc

        def _pump():
            try:
                for raw in proc.stdout:
                    self.streamLine.emit(sid, raw.decode("utf-8", "replace").rstrip("\r\n"))
            except Exception:
                pass
            code = proc.wait()
            self._streams.pop(sid, None)
            self.streamExited.emit(sid, int(code or 0))
        threading.Thread(target=_pump, daemon=True).start()
        return sid

    @Slot(int, str)
    def writeStream(self, sid: int, data: str):
        proc = self._streams.get(sid)
        if proc is None or proc.stdin is None:
            return
        try:
            proc.stdin.write(data.encode("utf-8"))
            proc.stdin.flush()
        except Exception:
            pass

    @Slot(int)
    def stopStream(self, sid: int):
        """Close the helper's stdin so it can tidy up (Discord status cleared) and exit by itself."""
        proc = self._streams.get(sid)
        if proc is None:
            return
        try:
            proc.stdin.close()
        except Exception:
            pass

        def _reap():
            try:
                proc.wait(timeout=2)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
        threading.Thread(target=_reap, daemon=True).start()

    @Slot()
    def quitApp(self):
        for sid in list(self._streams):
            self.stopStream(sid)
        _shutdown_and_exit_now()

    @Slot(str, result=str)
    def readFile(self, path: str) -> str:
        if not path:
            return ""
        if path.startswith("/tmp"):
            path = os.path.join(pc.get_temp_dir(), path[5:].lstrip("/\\"))
        if not os.path.exists(path):
            return ""
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as f:
                return f.read()
        except Exception:
            return ""

    @Slot(str, result=str)
    def checkFileMtime(self, path: str) -> str:
        if not path:
            return ""
        if path.startswith("/tmp"):
            path = os.path.join(pc.get_temp_dir(), path[5:].lstrip("/\\"))
        if not os.path.exists(path):
            return ""
        try:
            return str(os.path.getmtime(path))
        except Exception:
            return ""

    @Slot(str)
    def copyToClipboard(self, text: str):
        try:
            from PySide6.QtGui import QGuiApplication
            cb = QGuiApplication.clipboard()
            if cb:
                cb.setText(str(text))
        except Exception as e:
            sys.stderr.write(f"copyToClipboard failed: {e}\n")

    @Slot(result=str)
    def getClipboardText(self) -> str:
        try:
            from PySide6.QtGui import QGuiApplication
            cb = QGuiApplication.clipboard()
            if cb:
                return cb.text() or ""
        except Exception as e:
            sys.stderr.write(f"getClipboardText failed: {e}\n")
        return ""

    @Slot(str, str)
    def showTrayNotification(self, title: str, message: str):
        try:
            if tray_icon_ref[0] and hasattr(tray_icon_ref[0], "showMessage"):
                tray_icon_ref[0].showMessage(str(title), str(message))
        except Exception as e:
            sys.stderr.write(f"showTrayNotification error: {e}\n")

    # A friend's event shows the sender's avatar: fetched off the UI thread into the cache
    # (kept on disk by URL hash), then shown on the UI thread through trayAvatarReady.
    trayAvatarReady = Signal(str, str, str)

    @Slot(str, str, str)
    def showTrayNotificationWithAvatar(self, title: str, message: str, avatar_url: str):
        if not getattr(self, "_tray_avatar_wired", False):
            self.trayAvatarReady.connect(self._showTrayWithIcon)
            self._tray_avatar_wired = True
        url = str(avatar_url or "")
        if not url.startswith(("http://", "https://")):
            local = url[7:] if url.startswith("file://") else url
            self._showTrayWithIcon(title, message, local if local and os.path.isfile(local) else "")
            return

        def _fetch():
            path = ""
            try:
                import hashlib
                import urllib.request
                folder = os.path.join(pc.get_cache_dir(), "notify-avatars")
                os.makedirs(folder, exist_ok=True)
                path = os.path.join(folder, hashlib.sha1(url.encode("utf-8")).hexdigest() + ".img")
                if not os.path.isfile(path) or os.path.getsize(path) == 0:
                    req = urllib.request.Request(url, headers={"User-Agent": "Nutsty"})
                    with urllib.request.urlopen(req, timeout=4) as r:
                        data = r.read(2 * 1024 * 1024)
                    with open(path + ".tmp", "wb") as f:
                        f.write(data)
                    os.replace(path + ".tmp", path)
            except Exception as e:
                sys.stderr.write(f"tray avatar fetch failed: {e}\n")
                path = ""
            self.trayAvatarReady.emit(str(title), str(message), path)

        threading.Thread(target=_fetch, daemon=True).start()

    @Slot(str, str, str)
    def _showTrayWithIcon(self, title: str, message: str, icon_path: str):
        try:
            tray = tray_icon_ref[0]
            if not tray or not hasattr(tray, "showMessage"):
                return
            icon = QIcon(icon_path) if icon_path else QIcon()
            if icon_path and not icon.isNull():
                tray.showMessage(str(title), str(message), icon, 6000)
            else:
                tray.showMessage(str(title), str(message))
        except Exception as e:
            sys.stderr.write(f"showTrayNotificationWithAvatar error: {e}\n")

    @Slot(str)
    def openUrl(self, url: str):
        try:
            if url:
                if hasattr(os, "startfile"):
                    os.startfile(url)
                else:
                    import webbrowser
                    webbrowser.open(url)
        except Exception as e:
            sys.stderr.write(f"openUrl error: {e}\n")

    @Slot(str, str)
    def writeConfigFile(self, rel_path: str, content: str):
        """Atomically write a configuration file into ~/.config/noctalia/ or specified path."""
        def _write_worker():
            try:
                if rel_path.startswith("~") or os.path.isabs(rel_path):
                    target_path = os.path.expanduser(rel_path)
                else:
                    target_path = os.path.expanduser(os.path.join("~/.config/noctalia", rel_path))
                os.makedirs(os.path.dirname(target_path), exist_ok=True)
                tmp_path = target_path + ".tmp"
                with open(tmp_path, "w", encoding="utf-8") as f:
                    f.write(content)
                os.replace(tmp_path, target_path)
            except Exception as e:
                sys.stderr.write(f"writeConfigFile failed for {rel_path}: {e}\n")
        _safe_submit(_write_worker)

    @Slot(QObject, int, int, int, int)
    def setWindowMaskRect(self, win_obj, x: int, y: int, w: int, h: int):
        try:
            if win_obj and hasattr(win_obj, "winId"):
                hwnd = int(win_obj.winId())
                is_compact = False
                try:
                    if hasattr(win_obj, "width") and hasattr(win_obj, "height"):
                        if 0 < win_obj.width() <= 300 and 0 < win_obj.height() <= 300:
                            is_compact = True
                except Exception:
                    pass

                if not is_compact:
                    native_filter.set_mask(hwnd, x, y, w, h)
                    if pc.IS_WINDOWS and hwnd > 0:
                        import ctypes
                        from ctypes import wintypes
                        user32 = ctypes.windll.user32
                        gdi32 = ctypes.windll.gdi32
                        if w <= 0 or h <= 0 or x < -50 or y < -50:
                            hrgn = gdi32.CreateRectRgn(0, 0, 0, 0)
                            user32.SetWindowRgn(hwnd, hrgn, True)
                        else:
                            dpr = 1.0
                            if hasattr(user32, "GetDpiForWindow"):
                                user32.GetDpiForWindow.argtypes = [wintypes.HWND]
                                user32.GetDpiForWindow.restype = wintypes.UINT
                                dpi = user32.GetDpiForWindow(hwnd)
                                if dpi > 0:
                                    dpr = dpi / 96.0
                            px = int(round(x * dpr))
                            py = int(round(y * dpr))
                            pw = int(round(w * dpr))
                            ph = int(round(h * dpr))
                            hrgn = gdi32.CreateRectRgn(px, py, px + pw, py + ph)
                            user32.SetWindowRgn(hwnd, hrgn, True)
        except Exception as e:
            sys.stderr.write(f"setWindowMaskRect error: {e}\n")

    _panelFirstFrame = Signal(QObject)

    @Slot(QObject)
    def armWindowRegion(self, win_obj):
        """Let a desktop panel clip itself only after its first presented frame. A window
        region set before that makes the D3D11 swapchain lose alpha (solid black/white box)."""
        try:
            def _on_swap():
                win_obj.frameSwapped.disconnect(_on_swap)
                self._panelFirstFrame.emit(win_obj)
            win_obj.frameSwapped.connect(_on_swap, Qt.ConnectionType.DirectConnection)
            win_obj.requestUpdate()
        except Exception as e:
            sys.stderr.write(f"armWindowRegion error: {e}\n")

    @Slot(QObject)
    def _onPanelFirstFrame(self, win_obj):
        try:
            if win_obj.isVisible():
                win_obj.setProperty("regionReady", True)
        except Exception as e:
            sys.stderr.write(f"_onPanelFirstFrame error: {e}\n")

    @Slot(QObject)
    def watchOcclusion(self, win_obj):
        """Start reporting `occluded` on a desktop panel (QML pauses its animations)."""
        if not pc.IS_WINDOWS or win_obj is None:
            return
        wid = int(win_obj.winId())
        if not any(int(e[0].winId()) == wid for e in self._occlusionWatched):
            self._occlusionWatched.append([win_obj, 0])
        if not self._occlusionTimer.isActive():
            self._occlusionTimer.start()

    @Slot(QObject)
    def unwatchOcclusion(self, win_obj):
        try:
            wid = int(win_obj.winId()) if win_obj is not None else 0
            self._occlusionWatched = [e for e in self._occlusionWatched if int(e[0].winId()) != wid]
            if win_obj is not None:
                win_obj.setProperty("occluded", False)
        except Exception:
            pass
        if not self._occlusionWatched:
            self._occlusionTimer.stop()

    @Slot()
    def _pollOcclusion(self):
        for entry in list(self._occlusionWatched):
            win_obj = entry[0]
            try:
                if not win_obj.isVisible():
                    continue
                covered = panel_box_covered(int(win_obj.winId()))
            except Exception as e:
                sys.stderr.write(f"occlusion poll error: {e}\n")
                covered = False
            # Pause only after ~1.5 s fully covered (alt-tab flicker), resume at once.
            entry[1] = entry[1] + 1 if covered else 0
            want = entry[1] >= 3
            if bool(win_obj.property("occluded")) != want:
                win_obj.setProperty("occluded", want)

    @Slot(QObject)
    def removeWindowRegion(self, win_obj):
        """Drop the clip entirely (NULL region) and stop hit-testing a stale rect."""
        try:
            if win_obj and hasattr(win_obj, "winId") and pc.IS_WINDOWS:
                hwnd = int(win_obj.winId())
                native_filter.clear_mask(hwnd)
                if hwnd > 0:
                    import ctypes
                    ctypes.windll.user32.SetWindowRgn(hwnd, None, True)
        except Exception as e:
            sys.stderr.write(f"removeWindowRegion error: {e}\n")

    @Slot(QObject)
    def clearWindowMask(self, win_obj):
        try:
            if win_obj and hasattr(win_obj, "winId"):
                hwnd = int(win_obj.winId())
                is_compact = False
                try:
                    if hasattr(win_obj, "width") and hasattr(win_obj, "height"):
                        if 0 < win_obj.width() <= 300 and 0 < win_obj.height() <= 300:
                            is_compact = True
                except Exception:
                    pass

                if not is_compact:
                    native_filter.clear_mask(hwnd)
                    if pc.IS_WINDOWS and hwnd > 0:
                        import ctypes
                        user32 = ctypes.windll.user32
                        gdi32 = ctypes.windll.gdi32
                        hrgn = gdi32.CreateRectRgn(0, 0, 0, 0)
                        user32.SetWindowRgn(hwnd, hrgn, True)
        except Exception as e:
            sys.stderr.write(f"clearWindowMask error: {e}\n")

    @Slot(QObject)
    def pinWindowToDesktopBottom(self, win_obj):
        """Pin DesktopMusicWidget and DesktopLyricsWidget to Win32 HWND_BOTTOM (matching WlrLayer.Bottom)."""
        try:
            if not win_obj:
                return
            if hasattr(win_obj, "lower"):
                win_obj.lower()

            if pc.IS_WINDOWS and hasattr(win_obj, "winId"):
                import ctypes
                from ctypes import wintypes
                hwnd = int(win_obj.winId())
                if hwnd > 0:
                    is_compact_widget = False
                    try:
                        if hasattr(win_obj, "width") and hasattr(win_obj, "height"):
                            if 0 < win_obj.width() <= 300 and 0 < win_obj.height() <= 300:
                                is_compact_widget = True
                    except Exception:
                        pass

                    if not is_compact_widget:
                        native_filter.register_panel_hwnd(hwnd)
                    user32 = ctypes.windll.user32
                    GWL_EXSTYLE = -20
                    WS_EX_NOACTIVATE = 0x08000000
                    WS_EX_TOOLWINDOW = 0x00000080
                    WS_EX_APPWINDOW = 0x00040000
                    WS_EX_TOPMOST = 0x00000008

                    # 64-bit safe Get/SetWindowLongPtr
                    if hasattr(user32, "GetWindowLongPtrW"):
                        user32.GetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int]
                        user32.GetWindowLongPtrW.restype = ctypes.c_ssize_t
                        ex_style = user32.GetWindowLongPtrW(hwnd, GWL_EXSTYLE)
                    else:
                        user32.GetWindowLongW.argtypes = [wintypes.HWND, ctypes.c_int]
                        user32.GetWindowLongW.restype = wintypes.LONG
                        ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)

                    target_ex = (ex_style | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW) & ~(WS_EX_APPWINDOW | WS_EX_TOPMOST)
                    if ex_style != target_ex:
                        if hasattr(user32, "SetWindowLongPtrW"):
                            user32.SetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int, ctypes.c_ssize_t]
                            user32.SetWindowLongPtrW.restype = ctypes.c_ssize_t
                            user32.SetWindowLongPtrW(hwnd, GWL_EXSTYLE, target_ex)
                        else:
                            user32.SetWindowLongW.argtypes = [wintypes.HWND, ctypes.c_int, wintypes.LONG]
                            user32.SetWindowLongW.restype = wintypes.LONG
                            user32.SetWindowLongW(hwnd, GWL_EXSTYLE, target_ex)

                    # Extend DWM frame for true transparent alpha composition on Windows
                    try:
                        class MARGINS(ctypes.Structure):
                            _fields_ = [
                                ("cxLeftWidth", ctypes.c_int),
                                ("cxRightWidth", ctypes.c_int),
                                ("cyTopHeight", ctypes.c_int),
                                ("cyBottomHeight", ctypes.c_int),
                            ]
                        margins = MARGINS(-1, -1, -1, -1)
                        ctypes.windll.dwmapi.DwmExtendFrameIntoClientArea(hwnd, ctypes.byref(margins))
                    except Exception:
                        pass

                    # Place above desktop wallpaper/icons while remaining below normal active app windows
                    HWND_NOTOPMOST = -2
                    SWP_NOSIZE = 0x0001
                    SWP_NOMOVE = 0x0002
                    SWP_NOACTIVATE = 0x0010
                    # The exstyle change above only takes effect (no stale cached frame) with SWP_FRAMECHANGED
                    SWP_FRAMECHANGED = 0x0020
                    user32.SetWindowPos.argtypes = [wintypes.HWND, wintypes.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wintypes.UINT]
                    user32.SetWindowPos.restype = wintypes.BOOL
                    user32.SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE | SWP_FRAMECHANGED)
        except Exception as e:
            sys.stderr.write(f"pinWindowToDesktopBottom error: {e}\n")

    @Slot(result=bool)
    def launchAtLoginSupported(self):
        # an installed build only: a source checkout or a test profile must not land in Run
        return bool(pc.IS_WINDOWS and getattr(sys, "frozen", False) and not os.environ.get("NUTSTY_PROFILE"))

    @Slot(result=bool)
    def isLaunchAtLoginEnabled(self):
        return _get_launch_at_login() if self.launchAtLoginSupported() else False

    @Slot(bool, result=bool)
    def setLaunchAtLogin(self, enabled):
        if not self.launchAtLoginSupported():
            return False
        _set_launch_at_login(bool(enabled))
        return _get_launch_at_login()

    @Slot()
    @Slot(QObject)
    def restoreWindow(self, win_obj=None):
        try:
            if not win_obj:
                win_obj = main_win_ref[0]
            if not win_obj:
                for tw in QGuiApplication.topLevelWindows():
                    try:
                        if not bool(tw.property("isDesktopBottomPanel")) and tw.width() >= 500:
                            win_obj = tw
                            main_win_ref[0] = tw
                            break
                    except Exception:
                        pass
            if not win_obj:
                return
            if hasattr(win_obj, "setVisible"):
                win_obj.setVisible(True)
            if hasattr(win_obj, "setProperty"):
                win_obj.setProperty("visible", True)
            if hasattr(win_obj, "showNormal"):
                win_obj.showNormal()
            if hasattr(win_obj, "show"):
                win_obj.show()
            if hasattr(win_obj, "raise_"):
                win_obj.raise_()
            elif hasattr(win_obj, "raise"):
                getattr(win_obj, "raise")()
            if hasattr(win_obj, "requestActivate"):
                win_obj.requestActivate()
            if pc.IS_WINDOWS:
                import ctypes
                from ctypes import wintypes
                user32 = ctypes.windll.user32
                hwnd = 0
                if hasattr(win_obj, "winId"):
                    try:
                        hwnd = int(win_obj.winId())
                    except Exception:
                        hwnd = 0
                if hwnd > 0:
                    SW_RESTORE = 9
                    SW_SHOW = 5
                    HWND_TOPMOST = -1
                    HWND_NOTOPMOST = -2
                    SWP_NOSIZE = 0x0001
                    SWP_NOMOVE = 0x0002
                    SWP_SHOWWINDOW = 0x0040

                    user32.AllowSetForegroundWindow.argtypes = [wintypes.DWORD]
                    user32.AllowSetForegroundWindow.restype = wintypes.BOOL
                    user32.AllowSetForegroundWindow(0xFFFFFFFF)  # ASFW_ANY = -1
                    user32.ShowWindow.argtypes = [wintypes.HWND, ctypes.c_int]
                    user32.ShowWindow.restype = wintypes.BOOL
                    user32.BringWindowToTop.argtypes = [wintypes.HWND]
                    user32.BringWindowToTop.restype = wintypes.BOOL
                    user32.SetForegroundWindow.argtypes = [wintypes.HWND]
                    user32.SetForegroundWindow.restype = wintypes.BOOL
                    user32.SetWindowPos.argtypes = [wintypes.HWND, wintypes.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wintypes.UINT]
                    user32.SetWindowPos.restype = wintypes.BOOL

                    # Bring window to front by temporarily toggling TOPMOST (bypasses Windows foreground lock)
                    user32.SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)
                    user32.SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)

                    user32.ShowWindow(hwnd, SW_RESTORE)
                    user32.ShowWindow(hwnd, SW_SHOW)

                    fg_hwnd = user32.GetForegroundWindow()
                    fg_thread = user32.GetWindowThreadProcessId(fg_hwnd, None)
                    cur_thread = ctypes.windll.kernel32.GetCurrentThreadId()
                    if fg_thread and fg_thread != cur_thread:
                        user32.AttachThreadInput(cur_thread, fg_thread, True)
                        user32.BringWindowToTop(hwnd)
                        user32.SetForegroundWindow(hwnd)
                        user32.AttachThreadInput(cur_thread, fg_thread, False)
                    else:
                        user32.BringWindowToTop(hwnd)
                        user32.SetForegroundWindow(hwnd)
                    _apply_win32_taskbar_icon_to_window(win_obj, _current_app_ico_path[0])
        except Exception as e:
            sys.stderr.write(f"restoreWindow error: {e}\n")


    @Slot()
    def stopImmediate(self):
        """Immediately stop and pause MPV playback with 0ms latency upon track change."""
        try:
            import player_daemon
            player_daemon.send_mpv_cmd(["set_property", "pause", True])
            player_daemon.send_mpv_cmd(["stop"])
        except Exception as e:
            sys.stderr.write(f"stopImmediate error: {e}\n")

    @Slot(list)
    def execDetached(self, args: list):
        if not args:
            return

        if args[0] == "wl-copy":
            self.copyToClipboard(args[1] if len(args) > 1 else "")
            return

        if args[0] == "xdg-open" and len(args) > 1:
            try:
                target_path = os.path.normpath(args[1])
                os.makedirs(target_path, exist_ok=True)
                if hasattr(os, "startfile"):
                    os.startfile(target_path)
            except Exception as e:
                sys.stderr.write(f"xdg-open failed: {e}\n")
            return

        # Fast path for python3 -c inline commands (prevents spawning Nutsty.exe subprocess and hourglass cursor)
        if args and args[0] in ("python3", "python") and len(args) >= 3 and args[1] == "-c":
            code_str = args[2]
            code_argv = [args[0]] + list(args[3:])
            def _in_proc_c():
                with sys_argv_lock:
                    old_argv = sys.argv
                    sys.argv = code_argv
                    try:
                        exec(code_str, {"__name__": "__main__", "sys": sys, "os": os})
                    except Exception as e:
                        sys.stderr.write(f"In-process execDetached -c failed: {e}\n")
                    finally:
                        sys.argv = old_argv
            _safe_submit(_in_proc_c)
            return

        # In-process fast path for backend Python scripts (prevents heavy Nutsty.exe subprocess spawn)
        target_script = ""
        script_args = []
        for i, a in enumerate(args):
            base_a = os.path.basename(a)
            if base_a in BACKEND_MAP:
                target_script = base_a
                script_args = list(args[i+1:])
                break

        if target_script:
            mod_name = BACKEND_MAP[target_script]
            def _in_proc_detached():
                try:
                    import importlib
                    if mod_name in sys.modules:
                        mod = sys.modules[mod_name]
                    else:
                        mod = importlib.import_module(mod_name)
                    if hasattr(mod, "handle_cli"):
                        mod.handle_cli(script_args)
                    elif hasattr(mod, "main"):
                        with sys_argv_lock:
                            old_argv = sys.argv
                            sys.argv = [target_script] + script_args
                            try:
                                mod.main()
                            finally:
                                sys.argv = old_argv
                    else:
                        import runpy
                        with sys_argv_lock:
                            old_argv = sys.argv
                            sys.argv = [target_script] + script_args
                            try:
                                runpy.run_module(mod_name, run_name="__main__", alter_sys=False)
                            finally:
                                sys.argv = old_argv
                except SystemExit:
                    pass
                except Exception as e:
                    sys.stderr.write(f"In-process execDetached {target_script} failed: {e}\n")
            _safe_submit(_in_proc_detached)
            return

        cmd = list(args)
        if cmd[0] == "python3" or cmd[0] == "python":
            cmd[0] = sys.executable
        elif sys.platform == "win32" and not cmd[0].lower().endswith((".exe", ".bat", ".cmd")):
            if os.path.isfile(cmd[0] + ".exe"):
                cmd[0] = cmd[0] + ".exe"
        try:
            subprocess.Popen(cmd, **pc.get_daemon_popen_kwargs())
        except Exception as e:
            sys.stderr.write(f"execDetached failed: {e}\n")

    @Slot(list, "QJSValue")
    def runProcess(self, args: list, callback):
        """Run process asynchronously and invoke JS callback(stdout, stderr, exitCode)."""
        if not args:
            return

        with self._cb_lock:
            self._cb_id += 1
            cb_id = self._cb_id
            self._callbacks[cb_id] = (callback, time.time())

        if args[0] == "wl-copy":
            self.copyToClipboard(args[1] if len(args) > 1 else "")
            self.processFinished.emit(cb_id, "", "", 0)
            return

        target_script = ""
        script_args = []
        for i, a in enumerate(args):
            base_a = os.path.basename(a)
            if base_a in BACKEND_MAP:
                target_script = base_a
                script_args = list(args[i+1:])
                break

        # Fast path for player_daemon status (executes in 0.1ms in-process with direct JSON getter)
        if target_script == "player_daemon.py" and script_args and script_args[0] == "status":
            def _status_worker():
                out, err, code = "", "", 1
                try:
                    import player_daemon
                    out = player_daemon.get_status_json()
                    err = ""
                    code = 0
                except Exception as e:
                    out = ""
                    err = str(e)
                    code = 1
                finally:
                    self.processFinished.emit(cb_id, out, err, code)
            fut = _safe_submit(_status_worker)
            if fut is None:
                self.processFinished.emit(cb_id, "", "Worker pool unavailable", 1)
            return

        # Fast unified in-process execution for all backend scripts in BACKEND_MAP (except browser_login which requires isolated subprocess)
        if target_script and target_script != "browser_login.py":
            mod_name = BACKEND_MAP[target_script]
            def _in_proc_run():
                import io, importlib
                out_buf = io.StringIO()
                err_buf = io.StringIO()
                code = 0

                # Set thread-local output streams so concurrent calls don't interfere
                if hasattr(sys.stdout, "set_stream"):
                    sys.stdout.set_stream(out_buf)
                if hasattr(sys.stderr, "set_stream"):
                    sys.stderr.set_stream(err_buf)

                try:
                    if mod_name in sys.modules:
                        mod = sys.modules[mod_name]
                    else:
                        mod = importlib.import_module(mod_name)

                    if hasattr(mod, "handle_cli"):
                        mod.handle_cli(script_args)
                    elif hasattr(mod, "main"):
                        with sys_argv_lock:
                            old_argv = sys.argv
                            sys.argv = [target_script] + script_args
                            try:
                                mod.main()
                            finally:
                                sys.argv = old_argv
                    else:
                        import runpy
                        with sys_argv_lock:
                            old_argv = sys.argv
                            sys.argv = [target_script] + script_args
                            try:
                                runpy.run_module(mod_name, run_name="__main__", alter_sys=False)
                            finally:
                                sys.argv = old_argv
                except SystemExit as se:
                    code = se.code if isinstance(se.code, int) else 0
                except Exception as e:
                    err_buf.write(str(e))
                    code = 1
                finally:
                    if hasattr(sys.stdout, "clear_stream"):
                        sys.stdout.clear_stream()
                    if hasattr(sys.stderr, "clear_stream"):
                        sys.stderr.clear_stream()

                    out = out_buf.getvalue()
                    err = err_buf.getvalue()
                    if err and default_err:
                        try:
                            default_err.write(f"[_in_proc_run {target_script}]: {err}\n")
                            default_err.flush()
                        except Exception:
                            pass
                    self.processFinished.emit(cb_id, out, err, code)

            fut = _safe_submit(_in_proc_run)
            if fut is None:
                self.processFinished.emit(cb_id, "", "Worker pool unavailable", 1)
            return

        cmd = list(args)
        if cmd[0] == "python3" or cmd[0] == "python":
            cmd[0] = sys.executable
        elif sys.platform == "win32" and not cmd[0].lower().endswith((".exe", ".bat", ".cmd")):
            if os.path.isfile(cmd[0] + ".exe"):
                cmd[0] = cmd[0] + ".exe"

        def _worker():
            out, err, code = "", "", 1
            try:
                proc_timeout = 360 if any("browser_login" in str(x) for x in cmd) else 60
                # Nutsty helpers and mpv emit UTF-8 to their pipes, independent of the Windows ANSI code page.
                res = subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace",
                                     timeout=proc_timeout, **pc.get_daemon_popen_kwargs())
                out = res.stdout or ""
                err = res.stderr or ""
                code = res.returncode
            except Exception as e:
                out = ""
                err = str(e)
                code = 1
            finally:
                self.processFinished.emit(cb_id, out, err, code)

        fut = _safe_submit(_worker)
        if fut is None:
            self.processFinished.emit(cb_id, "", "Worker pool unavailable", 1)

# Quickshell Compatibility Classes
class WlrLayershellAttached(QObject):
    def __init__(self, parent=None):
        super().__init__(parent)
        self._layer = 0
        self._namespace = ""
    @Property(int)
    def layer(self): return self._layer
    @layer.setter
    def layer(self, v): self._layer = v
    @Property(str)
    def namespace(self): return self._namespace
    @namespace.setter
    def namespace(self, v): self._namespace = v

def register_qml_types():
    if IS_PYSIDE:
        @QmlAttached(WlrLayershellAttached)
        class WlrLayershell(QObject):
            @staticmethod
            def qmlAttachedProperties(*args, **kwargs):
                parent = args[-1] if (args and isinstance(args[-1], QObject)) else None
                return WlrLayershellAttached(parent)
        qmlRegisterType(WlrLayershell, "Quickshell.Wayland", 1, 0, "WlrLayershell")
    else:
        class WlrLayershell(QObject):
            qmlAttachedProperties = WlrLayershellAttached
        qmlRegisterType(WlrLayershell, "Quickshell.Wayland", 1, 0, "WlrLayershell", attachedProperties=WlrLayershellAttached)

_nutsty_daemon_proc = None

def daemon_env():
    """nutsty-daemon forwards most routes to Python workers. A PC with only Nutsty.exe has no
    `python` on PATH, so hand it our own interpreter (Nutsty.exe when frozen, which runs
    route_dispatcher.py headless through check_cli_dispatch)."""
    env = os.environ.copy()
    env["NUTSTY_PYTHON"] = sys.executable
    return env

def start_daemons():
    """Start resident backend daemons (nutsty-daemon native Rust or auth_server HTTP daemon, palette_extractor)."""
    global _nutsty_daemon_proc
    daemon_exe = os.path.join(APP_ROOT, "bin", "nutsty-daemon.exe")
    # Off by default: the daemon forwards most routes to a second Nutsty.exe
    # (route_dispatcher --serve, ~35 MB) that re-imports the backend this process already
    # holds. auth_server below serves the same routes in-process. NUTSTY_RUST_DAEMON=1 opts in.
    if os.environ.get("NUTSTY_RUST_DAEMON") == "1" and os.path.isfile(daemon_exe):
        try:
            import socket
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            sock.settimeout(0.3)
            res = sock.connect_ex(("127.0.0.1", 17890))
            sock.close()
            if res != 0:
                _nutsty_daemon_proc = subprocess.Popen([daemon_exe], env=daemon_env(), **pc.get_daemon_popen_kwargs())
        except Exception as e:
            sys.stderr.write(f"nutsty-daemon launch error: {e}\n")
    """Start resident backend daemons (auth_server HTTP daemon, palette_extractor)."""
    def _auth_runner():
        try:
            import auth_server
            if hasattr(auth_server, "run_server"):
                auth_server.run_server()
            elif hasattr(auth_server, "main"):
                auth_server.main()
        except Exception as e:
            sys.stderr.write(f"auth_server daemon thread error: {e}\n")

    def _palette_runner():
        try:
            import palette_extractor
            # Keeps extracting when the wallpaper changes (Spotlight rotation, Settings),
            # so desktop lyrics and the accent follow it without restarting Nutsty
            if hasattr(palette_extractor, "watch_wallpaper"):
                # Reload the palette FileViews right after a write, not on their next mtime poll
                def _written(path):
                    if bridge_ref[0]:
                        bridge_ref[0].fileWritten.emit(path)
                palette_extractor.on_written = _written
                palette_extractor.watch_wallpaper(active=WALLPAPER_WATCH)
            elif hasattr(palette_extractor, "main"):
                palette_extractor.main()
        except Exception as e:
            sys.stderr.write(f"palette_extractor daemon thread error: {e}\n")

    def _library_runner():
        try:
            import library
            if hasattr(library, "main"):
                library.main()
        except Exception as e:
            sys.stderr.write(f"library scanner daemon thread error: {e}\n")

    threading.Thread(target=_auth_runner, daemon=True).start()
    threading.Thread(target=_palette_runner, daemon=True).start()
    threading.Thread(target=_library_runner, daemon=True).start()

def _detect_software_rhi() -> bool:
    """
    True when Qt Quick would rasterize on the CPU. Display-only adapters (QEMU QXL, no GPU driver)
    leave D3D11 on the Microsoft Basic Render Driver (WARP), which renders every frame on all
    CPU cores, so full-window shaders and blurs cost 50-90% CPU. Needs a QGuiApplication.
    """
    if sys.platform != "win32" or os.environ.get("QSG_RHI_BACKEND", "") != "d3d11":
        return False
    try:
        from PySide6.QtGui import QRhi, QRhiD3D11InitParams, QRhiDriverInfo
        rhi = QRhi.create(QRhi.Implementation.D3D11, QRhiD3D11InitParams())
        if rhi is None:
            return True
        info = rhi.driverInfo()
        name = bytes(info.deviceName).decode("utf-8", "replace").lower()
        return (info.deviceType == QRhiDriverInfo.DeviceType.CpuDevice
                or "basic render" in name or "warp" in name)
    except Exception:
        return False


_single_instance_mutex = None
single_inst_server_ref = [None]


def _release_single_instance_resources():
    """Close local IPC server and release/close the Win32 single-instance mutex."""
    global _single_instance_mutex
    srv = single_inst_server_ref[0]
    if srv is not None:
        try:
            srv.close()
        except Exception:
            pass
        single_inst_server_ref[0] = None
    if sys.platform == "win32" and _single_instance_mutex:
        try:
            kernel32 = ctypes.windll.kernel32
            kernel32.ReleaseMutex(_single_instance_mutex)
        except Exception:
            pass
        try:
            kernel32 = ctypes.windll.kernel32
            kernel32.CloseHandle(_single_instance_mutex)
        except Exception:
            pass
        _single_instance_mutex = None


def _shutdown_and_exit_now():
    """Terminate helper daemons, release tray/mutex handles, and exit without Qt/Python teardown deadlock."""
    global _nutsty_daemon_proc
    if _nutsty_daemon_proc is not None:
        try:
            _nutsty_daemon_proc.terminate()
        except Exception:
            pass
    try:
        if tray_icon_ref[0]:
            tray_icon_ref[0].hide()
    except Exception:
        pass

    def _stop_mpv():
        try:
            import player_daemon
            player_daemon.handle_cli(["stop"])
        except Exception:
            pass

    t = threading.Thread(target=_stop_mpv, daemon=True)
    t.start()
    t.join(timeout=0.8)
    _release_single_instance_resources()
    try:
        sys.stdout.flush()
        sys.stderr.flush()
    except Exception:
        pass
    os._exit(0)


def _read_ui_locale() -> str:
    """Return 'en' or 'vi' from nutsty_settings.json (defaults to 'vi')."""
    try:
        settings_path = os.path.join(pc.get_config_dir(), "nutsty_settings.json")
        if os.path.exists(settings_path):
            with open(settings_path, "r", encoding="utf-8", errors="replace") as f:
                data = json.load(f)
            if isinstance(data, dict) and data.get("locale") == "en":
                return "en"
    except Exception:
        pass
    return "vi"


def _show_win_messagebox(text: str, title: str, flags: int) -> int:
    """Display a Win32 MessageBoxW dialog (isolated helper for testability)."""
    if sys.platform != "win32":
        return 0
    try:
        return int(ctypes.windll.user32.MessageBoxW(0, str(text), str(title), int(flags)))
    except Exception:
        return 0


def _find_other_nutsty_pids(exe_name: str = "") -> list:
    """Return [(pid, is_still_active)] for other processes sharing our executable name."""
    if sys.platform != "win32":
        return []
    target_name = (exe_name or os.path.basename(sys.executable) or "Nutsty.exe").lower()
    if target_name in ("python.exe", "pythonw.exe"):
        target_name = "nutsty.exe"
    my_pid = os.getpid()
    TH32CS_SNAPPROCESS = 0x00000002
    PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
    STILL_ACTIVE = 259

    class PROCESSENTRY32W(ctypes.Structure):
        _fields_ = [
            ("dwSize", wintypes.DWORD),
            ("cntUsage", wintypes.DWORD),
            ("th32ProcessID", wintypes.DWORD),
            ("th32DefaultHeapID", ctypes.c_size_t),
            ("th32ModuleID", wintypes.DWORD),
            ("cntThreads", wintypes.DWORD),
            ("th32ParentProcessID", wintypes.DWORD),
            ("pcPriClassBase", ctypes.c_long),
            ("dwFlags", wintypes.DWORD),
            ("szExeFile", wintypes.WCHAR * 260),
        ]

    kernel32 = ctypes.windll.kernel32
    snap = kernel32.CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0)
    if snap == ctypes.c_void_p(-1).value or not snap:
        return []
    found = []
    try:
        entry = PROCESSENTRY32W()
        entry.dwSize = ctypes.sizeof(PROCESSENTRY32W)
        ok = kernel32.Process32FirstW(snap, ctypes.byref(entry))
        while ok:
            pid = int(entry.th32ProcessID)
            if pid != my_pid and entry.szExeFile.lower() == target_name:
                still_active = False
                h_proc = kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
                if h_proc:
                    ec = wintypes.DWORD(0)
                    if kernel32.GetExitCodeProcess(h_proc, ctypes.byref(ec)):
                        still_active = (int(ec.value) == STILL_ACTIVE)
                    kernel32.CloseHandle(h_proc)
                found.append((pid, still_active))
            ok = kernel32.Process32NextW(snap, ctypes.byref(entry))
    finally:
        kernel32.CloseHandle(snap)
    return found


def _terminate_pid(pid: int) -> bool:
    """Force-terminate a hung Win32 process by PID."""
    if sys.platform != "win32":
        return False
    PROCESS_TERMINATE = 0x0001
    kernel32 = ctypes.windll.kernel32
    h_proc = kernel32.OpenProcess(PROCESS_TERMINATE, False, int(pid))
    if not h_proc:
        return False
    try:
        return bool(kernel32.TerminateProcess(h_proc, 1))
    finally:
        kernel32.CloseHandle(h_proc)


def _send_show_to_ipc(server_name: str, attempts: int = 20, delay_sec: float = 0.25) -> bool:
    """Try sending SHOW to the primary instance's QLocalServer; return True only if written."""
    try:
        from PySide6.QtNetwork import QLocalSocket
        for _ in range(attempts):
            sock = QLocalSocket()
            sock.connectToServer(server_name)
            if sock.waitForConnected(200):
                written = sock.write(b"SHOW")
                flushed = sock.waitForBytesWritten(500)
                sock.disconnectFromServer()
                if written > 0 and flushed:
                    return True
            time.sleep(delay_sec)
    except Exception:
        pass
    return False


def _check_single_instance_or_activate(server_name=_SINGLE_INSTANCE_IPC, background: bool = False) -> bool:
    """
    Guarantees strict single-instance execution via Win32 Named Mutex + QLocalSocket IPC.
    Returns True if this is the primary master instance, False if secondary (or blocked).
    A background (launch-at-login) start never pulls the running window forward or asks
    anything: it just leaves.
    """
    global _single_instance_mutex
    if sys.platform != "win32":
        return True

    kernel32 = ctypes.windll.kernel32
    ERROR_ALREADY_EXISTS = 183
    MB_OK = 0x00
    MB_YESNO = 0x04
    MB_ICONERROR = 0x10
    MB_ICONWARNING = 0x30
    IDYES = 6

    _single_instance_mutex = kernel32.CreateMutexW(None, True, _MUTEX_NAME)
    last_err = kernel32.GetLastError()
    if last_err != ERROR_ALREADY_EXISTS:
        return True

    if background:
        _release_single_instance_resources()
        sys.stderr.write("Background Nutsty launch: an instance already runs. Exiting.\n")
        return False

    if _send_show_to_ipc(server_name):
        _release_single_instance_resources()
        sys.stderr.write("Secondary Nutsty launcher detected and activated primary window. Exiting.\n")
        return False

    sys.stderr.write("Secondary Nutsty launcher: mutex exists but IPC server did not respond.\n")
    locale = _read_ui_locale()
    others = _find_other_nutsty_pids()
    live_pids = [pid for pid, active in others if active]

    if live_pids:
        prompt = (
            "An earlier Nutsty instance is not responding. Do you want to close it and relaunch Nutsty?"
            if locale == "en"
            else "Nutsty trước đó đang không phản hồi. Bạn có muốn đóng tiến trình cũ để mở lại Nutsty không?"
        )
        choice = _show_win_messagebox(prompt, "Nutsty", MB_YESNO | MB_ICONWARNING)
        if choice != IDYES:
            _release_single_instance_resources()
            return False
        for pid in live_pids:
            _terminate_pid(pid)
        _release_single_instance_resources()
        for _ in range(15):
            time.sleep(0.2)
            _single_instance_mutex = kernel32.CreateMutexW(None, True, _MUTEX_NAME)
            if kernel32.GetLastError() != ERROR_ALREADY_EXISTS:
                return True
            _release_single_instance_resources()
    else:
        _release_single_instance_resources()
        time.sleep(0.5)
        _single_instance_mutex = kernel32.CreateMutexW(None, True, _MUTEX_NAME)
        if kernel32.GetLastError() != ERROR_ALREADY_EXISTS:
            return True
        _release_single_instance_resources()

    err_msg = (
        "A previous Nutsty process is stuck terminating in Windows, so Nutsty cannot start right now. Please restart your computer and try again."
        if locale == "en"
        else "Tiến trình Nutsty cũ vẫn đang bị kẹt trong Windows nên chưa thể mở lại lúc này. Vui lòng khởi động lại máy tính rồi mở lại Nutsty."
    )
    _show_win_messagebox(err_msg, "Nutsty", MB_OK | MB_ICONERROR)
    return False

_RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
_RUN_VALUE = "Nutsty"
_AUTOSTART_MARKER = ".launch_at_login_default_applied"


def _winreg_module(reg=None):
    if reg is not None:
        return reg
    try:
        import winreg
        return winreg
    except ImportError:
        return None


def _autostart_command():
    """Command line Windows runs at sign-in: the bundled Nutsty.exe, or pythonw + this
    launcher for a source checkout (no console window). None when it cannot be built."""
    if getattr(sys, "frozen", False):
        return f'"{sys.executable}" {BACKGROUND_FLAG}'
    exe_dir = os.path.dirname(sys.executable)
    pythonw = os.path.join(exe_dir, "pythonw.exe")
    interp = pythonw if os.path.isfile(pythonw) else sys.executable
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "launcher_win.py")
    return f'"{interp}" "{script}" {BACKGROUND_FLAG}'


def _read_run_value(reg=None):
    reg = _winreg_module(reg)
    if reg is None:
        return None
    try:
        with reg.OpenKey(reg.HKEY_CURRENT_USER, _RUN_KEY, 0, reg.KEY_READ) as key:
            value, _typ = reg.QueryValueEx(key, _RUN_VALUE)
            return value
    except OSError:
        return None


def _get_launch_at_login(reg=None) -> bool:
    if reg is None and pc.IS_MSIX:
        # HKCU writes stay inside an MSIX package, so the Store build uses its startup task
        from win_package import is_startup_task_enabled
        return is_startup_task_enabled()
    return bool(_read_run_value(reg))


def _set_launch_at_login(enabled: bool, reg=None) -> bool:
    """Adds or removes the HKCU Run entry. True when the registry now matches `enabled`."""
    if reg is None and pc.IS_MSIX:
        from win_package import set_startup_task_enabled
        return set_startup_task_enabled(enabled)
    reg = _winreg_module(reg)
    if reg is None:
        return False
    try:
        with reg.CreateKey(reg.HKEY_CURRENT_USER, _RUN_KEY) as key:
            if enabled:
                cmd = _autostart_command()
                if not cmd:
                    return False
                reg.SetValueEx(key, _RUN_VALUE, 0, reg.REG_SZ, cmd)
            else:
                try:
                    reg.DeleteValue(key, _RUN_VALUE)
                except FileNotFoundError:
                    pass
        return True
    except OSError as e:
        sys.stderr.write(f"launch-at-login update failed: {e}\n")
        return False


def _apply_autostart_default(config_dir: str, reg=None):
    """Launch at login starts on (once): the marker remembers it was applied, so turning it
    off in Settings sticks. While on, the entry follows the exe if the install moved."""
    marker = os.path.join(config_dir, _AUTOSTART_MARKER)
    if not os.path.exists(marker):
        if _set_launch_at_login(True, reg):
            try:
                os.makedirs(config_dir, exist_ok=True)
                with open(marker, "w", encoding="utf-8") as f:
                    f.write("1")
            except OSError:
                pass
        return
    if reg is None and pc.IS_MSIX:
        return  # the startup task names the packaged exe itself; nothing to follow
    current = _read_run_value(reg)
    if current and current != _autostart_command():
        _set_launch_at_login(True, reg)


def _heal_shortcuts_in_background():
    """Start Menu / Desktop "Nutsty.lnk" follow this exe after the folder moved (portable zip
    unzipped somewhere new, old folder deleted). PowerShell takes about a second: off the UI thread."""
    def work():
        try:
            from win_shortcuts import apply_shortcut_icon, heal_shortcuts, needs_icon_sync
            cfg_dir = pc.get_config_dir()
            choice = app_icons.read_windows_choice(Path(APP_ROOT), Path(cfg_dir))
            icon_loc = app_icons.windows_shortcut_icon(
                Path(APP_ROOT), Path(cfg_dir), choice, sys.executable
            )
            fixed = heal_shortcuts(sys.executable, cfg_dir, icon_location=icon_loc)
            if fixed:
                sys.stderr.write("shortcuts: " + "; ".join(fixed) + "\n")
            if needs_icon_sync(sys.executable, icon_loc, cfg_dir):
                updated = apply_shortcut_icon(sys.executable, icon_loc, config_dir=cfg_dir)
                if updated:
                    sys.stderr.write("shortcut icons: " + "; ".join(updated) + "\n")
                    if bridge_ref[0] is not None:
                        bridge_ref[0].shortcutIconsSynced.emit()
        except Exception as e:
            sys.stderr.write(f"shortcut repair skipped: {e}\n")
    threading.Thread(target=work, name="nutsty-shortcuts", daemon=True).start()


def _main_window_geometry(ax: int, ay: int, aw: int, ah: int, implicit_w: int = 1280, implicit_h: int = 820):
    """Where compat FloatingWindow puts the main window inside a work area (x, y, w, h)."""
    w = min(implicit_w, max(760, aw - 16))
    h = min(implicit_h, max(500, ah - 30))
    return ax + max(0, round((aw - w) / 2)), ay + max(0, round((ah - h) / 2)), w, h


def _read_splash_colors():
    """(accent, background) from the wallpaper palette the shell itself uses, so the splash
    already wears the colors the window will open in."""
    accent, tint = "#deb06c", "#101218"
    try:
        with open(os.path.join(pc.get_config_dir(), "nutsty_palette.json"), "r", encoding="utf-8") as f:
            data = json.load(f)
        accent = str(data.get("accentColor") or accent)
        tint = str(data.get("backgroundTint") or tint)
    except Exception:
        pass
    return accent, tint


def _create_startup_splash(app):
    """A frameless card at the main window's spot, painted within ~0.1 s of the click while
    the 7k-line shell compiles. Plain QtWidgets: it needs no QML, so it is up before any is
    parsed. Closed by main() once the real window has drawn its first frame."""
    from PySide6.QtWidgets import QWidget
    from PySide6.QtGui import QPainter, QColor, QPen, QFont
    from PySide6.QtCore import Qt as _Qt, QRectF

    accent_hex, tint_hex = _read_splash_colors()
    label = "Opening Nutsty" if _read_ui_locale() == "en" else "Đang mở Nutsty"

    class _Splash(QWidget):
        def __init__(self):
            super().__init__(None, _Qt.WindowType.FramelessWindowHint | _Qt.WindowType.Tool)
            self.setAttribute(_Qt.WidgetAttribute.WA_TranslucentBackground)
            self.setAttribute(_Qt.WidgetAttribute.WA_ShowWithoutActivating)
            self.setWindowTitle("Nutsty")
            self._accent = QColor(accent_hex)
            self._tint = QColor(tint_hex)
            if not self._accent.isValid():
                self._accent = QColor("#deb06c")
            if not self._tint.isValid():
                self._tint = QColor("#101218")
            self._phase = 0.0
            self._timer = QTimer(self)
            self._timer.setInterval(33)
            self._timer.timeout.connect(self._tick)
            self._timer.start()

        def _tick(self):
            self._phase += 0.18
            self.update()

        def paintEvent(self, _ev):
            import math
            p = QPainter(self)
            p.setRenderHint(QPainter.RenderHint.Antialiasing)
            card = QRectF(self.rect()).adjusted(0.5, 0.5, -0.5, -0.5)
            bg = QColor(self._tint)
            bg.setAlpha(245)
            p.setBrush(bg)
            hair = QColor(self._accent)
            hair.setAlpha(90)
            p.setPen(QPen(hair, 1))
            p.drawRoundedRect(card, 24, 24)

            cx, cy = self.width() / 2, self.height() / 2
            bar_w, gap, max_h = 6, 6, 34
            p.setPen(_Qt.PenStyle.NoPen)
            p.setBrush(self._accent)
            for i in range(3):
                h = max_h * (0.35 + 0.65 * (0.5 + 0.5 * math.sin(self._phase + i * 1.1)))
                x = cx - (bar_w * 3 + gap * 2) / 2 + i * (bar_w + gap)
                p.drawRoundedRect(QRectF(x, cy - 12 - h, bar_w, h), 3, 3)

            f = QFont("Segoe UI")
            f.setPixelSize(14)
            f.setWeight(QFont.Weight.DemiBold)
            p.setFont(f)
            txt = QColor("#f8fafc")
            txt.setAlpha(200)
            p.setPen(txt)
            p.drawText(QRectF(0, cy + 4, self.width(), 24), _Qt.AlignmentFlag.AlignHCenter, label)
            p.end()

        def finish(self):
            self._timer.stop()
            self.close()
            self.deleteLater()

    splash = _Splash()
    screen = app.primaryScreen()
    if screen is not None:
        g = screen.availableGeometry()
        x, y, w, h = _main_window_geometry(g.x(), g.y(), g.width(), g.height())
    else:
        x, y, w, h = _main_window_geometry(0, 0, 1280, 820)
    splash.setGeometry(x, y, w, h)
    splash.show()
    app.processEvents()
    return splash


def main():
    if not _check_single_instance_or_activate(background=START_HIDDEN):
        sys.exit(0)
    if START_HIDDEN:
        os.environ["NUTSTY_START_HIDDEN"] = "1"
    if sys.platform == "win32":
        # Keep the descriptor alive for the GUI lifetime; native access violations need a stack too.
        try:
            import faulthandler
            os.makedirs(log_dir, exist_ok=True)
            fault_log = open(log_file_path, "ab", buffering=0)
            faulthandler.enable(file=fault_log, all_threads=True)
        except (OSError, RuntimeError, ValueError):
            pass
    os.environ["QT_QUICK_CONTROLS_STYLE"] = "Basic"
    sys.stderr.write(f"Nutsty starting. Active QSG_RHI_BACKEND: {os.environ.get('QSG_RHI_BACKEND', 'default')}\n")

    try:
        from PySide6.QtWidgets import QApplication, QSystemTrayIcon, QMenu
        from PySide6.QtGui import QCursor, QAction, QSurfaceFormat
        # Request explicit 8-bit alpha channel for Direct3D 11/OpenGL RHI swapchains
        from PySide6.QtQuick import QQuickWindow
        fmt = QSurfaceFormat.defaultFormat()
        fmt.setAlphaBufferSize(8)
        QSurfaceFormat.setDefaultFormat(fmt)
        QQuickWindow.setDefaultAlphaBuffer(True)
        app = QApplication(sys.argv)
        has_widgets = True
    except Exception:
        from PySide6.QtGui import QSurfaceFormat
        from PySide6.QtQuick import QQuickWindow
        fmt = QSurfaceFormat.defaultFormat()
        fmt.setAlphaBufferSize(8)
        QSurfaceFormat.setDefaultFormat(fmt)
        QQuickWindow.setDefaultAlphaBuffer(True)
        app = QGuiApplication(sys.argv)
        has_widgets = False

    app.installNativeEventFilter(native_filter)

    splash = None
    if has_widgets and not START_HIDDEN:
        try:
            splash = _create_startup_splash(app)
        except Exception as e:
            sys.stderr.write(f"startup splash failed: {e}\n")

    if not os.environ.get("NUTSTY_SOFTWARE_RENDER", "").strip():
        os.environ["NUTSTY_SOFTWARE_RENDER"] = "1" if _detect_software_rhi() else "0"
    sys.stderr.write(f"Software rendering (CPU) mode: {os.environ['NUTSTY_SOFTWARE_RENDER']}\n")

    bridge = NutstyBridge()
    bridge_ref[0] = bridge
    bridge.shortcutIconsSynced.connect(_refresh_all_taskbar_tabs)
    bridge.startMediaSession()

    def _open_full_window():
        target_w = main_win_ref[0]
        if not target_w or _is_bottom_panel(target_w):
            for tw in app.topLevelWindows():
                if not _is_bottom_panel(tw) and tw.width() >= 500:
                    target_w = tw
                    main_win_ref[0] = tw
                    break
        if target_w:
            start_hidden_pending[0] = False
            target_w.setProperty("visible", True)
            bridge.restoreWindow(target_w)
            _apply_win32_taskbar_icon_to_window(target_w, _current_app_ico_path[0])

    pending_single_inst_show = [False]
    # A sign-in launch keeps the main window hidden until the user opens it (tray, taskbar, Start)
    start_hidden_pending = [START_HIDDEN]

    # Start single-instance IPC listener immediately (within milliseconds of launch)
    from PySide6.QtNetwork import QLocalServer
    single_inst_server = QLocalServer(app)
    single_inst_server.removeServer("Nutsty_Single_Instance_IPC")
    single_inst_server.listen("Nutsty_Single_Instance_IPC")
    single_inst_server_ref[0] = single_inst_server

    def _on_single_inst_conn():
        s = single_inst_server.nextPendingConnection()
        if s:
            def _on_read():
                try:
                    msg = bytes(s.readAll())
                    if b"SHOW" in msg:
                        target_w = main_win_ref[0]
                        if target_w:
                            _open_full_window()
                        else:
                            pending_single_inst_show[0] = True
                except Exception:
                    pass
            s.readyRead.connect(_on_read)
            # the early pipe write can land before the connection is handed over
            if s.bytesAvailable() > 0:
                _on_read()
    single_inst_server.newConnection.connect(_on_single_inst_conn)
    app.setQuitOnLastWindowClosed(False)
    app.setApplicationName("Nutsty")
    app.setOrganizationName("Nutsty")

    try:
        app_icon, initial_ico_path = _load_windows_app_icon_bundle(bridge.appIconChoice())
    except (OSError, ValueError, ImportError):
        app_icon, initial_ico_path = QIcon(), ""
    if app_icon.isNull():
        app_icon, initial_ico_path = _load_windows_app_icon_bundle(app_icons.DEFAULT)
    if initial_ico_path:
        _current_app_ico_path[0] = initial_ico_path
    if not app_icon.isNull():
        app.setWindowIcon(app_icon)

    register_qml_types()
    start_daemons()
    if pc.IS_WINDOWS:
        try:
            from PySide6.QtGui import QPixmapCache
            QPixmapCache.setCacheLimit(16384)
        except Exception:
            pass

    engine = QQmlApplicationEngine()
    engine_ref[0] = engine
    engine.warnings.connect(lambda warns: [sys.stderr.write(f"QML Warning: {w.toString()}\n") for w in warns])

    compat_path = os.path.join(APP_ROOT, "compat")
    engine.addImportPath(compat_path)
    engine.addImportPath(APP_ROOT)
    engine.addImportPath(os.path.join(APP_ROOT, "components"))

    if getattr(sys, "frozen", False):
        pyside_qml = os.path.join(APP_ROOT, "PySide6", "qml")
        if os.path.exists(pyside_qml):
            engine.addImportPath(pyside_qml)
        exe_dir = os.path.dirname(sys.executable)
        alt_pyside_qml = os.path.join(exe_dir, "_internal", "PySide6", "qml")
        if os.path.exists(alt_pyside_qml):
            engine.addImportPath(alt_pyside_qml)

    engine.rootContext().setContextProperty("__NutstyBridge", bridge)

    shell_qml = os.path.join(APP_ROOT, "shell.qml")
    shell_url = QUrl.fromLocalFile(shell_qml)
    # Compile on the loader thread first: after an update the disk cache is stale and the
    # shell recompiles for 5-10 s; doing that here keeps the splash animating and the
    # window out of "Not Responding". engine.load() then reuses the compiled type.
    precompiled = None
    try:
        from PySide6.QtQml import QQmlComponent
        from PySide6.QtCore import QEventLoop
        precompiled = QQmlComponent(engine, shell_url, QQmlComponent.CompilationMode.Asynchronous)
        if precompiled.isLoading():
            wait = QEventLoop()
            precompiled.statusChanged.connect(
                lambda st: wait.quit() if st != QQmlComponent.Status.Loading else None)
            if precompiled.isLoading():
                wait.exec()
    except Exception as e:
        sys.stderr.write(f"async QML precompile skipped: {e}\n")
    engine.load(shell_url)
    engine._nutsty_precompiled = precompiled  # keep the compiled type alive with the engine

    if not engine.rootObjects():
        if splash is not None:
            splash.finish()
        err_details = [
            f"Target QML: {shell_qml}",
            f"File Exists: {os.path.exists(shell_qml)}",
            f"APP_ROOT: {APP_ROOT}",
            f"Executable: {sys.executable}",
            f"sys._MEIPASS: {getattr(sys, '_MEIPASS', 'N/A')}",
            f"Log File: {log_file_path}",
        ]
        msg = "Fatal: Failed to load QML root object.\n\n" + "\n".join(err_details)
        sys.stderr.write(msg + "\n")
        try:
            if sys.platform == "win32":
                import ctypes
                ctypes.windll.user32.MessageBoxW(0, msg, "Nutsty Error", 0x10)
        except Exception:
            pass
        sys.exit(1)

    def _is_bottom_panel(w):
        try:
            return bool(w.property("isDesktopBottomPanel"))
        except Exception:
            return False

    def _setup_frameless_window(win_obj, radius=24):
        if not pc.IS_WINDOWS or not hasattr(win_obj, "winId"):
            return
        try:
            import ctypes
            from ctypes import wintypes
            hwnd = int(win_obj.winId())
            if hwnd <= 0:
                return

            dwmapi = ctypes.windll.dwmapi
            user32 = ctypes.windll.user32
            gdi32 = ctypes.windll.gdi32

            class MARGINS(ctypes.Structure):
                _fields_ = [
                    ("cxLeftWidth", ctypes.c_int),
                    ("cxRightWidth", ctypes.c_int),
                    ("cyTopHeight", ctypes.c_int),
                    ("cyBottomHeight", ctypes.c_int),
                ]
            margins = MARGINS(-1, -1, -1, -1)
            try:
                dwmapi.DwmExtendFrameIntoClientArea(hwnd, ctypes.byref(margins))
            except Exception:
                pass

            try:
                DWMWA_WINDOW_CORNER_PREFERENCE = 33
                DWMWCP_ROUND = 2
                val = ctypes.c_int(DWMWCP_ROUND)
                dwmapi.DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, ctypes.byref(val), ctypes.sizeof(val))
            except Exception:
                pass

            def _apply_rgn():
                try:
                    if _fills_screen(win_obj.property("visibility")):
                        user32.SetWindowRgn(hwnd, None, True)
                        return
                    rect = wintypes.RECT()
                    user32.GetClientRect(hwnd, ctypes.byref(rect))
                    phys_w = rect.right - rect.left
                    phys_h = rect.bottom - rect.top
                    if phys_w > 0 and phys_h > 0:
                        dpi = user32.GetDpiForWindow(hwnd) if hasattr(user32, "GetDpiForWindow") else 96
                        scale = dpi / 96.0
                        r = int(radius * scale * 2)
                        hrgn = gdi32.CreateRoundRectRgn(0, 0, phys_w + 1, phys_h + 1, r, r)
                        if hrgn:
                            user32.SetWindowRgn(hwnd, hrgn, True)
                except Exception:
                    pass

            _apply_rgn()
            if hasattr(win_obj, "widthChanged"):
                win_obj.widthChanged.connect(_apply_rgn)
            if hasattr(win_obj, "heightChanged"):
                win_obj.heightChanged.connect(_apply_rgn)
            if hasattr(win_obj, "visibilityChanged"):
                win_obj.visibilityChanged.connect(_apply_rgn)
                def _on_vis_trim():
                    try:
                        if int(win_obj.property("visibility")) in (0, 1):
                            QTimer.singleShot(300, trim_working_set)
                    except Exception:
                        pass
                win_obj.visibilityChanged.connect(_on_vis_trim)
            if hasattr(win_obj, "activeChanged"):
                def _on_active_trim():
                    try:
                        if not bool(win_obj.property("active")):
                            QTimer.singleShot(15000, trim_working_set)
                    except Exception:
                        pass
                win_obj.activeChanged.connect(_on_active_trim)
        except Exception as e:
            sys.stderr.write(f"_setup_frameless_window error: {e}\n")

    def _init_win(w):
        if _is_bottom_panel(w):
            if bool(w.property("visible")):
                w.show()
                bridge.pinWindowToDesktopBottom(w)
        else:
            if main_win_ref[0] is None and w.width() >= 500:
                main_win_ref[0] = w
            try:
                win_icon = app.windowIcon()
                if not win_icon.isNull():
                    w.setIcon(win_icon)
            except Exception:
                pass
            _setup_frameless_window(w, radius=24)
            if start_hidden_pending[0]:
                _apply_win32_taskbar_icon_to_window(w, _current_app_ico_path[0])
                return
            w.show()
            w.raise_()
            w.requestActivate()
            _apply_win32_taskbar_icon_to_window(w, _current_app_ico_path[0])

    main_win_ref[0] = None
    def _init_all_windows():
        for top_win in app.topLevelWindows():
            _init_win(top_win)
        if pending_single_inst_show[0]:
            pending_single_inst_show[0] = False
            _open_full_window()

    _init_all_windows()

    if splash is not None:
        # Hand over on the main window's first drawn frame, so there is never a blank gap
        def _close_splash(*_a):
            nonlocal splash
            if splash is not None:
                splash.finish()
                splash = None
        mw = main_win_ref[0]
        if mw is not None and hasattr(mw, "frameSwapped"):
            mw.frameSwapped.connect(_close_splash, Qt.ConnectionType.SingleShotConnection)
        QTimer.singleShot(4000, _close_splash)

    if pc.IS_WINDOWS and getattr(sys, "frozen", False) and not os.environ.get("NUTSTY_PROFILE"):
        QTimer.singleShot(3000, lambda: _apply_autostart_default(pc.get_config_dir()))
        QTimer.singleShot(3500, _heal_shortcuts_in_background)
    QTimer.singleShot(50, _init_all_windows)
    QTimer.singleShot(250, _init_all_windows)
    QTimer.singleShot(750, _init_all_windows)

    # Periodic background memory trimming (keeps RAM footprint ~100MB instead of hoarding 400MB+)
    mem_trim_timer = QTimer(app)
    mem_trim_timer.setInterval(90000) # every 90s
    mem_trim_timer.timeout.connect(trim_working_set)
    mem_trim_timer.start()
    QTimer.singleShot(6000, trim_working_set)

    # Setup Windows System Tray Icon with "Mở toàn màn hình / Mở cửa sổ chính" & "Tắt ứng dụng"
    tray_icon = None
    if has_widgets and QSystemTrayIcon.isSystemTrayAvailable():
        tray_icon = QSystemTrayIcon(app_icon, app)
        tray_icon_ref[0] = tray_icon
        tray_icon.setToolTip("Nutsty Music Player")

        tray_menu = QMenu()
        tray_menu.setStyleSheet("""
            QMenu {
                background-color: #101218;
                color: #ffffff;
                border: 1px solid rgba(222, 176, 108, 0.38);
                border-radius: 10px;
                padding: 6px;
                font-family: 'Segoe UI', 'Inter', sans-serif;
                font-size: 13px;
                font-weight: 600;
            }
            QMenu::item {
                padding: 8px 18px;
                border-radius: 6px;
                margin: 2px 2px;
            }
            QMenu::item:selected {
                background-color: rgba(222, 176, 108, 0.22);
                color: #ffffff;
            }
            QMenu::separator {
                height: 1px;
                background: rgba(255, 255, 255, 0.10);
                margin: 4px 8px;
            }
        """)





        def _quit_nutsty_completely():
            _shutdown_and_exit_now()

        act_open = QAction("Mở cửa sổ chính (Open Full)", tray_menu)
        act_open.triggered.connect(_open_full_window)
        tray_menu.addAction(act_open)


        act_settings = QAction("Cài đặt & Cập nhật (Settings)", tray_menu)
        act_settings.triggered.connect(lambda: request_open_settings(0))
        tray_menu.addAction(act_settings)

        tray_menu.addSeparator()

        act_quit = QAction("Tắt ứng dụng (Quit)", tray_menu)
        act_quit.triggered.connect(_quit_nutsty_completely)
        tray_menu.addAction(act_quit)

        tray_icon.setContextMenu(tray_menu)

        def _on_tray_activated(reason):
            # One left click opens the window (what new users try first); right click keeps the menu
            if reason in (QSystemTrayIcon.ActivationReason.Trigger, QSystemTrayIcon.ActivationReason.DoubleClick):
                _open_full_window()
            elif reason == QSystemTrayIcon.ActivationReason.Context:
                tray_menu.popup(QCursor.pos())
                tray_menu.activateWindow()

        tray_icon.activated.connect(_on_tray_activated)
        # A friend's message / invite / suggestion arrives as a tray balloon while the window is away;
        # clicking it brings the window back (same as the Linux notification's click)
        tray_icon.messageClicked.connect(_open_full_window)
        tray_icon.show()

    # Periodic Python GC & Qt Quick image cache cleanup (Runs every 45s without touching Win32 WorkingSet)
    def _trim_ram():
        try:
            import gc
            gc.collect()
            if engine_ref[0] is not None:
                engine_ref[0].trimComponentCache()
            from PySide6.QtGui import QPixmapCache
            QPixmapCache.clear()
        except Exception:
            pass

    mem_timer = QTimer(app)
    mem_timer.setInterval(45000)
    mem_timer.timeout.connect(_trim_ram)
    mem_timer.start()

    sys.exit(app.exec())

if __name__ == "__main__":
    main()

