"""Dựng báo cáo PDF từ report/BAO_CAO.md.

Cách dùng (Windows, trong thư mục repo):  python report/build_pdf.py
Cần: Python 3 + gói `markdown` (pip install markdown) và Google Chrome hoặc Microsoft Edge.
Kết quả: report/BAO_CAO.html (bản xem trước) và report/BAO_CAO.pdf (khổ A4).
"""
import pathlib
import shutil
import subprocess
import sys

import markdown

HERE = pathlib.Path(__file__).resolve().parent
SRC = HERE / "BAO_CAO.md"
HTML = HERE / "BAO_CAO.html"
PDF = HERE / "BAO_CAO.pdf"

CSS = """
@page { size: A4; margin: 16mm 15mm 16mm 15mm; }
* { box-sizing: border-box; }
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { font-family: "Segoe UI", Arial, sans-serif; font-size: 10pt; line-height: 1.42; color: #1a1a1a; margin: 0; }
h2 { font-size: 15pt; color: #12355b; border-bottom: 2px solid #12355b; padding-bottom: 3px; margin: 14pt 0 6pt; break-after: avoid; }
h3 { font-size: 11.5pt; color: #12355b; margin: 10pt 0 4pt; break-after: avoid; }
p { margin: 4pt 0; text-align: justify; }
ul, ol { margin: 3pt 0 3pt 16pt; padding: 0; }
li { margin: 1.5pt 0; }
code { font-family: Consolas, "Courier New", monospace; font-size: 8.8pt; background: #f1f3f6; padding: 0 2px; border-radius: 2px; }
pre { font-family: Consolas, "Courier New", monospace; font-size: 8.2pt; background: #f5f7fa; border: 1px solid #dde2ea; padding: 6px 8px; white-space: pre; break-inside: avoid; }
pre.diagram { font-size: 8.4pt; line-height: 1.22; background: #fbfcfe; width: fit-content; margin: 6pt auto; }
table { border-collapse: collapse; width: 100%; margin: 5pt 0 7pt; font-size: 9pt; break-inside: avoid; }
th, td { border: 1px solid #c9d1dc; padding: 3px 5px; vertical-align: top; text-align: left; }
th { background: #e7edf5; }
figure { margin: 6pt auto 8pt; text-align: center; break-inside: avoid; }
figure img { max-width: 100%; max-height: 82mm; border: 1px solid #c9d1dc; }
figcaption { font-size: 8.6pt; color: #444; margin-top: 3px; text-align: center; }
figure.w100 { width: 100%; } figure.w90 { width: 90%; } figure.w80 { width: 80%; }
figure.w70 { width: 70%; } figure.w55 { width: 55%; }
.pair { display: flex; gap: 8px; align-items: flex-start; break-inside: avoid; margin: 6pt 0 8pt; }
.pair figure { flex: 1 1 0; margin: 0; }
.pair figure img { max-height: 66mm; }
.cover { height: 255mm; display: flex; flex-direction: column; justify-content: center; text-align: center; break-after: page; }
.cover .school { font-weight: 600; font-size: 12pt; letter-spacing: .3px; margin: 0; text-align: center; }
.cover .course { font-size: 12pt; margin: 8mm 0 0; text-align: center; }
.cover .title { font-size: 24pt; color: #12355b; margin: 22mm 0 6mm; border: 0; }
.cover .subtitle { font-size: 12.5pt; margin: 0 0 22mm; text-align: center; }
.cover table.members { width: 82%; margin: 0 auto; font-size: 10.5pt; }
.cover .date { margin-top: 26mm; text-align: center; font-size: 11pt; }
.appendix { break-before: page; }
"""


def find_browser() -> str:
    candidates = [
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    ]
    for c in candidates:
        if pathlib.Path(c).exists():
            return c
    for name in ("google-chrome", "chromium", "chrome", "msedge"):
        if shutil.which(name):
            return shutil.which(name)
    sys.exit("Không tìm thấy Chrome hoặc Edge để xuất PDF")


def main() -> None:
    body = markdown.markdown(
        SRC.read_text(encoding="utf-8"),
        extensions=["tables", "fenced_code", "md_in_html"],
    )
    HTML.write_text(
        "<!DOCTYPE html><html lang='vi'><head><meta charset='utf-8'>"
        "<title>Báo cáo đồ án Linux</title><style>" + CSS + "</style></head><body>"
        + body + "</body></html>",
        encoding="utf-8",
    )
    browser = find_browser()
    subprocess.run(
        [browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
         "--run-all-compositor-stages-before-draw", f"--print-to-pdf={PDF}", HTML.as_uri()],
        check=True, capture_output=True,
    )
    print(f"Đã tạo {PDF}")


if __name__ == "__main__":
    main()
