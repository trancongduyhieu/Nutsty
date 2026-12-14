# Làm tiếp: phòng Mixtape (phía người nhận) — bàn giao từ máy Windows

Bạn là agent trên máy Linux (Niri / CachyOS). Đọc `AGENTS.md` trước, trả lời người dùng bằng tiếng Việt.
Code đã có sẵn ở commit `14b816f` trên `main` (`fix(mixtape): kinder first listen, saved progress and shelf, reply slip`).
Chạy `git pull` rồi `git show --stat 14b816f` để xem thay đổi.

## Đã làm (chỉ mới qua kiểm tra tĩnh, CHƯA test trong app thật)

- **Tiến độ nghe:** lưu theo từng cuộn vào `mixtape_progress<suffix>.json` (`backend/mixtape_store.py` `save_progress`, route `POST /api/mixtapes/progress`). Mở lại băng thì nghe tiếp đúng chỗ (`resumeFromProgress` trong `components/MixtapeStage.qml`).
- **Mốc "đã mở":** nghe xong một bài là băng bóc màng (gửi stage `"opened"`): hết "mới", không bị tự trả về sau 7 ngày, và tua được. Người gửi chỉ được báo khi bài cuối kết thúc (stage `"finished"`, relay đổi status sang `"heard"`).
- **Mẩu giấy trả lời:** lần đầu nghe hết một cuộn, mẩu giấy trượt ra để viết một câu. Câu đó tới người gửi dưới dạng event `mixtape_reply` (`components/social_engine.js`).
- **Lúc tải và lúc lỗi:** "đang lên băng…" khi đang tải, cuộn băng quay chậm (Lite: nhích 4 lần/giây). Bài không tìm thấy (backend trả `failed` token, hoặc 20 giây không có tiếng) thì bị gạch chéo bằng bút chì rồi tua qua.
- **Bìa băng (J-card):** chữ 18/15px, nét chì đậm hơn, vệt dạ quang sau bài đang phát. Gợi ý còn 2 dòng, có số ngày còn lại. Rê chuột vào hộp băng thì hiện dòng "chạm hộp băng để cất lên kệ".
- **Kệ và hộp giày:** nhớ cuộn nào trên kệ, cuộn nào trong hộp (`saveArrangement` / `arrange`, `shelf_box` trong `mixtape_shelf*.json`). Trước đây mỗi lần làm mới, mọi cuộn đều quay lại kệ.
- **`shell.qml`:** HomeFeed bị tắt (`enabled: !win.mixtapeOpen`) khi phòng mở. Trước đó TapHandler của thanh ghi chú vẫn nhận cú bấm xuyên qua phòng và mở modal ghi chú.
- **Relay (`cloud_relay/src/index.js`):**
  - Từ chối bài dài quá 30 phút hoặc cả cuộn quá 60 phút.
  - `/api/mixtapes/opened` nhận `stage` là `opened`, `finished` hoặc `reply`. Không có `stage` thì coi là `finished`, nên client cũ vẫn chạy như trước.
  - Inbox trả thêm trường `heard`.

## Việc 1 — DEPLOY RELAY (bắt buộc, làm trước khi phát hành)

```bash
cd cloud_relay && npx wrangler deploy
```
- Cần đăng nhập Cloudflare (`npx wrangler login`). Việc này người dùng tự bấm đồng ý; trên Windows không đăng nhập được.
- Chưa deploy mà phát hành app mới thì relay cũ bỏ qua `stage`, nên người gửi bị báo "đã nghe hết" ngay khi người nhận mới xong bài đầu.
- Kiểm tra sau khi deploy:
  - gọi `POST /api/mixtapes/opened` với `stage: "reply"` mà thiếu `text` thì phải nhận lỗi 400 "Empty reply";
  - gửi một băng có `clipEnd` hơn 1800 giây thì phải bị từ chối.

## Việc 2 — Test trong app thật (cả Linux lẫn Windows nếu được)

1. Nghe dở một cuộn, bấm hộp băng để cất lên kệ, mở lại: phải nghe tiếp đúng bài và đúng giây. Tắt app rồi mở lại cũng phải như vậy.
2. Kéo 2 cuộn vào hộp giày, thoát phòng rồi vào lại: 2 cuộn đó phải còn trong hộp.
3. Bấm khắp phòng, nhất là vùng ở chỗ thanh ghi chú bạn bè của trang chủ: modal ghi chú không được hiện lên.
4. Nghe hết một cuộn mới: mẩu giấy trả lời trượt ra. Gõ một câu, Enter hoặc "gửi đi": bên người gửi nhận thông báo kèm câu đó. Sau đó Space và Esc vẫn phải điều khiển phòng.
5. Băng mới: nghe xong bài 1 thì hết màng, tua được, thông báo ở notch giảm đi.
6. Bìa băng ở kích thước cửa sổ thật: chữ đọc được, dấu tiếng Việt không nhòe. Cửa sổ ~750px thì dòng gợi ý không tràn.
7. Bật Lite: cuộn băng vẫn nhích khi đang tải hoặc đang phát, và ánh đèn khi rê chuột tắt hẳn.

Chụp màn hình rồi tự xem ảnh. Lỗi nào thì sửa luôn. Chạy `python scripts/verify_codebase.py` và `python scripts/verify_qml_compat.py` trước khi commit.

## Lưu ý

- Người dùng đã chê mẩu băng dính "cất lên kệ" trên hộp và dòng "dở bài 3/5" trên gáy băng, nên cả hai đã bị bỏ. Đừng thêm lại.
- Trên Windows, app chạy từ thư mục repo không ghi được file ra ngoài repo (footgun `exe-inside-repo-cannot-write-config`). Trên Linux không có lỗi này, nên tiến độ và cách xếp kệ phải được lưu thật xuống đĩa. Hãy kiểm tra các file `~/.config/noctalia/mixtape_progress*.json` và `mixtape_shelf*.json`.
- Chưa làm:
  - báo cho người nhận khi một cuộn bị lấy khỏi kệ trong lúc đang nghe (hiện phòng lặng lẽ cất băng về kệ);
  - cho bàn phím với tới hộp giày.
- Phát hành bản mới (3.4.3) chỉ sau khi relay đã deploy và các bước test đều ổn. Làm theo quy trình release cũ: `VERSION`, badge README, mục `CHANGELOG.md` viết cho người dùng, tag `vX.Y.Z`.
- Xong việc thì xóa file `continue.md` này rồi commit.
