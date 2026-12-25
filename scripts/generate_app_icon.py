from __future__ import annotations

import math
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw


def draw_icon(size: int) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    pad = int(size * 0.08)
    radius = int(size * 0.22)
    draw.rounded_rectangle(
        [pad, pad, size - pad, size - pad],
        radius=radius,
        fill=(22, 22, 26, 255),
        outline=(60, 54, 44, 255),
        width=max(2, size // 64),
    )
    cx, cy = size / 2, size / 2
    r_outer = size * 0.31
    r_inner = size * 0.13
    draw.ellipse(
        [cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer],
        outline=(212, 163, 89, 255),
        width=max(3, size // 28),
    )
    for i in range(6):
        ang = i * math.pi / 3.0
        x1 = cx + math.cos(ang) * r_inner
        y1 = cy + math.sin(ang) * r_inner
        x2 = cx + math.cos(ang + 0.55) * r_outer
        y2 = cy + math.sin(ang + 0.55) * r_outer
        draw.line([(x1, y1), (x2, y2)], fill=(212, 163, 89, 220), width=max(2, size // 42))
    draw.ellipse(
        [cx - r_inner * 0.55, cy - r_inner * 0.55, cx + r_inner * 0.55, cy + r_inner * 0.55],
        fill=(212, 163, 89, 255),
    )
    return img


def main() -> int:
    out_icns = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("build/AppIcon.icns")
    iconset = out_icns.parent / "AppIcon.iconset"
    shutil.rmtree(iconset, ignore_errors=True)
    iconset.mkdir(parents=True, exist_ok=True)
    sizes = [16, 32, 128, 256, 512]
    for s in sizes:
        draw_icon(s).save(iconset / f"icon_{s}x{s}.png")
        draw_icon(s * 2).save(iconset / f"icon_{s}x{s}@2x.png")
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(out_icns)], check=True)
    shutil.rmtree(iconset, ignore_errors=True)
    print(f"OK: {out_icns}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
