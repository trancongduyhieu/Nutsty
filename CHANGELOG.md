# Changelog

Tất cả các tính năng mới và cải tiến của Nutsty được lưu trữ tại đây.

Số phiên bản có dạng `A.B.C`, ví dụ `1.2.0`:
- **C (số thứ 3)** tăng khi bản mới chỉ sửa lỗi và chỉnh nhỏ, không có tính năng mới. Ví dụ `2.1.0` lên `2.1.1`.
- **B (số thứ 2)** tăng khi có tính năng mới mà mọi thứ cũ vẫn dùng bình thường. Số thứ 3 về 0, ví dụ `2.1.3` lên `2.2.0`.
- **A (số đầu tiên)** tăng khi có thay đổi lớn buộc bạn làm lại gì đó hoặc dữ liệu, cài đặt của bản cũ không dùng được nữa. Hai số sau về 0, ví dụ `2.4.1` lên `3.0.0`.

## [Unreleased]

## [3.6.2] - 2026-12-22

### Changed
- **Nhập nhạc từ nhiều nguồn**. Ô nhập nhạc trong Thư viện giờ mang tên phù hợp với việc chuyển nhạc từ các nền tảng và tệp CSV.

### Fixed
- **Tìm đúng bài khi thu băng Mixtape**. Kết quả có cả bản nhạc và video âm nhạc, ưu tiên bản gốc phổ biến và tên nghệ sĩ khớp với từ khóa.
- **Chọn bài trên băng ổn định hơn**. Kết quả tìm kiếm đến muộn không còn thay thế kết quả mới. Trên Windows, hiệu ứng ghi tên bài dùng cách vẽ nhẹ hơn và tên bài có dấu được đọc đúng.
- **Thời lượng bài trên băng chính xác hơn**. Nutsty dùng thời lượng thật của bài khi tính chỗ trống trên hai mặt băng.
- **Phím cách hoạt động trở lại sau khi đóng chat Nghe Cùng**. Ô soạn thảo chỉ nhận bàn phím khi được mở, tránh gửi nhầm tin và giúp phím cách tiếp tục điều khiển nhạc.
- **Nút ba chấm trong danh sách phát tiếp theo**. Rê chuột lên nút để mở tùy chọn bài hát mà không còn nhấp nháy.

## [3.6.1] - 2026-12-21

### Fixed
- **Nghe Cùng mượt hơn**. Nutsty giữ nguyên tốc độ và cao độ, bỏ qua những sai lệch nhỏ và chỉ tua khi hai máy lệch rõ rệt.
- **Chọn bài một lần là đủ**. Khi người nghe chọn bài mới, Nutsty chờ chủ phòng xác nhận để tránh bài cũ bật lại.
- **Phát tiếp khi hết bài**. Thanh tiến độ dừng khi nhạc đã hết. Khi nghe cùng chủ phòng dùng phiên bản cũ, Nutsty có thể chuẩn bị các bài tiếp theo và phát tiếp nếu danh sách của phòng chưa được đồng bộ.
- **Trang chủ giữ nguyên khi đổi bài trong phòng**. Bạn có thể tiếp tục duyệt nhạc mà màn hình đang phát không tự mở lại.
- **Trạng thái online ổn định hơn**. Ảnh đại diện bạn bè ít bị mất chấm xanh khi mạng chậm.
- **Đăng nhập ổn định hơn**. Nutsty tránh tạo thêm tài khoản khi nhiều tiến trình cùng khôi phục thông tin đăng nhập.

## [3.6.0] - 2026-12-21

### Added
- **Chuyển danh sách phát từ nhiều nơi về Nutsty**. Ngoài Spotify, giờ bạn dán được link danh sách phát, album hoặc bài hát từ Apple Music, SoundCloud, YouTube, YouTube Music, Deezer và TIDAL. Bài từ YouTube và bài SoundCloud nghe được đầy đủ sẽ phát thẳng từ nơi đó. Các bài còn lại được tìm trên YouTube Music, ưu tiên đúng bản gốc thay vì bản remix hay bản live.
- **Nhập từ file CSV**. Bấm “Chọn file CSV” để nhập danh sách đã xuất từ Exportify, TuneMyMusic hoặc app Nhạc của Apple. File chữ mỗi dòng ghi “Ca sĩ - Tên bài” cũng dùng được.
- **Link TIDAL dùng tài khoản trong Cài đặt**. Nếu bạn chưa đăng nhập TIDAL, Nutsty sẽ nhắc bạn đăng nhập trước.
- **Bé Nutsty bê thùng chào khi chuyển xong**. Bé ló lên ở mép hộp thoại khi danh sách đã về tới Thư viện. Bấm vào bé để bé lắc lư.

### Changed
- **Màn hình chuyển giao mới**. Bạn thấy ảnh bìa và tên danh sách đang chuyển, cùng một dãy bài cuộn dần để biết bài nào xong, bài nào đang tìm. Khi xong, Nutsty cho biết bao nhiêu bài đã về, bài nào không tìm được, và có nút mở ngay danh sách vừa nhập.
- **Nghe Cùng phát đúng bài SoundCloud**. Khi chủ phòng phát một bài SoundCloud, người nghe cùng nghe đúng bài đó.

### Fixed
- **Lặp bài hát từ đầu khi phát hết**. Bài hát tiếp tục được phát lại khi bạn bật lặp một bài, kể cả khi thu ứng dụng xuống khay hệ thống.
- **Nghe Cùng giữ nguyên tốc độ và cao độ**. Khi hai máy lệch nhau một chút, Nutsty để nhạc tiếp tục phát tự nhiên. Nếu lệch rõ rệt, ứng dụng tua về vị trí gần với chủ phòng.
- **Cả phòng Nghe Cùng dùng chung hàng đợi**. Khi người nghe được phép chọn bài và mở một danh sách phát mới, chủ phòng nhận danh sách đó và phát tiếp những bài còn lại. Mọi người cùng phòng đều nghe theo hàng đợi mới.
- **Chuyển danh sách Spotify đầy đủ hơn**. Nutsty nhận biết khi bản xem trước chỉ có một phần danh sách và lấy đủ bài khi nguồn cho phép.

## [3.5.1] - 2026-12-14

### Fixed
- **Đổi biểu tượng ứng dụng áp dụng ngay lên Desktop, Start Menu và Taskbar trên Windows**: Khi chọn một biểu tượng mới trong Cài đặt → Giao diện (kể cả linh vật tự pha màu hoặc không nền), lối tắt trên Desktop, mục Nutsty trong Start Menu và biểu tượng ứng dụng đang mở trên thanh Taskbar đều đổi theo ngay từ lần bấm đầu tiên thay vì bị giữ biểu tượng cũ hoặc chậm một nhịp.
- **Chữ kiểu Lời nổi gợn nước và Phối cảnh không còn dính vào nhau**: Sửa lỗi đo khoảng cách chữ khi vừa nạp phông khiến các từ trong kiểu gợn nước đôi lúc bị đè sát vào nhau.

## [3.5.0] - 2026-12-14

### Added
- **Lời nổi xếp tầng**. Chọn mẫu 9 để từng từ hiện lần lượt từ trên xuống theo nhạc. Chữ uốn cong nhẹ, các từ đã hiện vẫn đứng yên khi từ tiếp theo xuất hiện. Phần hát bè trong ngoặc lướt vào bằng chữ nghiêng màu cam đào.
- **Tùy chỉnh phông chữ**. Chọn phông riêng cho tiêu đề, tiêu đề phụ và phần chữ còn lại. Bạn có thể xem thử ngay trên những bài vừa nghe, với ba phông mới hỗ trợ tiếng Việt là Be Vietnam Pro, Lora và Nunito.
- **Linh vật ngồi trên loa**. Trong Cài đặt, bé Nutsty đung đưa chân trên chiếc loa gỗ. Màng loa nảy theo tiếng trầm của bài đang phát và đứng yên khi bạn tạm dừng.
- **Lời nổi phối cảnh**. Chọn mẫu 10 để chữ in hoa, xen kẽ nét đặc và nét viền, nằm trên một mặt phẳng nghiêng. Kéo lời sang trái, giữa hoặc phải màn hình thì hướng nghiêng đổi theo. Trong lúc chờ câu mới, các từ nhấp nhô như sóng.
- **Lời nổi gợn nước**. Chọn mẫu 11 để một dải nước chảy từ trên xuống qua chữ, kèm những vệt mưa mảnh. Màu chữ lấy từ hình nền của bạn.
- **Biểu tượng Đất nặn**. Thêm một kiểu biểu tượng Nutsty thứ sáu: ba vạch nặn bằng đất sét cam trên nền hồng.
- **Tự chọn màu nền cho linh vật**. Trong Cài đặt → Giao diện → Biểu tượng ứng dụng, ô cầu vồng mở ba thanh Sắc màu, Độ đậm, Độ sáng và ô mã màu để bạn pha bất kỳ màu nào. Biểu tượng lớn bên trái đổi ngay khi bạn kéo, và chỉ được dùng khi bạn bấm “Áp dụng màu”.
- **Linh vật không màu nền**. Chọn ô ca-rô để biểu tượng chỉ còn hình linh vật, không có khung vuông phía sau.
- **Chọn nhanh vị trí lời bài hát**. Bạn có thể đặt lời bên trái, ở giữa hoặc bên phải màn hình. Bạn vẫn có thể kéo lời đến vị trí tùy ý hoặc chọn “Mặc định” để đặt lại.

### Changed
- **Cài đặt có thanh bên**. Bạn có thể chuyển giữa sáu mục trong cùng một cửa sổ. Phần chọn biểu tượng và phông chữ chỉ mở rộng khi bạn bấm vào.
- **Chọn biểu tượng ngay trong mục Giao diện**. Bấm vào một kiểu biểu tượng hoặc ô màu có sẵn để dùng ngay. Khi tự pha màu cho linh vật, bạn có thể xem thử trước khi bấm “Áp dụng màu”.
- **Biểu tượng trên tai thỏ phản hồi khi rê chuột và bấm**. Đĩa vinyl xoay ở nút Thư viện, các thanh chỉnh âm trượt ở nút Cài đặt và chuông rung khi có thông báo mới. Nút Tải xuống hiện tiến độ ngay dưới mũi tên rồi chuyển thành dấu tích khi tải xong.
- **Biểu tượng mới**. Nutsty giờ dùng biểu tượng viền trắng mảnh với ba vạch sóng nhạc trên thanh tác vụ, khay hệ thống, menu Start và Microsoft Store, thay cho đĩa than vàng cũ.
- **Chữ giao diện dùng font Inter trên cả Linux và Windows**. Chữ trông giống nhau trên mọi máy, và Inter đi kèm Nutsty nên máy chưa cài font này vẫn hiển thị đúng.
- **Bản Windows nhẹ hơn khoảng 30 MB**. Bộ cài không còn chứa những tệp Windows không dùng tới.
- **Xem thử các kiểu Lời nổi ngay trong Cài đặt**. Rê chuột qua tên từng kiểu để xem lời bài đang phát trên hình nền của bạn. Nếu chưa có lời để hiển thị, Nutsty dùng một đoạn lời mẫu. Chỉ khi bạn bấm chọn, kiểu mới được áp dụng.
- **Đổi bài nhanh hơn khi Nghe Cùng**. Khi biết bài tiếp theo trong hàng đợi của chủ phòng, Nutsty tải trước khoảng 12 giây đầu để bạn ít phải chờ hơn khi mạng yếu.
- **Vào lại phòng nhanh hơn**. Khi bạn quay lại, Nutsty cập nhật ngay bài và vị trí chủ phòng đang nghe để bạn bắt nhịp sớm hơn.
- **Nghe cùng nhau ít bị lệch nhịp hơn**. Khi hai bên chỉ lệch nhau một chút, Nutsty tăng hoặc giảm nhẹ tốc độ phát trong chốc lát để nhạc khớp lại mà không phải tua đột ngột.

### Fixed
- **Kéo thanh màu ổn định hơn**. Khi bạn chỉnh sắc màu, độ đậm hoặc độ sáng của nền linh vật, hai thanh còn lại giữ nguyên vị trí.
- **Ảnh đại diện không còn hiện mãi sau khi bạn bè mất kết nối**. Nếu một người đóng ứng dụng đột ngột hoặc mất mạng, Nutsty sẽ tự gỡ ảnh của họ khỏi danh sách người đang Nghe Cùng sau một lúc.
- **Tua liên tục không còn bị kéo về vị trí cũ**. Khi bạn tua nhiều lần liên tiếp, Nutsty ưu tiên vị trí cuối cùng bạn chọn và bỏ qua các lệnh tua cũ đến muộn.

## [3.4.3] - 2026-12-13

### Added
- **Gửi lời nhắn sau khi nghe hết băng**. Lần đầu nghe hết một cuộn Mixtape, bạn có thể viết một câu trên mẩu giấy và bấm Enter để gửi lại cho người tặng.

### Changed
- **Bóc màng sau bài đầu tiên**. Nghe hết một bài là bạn có thể tua và chọn bài. Người tặng chỉ nhận tin khi bạn nghe đến hết cuộn.
- **Bìa băng dễ đọc hơn**. Tên bài rõ hơn, bài đang nghe được tô nhẹ và cuộn băng vẫn nhích khi đang tải ở chế độ nhẹ.

### Fixed
- **Phòng Mixtape nhớ chỗ bạn dừng**. Cất băng hoặc mở lại Nutsty vẫn nghe tiếp đúng bài, đúng đoạn. Những cuộn đã cất vẫn nằm trong hộp giày, và bạn có thể mở hộp bằng bàn phím.
- **Thao tác trong phòng Mixtape không mở nhầm ghi chú**. Nếu cuộn đang nghe rời khỏi kệ, phòng đưa bạn về kệ và báo lý do.

## [3.4.2] - 2026-12-12

### Fixed
- **Nghe được cuộn băng bạn bè gửi**: Bài trong băng giờ phát có tiếng, kể cả bài người gửi lấy từ thư viện nhạc trong máy họ. Trước đây những bài này phát im lặng rồi băng tự nhảy bài.
- **Phím cách điều khiển cuộn băng**: Khi đang ở phòng Mixtape, phím cách và các phím mũi tên tạm dừng, phát tiếp và tua cuộn băng, không còn phát nhạc ở thanh phát nhạc bên dưới nữa.
- **Băng không còn tự nhảy bài giữa chừng**: Bấm phát hay tạm dừng nhiều lần lúc cuộn băng đang tải không còn làm thanh tiến độ đứng yên rồi tự nhảy sang bài kế sau vài chục giây.
- **Chuyển bài trong băng nhanh hơn**: Bấm vào bài nào trên bìa băng là nghe được bài đó sau chưa đến một giây, vì Nutsty chuẩn bị sẵn cả cuộn ngay khi bạn bắt đầu nghe.
- **Đúng băng, đúng bài khi quay lại phòng**: Ra khỏi phòng rồi quay lại, kể cả khi vừa nhận thêm băng mới, cuộn băng trên bàn vẫn là cuộn bạn đang nghe, đúng bài và đúng thời gian, và tự phát tiếp từ chỗ đã dừng.

## [3.4.1] - 2026-12-11

### Added
- **Bật/tắt cuộn băng Mixtape ở tai thỏ**: Trong Cài đặt → Tai thỏ có thêm công tắc để tắt cuộn băng thò thụt từ mép dưới tai thỏ khi bạn muốn giữ tai thỏ gọn gàng. Khi tắt, bạn vẫn mở kệ băng Mixtape bình thường từ trang Hồ sơ hoặc từ ghi chú của bạn bè.

### Changed
- **Kiểm tra cập nhật mới nhất mỗi lần mở ứng dụng**: Bỏ bộ nhớ đệm 6 tiếng cũ nên mỗi khi mở Nutsty, ứng dụng luôn kiểm tra trực tiếp bản mới nhất ngay lập tức thay vì chờ hết hạn đệm.

### Fixed
- **Gửi và nhận Mixtape giữa bạn bè**: Sửa lỗi gửi cuộn băng báo không gửi được và lỗi hộp thư không lấy được băng bạn bè gửi tới trên cả Windows và Linux.

## [3.4.0] - 2026-12-11

### Added
- **Điều khiển bằng nút trên tai nghe và phím media**: Bấm nút trên tai nghe có dây hay Bluetooth, hoặc phím phát, bài tiếp, bài trước trên bàn phím, thì Nutsty phát, tạm dừng hay đổi bài ngay, kể cả khi cửa sổ đang ẩn, giống Spotify. Trên Windows, Nutsty hiện tên bài, ca sĩ và ảnh bìa trong bảng điều khiển nhạc cạnh nút âm lượng. Trên Linux, Nutsty hiện trong ô điều khiển nhạc của thanh trạng thái và nghe lệnh từ `playerctl`. Đang nghe cùng bạn bè thì nút tai nghe tuân theo quyền điều khiển của chủ phòng như nút trên màn hình.
- **Góc phòng Mixtape, tặng bạn bè một cuộn băng**: Thu 5 đến 10 bài vào một cuộn băng cát-xét, cắt đúng đoạn muốn nghe, ghim một câu nhắn vào giây nào đó, viết thư tay kèm theo rồi gửi cho bạn. Bạn nhận băng trên kệ gỗ trong căn phòng riêng, nghe lần đầu theo đúng thứ tự người gửi xếp. Rê chuột vào mép dưới tai thỏ thì một cuộn băng trượt ra kèm dòng chữ viết tay; khi có quà, băng ló ra sẵn và ghi tên người gửi. Bấm "Tặng băng" trong ghi chú của bạn bè hoặc mở kệ từ trang cá nhân. Lần đầu vào phòng, Nutsty tải thêm khoảng 9,6 MB hình ảnh của căn phòng, chỉ một lần.
- **Viết ghi chú ngay trong tai thỏ**: Bấm "Thêm ghi chú" thì tai thỏ nở ra thành một hàng: ảnh của bạn, câu ghi chú chữ to, bài đang phát gắn sẵn và nút "Đăng". Bấm vào tên bài để đổi bài: ô tìm kiếm của tai thỏ mở ra, chỉ hiện bài hát, chọn một bài là gắn vào rồi quay lại câu đang viết; nút ‹ hoặc Esc để quay lại mà không đổi. Bấm dấu × để đăng không kèm bài. Còn 12 ký tự là chạm giới hạn 60 thì hiện bộ đếm, vượt thì chuyển đỏ và chưa cho đăng. Enter để đăng, bấm ra ngoài thì đóng nhưng vẫn giữ bản nháp.

