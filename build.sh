#!/bin/zsh
# Builds Buds Hub.app into ./build. No Xcode project needed.
set -euo pipefail
cd "${0:A:h}"

# macOS 26.5 SDK is used only with Command Line Tools: the CLT 27 SDK ships
# SwiftUI as macros without the SwiftUIMacros host plugin. Full Xcode keeps its
# own selected SDK even when the CLT SDK directory exists.
DEVELOPER_DIR_PATH="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEVELOPER_DIR_PATH" == *"CommandLineTools"* ]] && [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then
    export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi

# swiftc forwards the SDK to clang as --sysroot. clang then cannot infer the
# SDK version and ld records the deployment target instead (LC_BUILD_VERSION
# "sdk 14.0"), which puts macOS 26+ into legacy appearance mode. Pass the real
# SDK version explicitly; the minimum stays the package's macOS 14 target.
if [[ -n "${SDKROOT:-}" ]]; then
    SDK_VERSION="$(plutil -extract Version raw "$SDKROOT/SDKSettings.plist" 2>/dev/null || true)"
fi
SDK_VERSION="${SDK_VERSION:-$(xcrun --sdk macosx --show-sdk-version)}"

# VERSION comes from the release tag in CI (v1.2.3 -> 1.2.3); BUILD_NUMBER
# from the run number. Local builds fall back to the latest tag or 0.1.0.
VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

# UNIVERSAL=1 builds arm64 and x86_64 separately and joins them with lipo.
# Single-arch builds avoid xcbuild, so this also works with Command Line Tools.
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    ARCHS=(arm64 x86_64)
else
    ARCHS=("$(uname -m)")
fi

BINARIES=()
for ARCH in "${ARCHS[@]}"; do
    echo "Building BudsHub $VERSION ($ARCH, SDK $SDK_VERSION)…"
    FLAGS=(-c release --product BudsHub --arch "$ARCH"
           -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$SDK_VERSION")
    swift build "${FLAGS[@]}"
    # The bin path differs between SwiftPM build backends; ask for it and copy
    # the binary out before the next architecture overwrites it.
    mkdir -p "build/bin/$ARCH"
    cp "$(swift build "${FLAGS[@]}" --show-bin-path)/BudsHub" "build/bin/$ARCH/BudsHub"
    BINARIES+=("build/bin/$ARCH/BudsHub")
done

APP=build/BudsHub.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if (( ${#BINARIES[@]} > 1 )); then
    lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/BudsHub"
else
    cp "${BINARIES[1]}" "$APP/Contents/MacOS/BudsHub"
fi

# App icon, drawn once by tools/MakeIcon.swift.
if [[ ! -f build/AppIcon.icns ]]; then
    rm -rf build/AppIcon.iconset
    swiftc -O -swift-version 5 tools/MakeIcon.swift -o build/MakeIcon
    build/MakeIcon build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>BudsHub</string>
    <key>CFBundleDisplayName</key><string>Buds Hub</string>
    <key>CFBundleIdentifier</key><string>io.github.budshub</string>
    <key>CFBundleExecutable</key><string>BudsHub</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>Buds Hub talks to your Galaxy Buds to read battery, switch noise control and change sound settings.</string>
    <key>NSBluetoothPeripheralUsageDescription</key>
    <string>Buds Hub talks to your Galaxy Buds over Bluetooth.</string>
    <key>NSHumanReadableCopyright</key>
    <string>Protocol knowledge from GalaxyBudsClient (GPLv3). UI patterns from BudsControl (MIT).</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP ($VERSION, ${ARCHS[*]})"
