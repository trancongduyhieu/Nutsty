# Audio Backend, IPC & Queue Lifecycle Specification

Daemon phát nhạc, IPC mpv, YouTube Music engine và vòng đời hàng đợi. Worker pool, cập nhật, Tidal, Discord và tìm kiếm đa nguồn nằm trong [02-runtime-and-source-integrations.md](02-runtime-and-source-integrations.md).

## 1. Backend Daemon & Giao Thức IPC MPV
- **Tiến trình**: `backend/player_daemon.py` quản lý một instance `mpv` thường trú.
- **Giao tiếp**: Unix Domain Socket tại `/tmp/nutsty_mpv.sock`.
- **Tính năng âm thanh**:
  - Gapless, giải mã phần cứng.
  - Hook `yt-dlp` (`--ytdl-format="bestaudio"`) stream YouTube Music trực tiếp.
  - **Tránh HTTP 403 CDN & Autoplay tức thì**: `resolve_stream_url()` dùng `player_client: ["android"]` (không ép cookie web vào direct googlevideo URL). MPV thêm `--referrer=https://www.youtube.com/`, `--audio-buffer=0.4` để mở stream ~1 s.
- **Quy tắc**: mọi lệnh tới mpv đi qua socket IPC JSON, không dùng stdin/stdout.

## 2. YouTube Music Streaming (4 module + facade `ytmusic_helper.py`)
- `stream_resolver.py` (stream android, chặn 403), `catalog_engine.py` (shelves + continuation cho >10 mood), `song_enrichment.py` (metadata, lyrics, related), `ytmusic_auth.py` (OAuth/cookie).
## 3. Duyệt ≠ Hàng Đợi, Tiêu Đề Duyệt ≠ Nguồn Phát (`shell.qml`)
- `win.browsingTracks` (đang xem) tách khỏi `win.currentTracks` (hàng đợi thật); `win.mainSectionTitle` (đang xem) tách khỏi `win.playingSourceTitle` (đang phát). Duyệt, tìm kiếm, mở tab Tải xuống không ghi đè hàng đợi hay nguồn; chỉ bấm phát mới đổi.

## 5. Cơ Chế Snapshot & Reset Queue An Toàn Khi Chuyển Mood Chips
- **Tệp**: `shell.qml`, `components/YTMusicNowPlayingView.qml`. Bài/album mới (`!isAlreadyInQueue` hoặc `playingPlaylistTitle` đổi) reset `originalAlbumQueue = []`, `selectedMoodIndex = 0`; ở tab "Tất cả" nó bám theo `queueTracks`.
- **Đổi mood**: `loadQueueForChipIndex` snapshot danh sách mood 0 vào `originalAlbumQueue` trước khi nạp radio; quay lại index 0 thì khôi phục vào `win.currentTracks` + `queueUpdated`, không gọi API. `moodChipsProc` không tự gọi khi đang phát album/playlist.

## 6. Download Manager Daemon
- `backend/download_manager.py` thường trú, socket `/tmp/nutsty_download.sock`, trạng thái atomic JSON `/tmp/frostify_download_status.json`. Tải 192k AAC/M4A qua `yt-dlp`, nhúng tag + bìa, kèm `.lrc` vào `~/Music/Downloads_Phone`.
- UI: `DownloadManager.qml` (`FileView` + timer 250ms), `DownloadQueuePopover.qml`.
## 7. Modular Social & Music Engine (3 SSOT)
- `auth_server.py` → `music_routes.py` / `social_routes.py`; logic xã hội ở Deep Module `social_relay_core.py`. Frontend: `social_engine.js` (Listen Along, bạn bè, Danmaku), `playback_engine.js` (vòng đời phát, queue, MPV status).
- **SSOT**: #1 `platform_compat.get_config_dir()` = `~/.config/noctalia` mọi OS; #2 `social_relay_core.get_caller_identity()` từ `nutsty_cloud_identity.json`; #3 `SocialEngine.normalizePeer(raw)` → `{ user_id, tag, email, name, avatar, is_online }`.
- **Footgun định danh** — `cloud_identity_lock` khóa giữa tiến trình và luồng, đọc lại trước đăng ký, lưu atomic; 401 cũ chỉ thay tài khoản bị từ chối. Kiểm thử `test_cloud_identity.py`. Báo cáo chỉ đọc `cloud_relay/reports/account_activity.sql` lọc bằng dấu hiệu sử dụng.

