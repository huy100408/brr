#!/bin/bash
# Build and install Brr. For a release: SIGN_ID=... KEYCHAIN=... ./build.sh --no-install
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
B=.build/release/Brr
$B --selftest
A=build/Brr.app; I=build/Brr.iconset
rm -rf build; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources" "$I"
$B --icon "$I"; iconutil -c icns "$I" -o "$A/Contents/Resources/Brr.icns"
cp $B "$A/Contents/MacOS/"; cp LICENSE "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.brian.brr</string><key>CFBundleName</key><string>Brr</string>
<key>CFBundleExecutable</key><string>Brr</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Brr</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string><key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string><key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
if [ -n "${SIGN_ID:-}" ]; then codesign --force --options runtime --timestamp ${KEYCHAIN:+--keychain "$KEYCHAIN"} --sign "$SIGN_ID" "$A"
else codesign --force --options runtime --sign - "$A"; fi
[ "${1:-}" = --no-install ] && { echo "built $A"; exit 0; }
osascript -e 'tell application id "dev.brian.brr" to quit' >/dev/null 2>&1 || true
for _ in {1..50}; do pgrep -x Brr >/dev/null || break; sleep 0.2; done
rm -rf /Applications/Brr.app; ditto "$A" /Applications/Brr.app
echo installed