### Changed
- **Cửa sổ xem ghi chú của bạn và bạn bè mới**: Bỏ kiểu bong bóng xám và lặp ảnh đại diện 2 lần, thay bằng nền loang màu mờ trầm lấy sắc từ chính ảnh bìa bài hát (hoặc ảnh đại diện khi bạn bè chưa đăng ghi chú) và chiều cao tự ôm sát nội dung. Bìa đĩa giữ nguyên vẹn khi nghỉ, rê chuột vào mới hiện nút phát/tạm dừng; nút "Thay ghi chú" có ô biểu tượng màu nhấn đồng tâm, còn nút xóa mở rộng thành "Xác nhận xóa?" với đường viền chạy bao quanh 4 góc bo đếm ngược 3 giây.
- **Dải ghi chú bạn bè thoáng hơn và tự cân đều chiều ngang**: Bỏ hẳn khung bong bóng bao quanh để câu ghi chú (đủ cặp ngoặc kép “...”) và tem bìa đĩa nhỏ ở góc ảnh đại diện nổi thẳng lên nền, bấm trực tiếp vào bìa đĩa để phát nhanh bài đó. Nút "Thêm bạn" được ghim cố định ở mép trái nên luôn bấm được ngay dù có hơn 100 bạn bè. Bạn có ghi chú chiếm phần rộng hơn bạn chưa có ghi chú, cả dải tự giãn đều đầy chiều ngang khi ít bạn và tự chuyển sang cuộn ngang mượt mà khi danh sách dài hoặc khi mở panel bên cạnh. Viền xanh ngọc quanh ảnh đại diện phân biệt rõ bạn đang trực tuyến và bạn đang bật nhạc (hiện kèm tên bài đang nghe để vào Nghe Cùng nhanh hơn).
- **Khu Thư viện mới kiểu dòng thời gian**: Mục Yêu thích, Đã tải và trang từng danh sách phát giờ có chung cột bên trái để chuyển qua lại giữa các danh sách chỉ bằng một cú bấm; khi mở panel bên cạnh, cột trái tự thu gọn thành một dải chuyển tab đồng nhất trên đầu trang mà không làm cắt tiêu đề hay ẩn nút sắp xếp. Bài hát được chia thành từng nhóm theo ngày thêm (Hôm nay, Hôm qua, 7 ngày qua, từng tháng), chữ cái A–Z hoặc nghệ sĩ; rê chuột lên tiêu đề nhóm để phát riêng nhóm đó, hoặc bấm vào mốc thời gian / chữ cái ở cột trái để nhảy thẳng tới. Hàng nút điều khiển gom gọn một hàng: nút Phát là khối màu nhấn duy nhất, đi kèm nút trộn bài, đổi kiểu sắp xếp, ô tìm ngay trong danh sách (gõ không dấu cũng khớp, Ctrl+F để mở nhanh) và chế độ chọn nhiều bài với thanh thao tác mới có bộ đếm cuộn số. Cạnh số bài và tổng thời lượng có thêm một câu nhỏ quy thời lượng ra khoảnh khắc đời thường, như "vừa một cốc trà sữa" hay "đủ cho cả buổi chiều". Chuyển qua lại giữa các mục Thư viện và danh sách phát dài cũng mượt hơn hẳn, không còn khựng.
- **Hết các ô màu nâu đục trên nền tối**: Với màu nhấn ấm như màu mật ong, các nút, nhãn và ô biểu tượng tô màu nhạt trên nền đen trông thành màu nâu bẩn. Giờ ô biểu tượng nhỏ (trong tai thỏ, thư viện, cửa sổ thêm vào playlist, chuyển nhạc từ Spotify) tô đặc màu nhấn với biểu tượng màu tối. Nhãn, nút phụ, phím tắt và ô nhập chữ chỉ còn viền mảnh, viền sáng màu nhấn khi rê chuột. Các nút gạt chọn như "Bộ chỉnh âm / Tốc độ" hay "Danh sách phát / Yêu thích / Đã tải" tô đặc mục đang chọn với chữ tối, và công tắc trong Cài đặt khi tắt chỉ còn viền mảnh.
- **Thanh âm lượng mới nằm ngay trong thanh phát**: Rê chuột vào loa và để yên một chút thì một thanh trượt mảnh trượt ra bên trái loa trong khoảng nửa giây, phần tên bài nhường chỗ, còn loa đứng yên dưới con trỏ. Lia chuột ngang qua thanh phát thì không mở, nên thanh phát không còn co giãn lung tung. Rời chuột đi thì thanh trượt thu lại nhanh hơn lúc mở. Ở chế độ nhẹ, thanh mở và thu gần như ngay lập tức. Nút kéo là một vạch đứng nhỏ như cần gạt bàn trộn âm, chỉ hiện khi rê vào thanh. Bấm vào một chỗ thì mức âm lượng trượt mềm tới đó, kéo thì bám theo tay, kéo quá đầu thì thanh giãn nhẹ rồi bật lại. Loa tự cho biết to nhỏ bằng 1, 2 hay 3 vòng sóng. Bấm loa để tắt tiếng; lúc tắt tiếng còn một vạch mờ ở mức cũ, bấm lại là về đúng chỗ đó. Lăn chuột chỉnh 5 một nấc, giữ Shift để chỉnh từng 1. Chỉnh bằng phím mũi tên lên xuống thì thanh tự hé ra một giây kèm con số. Ô âm lượng dọc bật lên như trước đã được bỏ.

### Fixed
- **Ghi chú chỉ đính kèm nhạc, phát tiếp sau khi tạm dừng và hiển thị ngay khi mở app**: Đăng ghi chú chỉ có bài hát (không viết chữ) giờ giữ nguyên ổn định, không còn nhấp nháy biến mất rồi mới hiện lại. Bấm tạm dừng rồi bấm lại vào ảnh bìa trên ghi chú sẽ phát tiếp đúng đoạn đang nghe thay vì quay về đầu bài; khi vừa khởi động lại Nutsty, ghi chú của bạn cũng hiện ngay cùng danh sách bạn bè thay vì phải chờ gần 20 giây.
- **Mép trên đầu danh sách Thư viện không còn bị làm mờ nhầm**: Khi chuyển qua lại giữa Yêu thích, Đã tải hay mở một danh sách phát, vùng tiêu đề ở đầu trang luôn giữ nguyên độ rõ ngay khi chưa cuộn xuống.
- **Chuyển bài đúng theo khu vực và thứ tự đang xem**: Bấm một bài trong Yêu thích, Đã tải, kết quả tìm nhanh trong Thư viện hay một mục ở Trang chủ rồi bấm bài tiếp theo giờ đi tiếp đúng trong danh sách đó, không còn nhảy sang bài ở danh sách cũ hoặc tự mở radio khác. Đổi kiểu sắp xếp trong Thư viện hay kéo đổi thứ tự bài trong danh sách phát đang nghe cũng cập nhật ngay bài tiếp theo trong khi vẫn giữ các bài bạn tự xếp vào "Sắp phát". Nút xóa khi chọn nhiều giờ bỏ thích được các bài trong Yêu thích và xóa gọn các bài Đã tải kèm thông báo xác nhận; nhóm chữ cái D và Đ cũng không còn bị tách làm đôi.
- **Thời lượng bài đã thích và tìm kiếm trong Thư viện**: Bài đã thích từng lưu thiếu thời lượng giờ tự lấy từ bản đã tải nếu có, hoặc tự điền lại sau lần phát đầu tiên mà vẫn giữ nguyên ngày thích. Khi gõ tiếng Việt kiểu Telex vào ô tìm kiếm trong Thư viện, dòng chữ gợi ý không còn đè lên chữ đang gõ dở, và thông báo "Không có bài nào khớp" đã nằm ngay chính giữa.
- **Âm lượng hiển thị sai sau khi mở lại app**: Nếu bạn đã chỉnh âm lượng (ví dụ 50) rồi mở lại app, thanh âm lượng giờ hiện đúng mức đang phát thay vì luôn hiện 100.
- **Lối tắt Nutsty trên Windows báo "đã bị xóa"**: Giải nén bản mới sang thư mục khác rồi xóa thư mục cũ thì lối tắt "Nutsty" trong Start Menu và trên Desktop vẫn trỏ vào bản cũ đã nằm trong Thùng Rác. Giờ chỉ cần mở Nutsty.exe mới một lần, Nutsty tự sửa các lối tắt đó cho đúng, và tạo lối tắt trong Start Menu nếu chưa có. File zip có thêm tệp "DOC_TRUOC_Read_first.txt" nhắc giải nén hết rồi mới chạy, để không gặp lỗi thiếu tệp trong thư mục "_internal".
- **Kéo bài từ playlist lên tai thỏ**: Bài hát trong playlist, kết quả tìm kiếm và album giờ kéo lên tai thỏ được để thêm vào "Sắp phát", giống như ở mục Đã tải. Bấm để phát và chuột phải để mở menu vẫn như cũ.
- **Lời chào trên trang chủ thừa dấu**: Câu chào kết thúc bằng dấu hỏi giờ chèn tên vào trước dấu, thành "Dậy chưa hay còn nướng tiếp, Shiraori?" thay vì "Dậy chưa hay còn nướng tiếp?, Shiraori".

## [3.3.1] - 2026-12-04

### Changed
- **Bản Windows nhẹ hơn hẳn**: file zip tải về chỉ còn khoảng một nửa so với trước, vì bỏ các tệp bị chép hai lần và những phần của Qt mà Nutsty không dùng tới. Ứng dụng chạy y như cũ.

## [3.3.0] - 2026-12-04

### Added
- **Nutsty cho Linux dạng AppImage**: Mỗi bản phát hành giờ có thêm file `Nutsty-x86_64.AppImage`. Tải về, cho phép chạy (chuột phải, Thuộc tính, hoặc `chmod +x`) rồi mở là dùng được trên hầu hết các bản Linux, không cần tự cài Quickshell, mpv, yt-dlp hay Python vì mọi thứ đã có sẵn bên trong. Bài hát, playlist và cài đặt vẫn nằm ở chỗ cũ trong máy bạn. Cập nhật trong app vẫn chỉ tải phần nhỏ thay đổi như trước; chỉ khi bản mới cần bộ chạy mới thì Nutsty mới tải nguyên file AppImage và tự thay vào chỗ cũ. Bật "Khởi động cùng máy" khi dùng AppImage thì Nutsty mở đúng file AppImage đó. Bản nén `Nutsty_Linux.tar.gz` vẫn có cho ai thích cài kiểu cũ.
- **Tab Ứng dụng trong Cài đặt**: Phiên bản và cập nhật, "Điểm mới", "Ủng hộ Nutsty", "Khi đóng cửa sổ" và "Khởi động cùng máy" giờ nằm chung một tab riêng ở cuối, không còn chìm dưới đáy tab Giao diện. Tab Giao diện chỉ còn những gì bạn nhìn thấy. Dòng giải thích của "Khi đóng cửa sổ" giờ xuống dòng thay vì bị cắt.
- **Mời Nutsty ly trà sữa**: Sau khoảng 5 tiếng nghe nhạc, Nutsty hỏi nhẹ một lần, đúng lúc màn hình đang rảnh. Linh vật đứng trong ô màu mật ong, chìa ly trà sữa ra mời bạn, rê chuột lên nút "Mời một ly" thì bé nghiêng người mời thêm. Bấm vào là hiện mã VietQR, quét bằng app ngân hàng nào cũng được. Có thể tặng sao trên GitHub thay vì mời trà sữa. Bấm "Nuh uh không phải lúc này!" thì 30 ngày nữa mới hỏi lại, hỏi tối đa hai lần, bấm "Xong, cảm ơn nha!" thì không bao giờ hỏi nữa. Muốn ủng hộ lúc nào cũng được: vào Cài đặt, tab Ứng dụng, mục "Ủng hộ Nutsty" có nút "Mời Nutsty ly trà sữa" mở lại bảng này và nút "Tặng sao GitHub".
- **Trang chào mừng lần đầu**: Lần đầu mở Nutsty, bạn sẽ gặp linh vật của app, cô bé đội vương miện lệch, đứng trước một đĩa than đang quay. Chữ Nutsty bật lên từng chữ rồi được đội một chiếc vương miện lệch y như của bé. Bé chào bạn bằng vài câu tinh nghịch, mỗi lần mở một kiểu. Rê chuột thì cảnh nghiêng theo. Rê lên nút "Quẩy thôi" thì vương miện trên chữ Nutsty nghiêng thêm như sắp rớt và đĩa quay nhanh hơn. Bấm "Quẩy thôi" (hoặc nhấn Enter) thì đĩa quay vụt lên, một tấm rèm màu mật ong quét qua và mở ra bước nối nhạc. Ở chế độ nhẹ, mọi thứ hiện sẵn và đứng yên. Người đã dùng Nutsty rồi vẫn vào thẳng màn nhận thẻ.
- **Nối nhạc ngay từ lần đầu mở app**: Sau lời chào, Nutsty hỏi "Nhạc của bạn đang ở đâu?" và bày ra Spotify, YouTube Music, Tidal cạnh nhau. Nối cái nào cũng được, bao nhiêu cái cũng được. Mỗi ô tự báo đang chờ trình duyệt, đã nối hay cần thử lại. Nối Spotify xong, playlist của bạn hiện ra như một thùng đĩa than, kèm Bài hát đã thích. Đĩa ló ra khỏi bìa là sẽ đem về, mặc định ló hết. Bấm vào bìa nào thì đĩa trượt vào trong. Bấm "Đồng bộ" thì các đĩa quay trong lúc nhạc đang về. Lỡ quên bấm thì lúc đi tiếp Nutsty vẫn đồng bộ những cái đang chọn. Nhạc về dần trong lúc bạn đi tiếp. Đăng nhập YouTube Music thì tên và ảnh Google lên sẵn thẻ ở bước sau. Tidal hiện mã ngay trong ô để bạn đối chiếu trên trình duyệt. Không xài cái nào thì bấm "Để sau" (hoặc Esc), sau này vào Cài đặt nối vẫn được.
- **In thẻ người nghe ngay trước mắt**: Sau bước nối nhạc, Nutsty hỏi "Khoan, bạn là ai đã?" và đưa ra chiếc thẻ vàng của bạn, nghiêng theo chuột. Không có ô nhập nào: cứ gõ là từng chữ dập thẳng lên thẻ, thẻ khẽ nhún dưới mỗi chữ, gõ tiếng Việt có dấu cũng hiện ngay. Bấm vào ảnh trên thẻ (hoặc "Chọn từ máy") để đổi ảnh, hoặc dùng ảnh Google hay chữ cái đầu tên. Bấm "In thẻ cho tui" (hoặc Enter) thì một vệt ánh kim quét qua mặt thẻ, rồi thẻ lướt vào giữa màn hình và màn nhận thẻ bung pháo giấy ngay trên chính chiếc thẻ đó, không cắt cảnh. "Để sau" (hoặc Esc) thì giữ tên cũ. Ảnh chọn từ máy chỉ hiện trên máy này. Thẻ người nghe không có ảnh giờ in chữ cái đầu màu vàng nhạt trên nền mực thay cho vòng tròn xanh.
- **Làm quen với tai thỏ ngay trên app**: Thẻ người nghe bay vào avatar xong, tai thỏ sáng lên và một bong bóng nhỏ treo ngay dưới nó chỉ bạn ba việc, làm thật thì tự qua bước: kéo một bài hay playlist lên tai thỏ (đang có nhạc thì nó xếp ngay sau bài này, chưa có thì phát luôn), bấm chồng bìa "Sắp phát" để xem và giữ kéo đổi thứ tự (nếu Sắp phát còn trống, bong bóng nhắc kéo thêm một bài trước), rồi nhấn Ctrl+K để tìm bài ngay trong tai thỏ. Việc nào bạn làm trước thì được tính luôn. Khi bạn đang kéo hay đang mở danh sách, bong bóng tạm né đi. Bước nào chưa làm được thì một lúc sau có "Bỏ qua bước này"; "Bỏ qua" (hoặc Esc) tắt hẳn. Chỉ hiện một lần với người mới, và không hiện nếu bạn tắt tai thỏ.
- **Linh vật báo bản mới**: Khi có bản cập nhật, cô bé đội vương miện lệch ôm hộp quà nhảy lên trong bảng cập nhật, ngón tay chọc đúng vào vòng chữ số phiên bản làm nó quay vụt một vòng và sáng lên, rồi đứng nhún nhẹ chờ bạn bấm. Số phiên bản và lời nhắc lùi xuống ngay dưới để vẫn đọc rõ. Bấm cập nhật thì cô bé khều vòng chữ cho chạy, vòng đứng nguyên ở góc và quay nhanh hay chậm theo đúng tốc độ tải, mạng nhanh thì quay vù vù, mạng chậm thì lững thững. Di chuột lên cô bé thì cô nhún cao hơn, bấm vào thì cô nhảy lên khều vòng chữ một cái. Cô bé ở lại suốt lúc tải, và không còn vòng chữ nào ở góc dưới đè lên chữ. Tải xong thì cô bé trao quà xong, đổi sang nháy mắt giơ ngón cái và nảy nhẹ một cái; mở bảng cập nhật khi đang dùng bản mới nhất cũng gặp cô bé giơ ngón cái. Ở chế độ nhẹ, cô bé đứng yên.
- **Trang Thống kê so với kỳ trước**: Dưới tổng thời gian nghe có thêm một dòng như "65% so với tháng 11", kèm mũi tên lên hoặc xuống, hay "Gần bằng tháng 11" khi chênh nhau chưa tới 3%. Tháng hoặc năm đang diễn ra được so với kỳ trước tính đến cùng ngày đó ("tính đến thời điểm này"), nên đầu tháng không bị trông như nghe ít hẳn đi. Nếu kỳ trước bạn nghe chưa tới 10 phút thì dòng này không hiện.
- **Thẻ "Bài bạn nghe mãi không chán"**: Bài bạn bật nhiều lần nhất trong cùng một ngày (từ 3 lần trở lên), kèm ngày đó và số lần. Bấm vào để phát lại.
- **Thẻ "Nhạc mới bạn tìm thấy"**: Có bao nhiêu bài bạn nghe lần đầu trong tháng hoặc năm này, chúng chiếm bao nhiêu phần trăm thời gian nghe và bài mới nào bạn nghe nhiều nhất. Mở thẻ ra để xem 10 bài mới hàng đầu. Thẻ ẩn đi ở tháng đầu tiên bạn dùng Nutsty, vì lúc đó bài nào cũng mới.
- **Thẻ "Thói quen nghe"**: Số ngày có nghe trên số ngày đã qua, trung bình mỗi ngày nghe bao lâu, chuỗi ngày liên tiếp dài nhất, lần nghe liền mạch dài nhất kèm lúc bắt đầu, và ngày bạn nghe nhiều nhất.

### Changed
- **Chỉnh độ lệch lời bài hát dễ hiểu hơn**: Ô độ lệch cạnh lời bài hát giờ ghi "Trễ 2.1s" hoặc "Sớm 2.1s" thay vì "+2.1s" hay "-2.1s", nên nhìn là biết lời đang chạy chậm hay nhanh hơn nhạc. Nút + giờ đưa lời lên sớm hơn, nút - lùi lời lại muộn hơn, các con số trong bảng tinh chỉnh cũng theo cách này. Độ lệch bạn đã chỉnh cho từng bài vẫn giữ nguyên.
- **Lời bài hát trên tai thỏ hiện tên bài lúc chưa có lời**: Trước dòng lời đầu tiên và trong những đoạn nhạc dạo dài, tai thỏ hiện tên bài hát thay cho ba dấu chấm. Khi chuyển bài, tai thỏ đổi ngay sang tên bài mới trong lúc chờ tải lời, không còn thu lại rồi bung ra. Nếu bài mới không có lời thì tai thỏ mới thu lại.
- **Tai thỏ nghỉ khi cửa sổ ẩn**: Khi Nutsty chạy ẩn, dòng lời trên tai thỏ đứng yên và chữ dài thôi cuộn ngang, đến khi mở lại cửa sổ mới chạy tiếp theo bài hát.
- **Tên dài trên trang Thống kê không bị cắt nữa**: Tên bài, tên nghệ sĩ và thể loại dài giờ xuống dòng cho đủ thay vì bị cắt bằng dấu "...".

