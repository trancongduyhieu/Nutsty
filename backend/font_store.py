"""Keep a local copy of a user-selected desktop font, independent of its original path."""
import hashlib
import os
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.parse import unquote, urlsplit

MAX_BYTES = 16 * 1024 * 1024


def store_font(source: Path, config: Path) -> str:
    suffix = source.suffix.lower()
    if suffix not in (".ttf", ".otf") or not source.is_file():
        raise ValueError("Unsupported font")
    with source.open("rb") as stream:
        data = stream.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES or data[:4] not in (b"OTTO", b"\0\1\0\0", b"true"):
        raise ValueError("Invalid or oversized font")
    folder = config / "fonts"
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / (hashlib.sha256(data).hexdigest() + suffix)
    if not target.exists():
        tmp = NamedTemporaryFile(dir=folder, delete=False)
        staged = Path(tmp.name)
        try:
            with tmp:
                tmp.write(data)
            os.replace(staged, target)
        finally:
            staged.unlink(missing_ok=True)
    return target.as_uri()


if __name__ == "__main__":
    from platform_compat import get_config_path

    url = urlsplit(sys.argv[1])
    if url.scheme != "file" or url.netloc:
        sys.exit(1)
    try:
        print(store_font(Path(unquote(url.path)), get_config_path()))
    except (OSError, ValueError):
        sys.exit(1)
