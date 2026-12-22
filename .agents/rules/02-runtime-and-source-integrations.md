# Runtime & Source Integrations

## 1. Warm Python Worker Pool (`nutsty-daemon` → `route_dispatcher.py --serve`)
- **Tệp**: `nutsty-rs/crates/nutsty-daemon/src/main.rs` (`WorkerPool`), `backend/route_dispatcher.py` (`serve`). Daemon xử lý mỗi request trên 1 thread, giữ 2 worker Python sống (1 dòng JSON vào / 1 dòng ra); cache hit ~1 ms thay vì ~0,8 s spawn + import `ytmusicapi`.
- **Vòng đời**: worker 0 prewarm lúc daemon bật; tự thoát khi rảnh 10 phút, sau 500 request, hoặc khi có `backend/*.py` mới hơn lúc nạp (sửa code / updater) → spawn lại lười. Cả 2 bận > 400 ms → fallback one-shot cũ.
- **Footgun**: `/api/update*`, `/api/check_update`, `/api/spotify*` giữ tiến trình trong RAM nên **luôn pin worker 0**. Cache trong module phải chịu được nhiều tiến trình (auth status theo mtime `AUTH_FILE`, `online_tracks` reload theo mtime + merge khi ghi). Handler `print()` đi stderr; stdout là kênh trả lời.
- **Social fast path** (`social.rs`, `ureq`): notes, events, friends, now_playing gọi thẳng relay, không giữ worker Python.
- **Footgun**: `try_handle` trả `None` → Python xử lý (chưa có identity, cần sync tên/avatar, 401, events cục bộ, `/api/notes` lỗi mạng). Sửa route/identity ở Python phải sửa cả `social.rs`.

## 2. Cập Nhật Delta (`backend/update_delta.py`, `updater.py`, `components/UpdateModal.qml`)
- **Cơ chế**: Windows đọc central directory của zip release qua HTTP Range (CRC32 + size = manifest), chỉ tải tệp khác bản đang cài, kiểm CRC, tệp staged đúng thì bỏ qua (resume). Không có Range thì tải nguyên zip.
- **Delta**: chỉ Windows (~40 MB thay vì ~381 MB); Linux tải nguyên gói. MB chỉ hiện khi đã biết (`sizeKnown`), chưa biết thì Odometer quay.
- **API**: `/api/update/plan` (`planning`→`planned`), `/start`, `/cancel`, `/status`. UI: `UpdateModal.qml`, state ở `shell.qml` `updateState`.
- **UI**: opacity + Behavior (OutExpo), `FadeText`, thời lượng nhân `root.motion`. Demo: `open_settings?mock=1`.
- **Footgun**: CI phải ghim mpv (mpv đổi = ~97 MB mỗi bản). Suffix Range `bytes=-N` bị CDN GitHub từ chối (501), luôn dùng khoảng tuyệt đối. `.source`/`*.part` bị loại khi robocopy. Chạy `scripts/test_update_delta.py`.

## 3. Tidal Lossless (`backend/tidal_source.py`, `audio_output.py`, `lossless_logic.js`)
- **Resolve** (`resolve_media_path`): file đã tải > Tidal (bật, đã đăng nhập, không tạm tắt) > YouTube. Tidal lỗi/None/quá 4s → YouTube; epoch cũ bỏ kết quả. Nguồn thật ghi ở `now_source.json`.
- **Nghe Cùng**: `lossless_suspend 1` tạo cờ, đang phát Tidal thì nạp YouTube đúng vị trí; `0` chỉ xóa cờ. Chỉ tài khoản của chính người dùng, không log token, session chmod 600.
- **Nhãn**: `build_audio_specs` (Python) = `nutsty-bridge/src/audio_specs.rs`; không biết thì để trống, cấm bịa mặc định.
- **DAC**: không cần Tidal; lưu thiếu `dacModeStandalone` chỉ tính khi lossless bật. `exclusive` (Windows) restart mpv giữ vị trí, khóa AutoMix + âm lượng 100, ao lỗi → `shared` + toast. `rate_match` (Linux) chỉ ghi `90-nutsty-rates.conf` khi người dùng đồng ý, không đè `allowed-rates` có sẵn.
- **Footgun**: link FLAC/MPD hết hạn giữa bài → `stream_failed <pos>` nạp YouTube đúng vị trí, bỏ Tidal bài đó một lúc (`TIDAL_SKIP_FILE`). Test: `scripts/test_lossless_resolve.py`.

