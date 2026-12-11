# Trailer cinematic Nutsty: bản phác thảo đã duyệt (2026-12-11)

Đây là hướng dựng bản trailer thứ hai, thay cho bản ghép đoạn quay màn hình. Tham khảo: video Raycast 2026 và video TikTok của liner.app.

## Mục đích

- Trailer 16:9 cho trang Microsoft Store, dài khoảng 36 giây.
- Người xem thường không bật tiếng, nên không nghe vẫn phải hiểu.
- Thông điệp: nghe, hát và nghe cùng bạn bè trên máy tính.

## Hướng hình ảnh: "một mảnh kính trôi trên lụa đen"

- **Nền:** một nền satin đen duy nhất cho cả video, có vệt sáng chạy chậm. Màu nhấn duy nhất là vàng mật ong `#deb06c`.
- **Không quay màn hình, không cửa sổ nguyên khung.** Mỗi cảnh chỉ tách một mảnh giao diện thật, render từ QML của app ở độ phân giải gấp 4, nền trong suốt, dữ liệu mẫu tự làm.
- **Tai thỏ là nhân vật chính.** Nó xuất hiện lại suốt video và biến hình giữa các cảnh.
- **Chuyển cảnh:** kéo nét (mờ dần rồi nét dần) hoặc biến hình. Không trượt ngang, không tiêu đề to đè lên giao diện.
- **Chữ:**
  - Câu ngắn 2–4 từ, đứng riêng giữa các mảnh, chữ Inter.
  - Serif chỉ dùng điểm xuyết một từ. Chuỗi có dấu tiếng Việt thì dùng Noto Serif, không dùng Instrument Serif.

## Trình tự (120 BPM, một phách bằng 15 khung hình)

| Giây | Mảnh giao diện | Câu chữ (nháp) |
|---|---|---|
| 0–3 | Vệt sáng quét qua lụa, logo nét trắng tự vẽ, chữ mono nhỏ "NUTSTY" | |
| 3–8 | Tai thỏ cỡ lớn, một bìa bài rơi vào, nở ra "Đã thêm vào Sắp phát" | Ném vào là nghe. |
| 8–14 | Cột lời song ca. Xem quy tắc camera bên dưới | Hát cùng nhau. |
| 14–19 | Tai thỏ mọc 2 avatar, bong bóng chat | Nghe cùng bạn. |
| 19–24 | Thẻ ghi chú, chữ gõ to | Để lại một ghi chú. |
| 24–29 | Cận cảnh nhãn băng cassette, tên băng hiện ra, hộp gập lại | Tặng một cuộn băng. |
| 29–32 | Ba dịch vụ Spotify / YouTube Music / Tidal xếp hàng (từ màn chào mừng) | Nhạc của bạn, về một chỗ. |
| 32–36 | "Nghe. / Hát. / Cùng nhau." xếp chồng, rồi logo và "Có trên Microsoft Store" | |

**Camera cảnh song ca (người dùng yêu cầu):**
- Người bên trái hát: camera nghiêng, zoom cận vào bên trái, lướt theo dòng đúng nhịp từng chữ được hát (bám theo thời điểm của chữ trong lời).
- Người bên phải hát: làm tương tự về phía phải.
- Câu hát chung: kéo ra xa và thẳng lại, thấy cả hai bên.

## Âm thanh

- **Nhạc nền:** Mixkit 441 (`public/music/mixkit-441.mp3`), 120 BPM, nhịp bắt đầu ở giây 0,017. Giấy phép Mixkit Free License. Người dùng đã chọn bài này vì nó "ấn tượng".
- **Mix kiểu Raycast:** ngay trước mỗi lần biến hình, hạ nhạc gần im lặng. Đúng khung hình biến hình thì đẩy nhạc lên cùng một tiếng "hit" trầm.
- **Âm lượng tổng:** khoảng −14 LUFS, đỉnh ≤ −1 dBTP.

## Không làm

- Không quay màn hình.
- Không ảnh bìa, lời bài hát hay tên bạn bè thật.
- Không emoji.
- Không màu nhấn thứ hai.
- Không câu chữ dài hơn 5 từ.

## Đã dựng (2026-12-11)

- **Bản dựng:** `src/Cinematic.tsx`, hai bản `Cinematic-vi` và `Cinematic-en`, 41 giây. Bản trailer cũ (`Trailer-*`) giữ nguyên.
- **Các mảnh app:** `harness/render_pieces.sh` render và cắt khung vào `public/seq/<mảnh>-<ngôn ngữ>/`:
  - `notch`: `NotchHarness.qml`
  - `duet`: `DuetHarness.qml`
  - `note`, `tape`: `PiecesHarness.qml`, chọn mảnh bằng preset 2 và 1
- **Camera song ca:** mảng `DUET.keys` trong `Cinematic.tsx`. Đổi lời mẫu thì phải đo lại vị trí dòng lời.
- **Render:** `npx remotion render Cinematic-vi out/cinematic-vi.mp4`
