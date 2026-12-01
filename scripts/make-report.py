"""Build REPORT.pdf from REPORT.html with headless Edge/Chrome (run on Windows) or Chromium (Linux).

Usage:  python scripts/make-report.py
"""
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
html = ROOT / "REPORT.html"
pdf = ROOT / "REPORT.pdf"

candidates = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    shutil.which("chromium") or "",
    shutil.which("google-chrome") or "",
]
browser = next(c for c in candidates if c and Path(c).exists())
subprocess.run([browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                "--virtual-time-budget=5000", f"--print-to-pdf={pdf}", html.as_uri()],
               capture_output=True, check=False)
print(f"wrote {pdf}")
