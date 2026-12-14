"""Store Nutsty's per-device application icon and update the Linux launcher."""

import json
import os
import re
import sys
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile


DEFAULT = "default"
CHOICE_KEY = "X-Nutsty-AppIcon"
WINDOWS_ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 128, 256)


def icon_path(app_root: Path, choice: str) -> Path:
    if choice == DEFAULT:
        return app_root / "assets/icons/nutsty.png"
    if not re.fullmatch(r"[a-z][a-z0-9-]*", choice):
        raise ValueError("Invalid application icon")
    path = app_root / "assets/app-icons" / f"{choice}.png"
    if not path.is_file():
        raise ValueError("Unknown application icon")
    return path


def _valid_choice(app_root: Path, choice: str) -> str:
    try:
        if "@" in choice:
            _mascot_portrait(app_root, choice)
        else:
            icon_path(app_root, choice)
        return choice
    except ValueError:
        return DEFAULT


def _mascot_portrait(app_root: Path, choice: str) -> tuple[Path, str]:
    # "<mood>@none" is the portrait alone on a transparent canvas, a cut-out sticker
    match = re.fullmatch(r"([a-z]+)@([0-9a-f]{6}|none)", choice)
    if not match:
        raise ValueError("Invalid mascot icon color")
    mood, color = match.groups()
    portrait = app_root / "assets/app-icons/portraits" / f"{mood}.png"
    if not portrait.is_file():
        raise ValueError("Unknown mascot icon")
    return portrait, color


def _mascot_image(app_root: Path, choice: str):
    """Compose a 512x512 RGBA mascot icon image for `mood@color` or `mood@none`."""
    from PIL import Image, ImageDraw

    portrait, color = _mascot_portrait(app_root, choice)
    size = 512
    if color == "none":
        with Image.open(portrait) as image:
            return image.convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    margin = 12
    artwork_size = (size - 2 * margin, size - 2 * margin)
    tile = Image.new("RGBA", (size, size), f"#{color}")
    with Image.open(portrait) as image:
        artwork = image.convert("RGBA").resize(artwork_size, Image.Resampling.LANCZOS)
        tile.alpha_composite(artwork, (margin, margin))
    mask = Image.new("L", tile.size)
    far = size - margin - 1
    ImageDraw.Draw(mask).rounded_rectangle((margin, margin, far, far), radius=104, fill=255)
    tile.putalpha(mask)
    return tile


def _icon_bytes(app_root: Path, choice: str) -> bytes:
    if "@" not in choice:
        return icon_path(app_root, choice).read_bytes()

    from PIL import Image

    image = _mascot_image(app_root, choice)
    output = BytesIO()
    image.resize((256, 256), Image.Resampling.LANCZOS).save(output, format="PNG")
    return output.getvalue()


def _ico_bytes(app_root: Path, choice: str) -> bytes:
    """Build multi-resolution Windows .ico bytes for any bundled or custom icon choice."""
    if "@" not in choice:
        png = icon_path(app_root, choice)
        ico = png.with_suffix(".ico")
        if ico.is_file():
            return ico.read_bytes()
        from PIL import Image
        with Image.open(png) as raw:
            base = raw.convert("RGBA")
            frames = [base.resize((s, s), Image.Resampling.LANCZOS) for s in WINDOWS_ICO_SIZES]
    else:
        from PIL import Image
        base = _mascot_image(app_root, choice)
        frames = [base.resize((s, s), Image.Resampling.LANCZOS) for s in WINDOWS_ICO_SIZES]

    output = BytesIO()
    frames[-1].save(
        output,
        format="ICO",
        sizes=[(s, s) for s in WINDOWS_ICO_SIZES],
        append_images=frames[:-1],
    )
    return output.getvalue()


def _cache_path(folder: Path, choice: str, ext: str = "png") -> Path:
    return folder / "app-icons" / f"{choice}.{ext}"


def custom_icon_url(folder: Path, choice: str) -> str:
    if re.fullmatch(r"[a-z]+@([0-9a-f]{6}|none)", choice):
        path = _cache_path(folder, choice)
        if path.is_file():
            return path.resolve().as_uri()
    return ""


def windows_ico_path(app_root: Path, config_dir: Path, choice: str) -> Path:
    """Return a stable .ico file path for Windows windows, tray, and .lnk shortcuts."""
    if choice == DEFAULT:
        ico = app_root / "assets/icons/nutsty.ico"
        return ico if ico.is_file() else icon_path(app_root, choice)
    if "@" in choice:
        _mascot_portrait(app_root, choice)
    else:
        icon_path(app_root, choice)
    cached = _cache_path(config_dir, choice, "ico")
    if not cached.is_file():
        _replace(cached, _ico_bytes(app_root, choice))
    return cached


