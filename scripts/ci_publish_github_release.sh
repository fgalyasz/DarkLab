#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PACKAGE_NAME="DarkLab"
version="$(tr -d ' \t\n\r' < "${ROOT}/docs/version.txt")"
[[ "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
tag="v${version}"
dmg="${ROOT}/dist/DarkLab.dmg"
if [[ ! -f "${dmg}" ]]; then
  echo "Missing ${dmg}" >&2
  exit 1
fi
notes="DarkLab ${version} — Native macOS 15+ Apple Photos & On-Device AI Photo Studio."
if gh release view "${tag}" --repo fgalyasz/DarkLab >/dev/null 2>&1; then
  gh release upload "${tag}" "${dmg}" --repo fgalyasz/DarkLab --clobber
else
  gh release create "${tag}" "${dmg}" \
    --repo fgalyasz/DarkLab \
    --title "${PACKAGE_NAME} ${version}" \
    --notes "${notes}"
fi
echo "OK: GitHub release ${tag}"
