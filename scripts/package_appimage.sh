#!/usr/bin/env bash
# Builds Nutsty-x86_64.AppImage on Arch Linux from the staged Linux build of scripts/package_linux.sh.
#   Quickshell (upstream, Arch's quickshell package) and mpv: taken from the system and made portable with quick-sharun
#     (bundles their libraries, Qt plugins, QML modules and the loader; runs on any glibc).
#   Python: python-build-standalone with Nutsty's packages and yt-dlp installed into it.
#   The app itself: share/nutsty/app; packaging/appimage/nutsty copies it to a writable folder at launch.
# Usage: scripts/package_appimage.sh <staged Nutsty dir> [out_dir]   (default out: dist_appimage)
# Needs: quickshell, mpv, qt6-multimedia, curl. CI builds it in an Arch container (release.yml).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE="$(cd "${1:?usage: package_appimage.sh <staged Nutsty dir> [out_dir]}" && pwd)"
OUT="$(mkdir -p "${2:-$ROOT/dist_appimage}" && cd "${2:-$ROOT/dist_appimage}" && pwd)"
ARCH=x86_64
APPDIR="$OUT/AppDir"
TOOLS="$OUT/tools"

# Pinned: a newer Python or quick-sharun only lands on purpose (bump packaging/appimage/runtime.txt with it)
QUICK_SHARUN_URL="https://raw.githubusercontent.com/pkgforge-dev/Anylinux-AppImages/b00d53f92c825818f3d86c77bad577d79acc17d2/useful-tools/quick-sharun.sh"
PY_URL="https://github.com/astral-sh/python-build-standalone/releases/download/20261123/cpython-3.12.16+20261123-x86_64-unknown-linux-gnu-install_only.tar.gz"
PY_SHA256="386028a53cceb3be3c1ef8d8828f707d7d3aab67631049f9806e0fb3665a40c8"
PY_PACKAGES=(requests mutagen "yt-dlp[default]" syncedlyrics ytmusicapi pillow pypinyin pykakasi websockets tidalapi==0.8.11)

[ -f "$STAGE/shell.qml" ] || { echo "Not a staged Nutsty build: $STAGE" >&2; exit 1; }
QS_BIN="$(command -v quickshell)"
MPV_BIN="$(command -v mpv)"

echo "== Tools"
rm -rf "$APPDIR"
mkdir -p "$TOOLS" "$APPDIR/bin" "$APPDIR/share/nutsty"
[ -x "$TOOLS/quick-sharun" ] || { curl -fsSL "$QUICK_SHARUN_URL" -o "$TOOLS/quick-sharun"; chmod +x "$TOOLS/quick-sharun"; }
if [ ! -f "$TOOLS/python.tar.gz" ] || ! echo "$PY_SHA256  $TOOLS/python.tar.gz" | sha256sum -c --quiet; then
    curl -fsSL "$PY_URL" -o "$TOOLS/python.tar.gz"
    echo "$PY_SHA256  $TOOLS/python.tar.gz" | sha256sum -c --quiet
fi

echo "== Quickshell and mpv (quick-sharun)"
# The launcher is the AppImage's main program; it has to exist before quick-sharun checks for it
install -m 755 "$ROOT/packaging/appimage/nutsty" "$APPDIR/bin/nutsty"
export APPDIR ARCH
export DESKTOP="$ROOT/packaging/appimage/nutsty.desktop"
export ICON="$ROOT/assets/nutsty-app-icon.png"
export MAIN_BIN=nutsty
export OUTPATH="$OUT" OUTNAME="Nutsty-$ARCH.AppImage"
export DEPLOY_QT=1 DEPLOY_QML=1 DEPLOY_PIPEWIRE=1 DEPLOY_PULSE=1
# GPU drivers come from the host (loaded across libc by cross-libc-dlopen): no 100+ MiB Mesa/LLVM inside,
# and no bundled radeonsi that needs a newer kernel than the user has
export USE_HOST_DRIVERS=1
# No strace pass: Qt plugins and QML modules come from DEPLOY_QT/DEPLOY_QML, QtMultimedia is named below,
# so the result is the same on every machine (and the build needs no X server)
export STRACE_MODE=0
export UPINFO="gh-releases-zsync|trancongduyhieu|Nutsty|latest|Nutsty-$ARCH.AppImage.zsync"
# QtMultimedia is dlopened through its QML import (canvas videos, sound effects); naming the library makes
# quick-sharun deploy it with its FFmpeg plugin even when the strace pass does not touch it
QT_MM_LIB="$(qtpaths6 --query QT_INSTALL_LIBS 2>/dev/null || echo /usr/lib)/libQt6Multimedia.so.6"
(cd "$OUT" && "$TOOLS/quick-sharun" "$QS_BIN" "$MPV_BIN" "$QT_MM_LIB")

echo "== Python"
mkdir -p "$APPDIR/python"
tar -xzf "$TOOLS/python.tar.gz" -C "$APPDIR/python" --strip-components=1
"$APPDIR/python/bin/python3" -m pip install --quiet --no-cache-dir --disable-pip-version-check "${PY_PACKAGES[@]}"
find "$APPDIR/python" -name '__pycache__' -prune -exec rm -rf {} +
rm -rf "$APPDIR/python/lib/python3.12/test" "$APPDIR/python/lib/python3.12/idlelib" "$APPDIR/python/lib/python3.12/tkinter" \
       "$APPDIR/python/lib/python3.12/turtledemo" "$APPDIR/python/lib/"libtcl* "$APPDIR/python/lib/"libtk*
# PATH entries: python-build-standalone finds its own prefix from the real path, so plain links work.
# Pip's console scripts carry this build machine's path in their shebang, so yt-dlp gets a wrapper.
ln -sf ../python/bin/python3 "$APPDIR/bin/python3"
ln -sf ../python/bin/python3 "$APPDIR/bin/python"
cat > "$APPDIR/bin/yt-dlp" <<'EOF'
#!/bin/sh
exec "$APPDIR/python/bin/python3" -m yt_dlp "$@"
EOF
chmod 755 "$APPDIR/bin/yt-dlp"

echo "== App"
cp -a "$STAGE" "$APPDIR/share/nutsty/app"
install -m 644 "$ROOT/packaging/appimage/runtime.txt" "$APPDIR/share/nutsty/runtime.txt"

echo "== AppImage"
rm -f "$OUT"/*.AppImage "$OUT"/*.zsync
(cd "$OUT" && "$TOOLS/quick-sharun" --make-appimage)
ls -lh "$OUT"/*.AppImage