### Fixed
- **Người mới cài không bị coi là người cũ nữa**: Trước đây vài giây sau khi mở, Nutsty tự lưu cài đặt, nên lúc quyết định có hiện màn chào hay không thì người mới cài trông như đã dùng app rồi: bỏ qua linh vật và bước nối nhạc, vào thẳng màn nhận thẻ, xong còn bật bảng "Có gì mới". Giờ người mới cài đi đủ từ đầu và không thấy bảng "Có gì mới" nữa.
- **Vào phòng Nghe Cùng không còn bị tua lùi**: Lúc mới vào nghe cùng, bài hát đã chạy đúng đoạn chủ phòng đang nghe nhưng ngay sau đó bị kéo lùi lại vài giây, kèm thông báo "... đã tua đến ...". Giờ bài hát chạy tiếp liền mạch từ chỗ đã vào, các lệnh tua và tạm dừng của chủ phòng cũng được bù thời gian truyền qua mạng. Thông báo "đã bật quyền điều khiển chung" chỉ hiện khi chủ phòng thật sự đổi quyền, không hiện lại mỗi lần vào phòng.
- **Bài không phát được thì tự chuyển sang bài tiếp theo**: Gặp bài YouTube đã bị gỡ hoặc không mở được, Nutsty báo "Không phát được bài này" rồi chuyển sang bài kế sau khoảng 10 giây, thay vì đứng im mãi ở bài đó. Nếu nhiều bài liền nhau đều không mở được thì Nutsty dừng lại sau 3 bài, không chuyển bài vòng vòng. Khi đang Nghe Cùng với tư cách khách, Nutsty chờ chủ phòng chuyển bài.
- **Chỉnh độ lệch lời bài hát có tác dụng cả ở panel Mochy**: Nút chỉnh lời sớm hay muộn giờ áp dụng cho cả tab Lời bài hát ở panel bên cạnh, giống trang Now Playing, lời trên tai thỏ và lời trên desktop.
- **Lời bài hát không còn đè lên tai thỏ khi kéo bài vào**: Lúc kéo bài hát hay danh sách phát lên tai thỏ, và lúc tai thỏ báo "Đã thêm vào Sắp phát" kèm nút Hoàn tác, dòng lời tạm ẩn đi thay vì chồng chữ lên thông báo.
- **Màu ảnh bìa không còn tràn ra ngoài tai thỏ khi kéo bài vào**: Lúc kéo bài hát hay danh sách phát lên tai thỏ, màu ảnh bìa nhuộm bên trong giờ nằm gọn trong đúng hình tai thỏ, không còn loang thành một khối vuông ra ngoài mép.
- **Tai thỏ vẫn nhún theo nhịp khi bật lời bài hát**: Trước đây bật lời bài hát dưới tai thỏ thì tai thỏ đứng im, không còn nhún theo tiếng trống và lóe sáng theo nhịp. Giờ hiệu ứng vẫn chạy bên dưới dòng lời, còn dòng lời đứng yên không rung theo.
- **Kéo bài lên tai thỏ bay vào mượt hơn**: Khi thả bài hát, danh sách phát hay album lên tai thỏ, ảnh bìa bay tiếp theo đà tay kéo vào tai thỏ liền một mạch, không còn khựng lại một nhịp rồi mới bay vào. Dòng chữ trên tai thỏ cũng giữ nguyên lúc bạn thả thay vì nháy về "Kéo lên đây". Thả ra ngoài thì ảnh bìa cũng lướt về chỗ cũ theo đà như vậy.
- **Danh sách Sắp phát không tự đóng khi đang giữ một bài**: Giữ chuột vào một bài trong tai thỏ để kéo lên kéo xuống đổi thứ tự, danh sách không còn tự thu lại sau khoảng một giây. Danh sách chỉ tự đóng khi bạn đã thả chuột và rời khỏi nó.

## [3.2.0] - 2026-12-03

### Added
- **Mở Nutsty gần như tức thì trên Windows**: Nutsty giờ khởi động cùng Windows và chờ sẵn, ẩn dưới khay hệ thống. Khi bạn bấm vào biểu tượng Nutsty, cửa sổ hiện ra chưa tới nửa giây thay vì phải đợi vài giây, có khi tới 10 giây sau mỗi lần cập nhật. Lúc khởi động cùng máy, Nutsty không bật cửa sổ hay trình phát nhỏ nào lên màn hình. Không muốn vậy thì tắt "Khởi động cùng Windows" trong Cài đặt.
- **Có phản hồi ngay khi bấm mở trên Windows**: Khi Nutsty chưa chạy sẵn, một khung nhỏ mang màu hình nền của bạn hiện lên ngay đúng chỗ cửa sổ sắp mở, kèm dòng "Đang mở Nutsty", nên bạn biết app đã nhận lệnh thay vì tưởng nó không phản hồi.
- **Mở Nutsty gần như tức thì trên Linux**: Bật "Khởi động cùng máy" trong Cài đặt, mục Giao diện, thì Nutsty chạy ẩn ngay từ lúc đăng nhập. Khi bấm mở, cửa sổ hiện ra trong khoảng nửa giây thay vì 5 đến 6 giây. Nếu Nutsty đang chạy nền, bấm mở lại giờ chỉ mất khoảng 0,2 giây thay vì hơn 1 giây.

### Changed
- **Mở lại sau khi tắt hẳn nhanh hơn trên Linux**: Nutsty nhớ lại phần giao diện đã chuẩn bị từ lần trước, nên mở từ đầu chỉ còn khoảng 3,8 giây thay vì 5,5 giây. Lần mở đầu tiên sau khi cập nhật vẫn chậm như cũ vì Nutsty đang chuẩn bị.
- **Chạy ẩn trên Linux tốn ít RAM hơn nhiều**: Khi cửa sổ đã ẩn khoảng nửa phút, Nutsty trả lại phần lớn bộ nhớ cho máy, từ gần 300 MB xuống khoảng 35 MB. Nhạc đang phát không bị ảnh hưởng.

### Fixed
- **Không còn hai mục Nutsty trong ô tìm ứng dụng trên Linux**: Khi Nutsty đang mở, trình mở ứng dụng hay thanh dock trước đây hiện thêm một mục "Nutsty" thứ hai với biểu tượng lạ. Giờ cửa sổ đang mở được nhận đúng là Nutsty.

## [3.1.2] - 2026-12-03

### Fixed
- **Cập nhật trên Windows không còn kẹt ở bản cũ**: Trước đây khi cập nhật, nếu phiên bản cũ chưa đóng xong hoàn toàn thì bộ cài có thể bỏ qua tệp chương trình chính và xóa mất bản tải về, khiến các tính năng mới như ảnh đại diện trong thông báo bị thiếu hoặc bấm mở app không lên. Giờ quá trình cập nhật đợi ứng dụng cũ thoát hẳn, thử chép lại nhiều lần hơn và giữ nguyên tệp tạm nếu còn vướng để bạn thử lại không bị hỏng app.
- **Thông báo rõ khi mở ứng dụng bị vướng phiên bản cũ**: Nếu một phiên bản Nutsty cũ bị treo hoặc kẹt trong Windows làm app mới không mở được, Nutsty giờ hỏi đóng tiến trình cũ hoặc hiện thông báo hướng dẫn thay vì im lặng thoát ra.

## [3.1.1] - 2026-12-03

### Added
- **Bản tải sẵn cho Linux**: Mỗi bản phát hành giờ có thêm file `Nutsty_Linux.tar.gz` bên cạnh bản Windows. Giải nén rồi chạy `run.sh` là dùng được, không cần tự dựng gì thêm, và app tự cập nhật lên bản mới.

## [3.1.0] - 2026-12-03

### Added
- **Kéo bài lên tai thỏ để phát tiếp theo**: Kéo một bài hát, danh sách phát, album hay lối tắt trong Thư viện lên tai thỏ giữa rồi thả ra, các bài đó xếp ngay sau bài đang phát. Lúc kéo, tai thỏ nở ra đón và viền tai thỏ lóe một vệt sáng chạy từ giữa ra hai bên khi bạn thả. Thả cả danh sách phát hay album thì ảnh bìa của nó rơi vào ô Sắp phát rồi bìa ba bài trong đó trượt ra từ dưới ảnh bìa như chia bài, không còn lấp đầy đột ngột; mỗi lần thả thêm được hết các bài, không giới hạn 100 bài nữa. Ảnh bìa đang kéo có sức nặng: nó lắc lư theo tay kéo, dừng lại thì đong đưa vài nhịp rồi đứng yên, thay vì nghiêng cố định một bên.
- **Thẻ xác nhận có nút Hoàn tác**: Sau khi thả, tai thỏ hiện ảnh bìa, tên bài hoặc tên danh sách vừa thêm, kèm nút Hoàn tác. Nút có một vệt màu cạn dần cho biết còn bao lâu để hoàn tác; rê chuột lên thì vệt dừng lại chờ bạn.
- **Danh sách Sắp phát trong tai thỏ**: Bấm vào tai thỏ để xem các bài đang chờ phát. Rê lên một bài để phát ngay hoặc bỏ nó khỏi danh sách, nút "Xóa hết" để bỏ tất cả. Giữ chuột kéo một bài lên xuống để đổi thứ tự: các bài khác dạt ra nhường chỗ, kéo sát mép trên hay dưới thì danh sách tự cuộn theo, kéo hẳn ra ngoài rồi thả là bỏ bài đó.
- **Trộn danh sách Sắp phát**: Nút "Trộn" ở đầu danh sách xáo lại thứ tự các bài đang chờ, mỗi bài trượt từ chỗ cũ sang chỗ mới. Trong vài giây sau đó nút đổi thành "Hoàn tác" để trả lại thứ tự cũ. Chế độ phát ngẫu nhiên không đụng tới các bài bạn đã tự xếp, giống Spotify, nên nút này là cách để trộn chúng.
- **Sắp phát được giữ khi đổi bài**: Bấm sang bài khác giữa chừng, các bài bạn đã xếp vẫn đợi sau bài mới, và tai thỏ nhắc bạn rằng chúng vẫn còn đó.
- **Gacha bài hát trên tai thỏ**: Khi nhạc dừng một lúc (tạm dừng, hay đang lướt tìm mà chưa chọn được bài), tai thỏ gọi "Ê", rồi hỏi "đang không biết chọn gì hả?" hoặc "bí rồi thì gacha nè!" kèm một xấp ba ảnh bìa nhạc của bạn và một cần gạt như máy đánh bạc. Mỗi nửa tiếng tai thỏ chỉ rủ một lần. Xấp bìa chốc chốc lại xào đổi bìa trên cùng, cần gạt thỉnh thoảng giật nhẹ mời bấm; rê chuột vào thì xấp bìa xòe ra và lật bìa liên tục. Gạt cần là các bìa bay vào giữa tai thỏ và guồng quay ngay: ảnh bìa lấy từ bài bạn thích, gợi ý trang chủ và thư viện quay tít, tách tách qua kim chỉ, chậm dần rồi dừng ở một bài. Bìa trúng nảy lên, một vòng sáng tỏa ra, tên bài hiện lên và bài đó phát luôn kèm radio theo nó. Trong lúc quay, cả tai thỏ từ hàng nút xuống tận đáy nhuốm màu các bìa đi qua, cùng chất kính mờ với nền bên dưới, rồi lắng lại theo màu bài trúng.
- **Tự chọn lúc nào muốn gacha**: Trong Cài đặt, mục Giao diện có thêm "Gacha bài hát" với ba lựa chọn. "Thỉnh thoảng" (mặc định) giữ như cũ: nhạc dừng một lúc thì tai thỏ rủ quay bài. "Luôn sẵn" thì lúc nhạc đang dừng, bạn để chuột lên tai thỏ một chút là cần gạt hiện ra ngay, gạt là quay. "Tắt" thì tai thỏ không rủ nữa.
- **Hẹn giờ ngủ tách ra cạnh tai thỏ**: Khi đặt hẹn giờ ngủ, một viên nhỏ nảy ra từ bên trái tai thỏ, hiện biểu tượng mặt trăng và thời gian còn lại theo màu ảnh bìa. Ở phút cuối, viên thở chậm như sắp ngủ, tai thỏ tối và hẹp lại một chút. Bấm vào để mở phần hẹn giờ. Hết giờ thì viên thu lại vào tai thỏ.
- **Nhãn Hi-Res trên tai thỏ**: Khi bài đang phát lossless từ Tidal, tai thỏ hiện chữ HI-RES (hoặc LOSSLESS với chất lượng CD), hiện dần lên lúc bài bắt đầu. Rê chuột lên để xem đầy đủ chất lượng.
- **Thông báo từ bạn bè khi bạn đang làm việc khác**: Khi cửa sổ Nutsty đang ẩn hay bạn đang dùng ứng dụng khác, tin nhắn lúc nghe cùng, lời mời kết bạn, lời mời nghe cùng và bài được bạn bè gợi ý sẽ hiện thành thông báo của máy, kèm ảnh đại diện của người gửi. Bấm vào thông báo là Nutsty mở lên ngay. Khi bạn đang ở trong Nutsty thì không có thông báo nào làm phiền. Có cả trên Linux và Windows.
- **Bài tiếp theo hiện lên êm hơn**: Khi chuẩn bị sang bài kế, ảnh bìa rơi nhẹ xuống và chữ trượt vào chậm rãi hơn. Biểu tượng sóng âm cạnh tên bài giờ nhảy theo như đồng hồ đo âm lượng (đứng yên khi bật Chế độ nhẹ).


### Fixed
- **Đổi bài trên Windows không còn phát lại bài cũ**: Trước đây khi chuyển sang bài khác trên Windows, trong lúc bài mới còn đang tải thì bài vừa nghe tự kêu lại vài giây, nghe như bị lag. Giờ bài cũ im hẳn cho tới khi bài mới bắt đầu phát.
- **Thẻ trang chủ không còn phát nhầm bài**: Sau khi nghe một bài tìm từ SoundCloud, trang chủ đôi khi hiện một thẻ mang tên và ảnh bìa của bài đó nhưng bấm hay kéo lên tai thỏ lại phát một bài khác hẳn. Bài SoundCloud cũng không còn bị ghi nhầm thành bài khác vào lịch sử nghe YouTube Music của bạn.
- **Gacha chỉ hiện bài trúng một lần**: Quay gacha xong, tai thỏ không còn hiện lại tên và ảnh bìa bài vừa trúng thêm một lần nữa.
- **Nghe cùng không còn tự đổi bài**: Khi đang nghe theo một người bạn, hết bài thì máy bạn đôi khi tự chọn một bài khác trong danh sách gợi ý của mình, rồi đổi luôn bài của người kia dù không ai bấm gì. Giờ máy bạn chờ người đang phát chọn bài tiếp theo. Khi bài của họ hết và tự sang bài kế, bạn thấy thông báo "Bài tiếp theo: ..." thay vì "đã chuyển bài hát", để không ai tưởng là người kia vừa đổi bài.

## [3.0.1] - 2026-12-01

### Added
- **Lời bài hát chạy dưới tai thỏ**: Bật "Lời bài hát dưới tai thỏ" trong Cài đặt > Lời bài hát Desktop thì câu đang hát hiện ngay dưới tai thỏ giữa, chữ sáng dần theo giọng ca. Câu dài quá thì tự chạy ngang, đổi câu thì câu cũ trượt lên nhường chỗ câu mới. Lời tự ẩn khi bạn đang mở thẻ Lời bài hát. Mặc định tắt.
- **Bạn bè nghe cùng hiện trên tai thỏ**: Khi có người nghe cùng bạn, ảnh đại diện của họ xếp chồng sau ảnh của bạn trên tai thỏ, có viền theo màu ảnh bìa. Người vào thì ảnh nảy ra, người rời thì ảnh thu lại. Rê chuột lên để xem ai đang nghe cùng, bấm để mở danh sách người nghe cùng ngay bên dưới tai thỏ. Thanh phát nhạc nhờ vậy cũng gọn hơn: khi tai thỏ đã hiện ảnh bạn bè, thanh phát nhạc không lặp lại số người và ảnh của họ nữa.
- **Tin nhắn nghe cùng nhỏ giọt từ tai thỏ**: Tin nhắn khi nghe cùng, của bạn bè lẫn của chính bạn, giờ chảy ra từ đáy tai thỏ như một giọt nước rồi nở thành bong bóng, kèm một vệt sáng chạy dọc viền tai thỏ. Nhiều tin đến liền nhau thì lần lượt hiện từng tin.

### Fixed
- **Mời nghe cùng lần nữa được ngay**: Trước đây mời lại cùng một người trong vòng 30 giây thì lời mời không được gửi đi, và nút "Đã mời" bị khóa cho tới khi đóng danh sách. Giờ chỉ cần chờ vài giây là mời lại được, nút "Đã mời" cũng tự trở lại thành "Mời".

## [3.0.0] - 2026-12-01

