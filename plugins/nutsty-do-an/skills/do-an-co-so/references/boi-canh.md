# Bối cảnh đồ án cơ sở Nutsty

## Đề tài

**Xây dựng trình phát nhạc đa nền tảng Nutsty với giao diện màu thích ứng và lời bài hát đồng bộ thời gian thực.**
Ứng dụng Python + Qt 6/QML, chạy trên Linux (Wayland, Niri) và Windows. Bắt đầu phát triển tháng 9/2026; đến đầu môn học (tuần 14/12/2026) có khoảng 166 nghìn dòng mã và hơn 800 commit, đã nộp lên Microsoft Store. Mẫu đề cương của thầy (ví dụ "mô phỏng lập lịch CPU") chỉ để tham khảo; người dùng chọn mang nguyên Nutsty vào.

## Quy trình 5 bước của thầy (ghi trên bảng)

1. Chọn đề tài
2. Viết đề cương → bảo vệ đề cương → được duyệt
3. Thực hiện, có kiểm tra tiến độ và bản thảo
4. Viết quyển báo cáo + slide
5. Trình bày + trả lời câu hỏi

Vì sản phẩm có trước, bước 3 "làm ngược": viết báo cáo song song từ tuần 3, để báo cáo chỉ ra chỗ cần đo hoặc hoàn thiện. Mỗi lần kiểm tra tiến độ phải có thứ mới (chương bản thảo, bảng số liệu), không chỉ "app chạy rồi". Lịch chi tiết: `ke-hoach-12-tuan.json`.

## Sáu nhóm chức năng trong đề cương

(1) Quản lý thư viện nhạc, nhập danh sách phát từ Spotify · (2) Phát nhạc: liền mạch, chuyển bài mượt, cân bằng âm, nguồn trực tuyến · (3) Giao diện màu thích ứng · (4) Lời bài hát trong ứng dụng, chỉnh độ lệch · (5) Nghe Cùng và kết bạn · (6) Lời bài hát trên desktop với 11 mẫu: Điện ảnh Serif, Apple Music, Tối giản lướt, Đồ họa chuyển động, Biểu cảm Mochy, Biến hóa chuyển động, Sân khấu chữ, Sân khấu chữ tối đa, Xếp tầng, Phối cảnh, Gợn nước (`components/LyricsPresets.qml`).

## Cấu trúc báo cáo (40–60 trang) và nguồn tư liệu

| Chương | Nội dung | Lấy từ đâu |
|---|---|---|
| 1. Tổng quan | Bài toán, mục tiêu, phạm vi, sản phẩm tương tự | `PRODUCT.md`, `README.md` |
| 2. Cơ sở lý thuyết | Âm thanh số, mpv, IPC (Unix socket / Named Pipe); OKLAB/OKLCH và K-means; định dạng LRC; đồng bộ đồng hồ kiểu Cristian/NTP | `backend/palette_extractor.py` (`kmeans_oklab`, `rgb_to_oklab`), `backend/player_daemon.py`, `backend/crossfade_engine.py`, `backend/equalizer.py`, `components/lyrics_offset_logic.js` |
| 3. Phân tích, thiết kế | Use case, kiến trúc (QML ↔ daemon Python ↔ mpv ↔ Cloudflare Workers + D1), sơ đồ tuần tự, dữ liệu, giao diện | `.agents/repository-map.md`, `.agents/rules/02-audio-backend-and-queue-lifecycle.md`, `cloud_relay/`, `DESIGN.md` |
| 4. Cài đặt, thực nghiệm | Số đo (mục dưới) + các lỗi tiêu biểu và cách khắc phục | `tests/`, `scripts/test_playback_race.cjs`, `.agents/footguns/CATALOG.md` |
| 5. Kết luận | Kết quả, hạn chế, hướng phát triển | GitHub Issues nhãn `idea`, `roadmap` |

## Thực nghiệm dự kiến (tuần 7–9, chưa đo)

- Trích màu: K-means trên OKLAB so với K-means trên RGB và median-cut trên một bộ ảnh bìa; đo thời gian, độ lệch màu ΔE, độ tương phản WCAG.
- Hiệu năng Linux và Windows: thời gian khởi động, độ trễ chuyển bài, CPU, RAM.
- Nghe Cùng: độ lệch vị trí phát giữa hai máy trước và sau bù lệch đồng hồ.

## Ca lỗi tiêu biểu (có commit làm bằng chứng)

| Ca lỗi | Người dùng thấy | Nguyên nhân và cách sửa | Commit |
|---|---|---|---|
| Khách Nghe Cùng tự đổi bài của host | Host bị đổi sang bài lạ dù không ai bấm | Bản của khách hết sớm, khách tự sang bài kế trong hàng đợi riêng rồi gửi lên host. Khách chờ bài của host; host đánh dấu `auto` khi tự chuyển | `c22395b4` (03/12/2026) |
| Trạng thái cũ sau khi đổi bài | Thời gian sai, bài cũ phát lại, Next nhảy hai bài | mpv còn giữ file cũ trong lúc tìm luồng bài mới; bỏ trạng thái mang đường dẫn cũ | `ea92e2a6` (24/11/2026) |
| Phản hồi bất đồng bộ về muộn | Màu hoặc ảnh bìa bài trước đè bài sau | Mỗi yêu cầu mang mã của bài; phản hồi lệch mã thì bỏ | `ea92e2a6` |
| Lệch đồng hồ Linux và Windows | Khách luôn lệch vài giây | Bộ lọc cực tiểu kiểu Cristian/NTP trên độ lệch giờ host, test giả lập lệch 7 giây | `ea92e2a6` |
| Icon Windows không đồng bộ | Icon cửa sổ khác icon taskbar và desktop sau khi đổi | Đồng bộ icon lối tắt và taskbar khi đổi icon ứng dụng (bản 3.5.1) | `c2e8552b` |

Mô tả đầy đủ từng bẫy, kèm test: `.agents/footguns/CATALOG.md` và `.agents/footguns/skills/*/SKILL.md`.
