#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v dotnet >/dev/null 2>&1; then
  if [[ -x /opt/homebrew/opt/dotnet@8/libexec/dotnet ]]; then
    export DOTNET_ROOT=/opt/homebrew/opt/dotnet@8/libexec
    export PATH="$DOTNET_ROOT:$PATH"
  else
    echo "dotnet SDK 8+ is required." >&2
    exit 1
  fi
fi

OUT="dist/win-x64"
rm -rf "$OUT"
mkdir -p "$OUT"

dotnet publish Swallow.Windows/Swallow.Windows.csproj \
  -c Release \
  -r win-x64 \
  --self-contained true \
  -p:PublishSingleFile=false \
  -p:DebugType=None \
  -p:DebugSymbols=false \
  -o "$OUT"

# Native debug symbols shipped by Skia/HarfBuzz are not needed in the ZIP.
find "$OUT" -type f -name '*.pdb' -delete
rm -rf "$OUT/x86"
rm -f dist/Swallow-win-x64.zip
(cd "$OUT" && zip -q -r ../Swallow-win-x64.zip .)

echo "Built: windows/$OUT/Swallow.exe"
echo "Archive: windows/dist/Swallow-win-x64.zip"