### Added
- **Nền ảnh bìa đập theo nhịp bass**: Bật "Đập theo nhịp bass" trong Cài đặt > Giao diện thì nền ảnh bìa mờ phía sau cửa sổ, ở cả trang chủ lẫn màn Đang phát, phồng nhẹ và uốn nhanh hơn mỗi khi có cú bass. Cú bass ở đoạn cao trào đập mạnh hơn đoạn hát nhỏ, nhưng đoạn hát nhỏ vẫn đập thấy rõ. Tiếng bass ngân dài (như 808) làm nền đầy và trôi nhanh hơn một chút suốt lúc nó vang, thay vì giữ nền phồng cứng. Tiếng hát hay tiếng hi-hat không làm nền đập. Lần đầu nghe một bài, Nutsty cần vài giây để nghe trước cả bài; khi bài đang phát được nửa chừng, bài kế tiếp được nghe trước luôn nên chuyển bài là đập ngay. Nền đứng yên khi tạm dừng, khi bật Chế độ nhẹ và với bài lossless từ Tidal. Mặc định bật, tắt được trong Cài đặt.
- **Khung cửa sổ mới có tai thỏ**: Quanh cửa sổ Nutsty giờ có một viền kính tối mỏng, với các "tai thỏ" treo từ mép trên giống tai thỏ trên màn hình MacBook: giữa là các nút điều hướng, bên phải là nút phóng to và đóng, bên trái là biểu tượng Nutsty. Khung hiện ở mọi kích cỡ cửa sổ, cả khi phóng to.
- **Biểu tượng Nutsty đưa bạn về trang chủ**: Bấm biểu tượng Nutsty màu trắng ở tai thỏ bên trái là về trang chủ, kể cả khi đang mở màn Đang phát.
- **Chọn tâm trạng ngay trong tai thỏ**: Bấm nhãn tâm trạng ở giữa tai thỏ, tai thỏ nở rộng xuống với một cú nảy nhẹ, nền kính mờ tối để các lựa chọn tâm trạng dễ đọc. Bấm lần nữa để thu lại; bấm giữa chừng thì nó đổi chiều ngay.
- **Nút của màn Đang phát nằm trong tai thỏ**: Khi mở Đang phát, tai thỏ giữa đổi sang các nút chuyển giữa Ảnh bìa, Lời bài hát, Tiếp theo và hẹn giờ ngủ.
- **Đổi nguồn lời và chỉnh lời sớm, muộn cho từng bài**: Ở chế độ Lời bài hát, tai thỏ có thêm nút chọn nguồn lời (Nutsty tự tìm sẵn những nguồn có lời cho bài đang phát) và nút cho lời hiện sớm hơn hoặc muộn hơn: bấm - / +, hoặc mở bảng tinh chỉnh để gõ số chính xác hay chọn nhanh từ -1 đến +1 giây. Mức chỉnh được nhớ riêng cho từng bài và áp dụng cả cho lời bài hát trên màn hình nền.
- **Kiểu thanh bên mới (Bản 2)**: Cài đặt > Giao diện > Kiểu thanh bên có thêm Bản 2. Thanh bên phải nằm trên một tấm kính mờ bo góc, nổi cách đáy cửa sổ một chút. Phía trên có nút quay lại, tên mục kèm số bài hoặc số bình luận, và ba nút biểu tượng để chuyển giữa Lời bài hát, Bình luận và Tiếp theo. Bản 2 là kiểu mặc định; muốn dùng lại giao diện cũ thì chọn Bản 1. Nút "Nghiêng danh sách Phát tiếp theo" chỉ dùng được ở Bản 1, sang Bản 2 thì nút chuyển xám và không bật được.
- **Kéo thả để sắp xếp hàng đợi (Bản 2)**: Ở Bản 2, mục Tiếp theo hiện cả hàng đợi, bài đang phát có nền sáng nhẹ và danh sách tự cuộn tới bài đó khi đổi bài. Giữ chuột trái trên một bài rồi kéo lên hoặc xuống để đổi thứ tự: các bài khác dạt ra nhường chỗ, bài đang kéo nằm trên một tấm kính mờ nhìn xuyên được, và kéo sát mép trên hay dưới thì danh sách tự cuộn theo.
- **Bộ chỉnh âm trong thanh bên**: Thanh bên có thêm mục EQ (cạnh Lời bài hát, Bình luận và Tiếp theo). Kéo từng thanh để tăng giảm âm trầm, giọng hát hay âm cao, chọn nhanh các cấu hình theo thể loại, hoặc lưu tối đa 12 cấu hình của riêng bạn. Khi tăng nhiều dải cùng lúc, Nutsty tự hạ nhẹ âm lượng tổng để tiếng không bị rè. Lúc kéo, các thanh được nối với nhau bằng những tia sét nhỏ theo màu ảnh bìa, thả tay là tia sét tắt dần.
- **Chỉnh tốc độ, cao độ và độ vang**: Cũng trong mục EQ, bạn chỉnh được tốc độ phát, cao độ và độ vang (như nghe trong phòng rộng). Có thể khóa tông để nhanh chậm mà giọng vẫn giữ nguyên, hoặc nối tốc độ với cao độ cho giống đĩa than, băng cát-xét. Bật "Giữ khi chuyển bài" thì bài tiếp theo vẫn giữ các mức này. Bật độ vang không còn làm bài nhỏ tiếng đi.
- **Tai thỏ báo tin cho bạn**: Thông báo nhỏ như "Đã thêm vào hàng đợi" giờ hiện ngay trong tai thỏ giữa, kể cả ở màn Đang phát: tai thỏ nở xuống, hiện tin vài giây rồi thu lại. Rê chuột lên để giữ tin lâu hơn, bấm để đóng. Thông báo lỗi có màu đỏ dịu và được ưu tiên hiện trước. Khi tin mới đến lúc tin cũ còn đang hiện (ví dụ bấm thích rồi bỏ thích ngay), chữ cũ trượt lên và mờ đi, chữ mới trồi lên thay chỗ, tai thỏ co giãn mượt theo độ dài câu mới; tin cũ không hiện lại sau đó nữa.
- **Lời mời nghe cùng, gợi ý bài và nghe tiếp nằm trong tai thỏ**: Khi bạn bè gợi ý bài, mời nghe cùng, hoặc khi có bài đang nghe dở trên máy khác, tai thỏ nở ra thành một thẻ có ảnh bìa và các nút bấm (Phát ngay, Nghe cùng, Nghe tiếp, Để sau...) thay cho thẻ nổi giữa màn hình như trước.
- **Tai thỏ báo bài mới**: Khi Nutsty tự chuyển sang bài kế tiếp, tai thỏ nhô ra vài giây với ảnh bìa, tên bài và nghệ sĩ. Đổi bài liên tục thì nội dung chuyển mượt: ảnh bìa cũ thu nhỏ và mờ đi, ảnh mới nở ra, tên bài cũ trượt lên còn tên mới trượt vào, kèm một cú nảy nhẹ.
- **Bong bóng tải xuống cạnh tai thỏ**: Khi đang tải nhạc, một bong bóng tròn nhỏ tách ra từ bên phải tai thỏ, có vòng tiến độ chạy quanh. Rê chuột lên để xem đang tải bao nhiêu bài, bấm để mở danh sách tải xuống. Tải xong bong bóng thu về.
- **Xem lại tin nhắn khi nghe cùng**: Tin nhắn bạn bè gửi lúc nghe cùng vẫn bay lên như cũ, nhưng giờ còn được lưu trong bảng Thông báo (nút chuông) kèm ảnh đại diện và tên người gửi, để lỡ bỏ qua thì vẫn vào đọc lại được.
- **Tai thỏ gọi khi bạn vắng mặt**: Không phát nhạc và để yên chuột khoảng 3 phút, tai thỏ sẽ lên tiếng gọi bạn, mỗi lần một câu khác nhau. Thỉnh thoảng còn có một bất ngờ nhỏ. Bấm vào tai thỏ nếu muốn nó thôi sớm.
- **Tìm kiếm ngay trong tai thỏ**: Bấm kính lúp hoặc Ctrl+K, tai thỏ mở thành ô tìm kiếm và kết quả hiện ngay bên dưới. Gõ tiếng Việt có dấu bình thường, kết quả hiện ngay từ chữ đầu tiên. Bấm nút nguồn bên trái (mang biểu tượng của từng ứng dụng) để chọn tìm ở đâu: Tự động, YouTube Music, SoundCloud, Spotify, Apple Music, Tidal hoặc Thư viện máy. "Xem tất cả kết quả" mở trang tìm kiếm đầy đủ. Bài tìm thấy trên Spotify, Apple Music hay Tidal sẽ phát bản giống nhất trên YouTube Music; bài SoundCloud phát thẳng. Bấm Esc hoặc bấm ra ngoài để đóng.
- **Phím tắt và bảng phím tắt**: Điều khiển Nutsty bằng bàn phím: phím cách để phát hoặc tạm dừng, Ctrl kèm mũi tên trái phải để chuyển bài, mũi tên trái phải để tua 5 giây, mũi tên lên xuống để chỉnh âm lượng, M để tắt tiếng, L để thích bài, S để xáo trộn, R để đổi chế độ lặp, N để mở Đang phát, Y để mở lời bài hát, Q để mở hàng đợi, Ctrl+, để mở Cài đặt. Bấm ? ở bất cứ đâu để hiện bảng liệt kê mọi phím tắt, hoặc xem trong Cài đặt > Phím tắt. Khi bạn đang gõ chữ, các phím không kèm Ctrl tạm nghỉ để không bấm nhầm.

### Fixed
- **Hủy tải xuống là hủy hẳn**: Trước đây bấm hủy một bài đang tải, có lúc bài vẫn tải xong và hiện trong mục Đã tải. Giờ hủy là dừng ngay, mọi phần đã tải dở (kể cả ảnh bìa) đều được xóa, và bài không vào thư viện.
- **Tải lại sau khi hủy hiện đúng tiến độ**: Hủy một bài rồi bấm tải lại ngay trước đây không hiện vòng tiến độ, và lần tải cũ có thể chạy song song với lần mới. Giờ bấm tải lại là thấy tiến độ ngay và chỉ có một lần tải.
- **Tai thỏ co giãn mượt khi đổi trang**: Sang những trang không có nhãn tâm trạng (như Âm nhạc), tai thỏ trước đây giật về kích cỡ mới. Giờ nhãn tâm trạng thu lại mượt và các biểu tượng khép vào liền mạch tới tận cuối.
- **Bảng Thông báo nằm giữa tai thỏ**: Bảng Thông báo trước đây lệch sang trái so với tai thỏ. Giờ nó treo ngay chính giữa bên dưới tai thỏ.
- **Nút phóng to đưa cửa sổ về lại kích cỡ cũ**: Trên Linux, nút phóng to trước đây chỉ phóng to được mà không thu cửa sổ về như cũ. Giờ bấm lần nữa là cửa sổ trở lại kích cỡ trước đó.
- **Biết ngay cần tải bao nhiêu khi cập nhật trên Linux**: Trên Linux, bảng cập nhật có lúc cứ quay số mãi, không hiện dung lượng và không có nút cập nhật, chỉ còn nút "Để sau". Giờ chỉ một hai giây là hiện đúng phần cần tải (thường chỉ vài trăm KB), kèm nút "Cập nhật". Nếu không tính được, ví dụ lúc mất mạng, bảng ghi "Sẵn sàng cập nhật" và vẫn cho bấm cập nhật.
- **Bảng cập nhật hiện dung lượng sớm hơn**: Trước đây có lúc máy đã tính xong mà bảng cập nhật vẫn chờ thêm vài giây mới hiện con số và nút cập nhật. Giờ tính xong là hiện ngay, trên cả Windows lẫn Linux.

## [2.6.0] - 2026-11-27

### Added
- **Ảnh bìa Nutsty lên luôn Spotify**: Khi bật đồng bộ "Hai chiều", playlist nào bạn tự đặt ảnh bìa trong Nutsty (ví dụ ảnh tạo bằng "Tạo ảnh bìa") thì ở lần đồng bộ sau ảnh đó cũng thành ảnh bìa của playlist bên Spotify. Mỗi ảnh chỉ gửi một lần, đổi ảnh khác thì gửi lại. Nutsty tự cắt ảnh vuông và thu nhỏ cho vừa giới hạn của Spotify. Playlist của người khác và album thì không bị đổi. Ở "Một chiều", ảnh bìa bên Spotify giữ nguyên.

### Changed
- **Lời bài hát trên màn hình đổi màu mượt theo hình nền**: Khi hình nền đổi (đổi tay hay Windows tự xoay ảnh), màu lời bài hát chuyển dần sang màu mới trong chưa tới một giây thay vì đổi phắt, và Nutsty nhận ra hình nền mới chỉ trong khoảng một giây, không cần mở lại app. Lúc tắt lời bài hát trên màn hình, Nutsty ngừng theo dõi hình nền cho nhẹ máy.

### Fixed
- **Màu lời bài hát trên màn hình Windows theo đúng hình nền**: Trước đây lời bài hát trên màn hình có lúc giữ màu của hình nền cũ. Giờ màu luôn theo hình nền đang hiện.
- **Đồng bộ Spotify không còn kẹt ở "Đang đồng bộ"**: Nếu Nutsty bận lúc đang đồng bộ và lỡ một lần hỏi tiến độ, dòng "Đang đồng bộ" có thể đứng mãi và nút "Đồng bộ ngay" không bấm được nữa. Giờ Nutsty hỏi lại cho tới khi đồng bộ xong, và nếu khoảng một phút không có trả lời thì báo lỗi mạng để bạn bấm lại.
- **Bài xóa trên Spotify biến mất ngay khi bấm đồng bộ**: Trước đây xóa một bài trong playlist trên Spotify rồi bấm "Đồng bộ ngay", bài đó có khi hơn một phút sau mới mất khỏi Nutsty. Giờ mỗi lần bạn bấm "Đồng bộ ngay" hoặc quay lại cửa sổ Nutsty, từng playlist được đọc lại thẳng từ Spotify nên thay đổi về ngay.
- **Nhạc Hi-Res từ Tidal trên Windows mở nhanh hơn khi nghe lại**: Trên Windows, bài Hi-Res từ Tidal đã tìm trước đó không được dùng lại nên lần nào cũng phải hỏi Tidal từ đầu. Giờ bài nghe lại bắt đầu ngay.

## [2.5.0] - 2026-11-27

### Added
- **Nghe nhạc lossless qua Tidal**: Nếu bạn có gói Tidal nghe được lossless, vào Cài đặt, mục "Lossless", đăng nhập tài khoản Tidal của chính bạn rồi bật lên. Bài nào tìm được trên Tidal sẽ phát bản FLAC (16-bit, hoặc Hi-Res nếu gói của bạn có), bài không có trên Tidal vẫn phát bản YouTube như cũ. Trước khi bật, Nutsty nói rõ những gì sẽ thay đổi, ví dụ mỗi bài tốn khoảng 30-50 MB dữ liệu thay vì 3-5 MB. Khi Nghe Cùng, Nutsty tạm phát bản YouTube để hai bên nghe khớp nhau, dừng Nghe Cùng thì lossless trở lại. Tài khoản Tidal gói miễn phí không có lossless nên Nutsty vẫn phát YouTube như bình thường.
- **Thanh phát hiện đúng chất lượng thật**: Dưới tên bài, Nutsty ghi chất lượng của đúng bản đang phát (ví dụ FLAC 24-bit 96 kHz hay AAC). Chưa biết chắc thì để trống, không ghi bừa một con số.
- **Ba cách đưa âm thanh tới DAC**: Trong Cài đặt, mục "Lossless", chọn "Qua hệ thống" (giữ mọi tính năng như cũ), "Đúng tần số gốc" (chỉ có trên Linux, DAC nhận đúng tần số của từng bài, vẫn giữ AutoMix) hoặc "Nguyên bản tuyệt đối" (chỉ có trên Windows, âm thanh đi thẳng tới DAC không qua xử lý nào, đổi lại AutoMix tắt, âm lượng trong app cố định 100% và app khác không phát tiếng qua DAC được). Các chế độ này dùng được cả khi không bật Tidal, nên nhạc FLAC trong thư viện máy bạn cũng được phát đúng chất lượng gốc. Với "Đúng tần số gốc", Nutsty hỏi bạn trước khi đổi cài đặt âm thanh của máy và không đè lên cài đặt bạn đã tự chỉnh. Nếu DAC không nhận chế độ "Nguyên bản tuyệt đối", Nutsty tự quay về "Qua hệ thống" và báo cho bạn.
- **Tự cập nhật từ Spotify**: Đã đăng nhập Spotify trong Nutsty thì vào Cài đặt, bật "Tự cập nhật từ Spotify" rồi chạm vào ảnh bìa những playlist muốn giữ khớp. "Bài hát đã thích" và các album bạn đã lưu cũng chọn được. Từ đó bài bạn thêm hay bớt bên Spotify tự về Nutsty, mỗi khi bạn mở Nutsty hoặc quay lại cửa sổ, cứ mười lăm phút một lần, hoặc ngay khi bấm "Đồng bộ ngay". Bài bạn đã xóa trong Nutsty không bị thêm lại. Nếu một lần cập nhật định xóa nhiều bài, Nutsty tạm dừng và chờ bạn kiểm tra trên Spotify trước khi bấm "Vẫn áp dụng". Playlist bạn đã nhập từ Spotify trước đây được nối vào luôn, không tạo bản trùng. Chỉ cần bật trên một máy, các máy khác nhận qua đồng bộ tài khoản.
- **Đồng bộ hai chiều với Spotify**: Ở mục "Chiều đồng bộ", mặc định là "Một chiều": Nutsty chỉ lấy từ Spotify về, không đổi gì bên Spotify. Chọn "Hai chiều" thì bài bạn thích, bỏ thích, thêm hoặc bớt trong playlist của chính bạn ở Nutsty cũng đổi theo bên Spotify. Thay đổi của bạn tự lên Spotify khoảng hai mươi giây sau lần sửa cuối, không cần bấm gì, và Nutsty gửi chậm từng ít một cho an toàn. Những bài bạn đã thích từ trước khi bật cũng tự được đưa lên một lần, chạy chậm trong nền; tiến độ hiện ngay trong mục đồng bộ và bấm "Dừng" lúc nào cũng được. Nutsty chỉ gửi một bài lên Spotify khi chắc đúng bài, có tên ca sĩ khớp, nên bài YouTube có tên na ná không bị thêm nhầm. Tên playlist cũng đi theo: đổi tên trên Spotify thì Nutsty đổi theo ở lần đồng bộ sau; ở "Hai chiều", đổi tên trong Nutsty thì tên bên Spotify cũng đổi. Nếu cả hai bên cùng đổi tên thì giữ tên bên Spotify. Xóa cũng đi theo: playlist bạn xóa trên Spotify sẽ tự biến mất khỏi Nutsty sau một hai lần đồng bộ. Ở "Hai chiều", xóa một playlist đang đồng bộ trong Nutsty thì nó cũng bị xóa khỏi Spotify (playlist của người khác hay album thì chỉ bị bỏ khỏi thư viện của bạn), và Nutsty luôn hỏi lại trước khi xóa. Playlist bạn tự xóa trên Spotify vẫn khôi phục được trong trang tài khoản Spotify. Bài hát và tên trong playlist của người khác hay album thì không bao giờ bị sửa. Cách này dùng phiên web của Spotify nên có một chút rủi ro với tài khoản.
- **Hiện bài đang nghe trên Discord**: Vào Cài đặt, mục "Tài khoản", bật "Hiện bài đang nghe trên Discord". Khi bạn phát nhạc, hồ sơ Discord của bạn ghi "Đang nghe Nutsty" kèm tên bài, ca sĩ, ảnh bìa và thanh thời gian chạy theo bài. Bài trên YouTube Music có thêm nút để bạn bè mở nghe cùng bài. Đổi bài, tạm dừng hay tua thì Discord đổi theo sau vài giây. Tạm dừng lâu hơn mười phút hoặc tắt Nutsty thì trạng thái tự biến mất. Nếu máy có mở ứng dụng Discord thì không cần đăng nhập gì thêm. Nếu bạn dùng Discord trên trình duyệt, trên điện thoại hoặc không mở Discord, bấm "Đăng nhập Discord" ngay dưới công tắc và đồng ý một lần trên trình duyệt, trạng thái vẫn hiện như thường. Nutsty chỉ xin quyền đặt trạng thái đang nghe, không đọc tin nhắn hay danh sách bạn bè, và bạn có thể bấm "Đăng xuất" bất cứ lúc nào. Chưa kết nối được Discord thì Nutsty lặng lẽ chờ, nhạc vẫn phát bình thường. Mặc định tắt vì ai trên Discord cũng thấy bạn đang nghe gì.
- **Chọn danh sách phát dễ hơn khi thêm bài**: Chuột phải vào một bài rồi chọn "Thêm vào danh sách phát", một bảng kính mờ hiện ra giữa màn hình với ảnh bìa và tên từng danh sách phát của bạn, thay cho danh sách chữ nhỏ cùng một biểu tượng như trước. Danh sách nào đã có bài này thì có dấu tích và ghi "Đã có bài này". Dòng đầu tiên "Danh sách phát mới" tạo ngay một danh sách có sẵn bài đó. Bấm ra ngoài bảng hoặc nhấn Esc để đóng.

### Changed
- **Bảng kính mờ cho danh sách phát**: Ba bảng "Thêm vào danh sách phát", "Danh sách phát mới" và "Tạo ảnh bìa" giờ là một tấm kính mờ mịn: phía sau mờ hẳn nên chữ trong bảng dễ đọc, mép kính hơi bẻ cong ánh sáng, và màn hình không bị tối đi khi mở bảng. Ô nhập tên, mô tả và nút "Tạo ảnh bìa" cũng trong như kính, sáng viền theo màu nhấn khi bấm vào. Khi bật Lite mode, các bảng này là nền đặc, không có hiệu ứng nên rất nhẹ cho máy.
- **Đồng bộ giữa các máy chỉ chạy khi cần**: Khi máy chưa nối với máy nào khác, Nutsty chỉ kiểm tra một lần lúc mở app, không còn gửi liên tục mỗi lần sửa playlist, thích bài hay đổi bài. Nối máy rồi thì mọi thứ đồng bộ như cũ, kể cả những thay đổi làm từ trước.
- **Nói rõ khi danh sách không sửa được trên Spotify**: Album và playlist của người khác giờ ghi "Album trên Spotify" hoặc "Playlist của người khác trên Spotify", kèm một nhãn nhỏ cho biết Spotify không cho sửa nên thay đổi chỉ lưu trong Nutsty. Xóa bài khỏi những danh sách này cũng báo rõ như vậy.
- **Hỏi lại trước khi xóa danh sách phát**: Bấm "Xóa" giờ mở một hộp xác nhận cho biết rõ chuyện gì sẽ xảy ra: chỉ xóa trong Nutsty, hay xóa cả bên Spotify. Nút "Xóa" trong trang danh sách cũng mang màu đỏ hồng dịu cho dễ nhận ra.
- **Nút trong Cài đặt gọn và trong hơn**: Các nút "Đồng bộ ngay", "Thêm máy", "Nhập mã", "Xuất file", "Nhập file" giờ là viên kính trong có viền mảnh theo màu nhấn thay cho mảng màu đục, và biểu tượng nào cũng sáng rõ.

### Fixed
- **Đổi được tài khoản Google**: Trước đây đăng xuất rồi bấm "Đăng nhập Google" thì chỉ vài giây sau Nutsty đã tự đăng nhập lại tài khoản cũ, không kịp chọn tài khoản khác. Giờ cửa sổ đăng nhập hiện danh sách các tài khoản Google đã lưu và chờ bạn bấm chọn. Muốn dùng tài khoản mới thì bấm "Use another account". Tài khoản đã lưu vẫn được nhớ nên không phải gõ lại mật khẩu mỗi lần, và Nutsty đăng nhập đúng tài khoản bạn chọn kể cả khi trình duyệt có nhiều tài khoản.
- **Đăng nhập Google trên Linux chạy được ngay lần đầu**: Trên một số máy Linux, cửa sổ đăng nhập Google không mở được vì thiếu một phần cần thiết. Giờ Nutsty tự cài phần đó khi khởi động.
- **Biết ngay cần tải bao nhiêu khi cập nhật**: Trước đây mở bảng cập nhật trên Windows thì con số dung lượng quay rất lâu, có khi vài phút, trong lúc đó bảng hiện tạm dung lượng cả gói (khoảng 380 MB) và chưa cho bấm cập nhật. Giờ chỉ khoảng một hai giây là hiện đúng phần cần tải (ví dụ khoảng 70 MB thay vì 380 MB) và bấm cập nhật được ngay. Thay đổi này có tác dụng từ lần cập nhật sau bản 2.5.0, vì lần lên 2.5.0 vẫn do bản cũ trên máy bạn tính.
- **Tidal ổn định hơn**: Khi Tidal chậm hoặc mất mạng, Nutsty không còn đợi mãi mà chuyển sang bản YouTube sau vài giây. Link Tidal hết hạn giữa bài thì Nutsty phát tiếp bản YouTube đúng chỗ đang nghe. Bài chỉ có bản thường trên Tidal không bị hỏi lại mỗi lần phát. Tên bài có kèm tên ca sĩ phía sau (ví dụ "Hello - Adele") giờ cũng tìm đúng trên Tidal. Đăng nhập Tidal được giữ lâu dài, không phải đăng nhập lại sau vài ngày, và thông tin đăng nhập chỉ tài khoản máy của bạn đọc được.

