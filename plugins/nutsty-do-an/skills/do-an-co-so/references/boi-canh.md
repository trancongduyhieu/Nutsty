# Bối cảnh đồ án cơ sở Nutsty

## Đề tài (đổi ngày 15/12/2026)

**Chuyển giao trình phát nhạc Nutsty từ máy tính (Linux, Windows) lên nền tảng Android với lõi xử lý Rust dùng chung.**

Bản máy tính có trước môn học: Python + Qt 6/QML, chạy trên Linux (Wayland, Niri) và Windows, bắt đầu tháng 9/2026, khoảng 166 nghìn dòng mã, hơn 800 commit, đã nộp lên Microsoft Store. Đề tài ban đầu là chính bản máy tính; người dùng đổi sang Android để 12 tuần có phần làm mới thật sự.

## Kiến trúc bản Android (đề xuất trong đề cương, chưa làm)

| Phần | Cách làm | Dùng lại hay viết mới |
|---|---|---|
| Giao diện | Kotlin + Jetpack Compose | Viết mới (Quickshell, QML desktop không dùng được) |
| Phát nhạc | Media3: ExoPlayer + MediaSessionService (phát nền, thông báo, màn hình khóa) | Viết mới (daemon Python + mpv không chạy trên Android) |
| Trích màu OKLAB/OKLCH, K-means | `nutsty-rs/crates/nutsty-bridge/src/palette.rs` (`rgb_to_oklab`, `kmeans_oklab`, `extract_palette_from_rgb_buffer`) | Dùng lại |
| Lời bài hát LRC | `nutsty-rs/crates/nutsty-lyrics` (`SyncedLyrics`, `LyricLine`) | Dùng lại |
| Thư viện nhạc | `nutsty-rs/crates/nutsty-library` (SQLite, lofty); nguồn file lấy từ MediaStore | Dùng lại một phần |
| Nghe Cùng | `nutsty-rs/crates/nutsty-daemon/src/social.rs`, máy chủ `cloud_relay/` (Cloudflare Workers + D1) | Dùng lại máy chủ, chuyển logic client |
| Cầu nối | cargo-ndk biên dịch Rust cho arm64-v8a; UniFFI sinh binding Kotlin | Viết mới |

`nutsty-rs/crates/nutsty-audio` (cpal + symphonia) cũng chạy được trên Android, nhưng đề cương chọn Media3 vì Android cần MediaSession cho phát nền và màn hình khóa. Có thể nhắc tới ở Chương 5. Ngoài phạm vi: iOS, nhạc trực tuyến, lời bài hát nổi trên desktop.

## Quy trình 5 bước của thầy (ghi trên bảng)

1. Chọn đề tài
2. Viết đề cương → bảo vệ đề cương → được duyệt
3. Thực hiện, có kiểm tra tiến độ và bản thảo
4. Viết quyển báo cáo + slide
5. Trình bày + trả lời câu hỏi

Viết báo cáo song song với code từ tuần 3. Mỗi lần kiểm tra tiến độ (tuần 5, 8) phải có màn hình chạy được trên điện thoại kèm chương bản thảo. Lịch chi tiết: `ke-hoach-12-tuan.json`.

## Năm nhóm chức năng trong đề cương

(1) Thư viện nhạc trên điện thoại, danh sách phát · (2) Phát nhạc: hàng đợi, liền mạch, phát nền, điều khiển từ thông báo và màn hình khóa · (3) Giao diện màu thích ứng từ ảnh bìa qua lõi Rust · (4) Lời bài hát đồng bộ theo dòng và từng chữ, chỉnh độ lệch · (5) Nghe Cùng giữa Android và bản máy tính.

## Cấu trúc báo cáo (40–60 trang)

| Chương | Nội dung |
|---|---|
| 1. Tổng quan | Nutsty bản máy tính, lý do đưa lên Android, mục tiêu, phạm vi, ứng dụng tương tự |
| 2. Cơ sở lý thuyết | Vòng đời Activity, Service; MediaSession; Jetpack Compose; Rust và FFI (JNI, UniFFI); OKLAB/OKLCH, K-means; LRC; đồng bộ đồng hồ kiểu Cristian/NTP |
| 3. Phân tích, thiết kế | Use case, kiến trúc "giao diện riêng, lõi chung", bảng dùng lại và viết mới, sơ đồ tuần tự (phát nhạc nền, Nghe Cùng), dữ liệu, giao diện |
| 4. Cài đặt, thực nghiệm | Số đo (mục dưới), lỗi gặp khi chuyển giao và cách khắc phục |
| 5. Kết luận | Kết quả, hạn chế, hướng phát triển (iOS, nhạc trực tuyến, dùng nutsty-audio) |

## Thực nghiệm dự kiến (tuần 9, chưa đo)

- Trích màu trên điện thoại: lõi Rust so với cùng thuật toán viết bằng Kotlin; thời gian, kết quả có giống nhau không.
- Thời gian khởi động, RAM, mức hao pin khi phát nền một giờ.
- Nghe Cùng điện thoại ↔ máy tính: độ lệch vị trí phát trước và sau bù lệch đồng hồ.
- Tỉ lệ dòng mã dùng lại giữa hai bản.

## Ca lỗi tiêu biểu của bản máy tính (có commit làm bằng chứng)

Dùng trong Chương 3–4 như bài học khi thiết kế bản Android: đổi bài, phản hồi về muộn và lệch đồng hồ đều sẽ gặp lại trên điện thoại.

| Ca lỗi | Người dùng thấy | Nguyên nhân và cách sửa | Commit |
|---|---|---|---|
| Khách Nghe Cùng tự đổi bài của host | Host bị đổi sang bài lạ dù không ai bấm | Bản của khách hết sớm, khách tự sang bài kế trong hàng đợi riêng rồi gửi lên host. Khách chờ bài của host; host đánh dấu `auto` khi tự chuyển | `c22395b4` (03/12/2026) |
| Trạng thái cũ sau khi đổi bài | Thời gian sai, bài cũ phát lại, Next nhảy hai bài | mpv còn giữ file cũ trong lúc tìm luồng bài mới; bỏ trạng thái mang đường dẫn cũ | `ea92e2a6` (24/11/2026) |
| Phản hồi bất đồng bộ về muộn | Màu hoặc ảnh bìa bài trước đè bài sau | Mỗi yêu cầu mang mã của bài; phản hồi lệch mã thì bỏ | `ea92e2a6` |
| Lệch đồng hồ Linux và Windows | Khách luôn lệch vài giây | Bộ lọc cực tiểu kiểu Cristian/NTP trên độ lệch giờ host, test giả lập lệch 7 giây | `ea92e2a6` |
| Icon Windows không đồng bộ | Icon cửa sổ khác icon taskbar và desktop sau khi đổi | Đồng bộ icon lối tắt và taskbar khi đổi icon ứng dụng (bản 3.5.1) | `c2e8552b` |

Mô tả đầy đủ từng bẫy, kèm test: `.agents/footguns/CATALOG.md` và `.agents/footguns/skills/*/SKILL.md`.
