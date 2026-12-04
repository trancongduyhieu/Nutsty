#!/usr/bin/env bash
# Nutsty Entry Script
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Quickshell: the copy bundled in the AppImage (NUTSTY_QS), else the one on PATH, else Arch's path
QS="${NUTSTY_QS:-$(command -v quickshell 2>/dev/null || echo /usr/bin/quickshell)}"
SHELL_QML="$DIR/shell.qml"
# shell.qml and the backend find the app through this; without it they fall back to ~/Applications/FrostifyLocal
export NUTSTY_APP_DIR="$DIR"

# --background: the launch-at-login start (XDG autostart). The UI loads hidden, so the first
# click from the launcher or tray only has to show an already built window.
BACKGROUND=0
for arg in "$@"; do
    [ "$arg" = "--background" ] && BACKGROUND=1
done

# a git checkout is identified by its commit; a release copy (tar.gz, AppImage) by its VERSION file
CURRENT_COMMIT="$(git -C "$DIR" rev-parse HEAD 2>/dev/null || cat "$DIR/VERSION" 2>/dev/null || echo "unknown")"
LAST_COMMIT="$(cat /tmp/nutsty_running_commit 2>/dev/null || echo "")"

start_daemon() {
    if [ -x "$DIR/bin/nutsty-daemon" ]; then
        "$DIR/bin/nutsty-daemon" >/dev/null 2>&1 &
    else
        python3 "$DIR/backend/auth_server.py" >/dev/null 2>&1 &
    fi
}

start_tray_indicator() {
    # Terminate legacy heavy Python tray indicator if running
    if pgrep -f "backend/tray_indicator.py" >/dev/null 2>&1; then
        pkill -f "backend/tray_indicator.py" >/dev/null 2>&1 || true
    fi

    # Prefer ultra-lightweight Rust tray indicator (< 2MB RAM), fallback to Python if missing
    if [ -x "$DIR/bin/nutsty-tray" ]; then
        if ! pgrep -f "$DIR/bin/nutsty-tray" >/dev/null 2>&1; then
            "$DIR/bin/nutsty-tray" >/dev/null 2>&1 &
        fi
    elif [ -f "$DIR/backend/tray_indicator.py" ]; then
        if ! pgrep -f "backend/tray_indicator.py" >/dev/null 2>&1; then
            python3 "$DIR/backend/tray_indicator.py" >/dev/null 2>&1 &
        fi
    fi
}

# Fast path: the same version is already running (closed to the background, or the hidden
# sign-in launch), so only bring the window up. Everything below costs ~1 s and is skipped.
if [ "$1" != "--restart" ] && [ "$1" != "--rescan" ] && { [ -z "$LAST_COMMIT" ] || [ "$CURRENT_COMMIT" = "$LAST_COMMIT" ]; }; then
    if [ "$BACKGROUND" = 1 ]; then
        RUNNING=0
        "$QS" ipc -p "$SHELL_QML" show >/dev/null 2>&1 && RUNNING=1
    else
        RUNNING=0
        { "$QS" ipc -p "$SHELL_QML" call nutsty openWindow 2>/dev/null || "$QS" ipc -p "$SHELL_QML" call frostify openWindow 2>/dev/null; } && RUNNING=1
    fi
    if [ "$RUNNING" = 1 ]; then
        pgrep -f "$DIR/bin/nutsty-daemon" >/dev/null 2>&1 || start_daemon
        python3 "$DIR/backend/palette_extractor.py" >/dev/null 2>&1 &
        start_tray_indicator
        echo "Nutsty is already running, brought window to front."
        exit 0
    fi
fi