## [2.4.0] - 2026-11-25

### Added
- **Hẹn giờ ngủ mới, rộng và dễ dùng hơn**: Bấm nút mặt trăng ở màn Đang phát, hẹn giờ ngủ giờ mở thành một trang riêng thay cho ô nhỏ chật chội trước đây. Chọn số giờ và số phút bằng hai nút cộng trừ (cuộn chuột để chỉnh từng phút), rồi bấm "Bắt đầu hẹn giờ". Khi đang hẹn giờ, một vòng tròn đếm ngược cạn dần cho bạn thấy còn bao lâu nữa nhạc tắt. Nút "Dừng khi hết bài này" vẫn còn ngay bên dưới.
- **Đồng bộ giữa các máy**: Danh sách phát, danh sách phát đã lưu, bài đã thích và lịch sử nghe giờ giống nhau trên mọi máy dùng chung một tài khoản Nutsty, kể cả máy Linux với máy Windows. Để nối một máy mới, vào Cài đặt, mục "Đồng bộ giữa các máy", bấm "Thêm máy" trên máy cũ để lấy một mã 6 chữ, rồi bấm "Nhập mã" trên máy mới và gõ mã đó. Mã dùng được một lần và hết hạn sau 10 phút. Danh sách phát đang có trên máy mới vẫn được giữ và gộp chung vào. Nutsty tự đồng bộ khi mở app, vài giây sau khi bạn sửa gì đó, và cứ 5 phút một lần. Lúc mất mạng thì các thay đổi được giữ lại và gửi đi khi có mạng. Nếu hai máy cùng sửa một danh sách phát, bản sửa sau cùng được giữ.
- **Tắt đồng bộ hoặc tách máy ra**: Trong Cài đặt có thêm nút "Đồng bộ trên máy này". Tắt đi thì máy chỉ dùng dữ liệu của riêng nó, không gửi đi cũng không nhận về; bật lại thì những gì đã đổi được gộp chung. Nút "Tách ra" cho máy này một tài khoản riêng: danh sách phát, bài đã thích và lịch sử nghe vẫn ở lại máy, nhưng máy không còn đồng bộ với các máy kia nữa. Muốn nối lại thì dùng "Thêm máy" và "Nhập mã" như lúc đầu. Khi máy chưa nối với máy nào thì công tắc này mờ đi và nút "Tách ra" không hiện. Máy cũ đang hiện mã cũng tự biết khi máy mới đã nhập mã xong, chỉ trong vài giây.
- **Biết rõ máy nào đang dùng chung và bạn bè không bị mất khi nối**: Khi đã nối, Cài đặt hiện danh sách các máy đang dùng chung tài khoản theo tên máy (ví dụ "cachyos · Linux" hay "DESKTOP-ABC · Windows"), máy bạn đang dùng ghi "(máy này)". Trước khi nhập mã trên một máy đã có bạn bè, Nutsty báo trước rằng sau khi nối máy sẽ thấy bạn bè và ghi chú của tài khoản kia. Bạn bè cũ của máy đó không mất mà được cất lại: bấm "Tách ra" là máy quay về đúng tài khoản cũ của nó, cùng tên, bạn bè và ghi chú như trước khi nối. Bảng hỏi lại trước khi tách cũng nói rõ máy sẽ quay về tài khoản nào, hay nhận một tài khoản mới nếu trước đó chưa có gì.
- **Nghe tiếp bài đang dở từ máy khác**: Mở Nutsty trên máy khác, bạn sẽ thấy thông báo "Nghe tiếp từ máy khác" kèm bài đang nghe dở và chỗ đã dừng. Bấm "Nghe tiếp" là bài phát tiếp đúng chỗ đó. Thông báo không hiện khi máy này đang phát nhạc hoặc đang Nghe Cùng.
- **Chọn cách nhạc nhỏ dần trước khi tắt**: Không (nhạc dừng ngay khi hết giờ), 10 giây cuối (nhạc nhỏ dần trong 10 giây cuối), hoặc Suốt hẹn giờ (nhạc nhỏ dần đều từ lúc bắt đầu tới lúc tắt, trong lúc đó không chỉnh được âm lượng). Hủy hẹn giờ thì âm lượng trở lại như cũ.

### Changed
- **Nghe Cùng và ghi chú bạn bè đỡ tốn lượt hỏi máy chủ hơn nhiều**: Trước đây Nutsty hỏi máy chủ ba lần riêng (tin nhắn từ bạn bè, ghi chú, báo bài đang nghe), giờ gộp lại thành một lần. Khi Nghe Cùng, máy hỏi 1,5 giây một lần thay vì gần một giây, còn bên nghe tự tính bài của chủ phòng đang tới giây nào nên vẫn khớp. Danh sách bạn bè và ghi chú được làm mới thưa hơn khi bạn không mở cửa sổ. Nhờ vậy máy chủ miễn phí khó bị hết lượt trong ngày hơn, và ứng dụng vẫn chạy như cũ nếu máy chủ chưa được cập nhật.
- **Thấy ngay bạn bè đang nghe bài gì**: Thanh bạn bè ở trang chủ được làm mới ngay khi bạn mở trang chủ, quay lại cửa sổ Nutsty hoặc bấm vào ảnh một người bạn, thay vì đợi tới lượt làm mới kế tiếp (có khi tới 20 giây).
- **Bảng bên phải gọn và thoáng hơn**: Bảng Lời, Bình luận và Phát tiếp theo bên phải giờ chỉ còn một kiểu. Ảnh bìa nằm trên cùng, viền ảnh tan dần vào một quầng màu của bài thay vì cắt thẳng. Ba chữ Lời, Bình luận, Tiếp theo to và đậm ở đáy bảng dùng để chuyển tab. Nút đóng là một dấu X mảnh, xoay nhẹ khi rê chuột.
- **Chọn kiểu bảng trong Cài đặt đổi thành một công tắc**: Ba lựa chọn kiểu bảng cũ được thay bằng công tắc "Nghiêng danh sách Phát tiếp theo". Bật lên thì các bài sắp phát xếp nghiêng như đang lơ lửng, tắt thì đứng thẳng. Mặc định là tắt.
- **Thông báo về lời bài hát rõ ràng hơn**: Khi đang tìm lời, bạn thấy một hình nhỏ đổi dáng liên tục cùng dòng "Đang tìm lời bài hát…". Khi bài không có lời chạy theo nhạc, một biểu tượng lời bài hát hiện ra cùng dòng "Chưa có lời bài hát".

### Fixed
- **Không còn báo "Chưa có lời" rồi lời lại hiện ra**: Lúc mới đổi bài, bảng bên phải có khi báo chưa có lời bài hát trong khi lời đã có hoặc đang được tìm, một lúc sau lời lại hiện ra đè lên. Giờ dòng này chỉ hiện khi đã tìm xong mà thật sự không có lời.
- **Viền ảnh bìa luôn mờ mịn**: Viền ảnh bìa ở bảng bên phải có lúc mờ lúc không, nhất là với bài nghe lần đầu, sau khi ẩn rồi mở lại cửa sổ, hay vừa mở app đã bấm phát (khi đó còn hiện một khối màu vuông cạnh cứng). Bấm sang một cửa sổ khác cũng làm ảnh bìa hiện thành khung vuông cứng cho tới khi bấm lại vào Nutsty. Phía sau ảnh bìa cũng không còn hiện thêm một bản ảnh bìa mờ nữa, chỉ còn một vệt sáng theo màu của bài, và vệt sáng này không còn loang rộng sang bên trái làm mép trái nhòe và ngả màu hơn hẳn các mép khác. Giờ viền lúc nào cũng tan dần vào quầng màu của bài, và quầng màu hiện ra từ từ thay vì giật vào sau một giây. Trong lúc ảnh đang tải cũng không còn hiện một khối xám vuông nữa. Một số bài trong thư viện bị mất ảnh bìa gốc vì trình dọn bộ nhớ đệm xóa nhầm, nên phải dùng tạm ảnh YouTube có khung viền cứng. Giờ ảnh bìa của thư viện không bị dọn nữa, và ảnh nào đã mất sẽ được tạo lại khi mở app.
- **Dung lượng cập nhật không còn báo nhầm cả gói**: Lúc mở bảng cập nhật, nếu máy so file lâu hơn vài giây thì bảng có thể hiện tạm dung lượng cả gói (khoảng 380 MB) dù thật ra chỉ cần tải phần đã đổi. Giờ trong lúc còn so, con số cứ quay (hoặc hiện "đang tính..." khi bật Lite mode), so xong mới hiện số thật.
- **Bình luận tải lại khi mở lại tab**: Nếu lần trước không tải được bình luận, đóng rồi mở lại tab Bình luận giờ sẽ tải lại đúng như thông báo lỗi hướng dẫn, thay vì cứ hiện mãi lỗi cũ.
- **Chuyển bài nhanh không còn rối**: Trước đây bấm bài tiếp theo liên tục thì thanh thời gian có lúc hiện thời gian của bài trước, bài trước có lúc tự phát lại một chút, và bấm Tiếp khi bài sắp hết có thể nhảy qua luôn hai bài. Giờ bài mới chỉ bắt đầu chạy khi nó thật sự phát, và mỗi lần bấm chỉ chuyển đúng một bài.
- **Lời bài hát đúng bài khi chuyển nhanh**: Đổi bài liên tục đôi khi làm Nutsty tìm nhầm lời hoặc không tìm thấy lời. Giờ lời luôn được tìm theo đúng bài đang phát.
- **Màu giao diện theo đúng bài đang phát**: Chuyển bài nhanh có lúc làm màu nhấn của bài trước đè lên bài sau. Giờ màu luôn theo bài cuối cùng bạn chọn.
- **Nghe Cùng khớp nhau hơn**:
  - Ngay sau khi người mở phòng đổi bài, bạn bè không còn bị tua tới chỗ sai hay bị dừng nhầm vì lệnh của bài trước tới muộn.
  - Tạm dừng rồi phát lại nhiều lần, hai bên vẫn dừng và phát tiếp ở cùng một chỗ thay vì lệch dần.
  - Hai máy có đồng hồ chạy lệch nhau vài giây, ví dụ một máy Linux và một máy Windows, giờ vẫn nghe khớp nhau.

## [2.3.1] - 2026-11-19

### Added
- **Cập nhật chỉ tải phần thay đổi**: Trước đây mỗi lần cập nhật trên Windows đều phải tải lại cả gói gần 400 MB. Giờ Nutsty so với bản bạn đang dùng và chỉ tải những tệp thật sự khác, thường chỉ còn vài chục MB. Tải dở mà mất mạng thì lần sau làm tiếp từ chỗ cũ, tệp nào tải xong rồi không tải lại. Bản này vẫn phải cập nhật theo cách cũ một lần, từ bản kế tiếp mới nhẹ.
- **Hộp thoại cập nhật mới**: Bấm "Cập nhật ngay" trong Cài đặt hoặc ở Thông báo để mở một hộp thoại riêng. Vòng chữ xoay quanh số phiên bản, thấy ngay sẽ tải bao nhiêu MB và nhẹ hơn tải cả bản bao nhiêu phần trăm, kèm danh sách điểm mới. Khi tải có phần trăm lớn, tốc độ và thời gian còn lại, có nút Hủy, xong thì bấm Khởi động lại.

### Fixed
- **Bản phát hành không còn tự đổi trình phát mpv**: Trước đây mỗi bản mới lại kéo mpv mới nhất nên một tệp gần 100 MB đổi theo, làm cập nhật nặng vô ích. Giờ mpv được giữ nguyên giữa các bản.

## [2.3.0] - 2026-11-19

### Added
- **Mẫu 8: Sân khấu chữ tối đa**: Mẫu lời bài hát trên màn hình nền nhiều trò nhất từ trước tới nay. Cả khung hình như một trang sổ vẽ tay: nét bút đôi, hình vẽ nguệch ngoạc quanh chữ, vệt bút dạ phía sau từ quan trọng nhất của câu. Nutsty nghe nhịp hát của bài để quyết định cách bày từng câu:
  - **Câu cao trào**: Khi một câu chậm lại sau mấy câu hát nhanh, câu đó đứng riêng một mình và nhận một bất ngờ lớn. Có 13 kiểu khác nhau: bóng đèn rơi xuống rồi sáng lên, đèn sân khấu rọi xuống, tia truyện tranh tỏa ra, mực loang kín chữ, con dấu đóng mạnh, quả bóng bay buộc vào chữ rồi nổ thành pháo giấy, tờ giấy nhớ bay vào dán lên, máy bay giấy lượn vào cắm vào góc chữ, cuộn băng dính lăn qua dán gạch chân, dây leo mọc quanh chữ rồi nở hoa, lò xo bật ra tách đôi chữ, tờ giấy gấp mở ra từng nếp, và bàn tay vẽ thò vào dán sticker. Mỗi bài thường có vài câu như vậy, và hai câu cao trào liền nhau không bao giờ trùng kiểu.
  - **Câu dồn dập**: Câu hát nhanh được gạch dưới từng chữ, có vệt tốc độ và khung hình giật theo nhịp.
  - **Câu xếp chồng**: Hai hoặc ba câu liền nhau được nối với nhau bằng mũi tên, ngoặc nhọn, chữ "vs", đường lượn, khung giấy kẻ ô, số thứ tự 1 2 3, bậc thang hay nét gạch nháp.
  - **Mỗi kiểu nhạc một bộ hình vẽ riêng**: Mẫu 8 nhận ra bài đang phát thuộc kiểu nhạc nào dựa vào thể loại của nghệ sĩ, lời bài hát và nhịp hát, rồi chọn hình vẽ và bất ngờ hợp với bài:
    - **Rock, metal**: tia sét, vết nứt, chữ vỡ thành mảnh, dây đàn đứt, chữ bị xé đôi.
    - **Rap, hip-hop**: vương miện, sơn chảy, bình xịt vẽ graffiti sau chữ, micro rơi xuống nảy lên, băng dính dán chéo.
    - **Nhạc nhảy, điện tử**: sóng âm, quả cầu disco hạ xuống, cột âm lượng nhảy theo tiếng hát, tia laser quét qua chữ.
    - **Nhạc êm, không lời**: mây, giọt nước loang thành vòng, chiếc lá rơi đáp lên chữ, vầng trăng lên sau chữ.
    - **Jazz, blues, soul**: nốt nhạc, đĩa than lăn vào rồi quay, làn khói bay lên, kèn thổi ra nốt nhạc.
    - **Anime, nhạc phim**: ngôi sao bốn cánh lóe sáng, giọt mồ hôi, dấu giận, vệt tập trung kiểu truyện tranh, cánh hoa anh đào bay qua.
    - **Dân ca, đồng quê**: mặt trời mọc sau chữ, đàn chim bay qua, mầm cây mọc ra từ chữ.
    - Bài ballad tình cảm vẫn giữ bộ hình vẽ ngọt ngào như cũ, kể cả khi ban nhạc chơi rock. Khi không có mạng, Nutsty đoán theo lời và nhịp hát.
  - **Bảng tùy chỉnh riêng cho mẫu 8**: Bấm nút "Tùy chỉnh" trên thẻ mẫu 8 trong Cài đặt để mở một bảng có khung xem trước lớn. Ở đó bạn chọn được:
    - **Bộ hiệu ứng**: Để Tự động thì Nutsty chọn theo thể loại bài hát, và nút Tự động ghi luôn bộ đang được chọn. Muốn thì ép hẳn một trong 8 bộ: Ngọt ngào, Rock, Rap, Nhảy, Êm dịu, Jazz, Anime, Dân ca. Rê chuột lên từng bộ để đọc nó vẽ những gì.
    - **Câu cao trào**: Tự nhiên (chỉ khi bài chậm lại), Nhiều (thường xuyên hơn nhưng không hai câu liền nhau) hoặc Mọi câu.
    - **Hình vẽ**: Ít, Vừa hoặc Nhiều hình vẽ quanh chữ.
    - **Chất phim cũ**: Bật hoặc tắt hạt nhiễu và vết xước.
  - **Biết ngay mẫu 8 đang dùng bộ nào**: Góc khung xem trước của mẫu 8 ghi tên bộ hiệu ứng hợp với bài đang phát.
- **Mẫu 7: Sân khấu chữ**: Lời hiện thành từng chồng tối đa ba câu, từ quan trọng nhất to và mang màu của hình nền. Mỗi câu một kiểu chữ và một góc máy riêng, có hạt phim cũ, vết xước và sợi tóc máy chiếu, chữ viết tay và chữ bút dạ. Lời bè trong ngoặc đứng riêng một cột bên cạnh. Từ tục bị che dưới một thanh đen nhấp nháy. Khi bài nghỉ lâu có chấm chờ chạy dần. Câu rời đi bằng cách bay lên, bị gạch ngang, bị lem hoặc bị vẽ đè.
- **Mẫu 6: Biến hóa chuyển động**: Từng chữ cái chuyển động theo tâm trạng của bài (sôi động, êm, nhiễu hay xoay vòng), mỗi câu một kiểu chuyển động mới.
- **Mẫu 5: Biểu cảm Mochy**: Từ được hát to sẽ phóng lớn, các câu xếp chồng lên nhau. Từng chữ hiện ra lần lượt, hơi mờ rồi rõ dần, chữ cái nhấc lên khi được hát và có vệt sáng màu đuổi theo lời.
- **Xem trước mẫu ngay trên thẻ chọn**: Mỗi thẻ trong danh sách mẫu lời bài hát hiện lời trên chính hình nền của bạn, kể cả hình nền video. Thẻ đang chọn và thẻ bạn rê chuột vào sẽ chạy thật theo bài đang phát, các thẻ còn lại đứng yên ở một khung hình để máy chạy nhẹ trên cả Linux và Windows. Khi chưa phát gì, thẻ dùng một bài mẫu có sẵn.
- **Mẫu Apple Music đẹp hơn**: Lời trượt mượt vào giữa, câu dài tự xuống dòng, câu xa mờ dần như ống kính máy ảnh, có bóng đổ nhẹ và lời bè nở ra ngay dưới câu chính.
- **Vòng tua nhạc quanh ảnh bìa**: Ở bảng bên của mẫu Mochy, vòng quanh ảnh bìa cho biết bài đang ở đâu và kéo được để tua.

### Fixed
- **Mẫu Điện ảnh Serif lại mang màu hình nền**: Lời bài hát ở mẫu 1 lại đổi màu theo hình nền như trước.
- **Mẫu 7 và 8 luôn mở được**: Có lúc đổi sang hai mẫu này khi Nutsty đang chạy thì lời không hiện. Giờ đổi lúc nào cũng hiện đúng.

## [2.2.0] - 2026-11-18

