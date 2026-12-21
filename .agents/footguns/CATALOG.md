# Nutsty Footguns: Catalog

Mỗi dòng: `tên` — bẫy là gì — bằng chứng — triệu chứng người dùng thấy.
Đọc `README.md` để biết cách viết thêm.

---

## A · Đổi bài và trạng thái player (3)

1. `stale-player-status-after-switch` — mpv giữ file cũ trong lúc yt-dlp resolve bài mới; daemon
   ghi `prev_mpv_path`, bridge giữ "loading" tới khi path đổi, JS bỏ status mang path cũ —
   `loading_verdict` (bridge) + `get_status_dict` (Windows), `armStaleStatusGuard`, `test_playback_race.cjs`, `loading_tests` — thời gian sai sau skip, bài cũ tự phát lại,
   một lần Next nhảy hai bài.
2. `assign-dependents-before-trigger-property` — handler `onXChanged` chạy đồng bộ, nên state phụ
   phải gán trước `currentTrack` — `playOnlineTrack`, `playTrack`, `triggerRapidTrackSwitch` — lyric
   tra bằng độ dài của bài trước nên ra sai bản.
3. `drop-late-async-responses` — request theo bài hiện tại mang token, response lệch token thì bỏ;
   mỗi đường trả kết quả (XHR, Process) có token riêng — `shell.qml` (`paletteRequestUrl`,
   `songPaletteProc.forUrl`) — màu accent hoặc cover của bài trước đè lên bài sau.

## B · Nghe Cùng (Listen Along) (3)

4. `sync-events-carry-track-identity` — play/pause/seek mang videoId, event khác bài thì bỏ, event
   của bản cũ không có id vẫn nhận; khách theo host khi hết bài, có fallback cho host cũ thiếu queue — `listenSyncData`, `_eventIsForOtherTrack`, `isListenAlongGuest` — khách bị seek hoặc
   pause sai ngay sau khi host đổi bài; host bị đổi sang bài lạ dù không ai bấm.
5. `position-on-every-transport-command` — mọi lệnh mang vị trí, pause chốt vị trí, ngưỡng 1,5 s lúc phát và 0,16 s cho lệnh trực tiếp; lệnh mang `at` (giờ người gửi) để cộng thời gian đi đường, bản bù lúc khách
   vào phòng là một play/pause `sync: true` chứ không thêm seek riêng — receiver trong `social_engine.js`,
   `test_listen_along.mjs` — phòng lệch dần sau mỗi lần pause/play, khách giật vì seek liên tục, vừa
   vào phòng đã bị tua lùi vài giây.
6. `peer-clock-offset-min-filter` — relay lưu giờ của host, khách trừ offset bằng bộ lọc cực tiểu
   kiểu Cristian/NTP — `hostStampAgeSec`, test clock skew 7s — khách luôn lệch cố định vài giây
   giữa Linux và Windows.

## D · Quickshell nạp nóng và môi trường chạy (4)

8. `no-new-inline-component-on-hot-reload` — thêm `component X:` mới vào file QML đang chạy thì
   Quickshell (noctalia-qs 0.0.12) nạp lại báo "X is not a type" và giữ bản cũ; mở mới thì chạy —
   tái hiện bằng `quickshell -p` riêng, đổi file sang bản mới — giao diện mới không hiện, đọc
   `quickshell log --pid <pid>`. Component mới để file riêng và thêm vào `components/qmldir`.
9. `exe-inside-repo-cannot-write-config` — trên Windows, sandbox của AI agent chặn mọi exe nằm trong
   thư mục repo ghi ra ngoài repo, kể cả khi người dùng tự mở exe từ Explorer; `Desktop\Nutsty` là
   junction vào repo nên cũng dính — cùng một `python.exe` đặt trong repo bị `PermissionError` khi ghi
   `~/.config/noctalia`, đặt ngoài repo thì ghi được; PowerShell và Python hệ thống ghi bình thường —
   đồng bộ Spotify báo "internal", "Đang đồng bộ" rồi không có playlist, đổi cài đặt không lưu.
   Build xong chép `dist_*\Nutsty` ra `%LOCALAPPDATA%\Programs\Nutsty`, trỏ shortcut vào đó và để
   người dùng tự mở. Test cũng vậy: `venv\Scripts\python.exe` không ghi được `%TEMP%`, nên
   `tempfile` rơi về repo và test sqlite lỗi khóa file; chạy test bằng Python hệ thống hoặc chấp nhận.
10. `qs-urls-defeat-qml-disk-cache` — Quickshell phục vụ file của config qua URL `qs:@/qs/...`, cache
   QML của Qt chỉ nhận file cục bộ nên mỗi lần mở biên dịch lại ~188 file (~2 s); `shell.qml` phải
   `import components` qua `QML_IMPORT_PATH` (run.sh, launcher_win.py) — log
   `qt.qml.diskcache.debug`: "File has to be a local file", đo 5,5 s xuống 3,8 s — mở từ đầu chậm,
   chạy `quickshell -p shell.qml` trực tiếp thì lỗi "module components is not installed".
   Hệ quả: sửa file trong `components/` không còn tự nạp lại, chỉ đổi *nội dung* `shell.qml` mới
   nạp (`touch` hay ghi lại y hệt đều không) — kiểm tra bằng `quickshell log --log-times`.
11. `reclaim-only-own-cgroup` — `memory.reclaim` tác động cả cgroup, nên UI phải chạy trong scope
   riêng (`systemd-run --scope`, `NUTSTY_OWN_CGROUP=1`) và bỏ qua khi mpv nằm chung — `cgroupReclaimTimer`
   trong `shell.qml`, đo 293 MB xuống 34 MB khi ẩn — nếu sai: đẩy cả terminal/launcher ra zram,
   hoặc nhạc giật khi cửa sổ ẩn.

## C · Kiểm thử và chứng minh (1)

7. `prove-races-with-fake-clock-harness` — nạp nguyên engine JS vào `node vm` với `Date.now` giả và
   status mpv thật; chứng minh trước, sửa sau — `scripts/test_playback_race.cjs` — lỗi kiểu "skip
   nhanh thì đôi khi sai" không tái hiện được bằng tay.

---

## Đối chiếu với SimpMusic (`references/kotlin-footguns/skills/`)

| Nutsty | SimpMusic tương ứng | Khác biệt |
| :--- | :--- | :--- |
| `peer-clock-offset-min-filter` | `monotonic-clock-offset-sync` | SimpMusic có ping/pong nên trừ được thời gian xử lý của peer; Nutsty chỉ có stamp một chiều qua relay HTTP. |
| `position-on-every-transport-command` | `position-based-group-sync` | Cùng ba thành phần; Nutsty thêm việc pause chốt vị trí. |
| `sync-events-carry-track-identity` | `sync-room-bridge-echo-guard` | SimpMusic chặn tiếng vọng (echo); Nutsty chặn lệnh áp nhầm bài. |
| `stale-player-status-after-switch` | `queue-rebuild-state-machine` | Cùng ý: state trung gian lúc đổi item phải tường minh. |

## Ứng viên chưa viết (cần chứng minh trước)

- Cover art race khi `currentResolvedCover` về muộn (chưa có harness).
- `lyricsProc`: dòng stdout đã nằm trong buffer có còn được giao sau `running = false` không.
