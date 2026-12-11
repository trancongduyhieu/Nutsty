#!/usr/bin/env python3
"""Microsoft Store (MSIX) build: scripts/build_msix.py layout, and what the app does differently
when packaged (library.json out of the read-only install folder, no self-update, no shortcut
repair). NUTSTY_FAKE_MSIX_PACKAGE stands in for a real package, so this also runs on Linux."""
import json
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
sys.path.insert(0, os.path.join(ROOT, "backend"))

import build_msix  # noqa: E402

NS = {
    "f": "http://schemas.microsoft.com/appx/manifest/foundation/windows10",
    "uap": "http://schemas.microsoft.com/appx/manifest/uap/windows10",
    "desktop": "http://schemas.microsoft.com/appx/manifest/desktop/windows10",
    "uap6": "http://schemas.microsoft.com/appx/manifest/uap/windows10/6",
}


def test_version():
    assert build_msix.msix_version("3.3.1\n") == "3.3.1.0"
    assert build_msix.msix_version("v3.4") == "3.4.0.0"
    assert build_msix.msix_version("3.5.0-beta.2") == "3.5.0.0"
    for bad in ("", "70000.0.0"):
        try:
            build_msix.msix_version(bad)
        except ValueError:
            continue
        raise AssertionError(f"accepted {bad!r}")


def fake_dist(tmp):
    dist = os.path.join(tmp, "dist", "Nutsty")
    for rel in ("Nutsty.exe", "start.bat", "run_debug.bat", "DOC_TRUOC_Read_first.txt", "library.json",
                os.path.join("_internal", "shell.qml"), os.path.join("_internal", "library.json"),
                os.path.join("_internal", "bin", "mpv.exe")):
        path = os.path.join(dist, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "w").close()
    return dist


def test_layout():
    import win_package
    tmp = tempfile.mkdtemp()
    dist = fake_dist(tmp)
    out = os.path.join(tmp, "out")
    rc = build_msix.main(["--dist", dist, "--out", out, "--no-pack", "--identity-name", "12345Dev.Nutsty",
                          "--publisher", "CN=1A2B3C4D-0000-1111-2222-333344445555",
                          "--publisher-display-name", "Trần & co", "--version", "3.3.1"])
    assert rc == 0

    root = ET.parse(os.path.join(out, "layout", "AppxManifest.xml")).getroot()
    ident = root.find("f:Identity", NS)
    assert ident.get("Version") == "3.3.1.0"
    assert ident.get("Name") == "12345Dev.Nutsty"
    assert ident.get("Publisher") == "CN=1A2B3C4D-0000-1111-2222-333344445555"
    assert root.find("f:Properties/f:PublisherDisplayName", NS).text == "Trần & co"
    app = root.find("f:Applications/f:Application", NS)
    assert app.get("Executable") == "Nutsty.exe"
    task = app.find("f:Extensions/desktop:Extension/desktop:StartupTask", NS)
    assert task.get("TaskId") == win_package.STARTUP_TASK_ID, "manifest and win_package name the same task"
    # a packaged process ignores PATH: Qt plugins find Qt6*.dll only through these folders
    dirs = [e.get("FolderPath") for e in root.findall(
        "f:Extensions/uap6:Extension/uap6:LoaderSearchPathOverride/uap6:LoaderSearchPathEntry", NS)]
    assert "_internal\\PySide6" in dirs, dirs
    assert len(dirs) <= 5 and all(d and d[0] not in "\\/" and d[-1] not in "\\/" for d in dirs), dirs
    assert "{" not in open(os.path.join(out, "layout", "AppxManifest.xml"), encoding="utf-8").read()

    visual = app.find("uap:VisualElements", NS)
    referenced = [visual.get("Square150x150Logo"), visual.get("Square44x44Logo"),
                  root.find("f:Properties/f:Logo", NS).text,
                  visual.find("uap:DefaultTile", NS).get("Wide310x150Logo")]
    from PIL import Image
    for ref in referenced:
        path = os.path.join(out, "layout", *ref.split("\\"))
        assert os.path.isfile(path), ref
        name = os.path.basename(path)
        want = [(w, h) for n, w, h in build_msix.LOGOS if n == name][0]
        assert Image.open(path).size == want, (name, Image.open(path).size)

    with open(os.path.join(out, "mapping.txt"), encoding="utf-8") as f:
        lines = f.read().splitlines()
    assert lines[0] == "[Files]"
    targets = [l.rsplit('" "', 1)[1].rstrip('"') for l in lines[1:]]
    assert "Nutsty.exe" in targets and "_internal\\shell.qml" in targets and "AppxManifest.xml" in targets
    for gone in ("start.bat", "run_debug.bat", "DOC_TRUOC_Read_first.txt", "library.json", "_internal\\library.json"):
        assert gone not in targets, gone


