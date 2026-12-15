# nutsty-do-an

Plugin gom bối cảnh đồ án cơ sở (Nutsty làm đề tài) để AI nào mở repo cũng nắm được: đề tài, quy trình 5 bước, kế hoạch 12 tuần, cấu trúc báo cáo, các ca lỗi có commit làm bằng chứng, cùng hai script.

- `skills/do-an-co-so/SKILL.md`: điểm vào cho AI.
- `skills/do-an-co-so/references/boi-canh.md`: bối cảnh chi tiết.
- `skills/do-an-co-so/references/ke-hoach-12-tuan.json`: kế hoạch dùng chung.
- `skills/do-an-co-so/scripts/bao_cao_tuan.py`: báo cáo tuần `.docx` + `.md` từ git log và ghi chú tuần (chỉ thư viện chuẩn Python).
- `skills/do-an-co-so/scripts/de_cuong.cjs`: dựng lại đề cương (cần `npm install docx`).

Thông tin cá nhân, logo và file xuất ra nằm ở `docs/do-an-co-so/` (đã gitignore vì repo công khai). Máy mới: chép `templates/thong-tin.example.json` thành `docs/do-an-co-so/thong-tin.json` rồi điền.

## Cài cho Claude Code

```
/plugin marketplace add ./
/plugin install nutsty-do-an@nutsty
```

Codex, Gemini và các AI khác: đọc `.agents/skills/do-an-co-so/SKILL.md`, file đó trỏ về đây.
