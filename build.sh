#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
arch="${ARCH:-$(uname -m)}"
case "$arch" in
  arm64|x86_64) ;;
  *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac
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
  -framework Cocoa -framework WebKit -framework ImageIO -framework QuickLookThumbnailing -framework Carbon \
  -framework ServiceManagement -lsqlite3 -o "$d/MacOS/ClipCove"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == --test ]]; then
  (cd "$tmp" && "$app/Contents/MacOS/ClipCove" --self-test)
fi
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname ClipCove -srcfolder "$stage" -format UDZO -ov "build/ClipCove-${arch}.dmg"
echo "Created build/ClipCove-${arch}.dmg"
