#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="dist/Swallow.app"

# Build both slices so the app runs natively on Apple Silicon and Intel Macs.
swift build -c "$CONFIG" --arch arm64
swift build -c "$CONFIG" --arch x86_64

ARM_BIN=".build/arm64-apple-macosx/$CONFIG/Swallow"
X86_BIN=".build/x86_64-apple-macosx/$CONFIG/Swallow"
UNIVERSAL=".build/universal/Swallow"
mkdir -p "$(dirname "$UNIVERSAL")"
lipo -create "$ARM_BIN" "$X86_BIN" -output "$UNIVERSAL"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$UNIVERSAL" "$APP/Contents/MacOS/Swallow"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Support/MenuBarSwallow.png Support/MenuBarSwallow@2x.png "$APP/Contents/Resources/"
chmod +x "$APP/Contents/MacOS/Swallow"

codesign --force --sign - "$APP" >/dev/null 2>&1
echo "已生成 $APP"
