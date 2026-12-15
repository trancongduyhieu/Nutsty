---
name: do-an-co-so
description: Bối cảnh và công cụ cho đồ án cơ sở (Basic Project 1) lấy trình phát nhạc Nutsty làm đề tài. Dùng khi người dùng nhắc tới đồ án cơ sở, đề cương, báo cáo tiến độ tuần, kiểm tra tiến độ, thầy hướng dẫn, bảo vệ, quyển báo cáo, slide, video demo, chương lý thuyết hay thực nghiệm, ca lỗi tiêu biểu, hoặc hỏi "tuần này làm gì", kể cả khi không nói chữ "đồ án". Có script tạo báo cáo tuần (.docx) từ git log và script dựng lại đề cương.
---

# Đồ án cơ sở: Nutsty

Người dùng là sinh viên năm nhất ngành Khoa học máy tính ở VNUK (Đại học Đà Nẵng), đang làm môn đồ án cơ sở 12 tuần, đề tài là ứng dụng Nutsty có sẵn trong repo này. Thầy cho phép mang sản phẩm có sẵn vào và dùng AI hỗ trợ. Đọc `references/boi-canh.md` trước khi viết bất cứ nội dung nào cho báo cáo hoặc slide: file đó có đề tài, quy trình 5 bước của thầy, cấu trúc báo cáo, phần lõi ứng với file mã nào và các ca lỗi có commit làm bằng chứng.

## Dữ liệu nằm ở đâu

| Thứ | Đường dẫn | Commit? |
|---|---|---|
| Thông tin sinh viên, GVHD, ngày bắt đầu tuần 1, logo | `docs/do-an-co-so/thong-tin.json`, `logo-vnuk.png` | Không |
| Ghi chú từng tuần | `docs/do-an-co-so/tuan/tuan-NN.md` | Không |
| Báo cáo tuần đã xuất | `docs/do-an-co-so/bao-cao-tuan/` | Không |
| Đề cương đã xuất | `docs/do-an-co-so/de-cuong-nutsty.docx` | Không |
| Kế hoạch 12 tuần (dùng chung cho đề cương và báo cáo tuần) | `references/ke-hoach-12-tuan.json` | Có |

Repo Nutsty công khai trên GitHub, nên `docs/do-an-co-so/` nằm trong `.gitignore`. Đừng chép họ tên, MSSV, lớp hay tên thầy vào file nào ngoài thư mục đó, vì mọi thứ khác có thể bị push lên. Nếu `thong-tin.json` chưa có (máy mới), chép `templates/thong-tin.example.json` sang rồi hỏi người dùng các ô còn thiếu.

## Báo cáo tiến độ tuần

Thầy muốn mỗi tuần có tiến độ và báo cáo. Quy trình:

1. Xác định tuần: tuần 1 bắt đầu từ `ngay_bat_dau`, mỗi tuần 7 ngày tính từ thứ Hai.
2. Đọc `git log` của tuần đó và hỏi người dùng tuần này đã làm gì ngoài code (viết chương nào, đo gì, gặp thầy chưa). Viết `docs/do-an-co-so/tuan/tuan-NN.md` theo `templates/ghi-chu-tuan.md`: mục **Đã làm** viết bằng tiếng Việt thuần, gom commit thành việc mà giảng viên hiểu được ("hoàn thiện mẫu lời bài hát Gợn nước") thay vì chép tiêu đề commit tiếng Anh; mục **Khó khăn** ghi thật, không có thì để "Không có."
3. Chạy `python scripts/bao_cao_tuan.py --tuan N` từ bất kỳ đâu trong repo. Script tự lấy kế hoạch tuần này và tuần sau, đếm commit theo loại (`feat`, `fix`, `docs`, khác), gồm cả nhánh upstream, rồi ghi `.docx` để in và `.md` để AI khác đọc.
4. Báo cho người dùng đường dẫn file và nhắc điều cần tự kiểm tra (mức độ hoàn thành, chữ ký).

Tuần 5 và 8 là hai mốc kiểm tra tiến độ: lúc đó báo cáo cần kèm bản thảo chương tương ứng, không chỉ danh sách commit.

## Đề cương

`node scripts/de_cuong.cjs` dựng lại `de-cuong-nutsty.docx` (bìa có logo, khung viền đôi; mục tiêu; 6 nhóm chức năng; sản phẩm; bảng 12 tuần). Cần gói npm `docx`. Khi sửa kế hoạch, sửa `references/ke-hoach-12-tuan.json` để đề cương và báo cáo tuần khớp nhau. Máy không có LibreOffice thì không xem trước trang được: nói rõ là chỉ đọc lại phần chữ và nhờ người dùng mở bằng Word.

## Nguyên tắc

- **Không sửa lịch sử git, không tạo commit lùi ngày** để "ghi lại lỗi". Lịch sử thật (hơn 300 commit `fix`) và kho `.agents/footguns/` đã là bằng chứng; làm giả sẽ bị coi là gian lận nếu hội đồng xem `git log`.
- Phân biệt việc làm trong kỳ (đo đạc, công cụ so sánh, ghi chép ca lỗi, báo cáo) với phần có từ trước tháng 12/2026. Câu hỏi "app xong rồi thì 12 tuần em làm gì" gần như chắc chắn xuất hiện.
- Viết cho giảng viên: tiếng Việt chuẩn, thuật ngữ có giải thích lần đầu, số liệu có nguồn (commit, script đo, test). Không bịa số đo; chưa đo thì ghi là chưa đo.
- Người dùng xưng "tao/mày", trả lời bằng tiếng Việt, thân mật nhưng rõ ràng.
