from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    dmg = ROOT / "dist" / "DarkLab.dmg"
    if not dmg.is_file():
        print("missing required macOS installer dist/DarkLab.dmg", file=sys.stderr)
        return 1
    print(dmg)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
