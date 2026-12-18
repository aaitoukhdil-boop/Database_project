#!/usr/bin/env python3
"""Build the report and resolve the contents-page page numbers.

Loop: build docx -> convert to PDF -> locate every heading's page in the PDF
-> write toc_pages.json -> rebuild, until the numbers stop changing.
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DOCX = os.path.join(HERE, "Final Project Report.docx")
PDF = os.path.join(HERE, "Final Project Report.pdf")
HEAD = os.path.join(HERE, "headings.json")
TOC = os.path.join(HERE, "toc_pages.json")


def build():
    subprocess.run([sys.executable, os.path.join(HERE, "build_report.py")],
                   check=True, cwd=HERE)


def to_pdf():
    subprocess.run(["libreoffice", "--headless", "--convert-to", "pdf", DOCX,
                    "--outdir", HERE], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def pages_text():
    out = subprocess.run(["pdftotext", "-layout", PDF, "-"],
                         capture_output=True, text=True, check=True).stdout
    return out.split("\f")


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def compute(entries, pages):
    n = [norm(p) for p in pages]
    start = 0
    for i, t in enumerate(n[:4]):
        if "Contents" in t:
            start = i + 1
            break
    result = {}
    for level, text in entries:
        key = norm(text)
        found = None
        for i in range(start, len(n)):
            if key in n[i]:
                found = i + 1
                break
        result[text] = found
    return result


def main():
    new = None
    for it in range(5):
        build()
        to_pdf()
        entries = json.load(open(HEAD, encoding="utf8"))
        new = compute(entries, pages_text())
        old = json.load(open(TOC, encoding="utf8")) if os.path.exists(TOC) else None
        if old == new:
            print("TOC stable after", it + 1, "iteration(s)")
            break
        json.dump(new, open(TOC, "w", encoding="utf8"),
                  ensure_ascii=False, indent=1)
    else:
        print("warning: TOC page numbers did not stabilise")
    missing = [k for k, v in new.items() if v is None]
    if missing:
        print("headings not found in PDF:", missing)
    print("pages:", len(pages_text()) - 1)
    for k, v in new.items():
        print(f"  {v!s:>3}  {k}")


if __name__ == "__main__":
    main()