### Added
- **Thẻ người nghe của riêng bạn**: Bấm ảnh đại diện ở góc trên để mở trang hồ sơ. Ở đó có một tấm thẻ vàng mang tên, ảnh, số thẻ và ngày bạn tham gia Nutsty. Thẻ nghiêng theo chuột, kéo được rồi bật về chỗ cũ, bấm vào thì lật ra mặt sau có mã vạch. Bên phải có chữ NUTSTY khổng lồ trôi chậm lên trên.
- **Lời chào lần đầu**: Lần đầu mở bản mới, tấm thẻ bay vào giữa màn hình cùng pháo giấy và một lời chào lớn, rồi bay vào ảnh đại diện ở góc trên. Người mới cài và người dùng cũ nhận lời chào khác nhau. Bấm bất kỳ đâu để bỏ qua.
- **Trang hồ sơ**: Bấm vào thẻ, ảnh, tên và số thẻ bay vào đúng chỗ trên trang hồ sơ. Trang này cho xem tổng thời gian nghe theo từng khoảng thời gian, những bài nghe gần đây, danh sách phát của bạn và các nghệ sĩ bạn nghe nhiều nhất. Bấm vào một bài đã nghe để phát lại ngay.
- **Đếm thời gian nghe thật**: Nutsty ghi lại thời gian bạn thật sự nghe từng bài. Một bài được tính là một lượt khi bạn nghe đủ 30 giây, nghe lại từ đầu ở chế độ lặp một bài thì được tính thêm lượt mới.
- **Tổng kết tháng**: Cào lớp phủ trên mã vạch ở mặt sau tấm thẻ để mở bản tổng kết tháng của bạn. Khi cào có đồng xu bạc theo tay, vụn rơi ra từ chỗ vừa cào, tiếng sột soạt to nhỏ theo tốc độ tay và thẻ rung nhẹ. Cào gần hết thì phần còn lại tự bong ra. Màn hình chớp mắt một cái rồi thẻ bay đi, bản tổng kết hiện ra với chữ NUTSTY xoay từ dọc sang ngang. Các trang lần lượt cho xem thời gian nghe, nghệ sĩ nghe nhiều nhất cùng bài hát của họ lơ lửng bên cạnh, bài hát yêu thích kèm đĩa nhạc của nghệ sĩ nằm dưới ảnh bìa, một bức tường ảnh bìa các bài bạn đã nghe trong tháng và một tờ hóa đơn. Mỗi trang phát một đoạn ngắn của bài liên quan. Nhạc đang phát nhỏ dần khi mở và to dần trở lại khi đóng. Khi kết thúc, chữ NUTSTY xoay về dọc và tấm thẻ bay về chỗ cũ trên trang hồ sơ.
- **Trang thống kê chi tiết**: Trên trang hồ sơ, bấm "Xem thống kê chi tiết" để xem bạn nghe gì trong cả năm. Kéo hoặc bấm vào thước tháng ở trên cùng để chọn tháng, hoặc chọn năm khác. Trang cho xem thể loại bạn nghe nhiều nhất, nghệ sĩ và bài hát hàng đầu, bạn nghe nhiều vào ngày nào trong tuần và giờ nào trong ngày. Bấm vào từng thẻ để mở rộng xem thêm. Số liệu chỉ nằm trên máy bạn.
- **Thông tin phiên bản**: Cuối trang hồ sơ có thẻ cho biết bạn đang dùng phiên bản nào. Bấm "Giới thiệu" để xem lại những gì mới trong bản này.
- **Tổng kết mờ dần ở mép**: Trong tổng kết tháng, những gì chạy ra mép trên và mép dưới, như dải ảnh nghệ sĩ, tường ảnh bìa, tờ hóa đơn hay hàng chữ lớn chạy trên nền, giờ tan dần vào nền thay vì bị cắt ngang. Tờ hóa đơn mờ ở hai đầu ngay từ lúc mở, nên cuộn xuống rồi cuộn lên lại vẫn trông y như cũ. Ở chế độ nhẹ, hiệu ứng này được tắt để máy đỡ phải vẽ.
- **Lời chào và câu chữ vui hơn**: Mỗi lần mở Nutsty, lời chào trên Trang chủ, những dòng hiện khi danh sách hay hàng đợi còn trống, lúc đang tải và các câu trong trang thống kê được chọn ngẫu nhiên từ vài câu khác nhau, có câu tếu, có câu kiểu giới trẻ. Câu đã chọn giữ nguyên tới lần mở app sau. Tên các mục và các nút vẫn giữ nguyên để bạn dễ tìm. Có thêm lời chào riêng cho buổi khuya.
- **Chọn điều xảy ra khi đóng cửa sổ**: Trong Cài đặt có mục "Khi đóng cửa sổ" với hai lựa chọn. "Trình phát nhỏ" hiện ô nhạc vuông trên màn hình nền. "Chỉ phát nhạc" không hiện gì, nhạc vẫn phát và bạn mở lại Nutsty từ thanh tác vụ hoặc khay hệ thống.
- **Nút đóng trên trình phát nhỏ**: Góc trên bên phải trình phát nhỏ có nút X. Bấm vào để chọn ẩn trình phát nhỏ mà nhạc vẫn phát, hoặc thoát hẳn Nutsty. Không cần tìm biểu tượng ẩn trong khay hệ thống nữa.
- **Lời bài hát trên màn hình nền đã quay lại trên Windows**: Ô lời bài hát nổi trên màn hình nền giờ hiện trở lại trên Windows, không còn che màn hình bằng một khung đen hay giành mất chuột và bàn phím. Khi bị cửa sổ khác che kín, lời bài hát tạm ngừng vẽ để máy đỡ nặng.

### Fixed
- **Thanh phát nhạc luôn trong như kính**: Trước đây lớp kính mờ của thanh phát nhạc chỉ cập nhật khi cuộn ở Trang chủ, ở trang khác phải chạm vào thanh mới thấy đúng nền phía sau. Giờ cuộn ở bất kỳ đâu hay chuyển bài, lớp kính đều cập nhật theo mà máy vẫn nhẹ.
- **Tổng kết không còn lộ bài hát nghe nhiều nhất**: Khi bài nghe nhiều nhất là của nghệ sĩ nghe nhiều nhất, trang nghệ sĩ từng phát luôn bài đó, nên tới trang bài hát là đã biết trước đáp án. Giờ trang nghệ sĩ phát một bài khác của chính nghệ sĩ đó. Nếu bạn chỉ nghe đúng một bài của họ, mỗi lần mở tổng kết Nutsty gợi ý ngẫu nhiên một bài nổi tiếng khác của nghệ sĩ để bạn thử nghe. Khi bạn đã nghe thêm bài khác của họ, trang hiện luôn bài đó.
- **Kéo thẻ để cào được cả khi đã cuộn xuống**: Trước đây phải cuộn trang hồ sơ lên tận đầu mới kéo thẻ xuống để cào được. Giờ kéo thẻ xuống ở đâu cũng được, trang tự cuộn về đầu rồi mở lớp cào.
- **Cuộn được tới cuối trang hồ sơ và trang thống kê**: Phần cuối hai trang này không còn bị thanh phát nhạc che mất.
- **Lớp cào trên thẻ không còn rơi vụn lỗi**: Vụn rơi ra khi cào giờ hiện đều và đúng chỗ.
- **Không còn chữ lẫn tiếng Anh và tiếng Việt**: Nhiều chỗ trước đây hiện tiếng Anh khi đang dùng tiếng Việt, hoặc ngược lại. Giờ mỗi ngôn ngữ hiện đúng ngôn ngữ đó. Các biểu tượng cảm xúc còn sót cũng được thay bằng biểu tượng của Nutsty.
- **Thông báo thành công trong Cài đặt hiện đúng màu**: Khi dùng tiếng Việt, thông báo đã lưu thành công từng hiện màu đỏ như báo lỗi. Giờ chỉ lỗi mới hiện màu đỏ.
- **Ghi chú vừa đăng không còn biến mất trên Windows**: Trên những máy Windows chỉ cài Nutsty mà không có Python, ghi chú vừa đăng không lên được và biến mất ở lần làm mới tiếp theo. Giờ ghi chú được đăng bình thường.
- **Người dùng tên Shiraori giữ đúng tên**: Trước đây tên này bị coi như tên tạm và có thể bị thay bằng tên khác. Giờ tên của bạn được giữ nguyên.
- **Bản Windows tự cập nhật thư viện đi kèm**: Khi bản mới cần thư viện mới hơn, lần mở đầu tiên tự cài lại cho đúng thay vì dùng bản cũ. Biểu tượng động cần thư viện mới này, nên máy dùng bản cũ sẽ thấy biểu tượng đứng yên kèm lời nhắc cập nhật.
- **Đóng cửa sổ vẫn giữ biểu tượng trên thanh tác vụ**: Trên Windows, khi đóng cửa sổ, Nutsty thu xuống thanh tác vụ thay vì biến mất. Bấm vào biểu tượng là mở lại ngay. Bấm một lần vào biểu tượng trong khay hệ thống cũng mở lại cửa sổ.
- **Không còn cửa sổ đen nháy lên khi đổi bài**: Trên Windows, mỗi lần đổi bài từng có một cửa sổ dòng lệnh màu đen hiện lên rồi tắt, trông như phần mềm lạ. Giờ không còn cửa sổ nào hiện lên nữa.
- **Thoát là tắt nhạc**: Chọn thoát Nutsty thì nhạc dừng luôn, không còn phát tiếp sau khi ứng dụng đã tắt.
- **Nhẹ máy hơn**: Trên Windows, Nutsty chạy gọn trong một tiến trình thay vì ba, đỡ tốn bộ nhớ.
- **Lời chào hiện đúng tên ngay từ đầu**: Lời chào khi mở bản mới không còn hiện thoáng qua một tên khác trước khi đổi sang tên của bạn.
- **Bấm và kéo trình phát nhỏ chính xác hơn**: Một cú bấm hơi rung tay không còn bị tính là kéo, nên lần bấm đầu tiên luôn có tác dụng.

## [2.1.0] - 2026-11-17

### Added
- **Sao lưu và khôi phục thư viện**: Vào Cài đặt, mục Tài khoản, phần Sao lưu danh sách phát. Bấm "Xuất file" để lưu vào một file toàn bộ danh sách phát bạn tự tạo, các danh sách đã yêu thích, bài hát yêu thích và danh sách bài đã tải về, rồi giữ file đó trong USB, Google Drive hay gửi qua tin nhắn. Khi đổi máy hoặc cài lại Windows, bấm "Nhập file" và chọn file đó để lấy lại tất cả. Nhập file chỉ thêm vào chứ không xóa gì: danh sách chưa có sẽ được thêm mới, danh sách đã có sẽ được bổ sung những bài còn thiếu, nên nhập lại nhiều lần cũng không bị trùng.
- **Mục "Của bạn" trên Trang chủ**: Ngay dưới lời chào và hàng ghi chú của bạn bè là các ô Bài hát yêu thích, Đã tải và những danh sách phát của bạn. Bấm vào ô để mở, di chuột lên ô rồi bấm nút tròn để phát ngay. Danh sách đang phát luôn đứng đầu và có biểu tượng sóng nhạc.
- **Tự tạo ảnh bìa cho danh sách phát**: Trong bảng sửa danh sách phát, chọn ảnh bìa từ máy hoặc tự tạo một bìa mới với tên danh sách, chọn kiểu chữ, màu và mẫu dựng sẵn. Chữ tiếng Việt có dấu hiển thị đúng font. Bìa tạo ra luôn bo góc gọn gàng, không còn viền đen ở góc.
- **Bảng sửa danh sách phát mới**: Bố cục gọn gàng hơn, xem trước ảnh bìa ngay khi chỉnh, các nút mang màu của bài đang phát.
- **Trung tâm thông báo**: Bấm biểu tượng chuông để xem lại những thông báo đã qua (thêm vào danh sách phát, tải xong, lời mời nghe cùng...). Thông báo nổi cũng có biểu tượng riêng cho từng loại, dễ nhận ra hơn.
- **Lặp lại và phát ngẫu nhiên đúng kiểu**: Nút lặp có ba chế độ: tắt (hết danh sách thì dừng), lặp cả danh sách, và lặp một bài. Phát ngẫu nhiên giờ phát hết mọi bài trong danh sách rồi mới quay lại bài đã nghe, không còn một bài bị lặp lại liên tục, và nút bài trước quay về đúng bài vừa nghe.
- **Thư viện sắp xếp lại**: Ba mục Danh sách phát, Yêu thích và Đã tải nằm trong một thanh chọn bo tròn, có vệt sáng trượt mượt sang mục bạn chọn. Thư viện mở sẵn ở Danh sách phát và nhớ mục bạn xem lần trước.

### Fixed
- **Tiêu đề thư viện không còn bị cắt khi mở bảng cạnh bên**: Khi màn hình hẹp, tiêu đề và thanh chọn mục tự xuống hàng thay vì bị cắt mất ở hai bên.
- **Góc bảng cạnh bên không còn viền đen**: Bốn góc bo của bảng áp phích cạnh bên giờ mịn, không còn răng cưa tối.
- **Đóng màn hình Đang phát không còn nháy**: Khi thu nhỏ ảnh bìa về thanh phát nhạc, màn hình phía sau không còn lộ ra một thoáng trước khi hiệu ứng bắt đầu.
- **Thông báo căn giữa khi di chuột**: Vùng sáng khi di chuột lên một thông báo nằm cân giữa, không còn dính sát mép trái.
- **Bản Windows mở được trở lại**: Một số máy Windows báo lỗi "Failed to load QML root object" và không mở được ứng dụng sau khi cài bản 2.0.0. Lỗi này đã được sửa, ứng dụng mở bình thường như trước.
- **Sửa tên và ảnh bìa danh sách phát cùng lúc không còn bị mất**: Trước đây khi vừa đổi tên vừa đổi ảnh bìa trong một lần sửa, đôi khi chỉ một trong hai thay đổi được giữ lại. Giờ cả hai luôn được lưu.
- **Mở thư mục chứa bài hát trên Windows**: Lựa chọn mở thư mục chứa file trong menu chuột phải của bài hát giờ hoạt động trên Windows, mở đúng thư mục trong File Explorer.
- **Thay đổi danh sách phát luôn được lưu đủ**: Trước đây khi thêm, xóa hay sắp xếp nhiều bài liên tiếp thật nhanh, hoặc vừa chuyển danh sách từ Spotify vừa sửa một danh sách khác, đôi khi có thay đổi bị mất sau khi mở lại ứng dụng. Giờ mọi thay đổi được lưu lần lượt và không cái nào bị ghi đè.
- **Thông báo danh sách phát nói đúng sự thật**: Các thông báo như "Đã thêm vào danh sách phát" hay "Đã tạo danh sách phát mới" chỉ hiện khi thay đổi đã thật sự được lưu. Nếu không lưu được, ứng dụng báo lỗi và đưa danh sách về đúng như đang lưu, thay vì hiện như đã xong.
- **Danh sách đang mở luôn hiện mới nhất**: Khi đang xem một danh sách phát, mọi thay đổi (đổi tên, thêm bài, bỏ yêu thích...) hiện ngay trên màn hình đó và trong ô tìm bài để thêm, không còn chỗ cũ chỗ mới.

## [2.0.0] - 2026-11-16

