#!/usr/bin/env python3
"""
On-demand Mixtape 3D Asset Pack Manager.
Downloads and extracts the WebP asset pack once into the SSOT Nutsty config directory
(<get_config_dir()>/mixtape_assets/v1/) so Linux & Windows base installers gain 0 MB.
"""
import hashlib
import json
import os
import shutil
import tarfile
import tempfile
import threading
import urllib.request
from pathlib import Path

try:
    from . import platform_compat as pc
except (ImportError, ValueError):
    import platform_compat as pc

ASSET_VERSION = "v1"
DEFAULT_ASSET_URL = (
    "https://github.com/trancongduyhieu/Nutsty/releases/download/"
    f"mixtape-assets-{ASSET_VERSION}/nutsty-mixtape-assets-{ASSET_VERSION}.tar.gz"
)


def _cache_root() -> Path:
    return Path(pc.get_config_dir()) / "mixtape_assets" / ASSET_VERSION


def _dev_demo_dir() -> Path:
    return Path(pc.APP_ROOT) / ".impeccable" / "demo" / "mixtape"


def _local_tarball_candidate() -> Path:
    return Path(pc.APP_ROOT) / "dist" / f"nutsty-mixtape-assets-{ASSET_VERSION}.tar.gz"


def _is_cache_ready(root: Path) -> bool:
    manifest = root / "manifest.json"
    if not manifest.is_file():
        return False
    if not (root / "render" / "wall_bg.webp").is_file():
        return False
    return True


def _is_dev_demo_ready(root: Path) -> bool:
    return (root / "render" / "wall_bg.png").is_file() and (root / "render" / "desk_bg.png").is_file()


def _dir_to_file_url(p: Path) -> str:
    uri = p.resolve().as_uri()
    return uri if uri.endswith("/") else uri + "/"


