#!/bin/bash
set -eu
cd "$(dirname "$0")"
B="明前奶绿.app"
mkdir -p "$B/Contents/"{MacOS,Resources/Nailv}
cp Info.plist "$B/Contents/Info.plist"
cp NailvApp "$B/Contents/MacOS/"
cp Stage.png "$B/Contents/Resources/"
cp -R Nailv/. "$B/Contents/Resources/Nailv/"
cp Costume.png "$B/Contents/Resources/Nailv/textures/texture_00.png"
if [[ -d Characters ]]; then cp -RX Characters "$B/Contents/Resources/"; fi
if [[ -f Nailv.icns ]];then cp Nailv.icns "$B/Contents/Resources/";fi
/usr/bin/plutil -lint "$B/Contents/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$B"
/usr/bin/codesign --verify --strict --verbose "$B"
