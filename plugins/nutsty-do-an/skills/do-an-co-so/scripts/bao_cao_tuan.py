#!/usr/bin/env python3
"""Tạo báo cáo tiến độ tuần của đồ án cơ sở Nutsty (.docx và .md).

Chỉ dùng thư viện chuẩn, chạy được trên Linux và Windows.

    python bao_cao_tuan.py              # tuần hiện tại, tính từ ngay_bat_dau
    python bao_cao_tuan.py --tuan 3

Đọc:
  docs/do-an-co-so/thong-tin.json      thông tin sinh viên (không commit, repo công khai)
  docs/do-an-co-so/tuan/tuan-NN.md     ghi chú tuần: ## Đã làm, ## Khó khăn, ## Mức độ hoàn thành
  references/ke-hoach-12-tuan.json     kế hoạch 12 tuần trong đề cương
  git log trong khoảng ngày của tuần   làm minh chứng
Ghi:
  docs/do-an-co-so/bao-cao-tuan/bao-cao-tuan-NN.docx và .md
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import subprocess
import sys
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

SKILL_DIR = Path(__file__).resolve().parent.parent
PLAN_FILE = SKILL_DIR / "references" / "ke-hoach-12-tuan.json"
DE_TAI = ("Xây dựng trình phát nhạc đa nền tảng Nutsty với giao diện màu thích ứng "
          "và lời bài hát đồng bộ thời gian thực")
NHOM = [("feat", "Tính năng mới"), ("fix", "Sửa lỗi"), ("docs", "Tài liệu"), ("khac", "Khác")]
TOI_DA_MOI_NHOM = 15
TRONG = "................................................................"


def repo_root() -> Path:
    out = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return Path(out.stdout.strip()) if out.returncode == 0 else Path.cwd()


def doc_ghi_chu(path: Path) -> dict[str, list[str]]:
    """Tách file ghi chú theo các mục '## Tiêu đề'."""
    muc: dict[str, list[str]] = {}
    if not path.exists():
        return muc
    hien_tai = None
    for dong in path.read_text(encoding="utf-8").splitlines():
        if dong.startswith("## "):
            hien_tai = dong[3:].strip().lower()
            muc[hien_tai] = []
        elif hien_tai and dong.strip() and not dong.lstrip().startswith("<!--"):
            muc[hien_tai].append(re.sub(r"^\s*[-*]\s+", "", dong).strip())
    return muc


def lay_commit(repo: Path, tu: dt.date, den: dt.date) -> dict[str, list[tuple[str, str, str]]]:
    # Gồm cả nhánh upstream (vd. origin/main) để commit đã push từ máy khác cũng được tính.
    refs = ["HEAD"]
    up = subprocess.run(["git", "-C", str(repo), "rev-parse", "--verify", "-q", "@{upstream}"],
                        capture_output=True, text=True)
    if up.returncode == 0:
        refs.append(up.stdout.strip())
    out = subprocess.run(
        ["git", "-C", str(repo), "log", *refs, "--no-merges", "--date=short", "--format=%h|%ad|%s",
         f"--since={tu.isoformat()} 00:00", f"--until={den.isoformat()} 23:59:59"],
        capture_output=True, text=True, encoding="utf-8")
    nhom: dict[str, list[tuple[str, str, str]]] = {k: [] for k, _ in NHOM}
    for dong in out.stdout.splitlines():
        ma, ngay, tieu_de = dong.split("|", 2)
        m = re.match(r"(\w+)(\([^)]*\))?!?:", tieu_de)
        loai = m.group(1) if m and m.group(1) in nhom else "khac"
        nhom[loai].append((ngay, ma, tieu_de))
    return nhom


# ---------- docx tối giản bằng thư viện chuẩn ----------
FONT = "Times New Roman"


def run(text: str, bold=False, size=26) -> str:
    b = "<w:b/>" if bold else ""
    return (f'<w:r><w:rPr><w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}" w:cs="{FONT}"/>{b}'
            f'<w:sz w:val="{size}"/></w:rPr><w:t xml:space="preserve">{escape(text)}</w:t></w:r>')


def para(runs: str | list[str], align=None, before=0, after=80, indent=0, hanging=0) -> str:
    if isinstance(runs, str):
        runs = [run(runs)]
    jc = f'<w:jc w:val="{align}"/>' if align else ""
    ind = f'<w:ind w:left="{indent}" w:hanging="{hanging}"/>' if indent else ""
    return (f'<w:p><w:pPr><w:spacing w:before="{before}" w:after="{after}" w:line="300" '
            f'w:lineRule="auto"/>{ind}{jc}</w:pPr>{"".join(runs)}</w:p>')


def bullet(text: str) -> str:
    return para([run("–\t" + text)], indent=720, hanging=360, after=40)


def heading(text: str) -> str:
    return para([run(text, bold=True)], before=200, after=100)


def table(rows: list[list[str]], widths: list[int], header=True, borders=True) -> str:
    b = ('<w:tblBorders>' + "".join(
        f'<w:{s} w:val="single" w:sz="4" w:space="0" w:color="808080"/>'
        for s in ("top", "left", "bottom", "right", "insideH", "insideV")) + '</w:tblBorders>'
         if borders else "")
    grid = "".join(f'<w:gridCol w:w="{w}"/>' for w in widths)
    out = [f'<w:tbl><w:tblPr><w:tblW w:w="{sum(widths)}" w:type="dxa"/>{b}'
           f'<w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>{grid}</w:tblGrid>']
    jc = '<w:jc w:val="center"/>'
    for i, r in enumerate(rows):
        dau = header and i == 0
        shade = '<w:shd w:val="clear" w:color="auto" w:fill="E7E6E6"/>' if dau else ""
        out.append('<w:tr>' + ("<w:trPr><w:tblHeader/></w:trPr>" if dau else ""))
        for w, cell in zip(widths, r):
            lines = cell.split("\n")
            ps = "".join(
                f'<w:p><w:pPr><w:spacing w:after="0"/>{"" if borders else jc}</w:pPr>{run(ln, bold=dau or (not borders and ln == lines[0] and i == 0), size=24 if borders else 26)}</w:p>'
                for ln in lines)
            out.append(f'<w:tc><w:tcPr><w:tcW w:w="{w}" w:type="dxa"/>{shade}</w:tcPr>{ps}</w:tc>')
        out.append('</w:tr>')
    out.append('</w:tbl>')
    return "".join(out)


def ghi_docx(path: Path, body: list[str]) -> None:
    ns = ('xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"')
    doc = (f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document {ns}><w:body>'
           + "".join(body) +
           '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" '
           'w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>'
           '</w:body></w:document>')
    styles = (f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles {ns}>'
              f'<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}" '
              f'w:cs="{FONT}" w:eastAsia="{FONT}"/><w:sz w:val="26"/><w:lang w:val="vi-VN"/></w:rPr>'
              '</w:rPrDefault></w:docDefaults></w:styles>')
    ct = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
          '</Types>')
    rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
            '</Relationships>')
    doc_rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
                '</Relationships>')
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", ct)
        z.writestr("_rels/.rels", rels)
        z.writestr("word/document.xml", doc)
        z.writestr("word/styles.xml", styles)
        z.writestr("word/_rels/document.xml.rels", doc_rels)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tuan", type=int, help="số tuần (mặc định: tuần hiện tại)")
    ap.add_argument("--thu-muc", type=Path, help="thư mục đồ án (mặc định: <repo>/docs/do-an-co-so)")
    a = ap.parse_args()

    repo = repo_root()
    goc = a.thu_muc or repo / "docs" / "do-an-co-so"
    info_path = goc / "thong-tin.json"
    if not info_path.exists():
        print(f"Thiếu {info_path}. Chép templates/thong-tin.example.json sang đó rồi điền.", file=sys.stderr)
        return 1
    info = json.loads(info_path.read_text(encoding="utf-8"))
    plan = json.loads(PLAN_FILE.read_text(encoding="utf-8"))
    bat_dau = dt.date.fromisoformat(info["ngay_bat_dau"])
    tuan = a.tuan or max(1, (dt.date.today() - bat_dau).days // 7 + 1)
    tu = bat_dau + dt.timedelta(days=7 * (tuan - 1))
    den = tu + dt.timedelta(days=6)
    theo_tuan = {w["tuan"]: w for w in plan["tuan"]}
    ke_hoach = theo_tuan.get(tuan)
    tuan_sau = theo_tuan.get(tuan + 1)

    ghi_chu = doc_ghi_chu(goc / "tuan" / f"tuan-{tuan:02d}.md")
    da_lam = ghi_chu.get("đã làm") or []
    kho_khan = ghi_chu.get("khó khăn") or []
    muc_do = (ghi_chu.get("mức độ hoàn thành") or [""])[0]
    commits = lay_commit(repo, tu, den)
    tong = sum(len(v) for v in commits.values())
    fmt = lambda d: d.strftime("%d/%m/%Y")

    body: list[str] = [
        para([run("BÁO CÁO TIẾN ĐỘ ĐỒ ÁN CƠ SỞ", bold=True, size=32)], align="center", after=40),
        para([run(f"TUẦN {tuan}  (từ {fmt(tu)} đến {fmt(den)})", bold=True)], align="center", after=240),
        para([run("Đề tài: ", bold=True), run(DE_TAI)]),
        para([run("Sinh viên: ", bold=True), run(f"{info['sinh_vien']}   –   MSSV: {info['mssv']}   –   Lớp: {info['lop']}")]),
        para([run("Giảng viên hướng dẫn: ", bold=True), run(info["gvhd"])]),
    ]
    md = [f"# Báo cáo tiến độ tuần {tuan} ({fmt(tu)} – {fmt(den)})", ""]

    body.append(heading("1. Công việc theo kế hoạch"))
    md.append("## 1. Công việc theo kế hoạch")
    if ke_hoach:
        if tuan in plan.get("kiem_tra_tien_do", []):
            body.append(para([run("Tuần này có kiểm tra tiến độ.", bold=True)]))
        body += [bullet(ke_hoach["noi_dung"]), bullet("Kết quả cần đạt: " + ke_hoach["ket_qua"])]
        md += [f"- {ke_hoach['noi_dung']}", f"- Kết quả cần đạt: {ke_hoach['ket_qua']}"]
    else:
        body.append(bullet("Ngoài kế hoạch 12 tuần."))

    body.append(heading("2. Công việc đã thực hiện"))
    md += ["", "## 2. Công việc đã thực hiện"]
    for x in da_lam or [TRONG, TRONG]:
        body.append(bullet(x))
        md.append(f"- {x}")

    body.append(heading("3. Minh chứng"))
    md += ["", "## 3. Minh chứng"]
    tom_tat = ", ".join(f"{len(commits[k])} {ten.lower()}" for k, ten in NHOM if commits[k])
    dong = f"Trong tuần có {tong} commit trên kho mã nguồn" + (f" ({tom_tat})." if tong else ".")
    body.append(para(dong))
    md.append(dong)
    if tong:
        rows = [["Ngày", "Mã", "Nội dung commit"]]
        for k, ten in NHOM:
            ds = commits[k]
            if not ds:
                continue
            rows.append(["", "", f"{ten} ({len(ds)})"])
            md += ["", f"**{ten} ({len(ds)})**"]
            for ngay, ma, td in ds[:TOI_DA_MOI_NHOM]:
                rows.append([dt.date.fromisoformat(ngay).strftime("%d/%m"), ma, td])
                md.append(f"- {ngay} `{ma}` {td}")
            if len(ds) > TOI_DA_MOI_NHOM:
                con = f"… và {len(ds) - TOI_DA_MOI_NHOM} commit khác"
                rows.append(["", "", con])
                md.append(f"- {con}")
        body.append(table(rows, [900, 1100, 7360]))

    body.append(heading("4. Khó khăn, vướng mắc"))
    md += ["", "## 4. Khó khăn, vướng mắc"]
    for x in kho_khan or ["Không có."]:
        body.append(bullet(x))
        md.append(f"- {x}")

    body.append(heading("5. Mức độ hoàn thành so với kế hoạch"))
    body.append(para(muc_do or TRONG))
    md += ["", "## 5. Mức độ hoàn thành", muc_do or "…"]

    body.append(heading("6. Kế hoạch tuần tiếp theo"))
    md += ["", "## 6. Kế hoạch tuần tiếp theo"]
    if tuan_sau:
        body.append(bullet(f"Tuần {tuan + 1}: {tuan_sau['noi_dung']}"))
        md.append(f"- Tuần {tuan + 1}: {tuan_sau['noi_dung']}")
    else:
        body.append(bullet("Kết thúc kế hoạch."))

    ky = table([["Xác nhận của giảng viên hướng dẫn", "Sinh viên thực hiện"],
                ["\n\n\n" + info["gvhd"], "\n\n\n" + info["sinh_vien"]]],
               [4680, 4680], header=False, borders=False)
    body += [para("", after=200), ky]

    ra = goc / "bao-cao-tuan"
    ra.mkdir(parents=True, exist_ok=True)
    docx_path = ra / f"bao-cao-tuan-{tuan:02d}.docx"
    ghi_docx(docx_path, body)
    (ra / f"bao-cao-tuan-{tuan:02d}.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print(f"Tuần {tuan}: {fmt(tu)}–{fmt(den)}, {tong} commit, ghi chú: {'có' if da_lam else 'chưa có'}")
    print(docx_path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