class MixtapeAssetManager:
    def __init__(self):
        self._lock = threading.RLock()
        self._state = "idle"  # idle | downloading | extracting | ready | error | cancelled
        self._progress = 0.0
        self._bytes_done = 0
        self._bytes_total = 0
        self._error = ""
        self._cancel_event = threading.Event()
        self._thread = None

    def get_status(self) -> dict:
        cache = _cache_root()
        if _is_cache_ready(cache):
            return {
                "ready": True,
                "version": ASSET_VERSION,
                "format": "webp",
                "ext": ".webp",
                "base_url": _dir_to_file_url(cache),
                "source": "cache",
                "state": "ready",
                "progress": 100.0,
                "bytes_done": 0,
                "bytes_total": 0,
                "error": "",
            }

        force_remote = os.getenv("NUTSTY_MIXTAPE_FORCE_REMOTE", "").strip().lower() in ("1", "true", "yes")
        dev_dir = _dev_demo_dir()
        if not force_remote and _is_dev_demo_ready(dev_dir):
            return {
                "ready": True,
                "version": ASSET_VERSION,
                "format": "png",
                "ext": ".png",
                "base_url": _dir_to_file_url(dev_dir),
                "source": "dev_local",
                "state": "ready",
                "progress": 100.0,
                "bytes_done": 0,
                "bytes_total": 0,
                "error": "",
            }

        with self._lock:
            return {
                "ready": False,
                "version": ASSET_VERSION,
                "format": "webp",
                "ext": ".webp",
                "base_url": "",
                "source": "remote",
                "state": self._state,
                "progress": round(self._progress, 1),
                "bytes_done": self._bytes_done,
                "bytes_total": self._bytes_total,
                "error": self._error,
            }

    def start_download(self, custom_url: str = "") -> dict:
        st = self.get_status()
        if st["ready"]:
            return {"success": True, "already_ready": True, "status": st}

        with self._lock:
            if self._thread is not None and self._thread.is_alive():
                return {"success": True, "already_running": True, "status": self.get_status()}
            self._cancel_event.clear()
            self._state = "downloading"
            self._progress = 0.0
            self._bytes_done = 0
            self._bytes_total = 0
            self._error = ""
            url = (custom_url or os.getenv("NUTSTY_MIXTAPE_ASSETS_URL") or DEFAULT_ASSET_URL).strip()
            self._thread = threading.Thread(target=self._run_download, args=(url,), daemon=True)
            self._thread.start()
            return {"success": True, "started": True, "status": self.get_status()}

    def cancel(self) -> dict:
        with self._lock:
            self._cancel_event.set()
            if self._state in ("downloading", "extracting"):
                self._state = "cancelled"
        return {"success": True, "status": self.get_status()}

    def _safe_extract(self, tar_path: Path, dest_dir: Path) -> None:
        dest_resolved = dest_dir.resolve()
        with tarfile.open(tar_path, "r:gz") as tf:
            members = tf.getmembers()
            total = max(1, len(members))
            for idx, m in enumerate(members, 1):
                if self._cancel_event.is_set():
                    raise RuntimeError("cancelled")
                if m.issym() or m.islnk() or m.isdev():
                    continue
                target = (dest_dir / m.name).resolve()
                if not str(target).startswith(str(dest_resolved) + os.sep) and target != dest_resolved:
                    raise RuntimeError(f"Unsafe archive path: {m.name}")
                tf.extract(m, dest_dir)
                if idx % 40 == 0 or idx == total:
                    with self._lock:
                        self._progress = 80.0 + 20.0 * (idx / total)

    def _verify_manifest(self, root: Path) -> None:
        manifest_path = root / "manifest.json"
        if not manifest_path.is_file():
            raise RuntimeError("Missing manifest.json in mixtape asset pack")
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        files = data.get("files") or {}
        if not files or not (root / "render" / "wall_bg.webp").is_file():
            raise RuntimeError("Incomplete mixtape asset pack")
        # Verify core scene textures quickly via SHA-256
        for key in ("render/wall_bg.webp", "render/desk_bg.webp", "render/rec_pen_hold.webp"):
            meta = files.get(key)
            if not meta:
                continue
            p = root / key
            if not p.is_file():
                raise RuntimeError(f"Missing required asset: {key}")
            h = hashlib.sha256(p.read_bytes()).hexdigest()
            if h != meta.get("sha256"):
                raise RuntimeError(f"Checksum mismatch on {key}")

    def _run_download(self, url: str) -> None:
        tmp_dir = Path(tempfile.mkdtemp(prefix="nutsty_mixtape_dl_"))
        tar_path = tmp_dir / "pack.tar.gz"
        extract_dir = tmp_dir / "extracted"
        extract_dir.mkdir(parents=True, exist_ok=True)
        try:
            # Allow local prebuilt tarball during testing (dist/nutsty-mixtape-assets-v1.tar.gz)
            local_tar = _local_tarball_candidate()
            if url.startswith("file://"):
                src_file = Path(urllib.request.url2pathname(url[7:]))
                shutil.copy2(src_file, tar_path)
                with self._lock:
                    sz = tar_path.stat().st_size
                    self._bytes_total = sz
                    self._bytes_done = sz
                    self._progress = 80.0
            elif os.getenv("NUTSTY_MIXTAPE_USE_DIST_TAR", "") == "1" and local_tar.is_file():
                shutil.copy2(local_tar, tar_path)
                with self._lock:
                    sz = tar_path.stat().st_size
                    self._bytes_total = sz
                    self._bytes_done = sz
                    self._progress = 80.0
            else:
                req = urllib.request.Request(url, headers={"User-Agent": "Nutsty-Mixtape-AssetLoader/1.0"})
                with urllib.request.urlopen(req, timeout=30) as resp:
                    total = int(resp.headers.get("Content-Length") or 0)
                    with self._lock:
                        self._bytes_total = total
                    done = 0
                    with open(tar_path, "wb") as out:
                        while True:
                            if self._cancel_event.is_set():
                                raise RuntimeError("cancelled")
                            chunk = resp.read(65536)
                            if not chunk:
                                break
                            out.write(chunk)
                            done += len(chunk)
                            with self._lock:
                                self._bytes_done = done
                                if total > 0:
                                    self._progress = min(80.0, 80.0 * done / total)
                                else:
                                    self._progress = min(75.0, done / (32 * 1024 * 1024) * 75.0)

            with self._lock:
                self._state = "extracting"
            self._safe_extract(tar_path, extract_dir)
            self._verify_manifest(extract_dir)

            target = _cache_root()
            target.parent.mkdir(parents=True, exist_ok=True)
            staging = target.parent / f".{target.name}.staging"
            if staging.exists():
                shutil.rmtree(staging, ignore_errors=True)
            shutil.move(str(extract_dir), str(staging))
            if target.exists():
                shutil.rmtree(target, ignore_errors=True)
            os.replace(staging, target)

            with self._lock:
                self._state = "ready"
                self._progress = 100.0
                self._error = ""
        except Exception as e:
            msg = str(e)
            with self._lock:
                if self._cancel_event.is_set() or msg == "cancelled":
                    self._state = "cancelled"
                    self._error = ""
                else:
                    self._state = "error"
                    self._error = msg
        finally:
            shutil.rmtree(tmp_dir, ignore_errors=True)


asset_manager = MixtapeAssetManager()


def handle_http_path(handler, method: str, clean_path: str, req_json=None) -> bool:
    if method == "GET" and clean_path == "/api/mixtape/assets/status":
        handler._send_json(asset_manager.get_status(), 200)
        return True
    if method == "POST" and clean_path == "/api/mixtape/assets/download":
        url = req_json.get("url", "") if isinstance(req_json, dict) else ""
        res = asset_manager.start_download(custom_url=url)
        handler._send_json(res, 200 if res.get("success") else 400)
        return True
    if method == "POST" and clean_path == "/api/mixtape/assets/cancel":
        handler._send_json(asset_manager.cancel(), 200)
        return True
    return False
