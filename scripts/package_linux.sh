#!/usr/bin/env bash
# Builds Nutsty_Linux.tar.gz: the app as run.sh runs it, with the Rust helpers built fresh.
# Usage: scripts/package_linux.sh [out_dir]   (default: dist_linux)
# A .tar.gz, not a .zip: it keeps the run bit, and Nutsty 3.0.x on Windows would take any .zip as its own update.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/dist_linux}"
STAGE="$OUT/Nutsty"
RS="$ROOT/nutsty-rs"

echo "== Building Rust helpers"
(cd "$RS" && cargo build --release -p nutsty-bridge -p nutsty-daemon -p nutsty-library -p nutsty-discord)
# the tray is its own workspace (size-tuned profile)
(cd "$RS/crates/nutsty-tray" && cargo build --release)

echo "== Staging $STAGE"
rm -rf "$OUT"
mkdir -p "$STAGE/bin"
# what run.sh and shell.qml read at run time; library.json and the palette are made on the user's machine
for f in run.sh shell.qml VERSION CHANGELOG.md README.md requirements.txt; do
    cp "$ROOT/$f" "$STAGE/"
done
for d in components backend assets; do
    (cd "$ROOT" && git ls-files -z "$d" | xargs -0 -I{} cp --parents {} "$STAGE/")
done
rm -f "$STAGE/assets/nutsty_palette.json"
# reference art and not-yet-used scenes stay in the repo only (packaging/unshipped-assets.txt)
grep -v '^#' "$ROOT/packaging/unshipped-assets.txt" | while read -r p; do [ -n "$p" ] && rm -rf "${STAGE:?}/$p"; done
# the AppImage runtime this code expects; the updater swaps the whole AppImage when it changes
cp "$ROOT/packaging/appimage/runtime.txt" "$STAGE/appimage-runtime.txt"
find "$STAGE" -name '__pycache__' -prune -exec rm -rf {} +

for b in nutsty-bridge nutsty-daemon nutsty-library nutsty-discord; do
    install -m 755 "$RS/target/release/$b" "$STAGE/bin/$b"
done
install -m 755 "$RS/crates/nutsty-tray/target/release/nutsty-tray" "$STAGE/bin/nutsty-tray"
chmod 755 "$STAGE/run.sh"

echo "== Packing"
tar -czf "$OUT/Nutsty_Linux.tar.gz" -C "$STAGE" --owner=0 --group=0 .
ls -lh "$OUT/Nutsty_Linux.tar.gz"
