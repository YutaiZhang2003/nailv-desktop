#!/bin/bash
# Run from a macOS shell with Python 3 and dmgbuild 1.6.7 installed.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/Mac/花店桌宠与弹幕机.app"
codesign --verify --strict --deep "$app"
version="$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")"
mkdir -p build
temp="$(mktemp -d "$PWD/build/pack.XXXXXX")"
out="$temp/nailv-desktop-v$version-macOS-arm64"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [[ "$(swiftc -version)" == *"Swift version 6.1."* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk ]];then
  sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk
fi
swiftc -sdk "$sdk" -module-cache-path "$temp/modules" -target arm64-apple-macosx13.0 -swift-version 5 packaging/Installer.swift -o "$temp/installer"
"$temp/installer" "$temp"
"${PYTHON:-python3}" -m dmgbuild -s packaging/dmg.py -Dapp="$app" -Dart="$temp" "花店桌宠与弹幕机 $version" "$out.dmg"
hdiutil verify "$out.dmg"
mkdir "$temp/mount"
hdiutil attach "$out.dmg" -readonly -noautoopen -nobrowse -mountpoint "$temp/mount" >/dev/null
trap 'hdiutil detach "$temp/mount"' EXIT
codesign --verify --deep --strict "$temp/mount/花店桌宠与弹幕机.app"
cmp Mac/使用说明.txt "$temp/mount/使用说明.txt"
test "$(readlink "$temp/mount/Applications")" = "/Applications"
hdiutil detach "$temp/mount"
trap - EXIT
mkdir "$temp/folder"
ditto "$app" "$temp/folder/花店桌宠与弹幕机.app"
cp Mac/使用说明.txt "$temp/folder/"
ln -s /Applications "$temp/folder/Applications"
ditto -c -k --norsrc "$temp/folder" "$out.zip"
unzip -tq "$out.zip"
ditto -x -k "$out.zip" "$temp/zip-check"
codesign --verify --deep --strict "$temp/zip-check/花店桌宠与弹幕机.app"
cmp Mac/使用说明.txt "$temp/zip-check/使用说明.txt"
test "$(readlink "$temp/zip-check/Applications")" = "/Applications"
cd "$temp"
for file in *.dmg *.zip;do shasum -a 256 "$file" >"$file.sha256"; done
echo "Release directory  $temp"
