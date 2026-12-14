#!/usr/bin/env python3
"""Run Nutsty's QML checks with Qt 6 even when PATH defaults to Qt 5."""
import re
import shutil
import subprocess
import sys
from pathlib import Path

import PySide6
from PySide6.QtCore import QLibraryInfo

ROOT = Path(__file__).resolve().parents[1]


def find_qmllint():
    locations = QLibraryInfo.LibraryPath
    dirs = [Path(QLibraryInfo.path(k)) for k in
            (locations.BinariesPath, locations.LibraryExecutablesPath)]
    dirs.append(Path(QLibraryInfo.path(locations.PrefixPath)) / "libexec")
    dirs.append(Path(PySide6.__file__).resolve().parent)
    for directory in [*dirs, None]:
        for name in ("qmllint6", "qmllint"):
            exe = shutil.which(name, path=str(directory) if directory else None)
            if not exe:
                continue
            try:
                result = subprocess.run([exe, "--version"], capture_output=True, text=True)
            except OSError:
                continue
            if result.returncode == 0 and re.search(r"\bqmllint\s+6\.", result.stdout + result.stderr):
                return exe
    return None


def main():
    exe = find_qmllint()
    if not exe:
        print("Qt 6 qmllint not found in PySide6 or PATH.", file=sys.stderr)
        return 1
    files = sorted(p.relative_to(ROOT) for p in (ROOT / "components").glob("*.qml"))
    return subprocess.run([exe, "-I", ".", "-I", "compat", "-i", "components/qmldir", *files, "shell.qml"], cwd=ROOT).returncode


if __name__ == "__main__":
    sys.exit(main())