def windows_shortcut_icon(app_root: Path, config_dir: Path, choice: str, exe_path: str | Path | None = None) -> str:
    """Return the Windows IconLocation string (`<path>,0`) for .lnk shortcuts."""
    valid = _valid_choice(app_root, choice)
    if valid == DEFAULT and exe_path:
        return f"{os.path.abspath(str(exe_path))},0"
    return f"{windows_ico_path(app_root, config_dir, valid).resolve()},0"


def prepare_windows_icon(app_root: Path, config_dir: Path, choice: str) -> Path:
    if "@" not in choice:
        return icon_path(app_root, choice)
    _mascot_portrait(app_root, choice)
    path = _cache_path(config_dir, choice)
    if not path.is_file():
        _replace(path, _icon_bytes(app_root, choice))
    ico = _cache_path(config_dir, choice, "ico")
    if not ico.is_file():
        _replace(ico, _ico_bytes(app_root, choice))
    return path


def _replace(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = NamedTemporaryFile(dir=path.parent, delete=False)
    staged = Path(temp.name)
    try:
        with temp:
            temp.write(data)
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def read_windows_choice(app_root: Path, config_dir: Path) -> str:
    try:
        choice = (config_dir / "nutsty_app_icon").read_text(encoding="utf-8").strip()
    except (OSError, UnicodeError):
        return DEFAULT
    return _valid_choice(app_root, choice)


def save_windows_choice(config_dir: Path, choice: str) -> None:
    _replace(config_dir / "nutsty_app_icon", (choice + "\n").encode("utf-8"))


def _linux_data_home() -> Path:
    return Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")


def _desktop_entry(text: str) -> tuple[list[str], dict[str, str], list[str]]:
    lines = text.splitlines()
    start = lines.index("[Desktop Entry]") + 1
    end = next((index for index in range(start, len(lines)) if lines[index].startswith("[")), len(lines))
    entries = dict(line.split("=", 1) for line in lines[start:end] if "=" in line and not line.startswith("#"))
    return lines[:start], entries, lines[start:]


def read_linux_choice(app_root: Path) -> str:
    path = _linux_data_home() / "applications/nutsty.desktop"
    try:
        _, entries, _ = _desktop_entry(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return DEFAULT
    return _valid_choice(app_root, entries.get(CHOICE_KEY, DEFAULT))


def _desktop_escape(value: str) -> str:
    return value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _linux_launcher_template(app_root: Path, desktop_path: Path) -> str:
    data_dirs = (os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    candidates = [desktop_path, *(Path(directory) / "applications/nutsty.desktop" for directory in data_dirs if directory)]
    for candidate in candidates:
        if candidate.is_file():
            return candidate.read_text(encoding="utf-8")

    executable = os.getenv("NUTSTY_APPIMAGE") or str(app_root / "run.sh")
    quoted = re.sub(r'([\\"`$])', r"\\\1", executable).replace("%", "%%")
    return ("[Desktop Entry]\nType=Application\nName=Nutsty\n"
            f'Exec="{_desktop_escape(quoted)}"\nTerminal=false\n'
            f"Icon={_desktop_escape(str(app_root / 'assets/nutsty-app-icon.png'))}\n"
            "Categories=AudioVideo;Audio;Player;\nStartupWMClass=nutsty\n")


def apply_linux_choice(app_root: Path, choice: str) -> None:
    art = _icon_bytes(app_root, choice)
    data_home = _linux_data_home()
    desktop_path = data_home / "applications/nutsty.desktop"
    header, _, body = _desktop_entry(_linux_launcher_template(app_root, desktop_path))
    keys = {"Icon", CHOICE_KEY, "X-Nutsty-OriginalIcon"}
    # The launcher may outlive the checkout or AppImage mount that supplied the art.
    cache = _cache_path(data_home / "nutsty", choice)
    _replace(cache, art)
    header.extend((f"Icon={_desktop_escape(str(cache))}", f"{CHOICE_KEY}={choice}"))
    for index, line in enumerate(body):
        if line.startswith("["):
            header.extend(body[index:])
            break
        if line.split("=", 1)[0] not in keys:
            header.append(line)
    _replace(desktop_path, ("\n".join(header) + "\n").encode("utf-8"))


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    try:
        if len(sys.argv) == 2:
            apply_linux_choice(root, sys.argv[1])
        choice = read_linux_choice(root)
        print(json.dumps({"choice": choice, "customSource": custom_icon_url(_linux_data_home() / "nutsty", choice)}))
    except (OSError, ValueError, ImportError) as error:
        sys.exit(str(error))
