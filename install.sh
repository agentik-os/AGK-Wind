#!/bin/zsh
# Build AGK Wind, sign it, install the app in /Applications and its root helper (asks for sudo).
set -euo pipefail
cd "${0:A:h}"
# Your own Developer ID when you have one, otherwise a local signature ("-"). Both work.
IDENTITY="${IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)}"
IDENTITY="${IDENTITY:--}"
TARGET=arm64-apple-macos14
HELPER=com.agentik.wind.helper
APP=build/"AGK Wind.app"

rm -rf build; mkdir -p build/AppIcon.iconset "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -parse-as-library -swift-version 5 Sources/Shared/Glyph.swift Sources/Shared/Protocol.swift tools/icon.swift -o build/icon
build/icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -swift-version 5 -target $TARGET Sources/Shared/*.swift Sources/App/*.swift -o "$APP/Contents/MacOS/AGK Wind"
swiftc -O -swift-version 5 -target $TARGET Sources/Shared/Protocol.swift Sources/Shared/SMC.swift Sources/Helper/*.swift -o build/$HELPER
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --options runtime -s "$IDENTITY" -i $HELPER build/$HELPER
codesign --force --options runtime -s "$IDENTITY" "$APP"
# The helper obeys this exact app only: its signing team, or its fingerprint when it is signed locally.
SIGNATURE="$(codesign -d -r- "$APP" 2>/dev/null | sed -n 's/^#* *designated => //p')"
[[ -n "$SIGNATURE" ]] || { echo "The app has no signature"; exit 1; }
cp Resources/$HELPER.plist build/$HELPER.plist
plutil -insert ProgramArguments -string "$SIGNATURE" -append build/$HELPER.plist
[[ "${1:-}" == --build-only ]] && exit 0

sudo launchctl bootout system/$HELPER 2>/dev/null || true
sudo install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools
sudo install -o root -g wheel -m 755 build/$HELPER /Library/PrivilegedHelperTools/$HELPER
sudo install -o root -g wheel -m 644 build/$HELPER.plist /Library/LaunchDaemons/$HELPER.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/$HELPER.plist
pkill -x "AGK Wind" || true
rm -rf "/Applications/AGK Wind.app"
ditto "$APP" "/Applications/AGK Wind.app"
open -g "/Applications/AGK Wind.app"
