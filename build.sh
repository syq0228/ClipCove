#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
arch="${ARCH:-$(uname -m)}"
mode="${1:-}"
case "$mode" in ""|--test|--release) ;; *) echo "Usage: bash build.sh [--test|--release]" >&2; exit 2 ;; esac
signing_identity="${CLIPCOVE_SIGNING_IDENTITY:--}"
if [[ "$mode" == --release ]]; then
  if [[ "$signing_identity" == "-" && "${CLIPCOVE_ALLOW_ADHOC_RELEASE:-0}" == 1 ]]; then
    echo "Warning: ad hoc release is not notarized; updates may require reauthorization." >&2
  elif [[ "$signing_identity" != 'Developer ID Application:'* ]]; then
    echo "Set CLIPCOVE_SIGNING_IDENTITY to a Developer ID or explicitly set CLIPCOVE_ALLOW_ADHOC_RELEASE=1." >&2
    exit 2
  elif ! security find-identity -v -p codesigning | grep -F -- "\"$signing_identity\"" >/dev/null; then
    echo "Developer ID signing identity not found in the keychain." >&2
    exit 2
  fi
fi
mkdir -p build
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
stage="$tmp/image"
app="$stage/ClipCove.app"
d="$app/Contents"
icons="$tmp/AppIcon.iconset"
mkdir -p "$d/MacOS" "$d/Resources" "$icons"
for n in 16 32 128 256 512; do
  for s in 1 2; do
    suffix=""; if [ "$s" = 2 ]; then suffix="@2x"; fi
    px=$((n*s))
    sips -s format png -z "$px" "$px" Assets/ClipCove.svg --out "$icons/icon_${n}x${n}${suffix}.png" >/dev/null
  done
done
iconutil -c icns "$icons" -o "$d/Resources/AppIcon.icns"
cp -R Preview "$d/Resources/"
cp Languages.tsv "$d/Resources/"
cp LICENSE "$d/Resources/"
cp Info.plist "$d/"
# Prefer the matching stable SDK on systems with multiple CLT SDKs installed.
if [[ -z "${SDKROOT:-}" && "$(xcode-select -p)" == /Library/Developer/CommandLineTools && -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk ]]; then
  export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
fi
xcrun clang++ -arch "$arch" -mmacosx-version-min=14.0 -std=c++20 -O2 -fobjc-arc -Isrc main.mm src/core/*.cpp \
  -framework Cocoa -framework Quartz -framework WebKit -framework ImageIO -framework QuickLookThumbnailing -framework Carbon \
  -framework ServiceManagement -lsqlite3 -o "$d/MacOS/ClipCove"
if [[ "$mode" == --release && "$signing_identity" != "-" ]]; then
  codesign --force --timestamp --options runtime --sign "$signing_identity" "$app"
else
  codesign --force --sign "$signing_identity" "$app"
fi
codesign --verify --strict "$app"
if [[ "$mode" == --test ]]; then
  (cd "$tmp" && "$app/Contents/MacOS/ClipCove" --self-test)
fi
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname ClipCove -srcfolder "$stage" -format UDZO -ov "build/ClipCove-${arch}.dmg"
echo "Created build/ClipCove-${arch}.dmg"