# Ensure required Python dependencies before starting backend or UI. The import check alone costs
# ~0.75 s, so it is remembered per Python build (a Python upgrade changes the stamp and rechecks).
PY_DEPS="mutagen ytmusicapi syncedlyrics pypinyin websockets tidalapi"
DEPS_STAMP="${XDG_CACHE_HOME:-$HOME/.cache}/nutsty/python_deps.ok"
DEPS_KEY="$(command -v python3) $(stat -Lc %Y "$(command -v python3)" 2>/dev/null) $PY_DEPS"
if [ "$(cat "$DEPS_STAMP" 2>/dev/null)" != "$DEPS_KEY" ]; then
    if ! python3 -c "import ${PY_DEPS// /, }" >/dev/null 2>&1; then
        echo "Installing missing Python dependencies ($PY_DEPS)..."
        python3 -m pip install mutagen ytmusicapi syncedlyrics pypinyin websockets tidalapi==0.8.11 --quiet || \
        python3 -m pip install --break-system-packages --user mutagen ytmusicapi syncedlyrics pypinyin websockets tidalapi==0.8.11 --quiet || true
    fi
    if python3 -c "import ${PY_DEPS// /, }" >/dev/null 2>&1; then
        mkdir -p "$(dirname "$DEPS_STAMP")" && echo "$DEPS_KEY" > "$DEPS_STAMP"
    fi
fi

# Terminate legacy heavy Python auth_server if running
pkill -f "backend/auth_server.py" >/dev/null 2>&1 || true

# Always restart nutsty-daemon so backend updates take effect immediately
pkill -f "$DIR/bin/nutsty-daemon" >/dev/null 2>&1 || true
sleep 0.15
start_daemon

# Automatically sync wallpaper palette for dynamic desktop atmosphere
python3 "$DIR/backend/palette_extractor.py" >/dev/null 2>&1 &

# If git commit changed (e.g. after git pull) or --restart flag passed, restart running Quickshell instance
if [ "$1" == "--restart" ] || { [ -n "$LAST_COMMIT" ] && [ "$CURRENT_COMMIT" != "$LAST_COMMIT" ]; }; then
    echo "Detected updated version ($CURRENT_COMMIT), restarting Nutsty UI..."
    pkill -9 -f "quickshell.*$DIR/shell.qml" >/dev/null 2>&1 || true
    while pgrep -f "quickshell.*$DIR/shell.qml" >/dev/null 2>&1; do
        sleep 0.1
    done
    sleep 0.2
fi

echo "$CURRENT_COMMIT" > /tmp/nutsty_running_commit 2>/dev/null || true

# Ensure high-performance Rust native bridge is ready
if [ ! -f "$DIR/bin/nutsty-bridge" ] && [ -d "$DIR/nutsty-rs" ]; then
    echo "Building high-performance Nutsty Rust bridge..."
    (cd "$DIR/nutsty-rs" && cargo build --release --bin nutsty-bridge)
    cp "$DIR/nutsty-rs/target/release/nutsty-bridge" "$DIR/bin/nutsty-bridge"
    chmod +x "$DIR/bin/nutsty-bridge"
fi

# Ensure high-performance Rust native library scanner is ready
if [ ! -f "$DIR/bin/nutsty-library" ] && [ -d "$DIR/nutsty-rs" ]; then
    echo "Building high-performance Nutsty Rust library scanner..."
    (cd "$DIR/nutsty-rs" && cargo build --release -p nutsty-library --bin nutsty-library)
    cp "$DIR/nutsty-rs/target/release/nutsty-library" "$DIR/bin/nutsty-library"
    chmod +x "$DIR/bin/nutsty-library"
fi

# Ensure ultra-lightweight Rust tray indicator is ready (< 2MB RAM)
if [ ! -f "$DIR/bin/nutsty-tray" ] && [ -d "$DIR/nutsty-rs/crates/nutsty-tray" ]; then
    echo "Building ultra-lightweight Nutsty Rust tray indicator..."
    (cd "$DIR/nutsty-rs/crates/nutsty-tray" && cargo build --release)
    cp "$DIR/nutsty-rs/crates/nutsty-tray/target/release/nutsty-tray" "$DIR/bin/nutsty-tray"
    chmod +x "$DIR/bin/nutsty-tray"