## 8. Friends 24h Notes, Listen Along & PlaybackEngine Consolidate
- **PlaybackEngine (`components/playback_engine.js`)**: Tập trung toàn bộ logic `playOnlineTrack`, `playTrack`, `togglePlay`, `playNext`, `seekAudio`, `handlePlayerStatus` (bù trôi, sleep timer, auto-advance). `shell.qml` chỉ giữ 1-line delegates.
- **Đồng bộ 2 chiều**: FIFO `/api/notes/events` (`join`, `leave`, `play`, `pause`, `seek`, `chat_message`) < 50ms. Drift: `expectedPos = np.position + elapsed`. Lệch >1,5s qua 2 snapshot (≥5s sửa ngay), cooldown 10s; lệnh trực tiếp 0,16s. Giữ tốc độ/cao độ. Giữ bài khách chọn tới host xác nhận (tối đa 25s).
- **Bẫy lỗi**: Host khi pause vẫn phải gửi `now_playing` kèm `is_playing: false` thay vì `null`. Cờ `isSyncingFromFriend` chặn loop phản hồi ngược. **Sự kiện kèm bài**: `play`/`pause`/`seek` gửi `listenSyncData` = `{videoId, position}`; khách bỏ qua sự kiện của bài khác (`_eventIsForOtherTrack`), pause dừng đúng vị trí host. Giờ host lệch giờ khách: `hostStampAgeSec` trừ độ lệch nhỏ nhất của 20 mẫu gần nhất (lọc min kiểu NTP).
- **Hàng đợi Nghe Cùng** — khách có quyền điều khiển gửi hàng đợi khi chọn nguồn phát mới qua `track_change.queue`; host nhận, phát tiếp và đồng bộ `room_queue` khi có người vào hoặc hàng đợi đổi. Chỉ chia sẻ ID YouTube/URL SoundCloud phát được trên máy khác; khách theo host, riêng host cũ thiếu queue: khách chọn bài được tạo radio, chỉ tiếp tục sau EOF hai phía. Đồng bộ bài không tự mở màn hình phát.
- **Lặp bài khi EOF** — mpv về idle và mất file nên seek 0 không còn tác dụng. `handlePlayerStatus` dùng đường mở bài thông thường để phát lại khi hết bài (lặp một bài hoặc hàng đợi chỉ có một bài). Host gửi `restart: true` để khách mở lại cùng bài; Sleep Timer được ưu tiên. Test: `node scripts/test_playback_race.cjs`, `node --test scripts/test_listen_watch.cjs`.
- **Footgun đổi bài**: mpv còn giữ bài cũ (đang pause) suốt lúc yt-dlp resolve bài mới, daemon ghi `prev_mpv_path`, bridge (`loading_verdict`) giữ loading tới khi path đổi; JS `armStaleStatusGuard` ghi `staleStatusPath`, `handlePlayerStatus` bỏ qua status của đường dẫn đó cho tới khi mpv mở file khác. Gán `totalDuration` **trước** `currentTrack` (lyric đọc đồng bộ). Test: `node scripts/test_playback_race.cjs`, `cargo test -p nutsty-bridge loading_tests`. Chi tiết: `.agents/footguns/`.

## 9. Cài Đặt (`nutsty_settings.json`) & Presence
- `shell.qml` nạp qua `FileView` + timer `delayedSettingsRead` (100ms); Shuffle/Repeat chỉ phát signal để `shell.qml` gọi `saveSettings()`.
- Presence: ngưỡng online 35s (`ONLINE_THRESHOLD_MS`); thoát app gọi `/api/users/offline` xóa `now_playing`, `last_active_at = 0`.