### Added
- **Công tắc Chế độ nhẹ trong Cài đặt**: Vào Cài đặt, mục Tài khoản, chọn Chế độ nhẹ. Tự động (mặc định) chỉ bật khi máy không có card đồ họa, Bật dùng cho laptop yếu hay bị giật, Tắt luôn giữ đủ hiệu ứng. Khi bật, nền ảnh bìa và sóng âm đứng yên, mép danh sách không mờ dần và thanh thời gian cập nhật thưa hơn để máy chạy mượt và mát hơn.
- **Mời bạn bè nghe cùng**: Khi đang nghe nhạc, mở danh sách người nghe cùng trên thanh phát nhạc và chọn "Mời thêm bạn bè", hoặc bấm "Mời nghe cùng" trong ghi chú của bạn bè. Người được mời thấy một thông báo kèm bìa đĩa, tên bài và ảnh đại diện của bạn, chỉ cần bấm "Nghe cùng" là vào phát cùng lúc, hoặc "Để sau" để bỏ qua. Lời mời hết hạn sau 2 phút, mỗi người chỉ được mời lại sau 30 giây, và nếu người nhận đang nghe cùng ai khác thì thông báo sẽ nhắc rằng nhận lời sẽ rời phiên hiện tại.
- **Bình luận YouTube ngay trong bảng bên phải**: Nút mới ở giữa đáy bảng bên phải mở danh sách bình luận của bài đang nghe, kèm ảnh đại diện, thời gian, lượt thích và dấu bình luận đã ghim. Cuộn xuống để xem thêm, bấm vào một bình luận để xem các phản hồi. Khi đã đăng nhập Google, bạn có thể viết bình luận, trả lời người khác và bấm thích bình luận ngay tại đó.
- **Bảng bên phải đóng lại mượt mà**: Khi đóng bảng ở mục Bình luận hoặc Phát tiếp theo, bảng giữ nguyên lớp kính mờ và màu sắc trong lúc trượt đi thay vì chuyển sang màu xám đen. Bảng cũng cao bằng khu vực nội dung bên trái để hai bên thẳng hàng.
- **Mờ dần ở mép khi cuộn**: Trang chủ, thư viện, nghệ sĩ, danh sách phát, tìm kiếm, các hàng thẻ lướt ngang, thanh bên và các bảng cài đặt, bạn bè giờ đều mờ dần ở mép còn nội dung phía sau, nhìn mềm mại thay vì bị cắt ngang. Mép nào đã cuộn tới cùng thì hiện rõ. Bạn có thể tắt hiệu ứng này trong Cài đặt nếu máy yếu bị giật khi cuộn. Cả ba mục Lời bài hát, Bình luận và Phát tiếp theo trong bảng bên phải dùng lớp kính trong suốt nhìn xuyên xuống dưới, vẫn giữ độ đậm để dễ đọc.
- **Bảng bên phải trông liền mạch và cao cấp hơn**: Cả ba mục Lời bài hát, Bình luận và Phát tiếp theo dùng chung một nền kính mờ theo bìa đĩa, riêng hai mục danh sách được làm đậm hơn một chút cho dễ đọc. Chữ mờ dần ở mép trên và mép dưới khi cuộn, ba nút ở đáy gom vào một khung bo tròn có vệt sáng trượt theo mục đang chọn, góc bo các lớp lồng nhau khớp với nhau và chữ phụ sáng rõ hơn.
- **Chuyển bài mượt mà**: Bật trong Cài đặt để bài đang phát nhỏ dần trong lúc bài kế tiếp to dần lên, không còn khoảng lặng giữa hai bài. Bạn chọn thời lượng hòa trộn 3, 6, 9 hoặc 12 giây. Khi bạn tạm dừng, chuyển bài hay tua giữa chừng, bài mới được giữ lại ngay lập tức.
- **Tự động hòa trộn**: Ứng dụng nghe trước đoạn cuối của bài đang phát và đoạn đầu của bài kế tiếp để chọn đúng lúc chuyển: bài kết thúc đột ngột thì hòa nhanh, bài có đoạn nhỏ dần dài thì hòa chậm, đồng thời bỏ qua khoảng im lặng ở đầu và cuối bài. Hoạt động với cả nhạc trực tuyến lẫn nhạc đã tải về.
- **Chuyển bài kiểu đa nhiệm khi hòa trộn**: Gần cuối bài, bìa đĩa đang phát thu nhỏ lại và trượt sang trái, bìa bài tiếp theo trượt vào bên phải với cùng kích thước, những hạt sáng mang màu hai bìa bay qua lại giữa chúng. Khi hòa trộn xong, bìa bài cũ trượt đi và bìa bài mới phóng to về giữa, mượt như khi vuốt chuyển ứng dụng trên điện thoại.
- **Chữ "Cooking" khi đang hòa trộn**: Trong lúc hai bài hòa vào nhau, dòng thông số âm thanh dưới thanh thời gian được thay bằng chữ "Cooking" với một vệt sáng lướt từ trái sang phải, rồi trở lại như cũ khi chuyển bài xong.
- **"Cooking" trên thanh phát nhạc**: Suốt lúc hòa trộn, giữa thanh phát nhạc hiện chữ "Cooking" lấp lánh thế chỗ dòng thông số âm thanh, dù bạn chỉnh thời gian hòa trộn dài hay ngắn. Tên bài và ảnh bìa nhẹ nhàng trượt lên nhường chỗ, chữ "Cooking" trồi lên với các chữ cái xích lại gần nhau; khi bài mới đã chuyển xong, "Cooking" chìm xuống và tên bài cùng ảnh bìa quay về. Thời gian của bài mới chạy ngay và độ dài hiện sẵn.
- **Không còn tự phát lại từ đầu**: Bài hát đã tải về đôi lúc tự quay lại từ đầu khi tua gần cuối thay vì chuyển sang bài tiếp theo. Giờ bài chuyển tiếp bình thường, và chữ "Cooking" hiện ở mỗi lần hòa trộn kể cả khi tua liên tục.
- **Bìa bài cũ không còn bị trùng bìa bài mới**: Khi hòa trộn, đôi lúc bìa bên trái (bài đang hết) lại hiện thành bìa của bài sắp phát, nhất là với bài có ảnh động. Giờ bên trái luôn giữ đúng bìa bài cũ cho tới khi chuyển xong.
- **Trang chủ, thể loại và bạn bè mở nhanh hơn hẳn**: Trước đây mỗi lần ứng dụng hỏi dữ liệu đều phải khởi động lại phần xử lý từ đầu, mất gần một giây. Giờ phần đó luôn sẵn sàng, nên những gì đã có sẵn hiện ra gần như ngay lập tức và nhiều mục tải cùng lúc không còn phải xếp hàng chờ nhau. Khi không dùng một lúc, ứng dụng tự trả lại bộ nhớ.
- **Quản lý bộ nhớ đệm trong Cài đặt**: Xem nhạc, ảnh và lời bài hát đang chiếm bao nhiêu dung lượng, chọn mức tối đa 1 GB, 1,5 GB hoặc 2 GB, và dọn dẹp chỉ với một nút. Khi đầy, bài lâu chưa nghe lại sẽ được xóa trước. Dọn dẹp không đụng tới tài khoản, lịch sử nghe và lời bài hát bạn đã chọn.
- **Bìa hai bên không còn nháy ô trống**: Lúc hòa trộn, bìa bên trái hoặc bên phải đôi khi hiện ô trống một thoáng rồi mới ra ảnh thật. Giờ ảnh bìa được chuẩn bị sẵn từ trước, và mỗi bìa chỉ hiện ra khi ảnh đã sẵn sàng.
- **Lời bài hát bảng cạnh bên chuyển câu đa dạng như Mochy**: Khi giữa hai câu có khoảng nghỉ, câu cũ bay lên tan biến và câu mới trồi lên đúng vị trí đó. Khi hai câu hát nối liền nhau, câu sau chờ sẵn bên dưới rồi trượt lên thế chỗ khi câu trên bay đi. Từng chữ lần lượt hiện ra, phóng nhẹ và hết nhòe; khi rời đi thì mờ dần, bay lên và nhòe đi, chạy mượt theo đúng tần số làm tươi của màn hình.
- **Chữ sáng dần theo từng ký tự đúng nhịp hát**: Lời bài hát trên bảng cạnh bên sáng lên theo từng chữ cái đúng khoảnh khắc ca sĩ hát tới, không còn sáng cả từ một lúc hay giật cục. Khi tua bài hay mở bảng giữa chừng, câu đang hát cũng hiện ra nhẹ nhàng thay vì bật lên đột ngột.
- **Chọn nguồn lời bài hát ngay trong menu ba chấm**: Mỗi nguồn hiển thị có lời hay không và loại chạy chữ (theo từng từ hoặc theo từng câu) trước khi bạn chọn; danh sách dài có thể cuộn gọn gàng.
- **Thanh thể loại kiểu viên nhộng**: Thanh chọn thể loại cảm xúc mang phong cách giống thanh chuyển chế độ ở màn hình Đang phát; thể loại đang chọn tự đổi màu theo ảnh bìa hoặc hình nền máy tính.
- **Ảnh bìa bảng cạnh bên phát quang**: Đường cong dưới ảnh bìa tỏa ánh sáng theo màu ảnh bìa thay cho bóng đổ tối, giúp mắt tập trung vào bài hát.
- **Biểu tượng lời bài hát mới** trên thanh phát nhạc, rõ ràng và đẹp mắt hơn.
- **Đảo thể loại thông minh tại trung tâm thanh điều hướng (Dynamic Mood Island)**: Toàn bộ 11 thể loại cảm xúc được tích hợp tinh tế vào chính giữa thanh công cụ trên cùng. Ở trạng thái nghỉ, toàn bộ thể loại được thu gọn thành một viên ngọc nhỏ nhắn `[ Tất cả ]` ngay tại tâm màn hình. Khi nhấp chuột, thanh dock kính mờ nhẹ nhàng bung mở hiển thị trọn vẹn 11 thể loại cảm xúc kèm viên ngọc lướt êm ái theo thể loại được chọn, và tự động thu gọn lại sau 4.5 giây hoặc ngay khi chọn xong thể loại, giải phóng không gian trang chủ luôn rộng mở và thanh thoát. Đảo thể loại tự ẩn khi bạn mở màn hình Đang phát.
- **Khôi phục hoạt ảnh gợn sóng nhịp nhàng cho bài hát (Mochy Ripple Wave Animation)**: Khôi phục trọn vẹn hiệu ứng gợn sóng xếp tầng khi tải trang chủ hoặc đổi thể loại cảm xúc. Từng thẻ bài hát lướt nhẹ từ dưới lên với độ trễ 35 mili-giây nhịp nhàng tạo chiều sâu thị giác sống động và nghệ thuật. Hiệu ứng chỉ xuất hiện một lần duy nhất khi nạp mới hoặc đổi thể loại, khi cuộn trang xem lại các bài hát đã tải sẽ hoàn toàn cố định và mượt mà.
- **Màn hình Đang phát mới phong cách tối giản**: Ảnh bìa vuông thu gọn nằm chính giữa, tỏa quầng sáng mềm mại mang đúng hai màu chủ đạo của ảnh bìa và tự đổi màu êm dịu khi chuyển bài. Tên bài hát, ca sĩ và bộ điều khiển trắng tinh giản được căn giữa gọn gàng ngay bên dưới.
- **Thanh chuyển chế độ dạng viên nhộng**: Ở góc trên bên phải, bạn chuyển nhanh giữa Ảnh bìa, Lời bài hát và Danh sách chờ chỉ với một chạm. Nút Hẹn giờ tắt nhạc cũng nằm ngay tại đây, kèm chấm nhỏ báo hiệu khi hẹn giờ đang chạy.
- **Thanh âm lượng cân đối**: Thanh âm lượng nằm gọn giữa nút phát ngẫu nhiên và nút lặp lại, hai đầu có biểu tượng loa nhỏ (bật/tắt tiếng) và loa lớn (tăng âm lượng) đối xứng hài hòa.
- **Menu ba chấm đầy đủ**: Bấm nút ba chấm cạnh tên ca sĩ để yêu thích, thích, không thích bài hát hoặc chọn nhanh nguồn lời bài hát (Apple Music, Spotify, LRCLIB, KuGou...) mà không cần mở Cài đặt; lời bài hát được tải lại ngay theo nguồn vừa chọn.
- **Biểu tượng chờ biến hình sinh động**: Khi đang tìm lời bài hát, một hình khối mềm mại vừa xoay vừa biến hình liên tục (bánh quy, bông hoa, cỏ bốn lá...) thay cho vòng xoay đơn điệu, kể cả trên bảng áp phích cạnh bên.
- **Màn hình trống thân thiện**: Danh sách phát chưa có bài hát, mục yêu thích trống, hàng đợi trống hay lịch sử tìm kiếm trống đều có hình minh họa và lời gợi ý rõ ràng, kèm nút tìm và thêm bài hát ngay.
- **Tìm lời bài hát nhanh hơn**: Mỗi lần tìm lời bài hát luôn kết thúc trong vòng vài giây và chọn ngay phiên bản chạy chữ theo từng từ tốt nhất, không còn phải chờ các nguồn chậm.
- **Bảng áp phích nghệ thuật cạnh bên (Mochy Side Panel)**: Bấm vào thanh phát nhạc bên dưới để mở nhanh bảng áp phích trình diễn lời bài hát và ảnh bìa khổ lớn cạnh bên màn hình. Thanh phát nhạc tự động lướt sang trái và co giãn cân xứng nhường chỗ cho bảng áp phích, mang lại trải nghiệm xem lời bài hát sống động mà không che khuất danh sách nhạc.
- **Chuyển động thanh phát nhạc nhịp nhàng & chống bấm nhanh**: Khi bạn chuyển đổi qua lại giữa các màn hình hoặc bấm liên tục vào thanh phát nhạc, thanh lướt êm dịu với độ mượt mà cao, loại bỏ hoàn toàn cảm giác giật cục hay trễ khung hình.
- **Đồng bộ xóa bài hát tức thì khỏi thư viện**: Khi xóa bài hát tải về, bài hát sẽ biến mất ngay lập tức khỏi màn hình thư viện mà không cần tải lại trang, đồng thời tự động cập nhật danh sách và bộ nhớ đệm ngầm một cách liền mạch.
- **Lời bài hát song ca & đối đáp điện ảnh**: Tự động nhận diện và phân chia giọng hát nam nữ hoặc các ca sĩ song ca (như *Die With A Smile*, *Señorita*). Câu hát của từng ca sĩ được căn chỉnh trực quan hai bên trái - phải hoặc đồng ca ở giữa hài hòa, cố định vị trí chuẩn xác ngay từ khung hình đầu tiên.
- **Hiệu ứng chữ hoa nở tỏa sáng khi ngân nga**: Từng âm tiết khi ca sĩ ngân dài sẽ nở rộng mềm mại và tỏa quầng sáng êm dịu theo đúng nhịp điệu của bài hát, tạo cảm giác sống động như thưởng thức một MV âm nhạc nghệ thuật.
- **Chấm tròn đếm ngược dạo nhạc thông minh**: Khi bài hát có đoạn nhạc dạo (từ 4 giây trở lên), 3 dấu chấm tròn sẽ nhẹ nhàng bung nở và phát sáng đếm ngược từng nhịp điệu, giúp bạn biết chính xác thời điểm câu hát tiếp theo chuẩn bị bắt đầu.
- **Căn lề cân đối chuẩn xác theo ca sĩ**: Dấu chấm dạo nhạc được căn chỉnh thẳng tắp theo lề lời bài hát của từng ca sĩ (bên trái, bên phải hoặc đồng ca chính giữa), tạo nên bố cục cân đối và thuận mắt.
- **Quầng sáng tỏa tròn 360° tự nhiên**: Ánh sáng xung quanh các chấm tròn được hoàn thiện tỏa tròn mềm mại và chuyển màu sống động theo bìa bài hát.
- **Giọng hát bè tự động bung nở & thu gọn**: Các câu bè phụ trong ngoặc đơn tự động bung mở mềm mại khi cất tiếng và thu lại nhịp nhàng sau khi dứt câu, loại bỏ hoàn toàn hiện tượng chớp nháy hay biến mất đột ngột.
- **Cuộn trang thông minh & đệm chờ 3.5 giây**: Khi bạn lăn chuột hoặc kéo lướt lên xuống để xem lại lời bài hát trước đó, màn hình sẽ giữ nguyên vị trí cho bạn thoải mái đọc trong 3.5 giây mà không bị giật hay nhảy cóc về câu ca sĩ đang hát. Hết 3.5 giây không chạm chuột, danh sách sẽ tự động lướt êm ái trở lại câu hát hiện tại.
- **Lăn chuột siêu nhạy và mượt mà**: Khôi phục hoàn toàn khả năng lăn con lăn chuột trên toàn bộ danh sách lời bài hát với độ nhạy cao, cuộn trơn tru tự nhiên trên cả chuột rời và bàn rê cảm ứng máy tính xách tay.
- **Căn chỉnh tầm mắt quang học chuẩn phòng chiếu**: Khoảng trống phía trên danh sách lời bài hát được tối ưu vừa vặn, câu hát đang thể hiện luôn nằm đúng tầm mắt nhìn tự nhiên nhất, kết hợp hiệu ứng làm mờ quang học điện ảnh giúp bạn hoàn toàn đắm chìm vào bài hát.
- **Phát nhạc siêu tốc tức thì**: Nghe nhạc trực tuyến ngay trong tích tắc chưa đầy 1 giây, loại bỏ hoàn toàn cảm giác chờ đợi khi chọn bài mới.
- **Phát lại không cần mạng & không độ trễ**: Bài hát đã nghe sẽ được lưu trữ thông minh vào bộ nhớ đệm ổ cứng, bấm nghe lại là cất tiếng ngay lập tức (0 giây) kể cả khi mất kết nối mạng.
- **Hệ thống đa nguồn lời bài hát song song**: Tự động tìm kiếm đồng thời qua nhiều kho lời bài hát lớn hàng đầu (Apple Music, YouTube Music, LRCLIB, KuGou...) để chọn ra phiên bản lời chuẩn xác nhất với đúng ngôn ngữ gốc của bài hát.
- **Tùy chọn 9 nguồn lời bài hát linh hoạt**: Trong phần Cài đặt, bạn có thể tự do chọn nguồn lời bài hát yêu thích như Apple Music, SimpMusic, KuGou, Spotify hay phụ đề YouTube chính thức.
- **Thanh phát nhạc kính lỏng viên nhộng**: Thiết kế thanh điều khiển nổi dạng viên nhộng trong suốt hiện đại, làm mờ êm ái hình ảnh bên dưới giúp tên bài hát và ca sĩ luôn nổi bật, dễ nhìn.
- **Quầng sáng tỏa lan khi giữ chuột**: Khi bạn nhấn giữ vào thanh phát nhạc, thanh sẽ phóng to nhẹ nhàng và tỏa ra vầng sáng nam châm mềm mại bám theo con trỏ chuột.
- **Thanh trượt âm lượng dạng dọc**: Bấm vào biểu tượng loa để mở thanh điều chỉnh âm lượng dọc nhỏ gọn, hỗ trợ bấm chọn mức âm lượng tức thì hoặc lăn con lăn chuột cực kỳ thuận tiện.
- **Hàng đợi bài hát tiếp theo**: Bấm biểu tượng danh sách cạnh nút Thích để mở nhanh danh sách các bài hát chuẩn bị phát.
- **Nút Thích và Đóng tiện lợi**: Trái tim đổi sang màu đỏ rực rỡ khi bạn yêu thích bài hát; nút [✕] giúp dừng phát và làm gọn thanh phát nhạc khi cần.
- **Hiển thị chất lượng nhạc & nguồn lời bài hát**: Biết chính xác chất lượng âm thanh đang nghe (Opus, AAC, FLAC Lossless) cùng nguồn cung cấp lời bài hát (Spotify, Apple Music, LRCLIB) ngay dưới tên ca sĩ.
- **Lời bài hát chạy từng từ một**: Phân biệt và ghi chú rõ ràng những bài hát có hỗ trợ nhấc chữ phát sáng theo từng từ khớp với giọng hát ca sĩ.
- **Bộ điều khiển gốc siêu tốc**: Nâng cấp bộ cầu nối điều khiển âm nhạc chuyên dụng bằng ngôn ngữ Rust với tốc độ phản hồi chỉ 1 mili-giây, đảm bảo mọi thao tác bấm đều ăn ngay lập tức.
- **Khung xương chờ dập dềnh êm ái & Chuyển giao 3 nhịp quang học**: Khi ứng dụng nạp dữ liệu bài hát, các khung xương vị trí hiển thị một dải sóng ánh sáng nhẹ nhàng quét ngang toàn bộ danh sách. Khi dữ liệu xuất hiện, khung xương mờ dần êm dịu và bài hát lướt nhẹ vào vị trí mà không bị chớp giật hay nhảy hình đột ngột.
- **Hiệu ứng trượt tầng nối đuôi thanh lịch**: Các bài hát, album và danh sách phát khi xuất hiện lần đầu sẽ lần lượt lướt nhẹ từ dưới lên theo hiệu ứng xếp tầng bậc thang mềm mại, tạo chiều sâu thị giác sống động. Hệ thống ghi nhớ thông minh chỉ diễn hoạt một lần duy nhất, khi bạn cuộn lên xuống xem lại sẽ hoàn toàn cố định, trơn tru.
- **Lướt ngang danh sách bài hát siêu mượt**: Nâng cấp toàn bộ các hàng bài hát, album và video lướt ngang bằng cơ chế tái sử dụng khung hình ảo hóa. Dù danh sách có hàng trăm bài hát, ứng dụng chỉ vẽ các mục đang hiển thị trên màn hình, giúp thao tác lướt qua lại bằng chuột hoặc phím mũi tên nhẹ như bay, không tốn tài nguyên máy tính.
- **Cô lập vùng vẽ đồ họa & Nền kính lỏng thích ứng tĩnh**: Toàn bộ các sóng âm chuyển động và hiệu ứng nhịp điệu được cô lập gọn gàng trong ranh giới riêng biệt, ngăn chặn hoàn toàn việc vẽ lại không cần thiết toàn bộ cửa sổ kính mờ. Thanh phát nhạc tự động nhận biết khi đứng yên để ngắt vẽ lại nền kính, đưa mức tiêu thụ đồ họa lúc nghỉ về 0%.
- **Tự động xả sạch RAM và hạ tải thông minh khi ẩn hoặc không chạm**: Khi bạn chuyển sang làm việc trên ứng dụng khác hoặc thu nhỏ Nutsty thành widget góc màn hình, ứng dụng tự động giảm tần số làm mới, tạm dừng toàn bộ hiệu ứng chuyển động ngầm và chủ động thu hồi hàng trăm Megabyte bộ nhớ RAM trả lại cho hệ thống máy tính sau 15 giây. Khi bạn bấm quay lại, toàn bộ giao diện phục hồi tức thì với tốc độ 60 khung hình/giây.
- **Nền mờ kính lỏng siêu nhẹ & Mát máy (Blur Effect Cache)**: Ứng dụng kỹ thuật thu nhỏ ảnh trước khi làm mờ kết hợp chuẩn hóa các nấc làm mờ cố định, giúp hiệu ứng kính mờ và quầng sáng nền vẫn mềm mại như nhung nhưng cắt giảm tới 80% tải đồ họa và bộ nhớ VRAM của máy tính. Đồng thời, các lớp mờ bị che khuất sẽ tự động ngắt hoàn toàn để tiết kiệm pin tối đa.
- **Tối ưu hóa bộ nhớ chuyên sâu & Thu hồi tài nguyên đồ họa ngầm**: Tự động giải phóng các vùng đệm hình ảnh và khuôn cắt bo tròn ngay khi hình ảnh nằm ngoài màn hình hoặc bị ẩn. Tinh chỉnh bộ đệm nạp trước thông minh giúp cắt giảm hơn 370 Megabyte bộ nhớ hoạt động, mang lại trải nghiệm cực kỳ mát máy và tiết kiệm pin mà vẫn giữ trọn độ mượt mà khi cuộn lướt.
- **Nền chất lỏng sống động & Quầng sáng quét lời bài hát điện ảnh (Liquid Warp & Lagged Bloom Engine)**: Nâng cấp toàn diện trải nghiệm hình ảnh khi phát nhạc với công nghệ biến dạng chất lỏng 2 chiều thời gian thực. Bìa bài hát được chuyển hóa thành các dải lụa màu sắc mềm mại, liên tục cuộn trôi và thở theo nhịp điệu bài hát mà không làm nóng máy hay tốn pin. Tốc độ sóng được tinh chỉnh giảm xuống mức lững lờ, thư thái và quý phái (chu kỳ 50 giây tuần hoàn khép kín hoàn hảo), kết hợp đồng bộ tone màu đen huyền bí sâu thẳm dịu mắt xuyên suốt cả hai màn hình, triệt tiêu hoàn toàn hiện tượng chói lóa ánh trắng khi gặp ảnh bìa sáng màu.
- **Phân tách hoàn hảo cử chỉ Nhấn giữ (Hold) và Nhấp nhanh (Click) trên thanh phát nhạc**: Khôi phục trọn vẹn khả năng nhấn giữ chuột trái ở bất kỳ đâu trên thanh phát nhạc để kích hoạt hiệu ứng quầng sáng Spotlight rực rỡ và phóng to nhẹ theo con trỏ chuột mà không bị kẹt bởi tiêu đề hay tên nghệ sĩ. Thao tác nhấp chuột nhanh sẽ mở/đóng bảng áp phích cạnh bên dứt khoát, và khi buông chuột sau khi nhấn giữ ngắm Spotlight thì thanh nhạc tự động thu về êm đềm mà không làm gián đoạn hay đóng/mở bảng áp phích ngoài ý muốn.