fi

# Ensure high-performance Rust native resident daemon is ready (< 5MB RAM)
if [ ! -f "$DIR/bin/nutsty-daemon" ] && [ -d "$DIR/nutsty-rs/crates/nutsty-daemon" ]; then
    echo "Building high-performance Nutsty Rust resident daemon..."
    (cd "$DIR/nutsty-rs" && cargo build --release -p nutsty-daemon --bin nutsty-daemon)
    cp "$DIR/nutsty-rs/target/release/nutsty-daemon" "$DIR/bin/nutsty-daemon"
    chmod +x "$DIR/bin/nutsty-daemon"
fi

# Still running here (e.g. --rescan while open): bring the window up, or stay hidden for --background
if "$QS" ipc -p "$SHELL_QML" show >/dev/null 2>&1; then
    [ "$BACKGROUND" = 1 ] || "$QS" ipc -p "$SHELL_QML" call nutsty openWindow 2>/dev/null || "$QS" ipc -p "$SHELL_QML" call frostify openWindow 2>/dev/null || true
    echo "Nutsty is already running, brought window to front."
    start_tray_indicator
    exit 0
fi

# The sign-in launch builds the whole UI hidden (shell.qml reads NUTSTY_START_HIDDEN)
if [ "$BACKGROUND" = 1 ]; then
    export NUTSTY_START_HIDDEN=1
fi

# Ensure background tray indicator is running
start_tray_indicator

# Scan library if missing or requested
if [ ! -f "$DIR/library.json" ] || [ "$1" == "--rescan" ]; then
    echo "Scanning music library..."
    if [ -x "$DIR/bin/nutsty-library" ]; then
        "$DIR/bin/nutsty-library" scan
    else
        python3 "$DIR/backend/library.py"
    fi
fi
# Re-make any library cover thumbnails that went missing from the cache (quiet, in the background)
python3 "$DIR/backend/library.py" heal >/dev/null 2>&1 &

# Memory allocator tuning: prevent jemalloc from using 2MB Transparent Huge Pages
# and aggressively return unused dirty memory to the OS (vital for CachyOS/Arch Linux)
export MALLOC_CONF="background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:1000,thp:never,metadata_thp:disabled"

# QML disk cache: shell.qml imports `components` as a module from this import path, so components load
# as file:// URLs that Qt can cache (Quickshell's own qs: URLs never are). Cold start ~5.5 s -> ~3.5 s.
export QML_IMPORT_PATH="$DIR${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export QML_DISK_CACHE_PATH="${XDG_CACHE_HOME:-$HOME/.cache}/nutsty/qmlcache"

# Wayland app_id "nutsty" (Quickshell's default is dev.noctalia.noctalia-qs): matches
# StartupWMClass=nutsty, so launchers and docks show the open window as Nutsty, not a second entry
export QS_APP_ID=nutsty

# Own systemd scope for the UI: shell.qml trims it through memory.reclaim while hidden, which must not
# touch the terminal, launcher or session that started us
LAUNCH_PREFIX=()
if command -v systemd-run >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
    LAUNCH_PREFIX=(systemd-run --user --scope --quiet --collect --slice=app.slice -E NUTSTY_OWN_CGROUP=1 --)
fi

# Launch Nutsty with Quickshell (with kernel THP disabled to prevent memory inflation)
echo "Launching Nutsty..."
exec "${LAUNCH_PREFIX[@]}" python3 -c '
import ctypes, os, sys
try:
    # PR_SET_THP_DISABLE = 41
    ctypes.CDLL(None).prctl(41, 1, 0, 0, 0)
except Exception:
    pass
os.execvp(sys.argv[2], [sys.argv[2], "-p", sys.argv[1]])
' "$DIR/shell.qml" "$QS"
