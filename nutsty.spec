# -*- mode: python ; coding: utf-8 -*-
import os
import sys
import glob

block_cipher = None

import re

# assets/ minus the reference art and not-yet-used scenes listed in packaging/unshipped-assets.txt
_unshipped = [l.strip() for l in open(os.path.join('packaging', 'unshipped-assets.txt'), encoding='utf-8')
              if l.strip() and not l.startswith('#')]
def _asset_datas():
    out = []
    for root, _dirs, files in os.walk('assets'):
        for name in files:
            rel = os.path.join(root, name).replace(os.sep, '/')
            if any(rel == u or (u.endswith('/') and rel.startswith(u)) for u in _unshipped):
                continue
            out.append((rel, root))
    return out

added_datas = [
    ('compat', 'compat'),
    ('components', 'components'),
    ('backend', 'backend'),
    ('shell.qml', '.'),
    ('VERSION', '.'),
] + _asset_datas()
# bin/ also holds the Linux builds of the Rust helpers (no extension): only the Windows files ship here
added_datas += [(f, 'bin') for f in glob.glob(os.path.join('bin', '*'))
                if os.path.isfile(f) and os.path.splitext(f)[1].lower() in ('.exe', '.dll', '.txt')]
if os.path.exists('CHANGELOG.md'):
    added_datas.append(('CHANGELOG.md', '.'))

# Do not bundle local developer's library.json into Windows portable release

try:
    from PyInstaller.utils.hooks import collect_data_files, collect_submodules
    added_datas += collect_data_files('ytmusicapi')
    added_datas += collect_data_files('pykakasi')
    added_datas += collect_data_files('pypinyin')
except Exception:
    pass

hidden_imports = [
    'PySide6.QtCore',
    'PySide6.QtGui',
    'PySide6.QtWidgets',
    'PySide6.QtQml',
    'PySide6.QtQuick',
    'PySide6.QtQuickControls2',
    'PySide6.QtQuickLayouts',
    'PySide6.QtMultimedia',
    'yt_dlp',
    'http',
    'http.server',
    'http.client',
    'email',
    'email.message',
    'email.parser',
    'html',
    'ssl',
    'socket',
    'threading',
    'subprocess',
    'ctypes',
    'ctypes.wintypes',
    'mutagen',
    'ytmusicapi',
    'syncedlyrics',
    'syncedlyrics.providers',
    'syncedlyrics.providers.base',
    'syncedlyrics.providers.lrclib',
    'syncedlyrics.providers.netease',
    'syncedlyrics.providers.musixmatch',
    'syncedlyrics.providers.deezer',
    'syncedlyrics.providers.genius',
    'syncedlyrics.providers.megalobiz',
    'syncedlyrics.providers.spotify',
    'bs4',
    'beautifulsoup4',
    'rapidfuzz',
    'requests',
    'sqlite3',
    'uuid',
    'random',
    'datetime',
    'base64',
    'shutil',
    'tempfile',
    'pathlib',
    'urllib.request',
    'urllib.error',
    'urllib.parse',
    'auth_server',
    'cloud_relay_client',
    'social_routes',
    'social_socket',
    'listen_buffer',
    'websockets.sync.client',
    'listening_routes',
    'database',
    'music_routes',
    'route_dispatcher',
    'player_daemon',
    'download_manager',
    'library',
    'palette_extractor',
    'lyrics_helper',
    'cache_manager',
    'playlist_manager',
    'ytmusic_helper',
    'social_notes',
    'platform_compat',
    'browser_login',
    'spotify_importer',
    'romanizer',
    'pypinyin',
    'pykakasi',
    'jaconv',
    'websockets',
    'websockets.client',
    'websockets.exceptions',
    'websockets.legacy',
    'websockets.legacy.client',
    'certifi',
    'urllib3',
]

try:
    hidden_imports += collect_submodules('ytmusicapi')
    hidden_imports += collect_submodules('syncedlyrics')
    hidden_imports += collect_submodules('pykakasi')
    hidden_imports += collect_submodules('pypinyin')
except Exception:
    pass

# Windows media session (headset buttons): backend/win_media_session.py imports these lazily
hidden_imports += [
    'win_media_session',

    'winrt.windows.media.playback',
    'winrt.windows.storage.streams',
]
# Microsoft Store (MSIX) build: backend/win_package.py (startup task, activation kind)
hidden_imports += [
    'win_package',
    'winrt.windows.foundation',
    'winrt.windows.applicationmodel',
    'winrt.windows.applicationmodel.activation',
]

try:
    import certifi
    certifi_dir = os.path.dirname(certifi.__file__)
    if os.path.exists(certifi_dir):
        added_datas.append((certifi_dir, 'certifi'))
except Exception:
    pass

a = Analysis(
    ['launcher_win.py'],
    pathex=['.', 'backend'],
    binaries=[],
    datas=added_datas,
    hiddenimports=hidden_imports,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=['tkinter', 'matplotlib', 'scipy', 'numpy'],
    win_no_prefer_redirects=False,
    win_private_assemblies=False,
    cipher=block_cipher,
    noarchive=False,
)

# Qt pieces PySide6's hooks drag in that Nutsty never loads (about 100 MB): a whole Chromium (WebEngine),
# 3D, PDF, charts and maps, the Controls styles other than Basic (launcher_win.py forces Basic), the QML
# debugger and Qt's own translations. Only paths under PySide6 are matched (assets/icons/material stays).
_UNUSED_QT = re.compile(
    r'^PySide6.*('
    r'WebEngine|WebChannel|WebView|WebSockets|Pdf|Quick3D|Qt63D|Qt3D|[\\/]QtQuick[\\/]Scene[23]D|Graphs|Charts|DataVisualization|'
    r'Location|Positioning|SpatialAudio|RemoteObjects|VirtualKeyboard|Scxml|StateMachine|Sensors|TextToSpeech|'
    r'StyleKit|Imagine|FluentWinUI3|Material|Universal|Fusion|qmltooling|Bluetooth|Nfc|SerialPort|HttpServer|'
    r'[\\/]translations[\\/])', re.IGNORECASE)
a.binaries = [b for b in a.binaries if not _UNUSED_QT.search(b[0])]
# Pillow's AVIF codec (about 8 MB): Nutsty never opens AVIF, and Pillow treats the module as optional
a.binaries = [b for b in a.binaries if not re.search(r'^PIL[\\/]_avif', b[0])]
a.datas = [d for d in a.datas if not _UNUSED_QT.search(d[0])]

pyz = PYZ(a.pure, a.zipped_data, cipher=block_cipher)

exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name='Nutsty',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    console=False,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
    icon='assets/icons/nutsty.ico' if os.path.exists('assets/icons/nutsty.ico') else None,
)

coll = COLLECT(
    exe,
    a.binaries,
    a.zipfiles,
    a.datas,
    strip=False,
    upx=True,
    upx_exclude=[],
    name='Nutsty',
)
