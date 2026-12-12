#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh release

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' dist/Swallow.app/Contents/Info.plist)
OUT="dist/release"
rm -rf "$OUT"
mkdir -p "$OUT"

# Thin copies of the universal app, re-signed after lipo.
for ARCH in arm64 x86_64; do
  APP="dist/Swallow-${ARCH}.app"
  rm -rf "$APP"
  cp -R dist/Swallow.app "$APP"
  lipo -thin "$ARCH" dist/Swallow.app/Contents/MacOS/Swallow \
    -output "$APP/Contents/MacOS/Swallow"
  codesign --force --sign - "$APP" >/dev/null 2>&1
  codesign --verify --deep --strict "$APP"
  echo "Architecture: $(lipo -archs "$APP/Contents/MacOS/Swallow") ($APP)"
done

# One universal ZIP remains the most compact source-compatible artifact.
ditto -c -k --sequesterRsrc --keepParent \
  dist/Swallow.app \
  "$OUT/Swallow-${VERSION}-macos-universal.zip"

make_dmg() {
  local APP="$1"
  local NAME="$2"
  local STAGE
  STAGE=$(mktemp -d)
  cp -R "$APP" "$STAGE/Swallow.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create \
    -volname "Swallow ${VERSION}" \
    -srcfolder "$STAGE" \
    -fs HFS+ \
    -format UDZO \
    -ov \
    "$OUT/$NAME" >/dev/null
  hdiutil verify "$OUT/$NAME" >/dev/null
  rm -rf "$STAGE"
  echo "DMG: $OUT/$NAME"
}

make_dmg "dist/Swallow.app" "Swallow-${VERSION}-macos-universal.dmg"
make_dmg "dist/Swallow-arm64.app" "Swallow-${VERSION}-macos-arm64.dmg"
make_dmg "dist/Swallow-x86_64.app" "Swallow-${VERSION}-macos-x86_64.dmg"

cd "$OUT"
shasum -a 256 ./*.zip ./*.dmg > SHA256SUMS.txt
echo "--- release artifacts"
ls -lh
cat SHA256SUMS.txt
