## 3. Cấu Trúc Thư Mục (Repository Structure)

```
./
├── run.sh / start.bat              # Khởi chạy Linux (run.sh) & Windows (start.bat); AppImage: packaging/appimage + scripts/package_appimage.sh
├── launcher_win.py                 # Entry point PySide6 + System Tray + Win32 bridge trên Windows
├── shell.qml                       # Entry point QML chính (FloatingWindow Nutsty + DesktopLyricsWidget)
├── compat/Quickshell/              # Lớp tương thích Quickshell QML cho Windows (FloatingWindow, Process)
├── assets/                         # Font Instrument Serif, SVG icons, dữ liệu tĩnh
├── scripts/
│   ├── verify_codebase.py          # Kiểm tra AST scope, py_compile & QML/JS contracts (< 1s)
│   ├── verify_qml_compat.py        # Contract test Quickshell seam: nạp toàn bộ QML qua compat (~2s)
│   ├── test_playlist_*.py          # Test ghi danh sách phát: backend (HTTP, profile, khóa) và PlaylistStore
│   └── run_dual_profile_test.sh    # Launcher test 2 profile song song (user1 & user2)
├── cloud_relay/                    # Cloudflare Worker & D1 Serverless Global Relay
│   ├── schema.sql                  # Schema D1 (users, friendships, events, notes)
│   ├── wrangler.toml               # Cấu hình Cloudflare Workers & D1 database binding
│   └── src/index.js                # Serverless Edge Router & Logic mạng xã hội toàn cầu
├── backend/
│   ├── route_dispatcher.py         # Subprocess CLI router cho nutsty-daemon (port 17890)
│   ├── social_relay_core.py        # Deep Module mạng xã hội, SSOT identity, unified cache
│   ├── stream_resolver.py          # Audio stream resolver (Android client, 403 prevention)
│   ├── spotify_sync*.py / spotify_web.py # Đồng bộ hai chiều Spotify: client web-player, merge 3 bên, state theo máy
│   ├── tidal_source.py             # Tidal lossless: đăng nhập link, khớp bài, cache, FLAC/MPD (tài khoản của chính người dùng)
│   ├── catalog_engine.py           # Shelves, mood continuation, artist/album/search
│   ├── song_enrichment.py          # Metadata enrichment, lyrics, related tracks
│   ├── ytmusic_auth.py             # Google OAuth & cookie session manager
│   ├── ytmusic_helper.py           # Facade tổng hợp 4 module streaming & catalog
│   ├── download_manager.py         # Daemon tải nhạc đa luồng (yt-dlp, FFmpeg, socket IPC)
│   ├── library.py                  # Bộ quét thư viện nhạc (~/Music) qua Mutagen
│   ├── lyrics_helper.py            # Trích xuất và phân giải file LRC (syncedlyrics fallback)
│   ├── palette_extractor.py        # OKLAB Chromatic Salience Clustering
│   ├── player_daemon.py            # Điều khiển mpv qua /tmp/nutsty_mpv.sock
│   └── platform_compat.py          # SSOT đường dẫn cấu hình (~/.config/noctalia) & đa nền tảng
├── components/
│   ├── social_engine.js            # Logic JS mạng xã hội, Listen Along, normalizePeer (SSOT #3)
│   ├── playback_engine.js          # Logic JS điều phối playback, queue mutations, MPV status
│   ├── AmberolDetailView.qml       # Màn hình chi tiết bài hát, đĩa xoay và lyric cuộn
│   ├── AppleMusicDesktopLyrics.qml # Mẫu 2: Parametric Multi-Line Engine (DoF quang học)
│   ├── CircularSpinner.qml         # Con quay loading xoay tròn phong cách Nutsty
│   ├── CoListenersPopover.qml      # Popover danh sách người nghe cùng & nút Dừng
│   ├── DesktopLyricsWidget.qml     # Universal Lyrics Harness (Host Layer-Shell, kéo thả)
│   ├── DownloadManager.qml         # State manager đồng bộ tải xuống từ download_manager.py
│   ├── DownloadQueuePopover.qml    # Popover quản lý hàng đợi tải xuống Minimalist Clean
│   ├── EnchantingSentence.qml      # Component từng câu lyric: staggered baselines, elastic pop
│   ├── FloatingChatBubble.qml      # Hiển thị bong bóng chat bay Danmaku khi nghe cùng
│   ├── FriendsPulseBar.qml         # Thanh avatar bạn bè 24h pulse lướt ngang ở HomeFeed
│   ├── FriendStoryModal.qml        # Modal xem ghi chú bạn bè, đĩa nhạc xoay & nút Nghe Cùng
│   ├── GachaAnimeLyricsView.qml    # Mẫu 1: Điện ảnh Serif (Instrument Serif)
│   ├── HomeFeedView.qml            # Màn hình trang chủ online: Mood pills, carousels, grids
│   ├── LosslessSettingsSection.qml # Mục Lossless (Tidal) trong Cài đặt + LosslessExplainModal.qml, lossless_logic.js
│   ├── LibraryData/Loader.qml      # Model danh sách bài hát QML & loader nạp library.json
│   ├── MainTrackGrid.qml           # Grid danh sách bài hát & nút phát tuần tự
│   ├── MarqueeText.qml             # Chữ cuộn ngang mượt mà khi text dài vượt giới hạn
│   ├── NavArrowButton.qml          # Nút mũi tên < > đồng bộ màu động accentColor
│   ├── NavSidebar.qml              # Sidebar điều hướng [ Playlists | Queue ]
│   ├── PlayerBarBottom.qml         # Thanh phát nhạc chính Nutsty
│   ├── PlaylistStore.qml           # Nguồn duy nhất của danh sách phát; ghi tuần tự qua HTTP (ADR-0007)
│   ├── PostNoteModal.qml           # Modal đăng ghi chú 24h kèm bài hát
│   ├── RoundedImage.qml            # Bo góc Design System (HiDPI 2x, lazy VRAM, fallback)
│   ├── SettingsModal.qml           # Modal đăng nhập Google Account Dark Glass
│   ├── ShuffleButton.qml           # Nút phát ngẫu nhiên chuẩn Liquid Glass & Dynamic Accent
│   ├── SpotifyImportModal.qml      # Modal chuyển giao Spotify Arc Gunshot Stage
│   ├── SpotifySync*.qml            # Đồng bộ hai chiều Spotify trong Cài đặt (thẻ Setting Card, chọn playlist, ghi ngược)
│   ├── SuggestTrackToast.qml       # Toast tương tác nhận đề xuất bài hát
│   ├── Theme.qml                   # Hệ thống token màu, bo góc, padding
│   ├── TrackCard/Row.qml           # Card bài hát trong grid & dòng bài hát trong hàng đợi
│   ├── TrackContextMenu.qml        # Menu chuột phải Dark Glass
│   └── UserNoteDetailModal.qml     # Modal xem/xóa ghi chú cá nhân Dark Glass
├── .agents/rules/                  # Quy tắc & kiến trúc chuyên sâu phân tầng
└── AGENTS.md                       # File này (Hiến pháp kiến trúc tối cao)
```
