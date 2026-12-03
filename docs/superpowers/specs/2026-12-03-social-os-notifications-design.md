# Thông báo hệ thống cho sự kiện bạn bè khi Nutsty không được focus

Ngày: 2026-12-03 · Kích thước: thay đổi nhỏ (short design)

## Mục đích
Đang nghe cùng mà làm việc ở cửa sổ khác thì bong bóng chat / toast trong Nutsty không ai thấy. Khi cửa sổ Nutsty không được focus, đẩy sự kiện bạn bè ra thông báo hệ thống (Linux Niri + Windows); bấm vào thông báo mở Nutsty.

## Phạm vi
- Có: tin nhắn Nghe Cùng (`chat_message`), lời mời kết bạn (`friend_request`), lời mời Nghe Cùng (`listen_invite`), gợi ý bài (`track_suggest`).
- Không: DM ngoài phiên Nghe Cùng; thông báo khi cửa sổ đang focus (UI trong app đã lo); thay đổi Cloudflare relay.
- Anti-goal: spam thông báo (tin trùng, hay hiện khi đang nhìn app); vỡ parity Linux/Windows; chuỗi lai Anh-Việt.

## Các hướng đã cân nhắc
- A. Hàm QML chung, chỉ hiện thông báo, bấm không làm gì. Gọn nhưng thông báo "cụt".
- **B. (đã chọn)** Như A + bấm vào thông báo mở Nutsty. Linux: `notify-send --wait --action` qua `Process`; Windows: `QSystemTrayIcon.messageClicked`.
- C. Gửi từ backend Python (D-Bus/Win32). Loại: event xử lý ở QML, phải nhân đôi logic chống trùng + kiểm tra focus.

## Thiết kế
- `win.osNotify(kind, title, body)` trong `shell.qml`: bỏ qua nếu `win.isWindowEffectivelyActive`. Gọi ở 4 nhánh event trong `components/social_engine.js`, ngay cạnh chỗ đã thêm vào `notificationStore` (nên dùng chung cơ chế chống trùng `_isDuplicateIncomingChat` sẵn có).
- Mọi chuỗi qua `I18n.tr(vi, en)`; không emoji. Tiêu đề = tên bạn bè, nội dung = tin nhắn / mô tả sự kiện.
- **Linux**: mỗi thông báo là một `Process` chạy `notify-send -a Nutsty -i <svg theo kind> --wait --action=open=<"Mở Nutsty"/"Open Nutsty"> title body`. Nếu stdout trả `open` (hoặc bấm vào thân thông báo = action `default`) thì gọi đường "mở cửa sổ chính" đã có (`onOpenFullAppRequested` ở `shell.qml`, tách thành hàm dùng chung `win.openFullWindow()`). Nếu Niri không cho tự lấy focus, fallback `niri msg action focus-window` theo tiêu đề cửa sổ — kiểm chứng thực tế.
- **Windows**: gọi `__NutstyBridge.showTrayNotification` sẵn có; trong `launcher_win.py` nối `tray_icon.messageClicked` tới `_open_full_window()` sẵn có.
- Gộp tin chat: nếu nhiều tin từ cùng người tới liên tiếp, thông báo vẫn hiện từng tin (giữ đơn giản) — quyết định của Claude, xem lại nếu thấy spam.

## Quyết định Claude tự chốt
- Lời mời Nghe Cùng chỉ có nút "Mở Nutsty", **không** có nút "Tham gia" trong thông báo: bóng thông báo khay Windows không hỗ trợ nút, giữ parity hai nền tảng (quy tắc #11). Toast mời trong app vẫn có nút Tham gia khi mở ra.
- Không thêm cài đặt bật/tắt ở vòng này.

## Để lại cho người làm
Icon cụ thể theo `notification_kinds.js`, giới hạn số `Process` notify-send đang chờ, cách dọn khi thông báo bị đóng.