## 4. Discord Rich Presence (`nutsty-rs/crates/nutsty-discord`, `components/DiscordPresence.qml`)
- **Cơ chế**: IPC cục bộ của Discord (`discord-ipc-0..9`: Unix socket Linux gồm cả Flatpak/Snap/Vesktop, named pipe Windows), không token/đăng nhập. Client ID app "Nutsty" nằm trong `main.rs`. Activity type 2 (Listening), ảnh bìa là URL https, bài local và huy hiệu nhỏ dùng `assets/discord/nutsty-mark.png` qua GitHub raw (phải push mới hiện; đổi ảnh thì đổi tên file vì Discord giữ cache).
- **Vòng đời**: `bin/nutsty-discord` chạy suốt khi bật công tắc (`discordPresenceEnabled`, mặc định tắt), nhận một dòng JSON mỗi thay đổi qua stdin, trả `{"status":...}` qua stdout. Stdin đóng → xóa status rồi thoát; bị kill thì Discord tự xóa khi socket đóng. Windows: compat `Process` có `stdinEnabled` → `__NutstyBridge.startStream/writeStream/stopStream`.
- **Không có app Discord** (`auth.rs`, `gateway.rs`): nút "Đăng nhập Discord" → OAuth PKCE public client (scope `openid identify sdk.social_layer_presence`), redirect cố định `http://127.0.0.1:47823/callback` (phải khai trong Portal, bật Public Client; thiếu form Social SDK → `invalid_scope`). Token ở `nutsty_discord_auth{suffix}.json` (chmod 600), gia hạn sớm 10 phút. Chỉ dùng khi IPC hỏng: gateway wss (IDENTIFY Bearer, op 3 kèm `application_id`, ảnh qua `/applications/{id}/external-assets` → `mp:`). Đang ở gateway mà app Discord mở → chuyển về IPC (tránh hiện 2 lần). Status `live_web`.
- **Footgun**: giới hạn 5 lần/20 s (`SendBudget`), lệch < 2,5 s không gửi (`looks_like`). Windows: đọc chặn trên pipe đồng bộ chặn luôn ghi qua handle clone, nên reader `PeekNamedPipe` trước. Test: `cargo test -p nutsty-discord` (thêm `-- --ignored` để chạm gateway thật: token sai phải ra 4004).

## 5. Tìm kiếm trong tai thỏ (`backend/source_search.py`, `components/NotchSearch*.qml`, `notch_search.js`)
- **Cơ chế**: `TopHeaderBar` có spring `srchMorph` (hàng nav thành ô tìm) và `resMorph` (bảng kết quả). Ctrl+K/kính lúp mở; IPC `nutsty notchSearch q source`. `NotchSearchResults` giữ state (query, source, debounce 320 ms, `reqSeq` bỏ response cũ).
- **Nguồn**: `/api/source_search?q&source&profile` → ytmusic (`filter_search` songs+artists), soundcloud (yt-dlp `scsearch` flat), apple (iTunes Search API, không key), spotify (`sp_dc` của người dùng), tidal (session Lossless). Thư viện máy lọc ở JS, bỏ dấu. Cache 5 phút, lỗi không cache.
- **Phát bài**: có `videoId` → `playOnlineTrack`; SoundCloud → `playTrack` với URL (mpv ytdl hook); Spotify/Apple/Tidal → `/api/source_match` (chấm điểm qua `spotify_importer`), không khớp thì toast.
- **Footgun**: fallback cũ lấy `res[0]` phát nhầm bài; URL http không có `videoId` phải qua `isDirectStream()` nếu không `playTrack` ↔ `playOnlineTrack` gọi nhau vô hạn. iTunes giới hạn ~20 lần/phút. Test: `scripts/test_source_search.py`, `scripts/test_notch_search.cjs`.

- **Mixtape**: `/api/source_search?purpose=mixtape` tra danh mục công khai Songs + Videos, xếp theo tên/nghệ sĩ khớp, bản gốc và lượt phát; giữ tối đa 30 bài. `MixtapeStage.qml` bỏ kết quả cũ theo mã request, giữ bài đã bấm theo object và đọc `durationMs`; lưu nháp qua API. Trên Windows, chữ viết lộ dần bằng clip QML để tránh đọc pixel Canvas khi thêm bài. Test: `test_mixtape_search.py`, `test_mixtape_picker.py`.
- **Footgun Windows**: stdout/stderr từ helper UTF-8; `launcher_win.runProcess` luôn giải mã UTF-8 (lỗi cp1252 0x8f làm mất kết quả và tạo exception readerthread). Launcher bật faulthandler vào `launcher.log` để ghi stack khi có lỗi native.