def test_path_limit():
    tmp = tempfile.mkdtemp()
    dist = fake_dist(tmp)
    deep = os.path.join(dist, "_internal", *(["d" * 40] * 5), "file.dll")
    os.makedirs(os.path.dirname(deep), exist_ok=True)
    open(deep, "w").close()
    try:
        build_msix.main(["--dist", dist, "--out", os.path.join(tmp, "out"), "--no-pack"])
    except SystemExit as e:
        assert "characters" in str(e), e
    else:
        raise AssertionError("a path past MAX_PATH was packed")


PACKAGED_PROBE = r"""
import json, os, sys, types
sys.path.insert(0, os.path.join(sys.argv[1], "backend"))
import platform_compat as pc, updater, win_shortcuts, palette_extractor
print(json.dumps({
    "msix": pc.IS_MSIX,
    "library": pc.get_library_json_path(),
    "env": os.environ.get("NUTSTY_LIBRARY_JSON"),
    "config": pc.get_config_dir(),
    "update": updater.check_for_updates(force=True),
    "start": updater.direct_updater.start_download_update("https://example.invalid/x.zip", "9.9.9"),
    "shortcuts": win_shortcuts.heal_shortcuts(os.path.join(sys.argv[2], "Nutsty.exe"), sys.argv[2],
                                              run=lambda *a, **k: types.SimpleNamespace(returncode=0, stdout="fixed lnk", stderr="")),
}))
"""


def probe(packaged):
    tmp = tempfile.mkdtemp()
    env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=os.path.join(tmp, "cfg"))
    env.pop("NUTSTY_LIBRARY_JSON", None)
    env.pop("NUTSTY_APP_DIR", None)
    if packaged:
        env["NUTSTY_FAKE_MSIX_PACKAGE"] = "12345Dev.Nutsty_3.3.1.0_x64__abcdefghijklm"
    else:
        env.pop("NUTSTY_FAKE_MSIX_PACKAGE", None)
    res = subprocess.run([sys.executable, "-c", PACKAGED_PROBE, ROOT, tmp], env=env,
                         capture_output=True, text=True, timeout=60)
    assert res.returncode == 0, res.stderr[-2000:]
    return json.loads(res.stdout.strip().splitlines()[-1])


def test_packaged_behaviour():
    p = probe(True)
    assert p["msix"] is True
    assert p["env"] == p["library"] == os.path.join(p["config"], "nutsty_library.json"), p
    assert p["update"]["has_update"] is False and p["update"]["store_managed"] is True
    assert p["start"]["success"] is False and p["start"]["store_managed"] is True
    assert p["shortcuts"] is None, "no shortcut repair inside the package"

    u = probe(False)
    assert u["msix"] is False and u["env"] is None
    assert u["library"] == os.path.join(ROOT, "library.json"), "portable/source build keeps library.json beside the app"
    assert u["shortcuts"] == ["fixed lnk"], "the portable build still repairs its shortcuts"
    assert "store_managed" not in u["update"]


def main():
    test_version()
    test_layout()
    test_path_limit()
    test_packaged_behaviour()
    print("test_msix_package: ok")


if __name__ == "__main__":
    main()
