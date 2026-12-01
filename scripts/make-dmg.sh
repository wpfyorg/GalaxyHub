#!/bin/zsh
# Packages build/BudsHub.app into a drag-to-install disk image.
# Run ./build.sh first. Output: build/BudsHub-<version>.dmg
set -euo pipefail
cd "${0:A:h}/.."

APP=build/BudsHub.app
if [[ ! -d "$APP" ]]; then
    echo "Missing $APP. Run ./build.sh first." >&2
    exit 1
fi

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="build/BudsHub-$VERSION.dmg"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

# ditto keeps the ad-hoc signature and extended attributes intact.
ditto "$APP" "$STAGING/Buds Hub.app"
ln -s /Applications "$STAGING/Applications"

rm -f "$DMG"
hdiutil create \
    -volname "Buds Hub $VERSION" \
    -srcfolder "$STAGING" \
    -fs HFS+ \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov "$DMG" >/dev/null

hdiutil verify "$DMG" >/dev/null
(cd build && shasum -a 256 "${DMG:t}") | tee "$DMG.sha256"
echo "Built $DMG"