### Fixed
- **Không còn ngốn CPU trên máy không có card đồ họa**: Trên máy ảo hoặc máy chưa cài driver card màn hình, mở Nutsty lên và phát nhạc từng chiếm tới 70-90% CPU. Giờ ứng dụng tự nhận ra và chuyển sang chế độ nhẹ: nền ảnh bìa đứng yên thay vì chuyển động, sóng âm cạnh ảnh bạn bè đứng yên, thanh thời gian cập nhật thưa hơn, mép danh sách không còn mờ dần khi cuộn. CPU chỉ còn khoảng 10-20%. Máy có card đồ họa bình thường vẫn giữ nguyên mọi hiệu ứng.
- **Nghe cùng không còn nhận lệnh lạ**: Sau khi rời phòng nghe cùng, đôi khi bạn vẫn bị coi là người nghe của chính chủ phòng cũ, và chủ phòng lại nhảy theo khi bạn tua bài. Giờ chỉ người đang thật sự ở trong phòng mới điều khiển được bài hát.
- **Tự dọn người nghe đã thoát**: Khi bạn bè tắt ứng dụng hoặc mất mạng mà không bấm rời phòng, khoảng nửa phút sau họ tự biến khỏi danh sách người nghe cùng kèm một thông báo nhỏ, thanh phát nhạc thu gọn lại như cũ.
- **Mở hai tài khoản cùng lúc trên một máy**: Cửa sổ thứ hai giờ phát đúng nhạc của chính tài khoản đó thay vì hiện bài của cửa sổ kia, và không còn bị bật trùng hai trình phát nhạc. Đóng một cửa sổ cũng không làm cửa sổ còn lại mất kết nối nữa.
- **Ghi chú không còn nháy**: Khi đăng hoặc xóa ghi chú, ghi chú cũ không còn thoáng hiện lại vài giây trước khi ghi chú mới xuất hiện.
- **Không còn tốn pin khi tạm dừng**: Trước đây, lúc nhạc đang dừng và cửa sổ đã ẩn đi, lời bài hát trên màn hình chính vẫn bị vẽ lại liên tục khiến máy nóng và tốn pin. Giờ khi bạn dừng nhạc, ứng dụng gần như không dùng tới bộ xử lý, nhẹ hơn hẳn trên máy cấu hình yếu.
- **Nhẹ bộ nhớ hơn**: Các cửa sổ ít dùng như quản lý bạn bè, ghi chú, hẹn giờ ngủ, danh sách tải về, tạo danh sách phát và có gì mới chỉ được tạo khi bạn mở và tự giải phóng sau khi đóng một lúc. Lời bài hát trên màn hình chỉ nạp kiểu hiển thị bạn đang dùng, ảnh bìa được giải mã vừa đúng kích thước hiển thị, thư viện nhạc không còn giữ sẵn toàn bộ ảnh bìa khi bạn đang ở màn khác, và phần xử lý phụ chạy nền chỉ bật khi thật sự cần rồi tự tắt sau một phút rưỡi rảnh.
- **Thanh phát nhạc gọn hơn, nút mới ở bảng bên phải**: Nút Lời bài hát và Danh sách chờ đã chuyển từ thanh phát nhạc xuống đáy bảng bên phải (bấm vào thanh phát nhạc để mở, bấm ảnh bìa để mở màn hình Đang phát). Nút nào đang không chọn sẽ mờ đi cho dễ nhìn. Các nút Nghe Cùng vẫn nằm trên thanh phát nhạc như cũ.
- **Nút Nghe Cùng trở lại trên thanh phát nhạc**: Khi có bạn nghe cùng, thanh phát nhạc giãn ra và hiện một viên nhỏ cạnh nút Thích. Trong đó có nút gửi bình luận bay để bạn bè thấy, và nút quản lý người nghe cùng (cho phép đổi bài, mời rời phiên). Nếu bạn đang nghe theo người khác, viên này hiện ảnh đại diện của họ kèm nút rời phiên. Khi phiên nghe cùng kết thúc, viên tự thu lại.
- **Bạn bè và ghi chú nhẹ máy hơn**: Việc cập nhật bạn bè, ghi chú, tin nhắn nghe cùng và bài đang nghe giờ được xử lý ngay trong phần lõi của ứng dụng. Phần xử lý nhạc trực tuyến không còn phải chạy suốt chỉ để làm việc này, nên khi bạn chỉ nghe nhạc, nó tự tắt và trả lại bộ nhớ.
- **Lời bài hát tiếng Việt bị tách chữ**: Sửa lỗi một số nguồn lời tách rời chữ cái như "n à o", giờ hiển thị đúng thành "nào".
- **Bảng bên lời bài hát**: Vùng ánh màu dưới bìa đĩa giờ mờ dần mượt mà, không còn bị cắt ngang thành một vệt tối ở gần cuối bảng.
- **Ảnh bìa khi chuyển bài**: Ảnh bìa của bài kế tiếp được chuẩn bị sẵn từ lúc bài đang phát còn khoảng 20%, nên khi chuyển bài không còn hiện nhầm ảnh bìa bài cũ, không nháy và không bị trống.
- **Bìa bên trái khi hòa trộn**: Bìa bài đang chuyển đi không còn thỉnh thoảng hiện nhầm ảnh của bài mới, và cả hai bìa chỉ hiện ảnh gọn gàng, không kèm chữ bên dưới.
- **Nút phát và thời lượng khi hòa trộn**: Trong lúc hai bài hòa vào nhau, nút phát vẫn hiện đang phát thay vì quay vòng chờ, và độ dài của bài mới hiện ngay thay vì 0:00.
- **Bìa bên trái không còn kẹt hình cũ**: Nếu bạn mở màn hình phát nhạc giữa lúc đang hòa trộn, bìa bên trái hiện đúng ảnh của bài đang chuyển đi thay vì một khung hình cũ của lần chuyển bài trước.
- **Bỏ qua bài không thích**: Khi bấm "Không thích" bài đang phát, ứng dụng chuyển sang bài kế tiếp trong hàng đợi thay vì quay lại phát bài đầu tiên.
- **Nền phía sau khi chuyển bài**: Nền màu chảy theo ảnh bìa giờ chuyển dần sang màu bài mới như chất lỏng đổi màu thay vì đổi đột ngột; khi hòa trộn, nền đổi màu cùng nhịp với âm thanh và hiệu ứng bìa đĩa.
- **Thể loại ở hai đầu thanh không còn lòi ra ngoài**: Các thể loại ở mép thanh được cắt gọn theo đường bo tròn, không còn viền đen bao quanh.
- **Quầng sáng ảnh bìa không còn vệt trắng**: Ánh sáng tỏa xuống dưới ảnh bìa mờ dần mềm mại thay vì bị cắt thành một mép thẳng trắng xóa.
- **Quầng sáng ảnh bìa tỏa tự nhiên**: Khắc phục hiện tượng quầng sáng quanh ảnh bìa bị chặn lại thành hình vuông khi tỏa xa, giờ ánh sáng lan mềm và bo tròn theo góc ảnh bìa.
- **Lời bài hát xuống dòng chuẩn xác**: Sửa lỗi câu hát đang chạy chữ bị ngắt dòng khác với câu tĩnh, khiến chữ nhảy vị trí khi chuyển câu.
- **Bố cục đáp ứng phẳng tuyệt đối cho hàng thẻ bài hát (Responsive Flush-Fit Carousel)**: Khắc phục triệt để hiện tượng mục "Nghe lại" (thẻ chữ nhật 16:9) và các hàng danh sách bài hát bị hở một khoảng trống lớn ở mép phải khi mở bảng áp phích hoặc bị xén dở dang khi mở rộng cửa sổ. Ứng dụng tự động tính toán số lượng thẻ vừa khít 100% bề rộng hiển thị theo tỷ lệ chuẩn, loại bỏ hoàn toàn tình trạng thẻ bị tàng hình vô lý, đảm bảo mọi hàng bài hát luôn dừng thẳng tắp sát mép nút điều hướng, chuẩn xác đến từng pixel ("không thiếu không dư").
- **Tự động chuyển bài mượt mà không bị ngắt tiếng**: Khắc phục triệt để hiện tượng bài hát khi phát hết không tự động chuyển sang bài tiếp theo mà lại bị dừng khựng ở trạng thái nghỉ, đảm bảo âm nhạc luôn ngân vang liên tục và liền mạch.
- **Khắc phục lỗi mất hiệu ứng quầng sáng Spotlight khi giữ chuột vào thanh phát nhạc**: Sửa triệt để xung đột sự kiện chuột giữa các vùng chữ và thân thanh phát, đảm bảo cử chỉ nhấn giữ để tỏa sáng và cử chỉ nhấp mở bảng áp phích luôn nhận lệnh chính xác và độc lập tuyệt đối.
- **Khắc phục hiện tượng chói lóa nền trắng trên màn hình phát nhạc**: Đồng bộ lớp phủ tối huyền bí, giữ trọn độ sâu và tương phản cao cấp của giao diện kể cả khi bài hát có ảnh bìa màu trắng sáng.
- **Cân đối khoảng cách đáy và lề cạnh bên hoàn hảo**: Tinh chỉnh khoảng cách lề dưới đáy bằng đúng khoảng cách lề bên phải, tạo nên bố cục cân xứng, thẳng tắp và thuận mắt trên toàn bộ cửa sổ ứng dụng.
- **Phân tách vùng bấm trên thanh phát nhạc**: Bấm vào ảnh bìa nhỏ sẽ mở xem chi tiết bài hát, bấm vào thân thanh phát để mở bảng áp phích, và các nút điều khiển âm lượng, chuyển bài, yêu thích luôn nhận lệnh độc lập, không bị bấm nhầm lẫn.
- **Hiển thị đầy đủ mọi thể loại nhạc không bị cắt viền**: Khắc phục hiện tượng thể loại "Tập trung" bị xén mất chữ hoặc chém mép viền, đảm bảo toàn bộ 11 thẻ thể loại đều hiển thị vuông vắn, tròn trịa và rõ ràng.
- **Không tự động che kín màn hình khi bấm phát nhạc**: Khắc phục hiện tượng chọn phát một bài hát từ danh sách trang chủ hoặc nghệ sĩ làm phóng to màn hình lời bài hát che mất danh sách đang xem.
- **Phát bài hát tải về trực tiếp không độ trễ**: Khi phát các bài hát đã tải về trong máy tính, nhạc cất tiếng ngay lập tức từ bộ nhớ cục bộ mà không cần kết nối mạng hay gửi yêu cầu chờ đợi.
- **Chấm dứt hiện tượng chớp nháy và biến mất đột ngột khi đổi thể loại nhạc**: Khắc phục triệt để lỗi khi bấm chọn thể loại tâm trạng (như Năng lượng, Thư giãn) bị hiện tạm bợ danh sách cũ rồi đột ngột biến mất để hiện danh sách mới. Nutsty hiện khung xương chờ đúng tên thể loại hoặc hoán đổi trực tiếp tại chỗ không chớp nháy khi đã có sẵn trong bộ nhớ đệm.
- **Nút Dừng & Phát nhạc dứt khoát tuyệt đối**: Sửa triệt để hiện tượng bấm Dừng nhưng nhạc vẫn chạy hoặc bấm Phát bị đảo ngược trạng thái, phản hồi cực kỳ chuẩn xác và ổn định.
- **Điều hướng bài hát chuẩn xác**: Thao tác chuyển bài kế tiếp và quay lại bài trước hoạt động mượt mà, đúng danh sách và đúng nhịp điệu của hàng đợi.
- **Tự động co gọn dấu chấm khi hết đoạn dạo**: Khắc phục hiện tượng dấu chấm bị lưu lại trên màn hình; khi chuẩn bị vào câu hát mới, 3 chấm sẽ tự động thu gọn êm ái về 0 và biến mất hoàn toàn.
- **Khắc phục vệt cắt góc cạnh của quầng sáng phát quang**: Loại bỏ triệt để hiện tượng quầng sáng bị xén viền hình chữ nhật, ánh sáng tỏa đều 360 độ dịu mắt và liền mạch.
- **Chấm dứt hiện tượng nhảy cóc lời bài hát khi cuộn**: Sửa triệt để lỗi danh sách lời bài hát tự động nhảy vọt xuống theo câu hát khi bạn đang kéo lên xem lại các câu trước, đảm bảo khung nhìn luôn đứng yên vững vàng cho bạn thoải mái đọc lời.
- **Triệt tiêu hiện tượng chớp nháy câu hát bè**: Khắc phục lỗi câu hát bè phụ bị biến mất rồi xuất hiện lại hoặc giật khựng khi chuyển câu, toàn bộ hiệu ứng hoa nở và thu hồi diễn ra mượt mà và liền mạch.
- **Khắc phục lỗi tê liệt con lăn chuột**: Sửa lỗi không cuộn được bằng con lăn chuột trên màn hình lời bài hát, thao tác lướt trang trở lại mượt mà, siêu nhạy và tự nhiên.
- **Phát nhạc mượt mà cất tiếng ngay lập tức**: Khắc phục triệt để lỗi bấm vào bài hát bị dừng ở giây 0:00 không có tiếng, nhạc luôn cất tiếng tức thì, ổn định và êm tai.
- **Lời bài hát tiếng Anh liền mạch tự nhiên**: Khắc phục hiện tượng các từ vựng tiếng Anh bị ngắt rời vụn vặt (như "member", "realized"), đảm bảo toàn bộ từ ngữ hiển thị trọn vẹn, chuẩn xác và dễ đọc khi hát theo.
- **Loại bỏ triệt để lời dịch sai lệch**: Hệ thống chấm điểm thông minh tự động ngăn chặn các bản dịch máy tiếng Trung bị gán nhầm vào bài hát tiếng Việt, Âu Mỹ hoặc tiếng Nhật.
- **Sửa lỗi tự chuyển nguồn lời bài hát**: Khắc phục tình trạng chọn nguồn Apple Music nhưng bị nhảy nhầm về nguồn khác, đảm bảo luôn nhận đúng lời bài hát chất lượng cao nhất.
- **Nút Thích 1 chạm dứt khoát**: Bấm một lần là gắn tim và thêm ngay bài hát vào thư viện yêu thích, bấm lại là huỷ thích tức thì mà không bị giật ngược trạng thái.
- **Phát ngẫu nhiên trong Thư viện & Danh sách phát**: Bấm "Phát ngẫu nhiên" xáo trộn ngay danh sách bài hát đang xem và phát ngẫu nhiên ở thanh phát nhạc bên dưới, không còn bị phóng to che kín màn hình.
- **Sắp xếp bài hát Cũ nhất & Mới nhất chuẩn xác**: Bộ lọc sắp xếp hoạt động chính xác cho cả bài hát yêu thích lẫn bài hát tải về, giúp bạn dễ dàng tìm lại bài hát mới thêm hoặc bài hát nghe đầu tiên.
- **Bảng âm lượng tối giản & biểu tượng loa sắc nét**: Bảng âm lượng dạng viên nhộng tối giản không còn viền màu bao quanh; biểu tượng loa hiển thị đầy đủ các vòng sóng âm tròn trịa, không bị cắt mép.
- **Nghe nhạc trực tuyến liền mạch**: Khắc phục lỗi bài hát bị đứng không phát ra tiếng khi nghe từ YouTube Music, đảm bảo nhạc luôn cất tiếng ngay lập tức.
- **Thanh tiến trình bài hát chính xác**: Đường tiến trình bài hát chạy sáng mượt mà theo đúng thời gian phát thực tế kèm chấm tròn kéo tua trực quan.
- **Chuẩn hóa chất lượng phát trực tuyến**: Sửa lỗi tự động chuyển về định dạng thông thường khi đã chọn chất lượng cao Opus trong Cài đặt, đảm bảo bạn luôn được thưởng thức âm thanh chi tiết và sống động nhất.
- **Bộ nhớ đệm lời bài hát thông minh**: Ghi nhớ chính xác nguồn lời bài hát đã lưu về máy để phát tức thì ở các lần nghe sau mà không cần tải lại.

## [1.0.6] - 2026-11-04

### Added
- **Lời bài hát trên màn hình & thanh Taskbar**: Bật/tắt lời bài hát nổi tự do trên màn hình máy tính hoặc hiển thị chữ chạy ngay trên thanh tác vụ bên dưới màn hình Windows.
- **Lời bài hát lướt sóng kiểu Apple Music**: Từng chữ phát sáng và nhấc nổi nhịp nhàng theo đúng giọng ca sĩ đang hát thay vì nhảy giật từng dòng.
- **Chấm tròn đếm ngược dạo nhạc**: Khi bài hát có đoạn nhạc dạo đầu hoặc giữa bài, 3 dấu chấm sẽ phát sáng đếm ngược giúp bạn biết chính xác khi nào ca sĩ cất giọng.

### Fixed
- **Chuyển bài mượt mà**: Bấm "Không thích" sẽ tự động bỏ qua và phát bài tiếp theo ngay lập tức, không còn bị khựng danh sách phát.
- **Hoạt động ổn định trên cả Windows và Linux**: Sửa triệt để lỗi không mở được ứng dụng sau khi cập nhật, đảm bảo mở là nghe ngay trên mọi hệ thống.

## [1.0.4.2] - 2026-10-30

### Added
- **Phiên âm lời bài hát tiếng Nhật, Hàn, Trung**: Tự động hiển thị chữ phiên âm Latin (Romaji, Romaja, Pinyin) bên dưới câu hát gốc giúp bạn dễ dàng hát theo bài hát yêu thích.
- **Thanh phát nhạc nền kính tối màu**: Lớp nền sẫm màu chống lem chữ khi cuộn danh sách bài hát, giúp nhìn rõ tên bài hát và ca sĩ mà không bị rối mắt.
- **Ảnh bìa và video bìa sắc nét**: Tự động tải ảnh bìa chất lượng cao và hiển thị video bìa chuyển động của bài hát từ Apple Music và Spotify.
- **Hẹn giờ tắt nhạc êm dịu**: Tự động giảm dần âm lượng trước khi tắt nhạc để bạn đi vào giấc ngủ dễ chịu hơn.

## [1.0.4.1] - 2026-10-24

### Fixed
- **Tiết kiệm pin và mát máy**: Tối ưu hóa xử lý đồ họa giúp máy tính chạy mát hơn, không bị nóng máy khi thu nhỏ cửa sổ.
- **Nghe nhạc không gián đoạn**: Tăng tốc độ tải nhạc trực tuyến, nghe nhạc mượt mà ngay cả khi mạng yếu.
- **Cửa sổ mini ổn định**: Bấm vào biểu tượng sóng âm trên widget góc màn hình để mở lại cửa sổ chính dễ dàng.

## [1.0.4] - 2026-10-12

### Added
- **Chất lượng âm thanh cao cấp**: Thưởng thức âm thanh trong trẻo, chi tiết với chuẩn nhạc trực tuyến chất lượng cao.
- **Tải trước bài hát**: Tự động nạp trước bài tiếp theo để chuyển bài nghe liền mạch không phải chờ đợi.

## [1.0.3] - 2026-09-23

### Added
- **Chia sẻ bài hát trong Ghi chú**: Đính kèm bài hát bạn yêu thích vào ghi chú 24h để bạn bè cùng nghe và tương tác.
- **Nghe nhạc cùng bạn bè mượt mà**: Khắc phục lỗi kết nối giúp bạn và bạn bè nghe chung một bài hát cùng lúc trên cả Windows và Linux.
