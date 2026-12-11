#!/usr/bin/env python3
"""
Package the PyInstaller build (dist/Nutsty: Nutsty.exe + _internal) as an MSIX for the Microsoft Store.

    python scripts/build_msix.py --dist dist/Nutsty --out dist_msix \
        --identity-name <Package/Identity/Name> --publisher "CN=..." --publisher-display-name "..."

Writes <out>/layout/ (AppxManifest.xml, Images/), <out>/mapping.txt, then runs MakeAppx from the
Windows SDK to make <out>/Nutsty_Windows_Store.msix. The package is unsigned: the Store signs it.
To install it on a test machine, sign a copy with a certificate whose subject equals --publisher
(release.yml does this with a self-signed one). --no-pack stops before MakeAppx (works on Linux).

The files are packed straight from --dist through the mapping file, without a copy. The portable
zip's helpers (*.bat, the read-first note) and a library.json left by a test run are left out.
"""
import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
from xml.sax.saxutils import escape

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEMPLATE = os.path.join(REPO, "packaging", "windows", "msix", "AppxManifest.xml.in")
ICON = os.path.join(REPO, "assets", "nutsty-app-icon.png")
PACKAGE_NAME = "Nutsty_Windows_Store.msix"

# Left out of the package, by name (case-insensitive) at the top of the build folder
SKIP_TOP_LEVEL = {"start.bat", "nutsty_safemode_opengl.bat", "run_debug.bat",
                  "doc_truoc_read_first.txt", "library.json"}
SKIP_ANYWHERE = {"library.json"}

# C:\Program Files\WindowsApps\<Name>_<Version>_x64__<13-char publisher id>\ ; paths past 259
# characters fail to load for code that is not long-path aware (Qt plugins, DLL loading)
INSTALL_ROOT = r"C:\Program Files\WindowsApps" + "\\"
MAX_PATH = 259

# (file name, width, height) under Images/
LOGOS = [
    ("StoreLogo.png", 50, 50),
    ("Square44x44Logo.png", 44, 44),
    ("Square150x150Logo.png", 150, 150),
    ("Wide310x150Logo.png", 310, 150),
]


def msix_version(raw):
    """'3.3.1' -> '3.3.1.0'. The Store needs four numbers with the last one 0."""
    nums = [int(n) for n in re.findall(r"\d+", raw.strip().lstrip("vV").split("-")[0].split("+")[0])][:3]
    if not nums:
        raise ValueError(f"no version number in {raw!r}")
    nums += [0] * (3 - len(nums))
    if any(n > 65535 for n in nums):
        raise ValueError(f"MSIX version parts must be at most 65535: {raw!r}")
    return ".".join(str(n) for n in nums) + ".0"


def check_identity(name, publisher):
    if not re.fullmatch(r"[A-Za-z0-9.\-]{3,50}", name):
        raise ValueError(f"Identity Name must be 3-50 letters, digits, '.' or '-': {name!r}")
    if not publisher.startswith("CN="):
        raise ValueError(f"Publisher must be a distinguished name starting with CN=: {publisher!r}")


def render_manifest(identity_name, publisher, publisher_display_name, version):
    with open(TEMPLATE, encoding="utf-8") as f:
        text = f.read()
    values = {
        "{IDENTITY_NAME}": identity_name,
        "{PUBLISHER}": publisher,
        "{PUBLISHER_DISPLAY_NAME}": publisher_display_name,
        "{VERSION}": version,
    }
    for key, value in values.items():
        text = text.replace(key, escape(value, {'"': "&quot;"}))
    return text


