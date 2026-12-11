# Chính sách quyền riêng tư của Nutsty

*English below.*

Cập nhật lần cuối: 11/12/2026

Nutsty là trình phát nhạc mã nguồn mở cho máy tính, do Shiraori phát triển. Trang này nói rõ Nutsty lưu những gì, lưu ở đâu và gửi đi đâu. Nutsty không có quảng cáo, không bán dữ liệu và không gửi số liệu theo dõi cách bạn dùng app.

## Dữ liệu chỉ nằm trên máy bạn

Những thứ sau nằm trong thư mục `.config/noctalia` và thư mục bộ nhớ đệm trong máy bạn. Nutsty không gửi chúng lên máy chủ của Nutsty:

- Danh sách bài hát trong thư mục Nhạc, cài đặt, hàng đợi và lịch sử phát trên máy.
- Thông tin đăng nhập YouTube Music (Google), Spotify và Tidal. Nutsty dùng chúng để gọi thẳng tới chính dịch vụ đó thay cho bạn.

Gỡ Nutsty hoặc xóa thư mục `.config/noctalia` là xóa hết các dữ liệu này.

## Dữ liệu gửi lên máy chủ Nutsty (chỉ khi bạn dùng tính năng bạn bè hoặc đồng bộ)

Các tính năng bạn bè, Nghe Cùng, ghi chú 24 giờ, băng cát-xét và đồng bộ giữa các máy chạy qua một máy chủ nhỏ của Nutsty đặt trên Cloudflare (Cloudflare Workers và D1). Máy chủ này lưu:

- **Danh tính**: mã người dùng ngẫu nhiên, khóa bí mật của máy, tên hiển thị kèm số thẻ (ví dụ `Shiraori#6180`), đường dẫn ảnh đại diện (ảnh Google nếu bạn đăng nhập), thời điểm tạo và lần hoạt động gần nhất.
- **Bạn bè**: lời mời kết bạn và danh sách bạn bè.
- **Bài đang nghe**: tên bài, ca sĩ và vị trí đang phát, để bạn bè thấy và nghe cùng.
- **Ghi chú 24 giờ**: câu ghi chú và bài gắn kèm. Bạn bè chỉ thấy ghi chú trong 24 giờ. Bạn xóa được ghi chú bất cứ lúc nào.
- **Tin gửi bạn bè**: bong bóng chat, lượt thả cảm xúc và bài gợi ý khi nghe cùng.
- **Băng cát-xét**: tên băng, danh sách bài, đoạn cắt, câu nhắn và thư tay gửi cho bạn. Băng không được mở sau 7 ngày thì trả lại người gửi.
- **Đồng bộ**: danh sách phát, bài đã thích, danh sách phát yêu thích, lượt phát và vị trí nghe dở, để các máy của bạn giống nhau. Mã liên kết máy mới hết hạn sau 10 phút.

Chỉ bạn bè đã chấp nhận lời mời mới thấy bài đang nghe, ghi chú và băng của bạn. Người khác chỉ tìm được tên hiển thị kèm số thẻ và ảnh đại diện của bạn.

Cloudflare xử lý dữ liệu này với tư cách nhà cung cấp hạ tầng, theo chính sách quyền riêng tư của Cloudflare.

## Dịch vụ bên ngoài

- **Nhạc trực tuyến, lời bài hát và ảnh bìa** được tải từ các dịch vụ đó. Họ nhận yêu cầu như khi bạn mở trang của họ, gồm địa chỉ IP của bạn và bài bạn tìm.
- **Tidal và Spotify** chỉ được dùng khi bạn tự đăng nhập, và dùng chính tài khoản của bạn.
- **Kiểm tra bản mới**: bản tải từ GitHub hỏi GitHub xem có bản mới không. Bản Microsoft Store thì do Store cập nhật.

## Giữ và xóa dữ liệu

- Dữ liệu trên máy chủ được giữ tới khi bạn yêu cầu xóa. Riêng ghi chú hết hạn, băng đã trả lại và tin đã nhận thì không còn hiện cho ai nữa.
- Muốn xóa toàn bộ dữ liệu của bạn trên máy chủ Nutsty, hãy mở một issue tại https://github.com/trancongduyhieu/Nutsty/issues kèm tên và số thẻ của bạn (không cần ghi thêm thông tin cá nhân nào). Dữ liệu sẽ được xóa trong vòng 30 ngày.

## Trẻ em

Nutsty không nhắm tới trẻ em dưới 13 tuổi và không cố ý thu thập dữ liệu của trẻ em.

## Thay đổi

Khi chính sách này thay đổi, ngày cập nhật ở đầu trang sẽ đổi theo, và CHANGELOG.md ghi lại thay đổi.

## Liên hệ

https://github.com/trancongduyhieu/Nutsty/issues

---

# Nutsty Privacy Policy

Last updated: December 11, 2026

Nutsty is an open-source desktop music player made by Shiraori. This page says what Nutsty stores, where, and where it sends it. Nutsty has no ads, sells no data, and sends no analytics about how you use the app.

## Data that stays on your computer

The following stay in the `.config/noctalia` folder and the cache folder on your computer. Nutsty does not send them to its own server:

- The songs in your Music folder, settings, queue and local play history.
- Your YouTube Music (Google), Spotify and Tidal sign-ins. Nutsty uses them to talk to that service directly on your behalf.

Uninstalling Nutsty or deleting the `.config/noctalia` folder removes all of this.

## Data sent to Nutsty's server (only when you use friends or sync)

Friends, Listen Along, 24-hour notes, cassettes and syncing between your computers run through a small Nutsty server on Cloudflare (Cloudflare Workers and D1). It stores:

- **Identity**: a random user ID, your device's secret key, a display name with a tag number (for example `Shiraori#6180`), an avatar link (your Google picture if you signed in), when the account was created, and when it was last active.
- **Friends**: friend requests and your friends list.
- **Now playing**: the song, artist and playback position, so friends can see it and listen along.
- **24-hour notes**: the note and its attached song. Friends see a note for 24 hours. You can delete it at any time.
- **Messages to friends**: chat bubbles, reactions and song suggestions while listening together.
- **Cassettes**: the tape's title, songs, clips, pinned messages and letter. A tape not opened within 7 days goes back to its sender.
- **Sync**: playlists, liked songs, favorite playlists, plays and listening progress, so your computers match. Codes for linking a new device expire after 10 minutes.

Only friends who accepted your request see what you're playing, your notes and your cassettes. Anyone else can only find your display name with tag and your avatar.

Cloudflare processes this data as the infrastructure provider, under Cloudflare's privacy policy.

## Outside services

- **Online music, lyrics and album art** come from those services. They receive requests as if you opened their site, including your IP address and what you search for.
- **Tidal and Spotify** are used only when you sign in yourself, with your own account.
- **Update checks**: the version from GitHub asks GitHub whether a new version exists. The Microsoft Store version is updated by the Store.

## Keeping and deleting data

- Data on the server is kept until you ask for it to be deleted. Expired notes, returned cassettes and received messages are no longer shown to anyone.
- To delete all your data from Nutsty's server, open an issue at https://github.com/trancongduyhieu/Nutsty/issues with your display name and tag (no other personal details needed). It will be deleted within 30 days.

## Children

Nutsty is not aimed at children under 13 and does not knowingly collect children's data.

## Changes

When this policy changes, the date at the top changes, and CHANGELOG.md records the change.

## Contact

https://github.com/trancongduyhieu/Nutsty/issues