## 10. Spotify: Import Embed & Đồng Bộ Hai Chiều (`spotify_importer.py`, `spotify_sync*.py`, `spotify_web.py`)
- **Import**: đọc `__NEXT_DATA__` của `open.spotify.com/embed/playlist/{id}`, không token, không 429.
- **Đồng bộ**: GraphQL web-player bằng cookie `sp_dc` của chính người dùng. Playlist liên kết id cố định `custom_pl_spotify_{pid}`, `spotifyLink.base` nằm trong bản ghi (đi theo account_sync); công tắc, `likedBase`, match cache theo máy + profile. Merge 3 chiều `spotify_sync_merge.three_way`.
- **Ghi ngược** (mặc định tắt): bật thì ghi mốc `localBaseline` + `writeBackAbsent`, chỉ thay đổi sau đó được đẩy. Ghi sau khi nhả khóa, đọc lại remote trước (xóa theo `uid`), 10 bài/lệnh, 3 s/lệnh, 30 bài/lượt; base chỉ nhận lệnh đã thành công. Backlog "đẩy bài thích cũ" giữ `_RUN_LOCK`, nghỉ 60 s mỗi 30 bài.
- **Footgun**: remote rỗng/thiếu **không** có nghĩa là xóa (`remote_is_valid`: complete + đủ `total`); xóa > nửa và > 3 bài bị chặn cả hai chiều tới khi bấm "Vẫn áp dụng". Biến GraphQL sai tên trả 400 `missing variable` (`addToPlaylist` cần `playlistItemUris`). Test: `scripts/test_spotify_sync.py`; smoke thật: `spotify_sync_smoke.py [--write <playlist nháp>]`.

## 11. Sắp phát & thả bài vào tai thỏ (`playback_engine.js` up next, `NotchDrop*.qml`, `NotchUpNext.qml`)
- **Cơ chế**: `win.upNext` = `{key, track, origIndex}` nằm thành 1 khối ngay sau bài hiện tại trong `currentTracks`. `playNext`/`peekNextTrack` ưu tiên `upNextHeadIndex` trước shuffle. Menu "Phát tiếp theo"/"Thêm vào hàng đợi" và gợi ý của host đi chung `enqueueUpNext` (đầu/cuối khối).
- **Kéo**: `NotchDragArea` (giữ 250 ms hoặc kéo > 10 px, click thường thành `tapped`) → singleton `NotchDrop` (tọa độ cửa sổ, `judge` do shell gán) → `NotchDragGhost` bay vào miệng → `swallowed` → shell `dropToUpNext` (bài, thư viện, playlist tự tạo lấy ngay; playlist/album online qua `ytmusic_helper.py playlist|album`, tối đa 100 bài).
- **Tai thỏ**: `dropOpen` (gần/hot), `dropTaste` (bìa mờ), gulp/pinch khi nuốt, chip bìa + số đếm lăn trong hàng icon, biên nhận có Hoàn tác (`removeUpNext(keys, true)` trả bài về `origIndex`), danh sách xóa/kéo sắp xếp/kéo ra ngoài để bỏ. Lite mode: không taste/gulp/bay bìa.
- **Footgun**: Sắp phát sống qua việc tự đổi bài/đổi playlist (`pruneUpNext` đặt lại khối khi bài mới thành hiện tại, trả `"kept"` → tai thỏ nhắc "Vẫn còn N bài" kèm Bỏ hết; lùi bài thì lặng lẽ); đường xóa có chủ đích (`removeTrackFromQueue`, dislike, xóa file) phải gọi `forgetUpNext` trước, nếu không khối tự quay lại. Đang nghe cùng (khách) chỉ gợi ý từng bài cho host. `NotchDragArea` đặt `liftOnHold: false` ở nơi nhấn giữ đã có nghĩa (chọn nhiều). Trộn: `shuffleUpNext` trả thứ tự cũ (shell giữ `lastUpNextOrder` cho Hoàn tác, `orderUpNext`), không đụng shuffle chung. ListView model là mảng JS: gán lại là delegate bị hủy giữa handler, nên đọc hết giá trị rồi mới emit. Test: `node scripts/test_up_next.cjs`.
