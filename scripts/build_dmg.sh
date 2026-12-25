#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version_file="${root}/docs/version.txt"
current="2.0.0"
if [[ -f "${version_file}" ]]; then
  current="$(tr -d ' \t\n\r' < "${version_file}")"
fi

if [[ "${SKIP_VERSION_BUMP:-0}" != "1" ]]; then
  IFS=. read -r major minor patch <<< "${current}"
  patch=$((patch + 1))
  app_version="${major}.${minor}.${patch}"
  printf '%s' "${app_version}" > "${version_file}"
else
  app_version="${current}"
fi

dist="${root}/dist"
app="${dist}/DarkLab.app"
dmg="${dist}/DarkLab.dmg"
icns="${root}/build/AppIcon.icns"

cd "${root}"
mkdir -p "${dist}" "${root}/build"
swift build -c release --product DarkLab

bin_path="$(swift build -c release --show-bin-path)/DarkLab"
if [[ ! -x "${bin_path}" ]]; then
  echo "ERROR: missing release binary at ${bin_path}" >&2
  exit 1
fi

if [[ ! -f "${icns}" ]]; then
  if command -v python3 >/dev/null 2>&1 && python3 -c "import PIL" >/dev/null 2>&1; then
    python3 "${root}/scripts/generate_app_icon.py" "${icns}"
  elif [[ -f "${root}/.venv/bin/python" ]]; then
    "${root}/.venv/bin/python" "${root}/scripts/generate_app_icon.py" "${icns}" || true
  fi
fi

rm -rf "${app}"
mkdir -p "${app}/Contents/MacOS" "${app}/Contents/Resources"
cp "${bin_path}" "${app}/Contents/MacOS/DarkLab"
chmod +x "${app}/Contents/MacOS/DarkLab"
if [[ -f "${icns}" ]]; then
  cp "${icns}" "${app}/Contents/Resources/AppIcon.icns"
fi

cat > "${app}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>DarkLab</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.tenprintsoftware.darklab</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>DarkLab</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${app_version}</string>
  <key>CFBundleVersion</key>
  <string>${app_version}</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPhotoLibraryUsageDescription</key>
  <string>DarkLab reads your Apple Photos library so you can browse, cull, edit, and save photos back non-destructively.</string>
  <key>NSPhotoLibraryAddUsageDescription</key>
  <string>DarkLab saves your non-destructive edits and albums back to Apple Photos.</string>
  <key>NSLocalNetworkUsageDescription</key>
  <string>DarkLab discovers and connects to your iPhone over USB-C and Wi-Fi for live tethering.</string>
  <key>NSBonjourServices</key>
  <array>
    <string>_darklab-tether._tcp</string>
  </array>
  <key>NSCameraUsageDescription</key>
  <string>DarkLab uses Continuity Camera for fallback tethered live preview when no iOS companion is paired.</string>
</dict>
</plist>
EOF

identity="DarkLab Local"
keychain="${HOME}/Library/Keychains/darklab-signing.keychain-db"
if security find-identity -v -p codesigning "${keychain}" 2>/dev/null | grep -q "${identity}"; then
  codesign --force --deep --sign "${identity}" --keychain "${keychain}" "${app}"
else
  codesign --force --deep --sign - "${app}"
fi

staging="${dist}/dmg-staging"
background="${root}/dmg_background.png"
tmp_rw_dmg="${dist}/DarkLab.rw.dmg"
disk_device=""
cleanup_dmg() {
  if [[ -n "${disk_device}" ]]; then
    hdiutil detach "${disk_device}" -quiet >/dev/null 2>&1 || true
  fi
  rm -f "${tmp_rw_dmg}" >/dev/null 2>&1 || true
}
trap cleanup_dmg EXIT

rm -rf "${staging}"
mkdir -p "${staging}"
ditto "${app}" "${staging}/DarkLab.app"
ln -s "/Applications" "${staging}/Applications"
rm -f "${dmg}" "${tmp_rw_dmg}"
hdiutil create -volname DarkLab -srcfolder "${staging}" -ov -format UDRW "${tmp_rw_dmg}" >/dev/null
attach_output="$(hdiutil attach -readwrite -noverify -noautoopen "${tmp_rw_dmg}")"
disk_device="$(echo "${attach_output}" | awk '/^\/dev\// {print $1; exit}')"
mount_point="$(echo "${attach_output}" | awk 'BEGIN{mp=""} /\/Volumes\// {mp=$NF} END{print mp}')"
if [[ -f "${background}" && -n "${mount_point}" ]]; then
  mkdir -p "${mount_point}/.background"
  cp "${background}" "${mount_point}/.background/background.png"
fi

if [[ "${SKIP_FINDER_STYLE:-0}" != "1" ]]; then
  timeout 15 osascript <<'EOF' || true
tell application "Finder"
  tell disk "DarkLab"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 200, 940, 640}
    set viewOptions to icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set text size of viewOptions to 12
    try
      set position of item "DarkLab.app" of container window to {180, 160}
    end try
    try
      set position of item "Applications" of container window to {540, 160}
    end try
    try
      if exists file ".background:background.png" then
        set background picture of viewOptions to file ".background:background.png"
      end if
    end try
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
EOF
fi

sync
hdiutil detach "${disk_device}" -quiet
disk_device=""
hdiutil convert "${tmp_rw_dmg}" -format UDZO -ov -o "${dmg}" >/dev/null
rm -f "${tmp_rw_dmg}"
trap - EXIT
rm -rf "${staging}"
echo "OK: ${dmg} (version ${app_version})"
