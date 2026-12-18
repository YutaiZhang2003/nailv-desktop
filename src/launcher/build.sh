#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
pet="$1"
board="$2"
app="$3/花店桌宠与弹幕机.app"
[[ ! -e "$app" ]]
for source in "$pet" "$board"; do
    codesign --verify --deep --strict "$source"
done
plutil -lint Info.plist
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [[ "$(swiftc -version)" == *"Swift version 6.1."* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk ]];then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk
fi
swiftc -sdk "$sdk" -module-cache-path "$PWD/cache" -target arm64-apple-macosx13.0 -swift-version 5 -O main.swift -o NailvTogether
mkdir -p "$app/Contents/"{MacOS,Resources,Helpers}
cp Info.plist "$app/Contents/"
cp NailvTogether "$app/Contents/MacOS/"
cp "$board/Contents/Resources/Badge.icns" "$app/Contents/Resources/Together.icns"
ditto "$pet" "$app/Contents/Helpers/明前奶绿.app"
ditto "$board" "$app/Contents/Helpers/花店弹幕机.app"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
du -sh "$app"