def make_logos(images_dir):
    from PIL import Image
    os.makedirs(images_dir, exist_ok=True)
    src = Image.open(ICON).convert("RGBA")
    for name, w, h in LOGOS:
        side = min(w, h)
        if w != h:
            side = int(h * 0.8)  # the wide tile: the mark centred with some air around it
        mark = src.resize((side, side), Image.LANCZOS)
        canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        canvas.paste(mark, ((w - side) // 2, (h - side) // 2), mark)
        canvas.save(os.path.join(images_dir, name))


def package_files(dist_dir):
    """(source path, path inside the package) for every file of the build that ships."""
    out = []
    for root, dirs, files in os.walk(dist_dir):
        dirs.sort()
        rel_root = os.path.relpath(root, dist_dir)
        for name in sorted(files):
            low = name.lower()
            if rel_root == "." and low in SKIP_TOP_LEVEL:
                continue
            if low in SKIP_ANYWHERE:
                continue
            rel = name if rel_root == "." else os.path.join(rel_root, name)
            out.append((os.path.join(root, name), rel.replace("/", "\\")))
    return out


def longest_install_path(rel_paths, identity_name, version):
    folder = f"{identity_name}_{version}_x64__{'x' * 13}"
    longest = max(rel_paths, key=len) if rel_paths else ""
    return len(INSTALL_ROOT + folder + "\\" + longest), longest


def write_layout(args):
    version = msix_version(args.version)
    check_identity(args.identity_name, args.publisher)
    layout = os.path.join(args.out, "layout")
    if os.path.isdir(layout):
        shutil.rmtree(layout)
    os.makedirs(layout)
    with open(os.path.join(layout, "AppxManifest.xml"), "w", encoding="utf-8") as f:
        f.write(render_manifest(args.identity_name, args.publisher, args.publisher_display_name, version))
    make_logos(os.path.join(layout, "Images"))

    files = package_files(args.dist)
    if not any(rel.lower() == "nutsty.exe" for _src, rel in files):
        raise SystemExit(f"{args.dist} has no Nutsty.exe: build with PyInstaller first")
    length, longest = longest_install_path([rel for _s, rel in files], args.identity_name, version)
    if length > MAX_PATH:
        raise SystemExit(f"Installed path would be {length} characters (limit {MAX_PATH}): {longest}")

    files += [(os.path.join(layout, "AppxManifest.xml"), "AppxManifest.xml")]
    files += [(os.path.join(layout, "Images", n), "Images\\" + n) for n, _w, _h in LOGOS]
    mapping = os.path.join(args.out, "mapping.txt")
    with open(mapping, "w", encoding="utf-8") as f:
        f.write("[Files]\n")
        for src, rel in files:
            f.write(f'"{os.path.abspath(src)}" "{rel}"\n')
    print(f"MSIX {version}: {len(files)} files, longest installed path {length} characters")
    return mapping


def find_sdk_tool(name):
    found = shutil.which(name)
    if found:
        return found
    pattern = os.path.join(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"),
                           "Windows Kits", "10", "bin", "10.*", "x64", name)
    candidates = glob.glob(pattern)
    candidates.sort(key=lambda p: [int(x) for x in re.findall(r"\d+", os.path.basename(os.path.dirname(os.path.dirname(p))))])
    if not candidates:
        raise SystemExit(f"{name} not found: install the Windows 10/11 SDK")
    return candidates[-1]


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dist", default=os.path.join("dist", "Nutsty"))
    p.add_argument("--out", default="dist_msix")
    p.add_argument("--version", default=None, help="defaults to the VERSION file")
    p.add_argument("--identity-name", default="Nutsty.Test")
    p.add_argument("--publisher", default="CN=Nutsty Test")
    p.add_argument("--publisher-display-name", default="Nutsty")
    p.add_argument("--no-pack", action="store_true", help="write the layout and mapping only")
    args = p.parse_args(argv)
    if args.version is None:
        with open(os.path.join(REPO, "VERSION"), encoding="utf-8") as f:
            args.version = f.read()
    os.makedirs(args.out, exist_ok=True)
    mapping = write_layout(args)
    if args.no_pack:
        return 0
    target = os.path.join(args.out, PACKAGE_NAME)
    makeappx = find_sdk_tool("makeappx.exe")
    # /o overwrite, /h SHA256 block map; MakeAppx also checks the manifest against its schema
    subprocess.run([makeappx, "pack", "/o", "/h", "SHA256", "/f", mapping, "/p", target], check=True)
    print(f"Wrote {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
