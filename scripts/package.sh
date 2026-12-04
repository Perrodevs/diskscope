#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/image/DiskScope.app"
out="$root/dist"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$out"
swift build -c release --arch arm64 --product DiskScope -Xswiftc -file-prefix-map -Xswiftc "$root=." -Xswiftc -debug-prefix-map -Xswiftc "$root=." -Xcc "-ffile-prefix-map=$root=."
bin="$(swift build -c release --arch arm64 --show-bin-path)"
cp "$bin/DiskScope" "$app/Contents/MacOS/DiskScope"
strip -S -x "$app/Contents/MacOS/DiskScope"
swift scripts/Icon.swift "$stage/DiskScope.iconset"
iconutil -c icns "$stage/DiskScope.iconset" -o "$app/Contents/Resources/DiskScope.icns"
cp scripts/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
ln -s /Applications "$stage/image/Applications"
dmg="DiskScope-1.0.0-beta.1-arm64.dmg"
hdiutil create -quiet -ov -volname DiskScope -fs HFS+ -format UDZO -srcfolder "$stage/image" "$stage/$dmg"
ditto "$app" "$out/DiskScope.app"
mv "$stage/$dmg" "$out/$dmg"
(cd "$out" && shasum -a 256 "$dmg" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
