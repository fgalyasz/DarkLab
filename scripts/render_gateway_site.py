from __future__ import annotations

import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: render_gateway_site.py <version> <gateway_dir>", file=sys.stderr)
        return 1
    version = sys.argv[1].strip()
    gateway = Path(sys.argv[2])
    gateway.mkdir(parents=True, exist_ok=True)
    dmg_url = f"https://github.com/fgalyasz/DarkLab/releases/download/v{version}/DarkLab.dmg"
    html = f"""<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>DarkLab {version}</title></head>
<body style="font-family:-apple-system,sans-serif;background:#161619;color:#f5f5f7;padding:48px;">
  <h1>DarkLab {version}</h1>
  <p>Native macOS 15+ Apple Photos &amp; On-Device AI Photo Studio.</p>
  <p><a href="{dmg_url}" style="color:#d4a359;">Download DarkLab.dmg (macOS)</a></p>
</body>
</html>
"""
    (gateway / "index.html").write_text(html, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
