#!/bin/bash
# Local, independently launchable player for the current Nailv rig.
set -euo pipefail
cd -P "$(dirname "$0")"
root="$(cd ../.. && pwd)"
resources="$root/Mac/花店桌宠与弹幕机.app/Contents/Helpers/明前奶绿.app/Contents/Resources"
mkdir -p "$root/build"
job=$(mktemp -d "$root/build/review.XXXXXX")
source=ActionReview.mm
identifier=io.github.nailv-desktop.action-review
if [[ ${1:-} == --test ]]; then
  source=test_review.mm
  identifier+=-test
fi
app="$job/奶绿动作试播.app"
dest="$app/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources"
cp Info.plist "$dest/Info.plist"
plist="$dest/Info.plist"
plutil -replace CFBundleIdentifier -string "$identifier" "$plist"
plutil -replace CFBundleName -string 奶绿动作试播 "$plist"
plutil -replace CFBundleDisplayName -string 奶绿动作试播 "$plist"
plutil -replace CFBundleExecutable -string ActionReview "$plist"
cp -RX "$resources/Nailv" "$resources/Nailv.icns" "$dest/Resources/"
cp Stage.png "$dest/Resources/"
cp Costume.png "$dest/Resources/Nailv/textures/texture_00.png"
export CLANG_MODULE_CACHE_PATH="$root/build/ReviewModules"
clang++ -O3 -Wall -std=c++17 -fobjc-arc -arch arm64 -mmacosx-version-min=13.0 \
  -framework AppKit -framework QuartzCore -framework Metal -framework MetalKit \
  -framework ImageIO -framework CoreGraphics -framework Foundation -framework JavaScriptCore \
  "$source" -o "$dest/MacOS/ActionReview"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
if [[ "$source" == test_review.mm ]]; then
  "$dest/MacOS/ActionReview"
else
  echo "$app"
fi
