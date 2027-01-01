#!/bin/bash
# Build a fresh app by default, or package the exact signed app already tested.
set -euo pipefail
die() { echo "无法打包，$*" >&2; exit 1; }
if [[ $# -gt 1 ]]; then die '用法为 bash packaging/package.sh [待打包的 .app 路径]'; fi
if [[ $# = 1 ]]; then
    [[ -d "$1/Contents" ]] || die "找不到应用 $1"
    app="$(cd "$1" && pwd -P)"
fi
cd "$(dirname "$0")/.."
if [[ $# = 0 ]]; then app="$(bash build.sh app-path)"; fi

name='花店桌宠与弹幕机.app'
[[ "${app##*/}" = "$name" ]] || die "请选择$name"
echo "核对打包来源  $app"
codesign --verify --strict --deep "$app"
readkey() { /usr/bin/plutil -extract "$2" raw -o - "$1"; }
check_bundle() {
    local info="$1/Contents/Info.plist" source="src/$2/Info.plist" key expected
    [[ "$(readkey "$info" CFBundleIdentifier)" = "io.github.nailv-desktop.$3" ]] ||
        die "组件标识不符 $1"
    for key in CFBundleShortVersionString CFBundleVersion CFBundleExecutable; do
        expected="$(readkey "$source" "$key")"
        [[ "$(readkey "$info" "$key")" = "$expected" ]] ||
            die "$2 的 $key 应为 ${expected}，请重新构建"
    done
}
pet="$app/Contents/Helpers/明前奶绿.app"
board="$app/Contents/Helpers/花店弹幕机.app"
check_bundle "$app" launcher together
check_bundle "$pet" pet teatime
check_bundle "$board" overlay taskbubbles
version="$(readkey "$app/Contents/Info.plist" CFBundleShortVersionString)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "更新器需要三段版本号"
head -1 Mac/使用说明.txt | grep -Fq "macOS $version" || die "安装说明与 $version 不一致"
gallery="$pet/Contents/Resources/Characters"
bash src/pet/check-characters.sh "$gallery"
cmp "$gallery/characters.json" "$board/Contents/Resources/characters.json" ||
    die '桌宠和弹幕机的角色清单不一致'
cmp "$gallery/player.js" src/pet/ArtMesh.js || die '角色播放器已更新，请重新构建'
[[ -s "$pet/Contents/Resources/Nailv/Nailv.moc3" ]] || die '缺少奶绿模型'

mkdir -p build
temp="$(mktemp -d "$PWD/build/pack.XXXXXX")"
out="$temp/nailv-desktop-v$version-macOS-arm64"
# dmg.py reads the guide beside the app. Both archives use this one snapshot.
mkdir "$temp/folder"
ditto "$app" "$temp/folder/$name"
cp -X Mac/使用说明.txt "$temp/folder/"
ln -s /Applications "$temp/folder/Applications"
verify_copy() {
    codesign --verify --deep --strict "$1/$name"
    diff -qr "$app" "$1/$name"
    cmp Mac/使用说明.txt "$1/使用说明.txt"
    [[ "$(readlink "$1/Applications")" = /Applications ]]
}
verify_copy "$temp/folder"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [[ "$(swiftc -version)" == *"Swift version 6.1."* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk ]];then
  sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk
fi
swiftc -sdk "$sdk" -module-cache-path "$temp/modules" -target arm64-apple-macosx13.0 -swift-version 5 packaging/Installer.swift -o "$temp/installer"
"$temp/installer" "$temp"
"${PYTHON:-python3}" -m dmgbuild -s packaging/dmg.py -Dapp="$temp/folder/$name" -Dart="$temp" "花店桌宠与弹幕机 $version" "$out.dmg"
hdiutil verify "$out.dmg"
mkdir "$temp/mount"
hdiutil attach "$out.dmg" -readonly -noautoopen -nobrowse -mountpoint "$temp/mount" >/dev/null
trap 'hdiutil detach "$temp/mount"' EXIT
verify_copy "$temp/mount"
hdiutil detach "$temp/mount"
trap - EXIT
ditto -c -k --norsrc "$temp/folder" "$out.zip"
unzip -tq "$out.zip"
ditto -x -k "$out.zip" "$temp/zip-check"
verify_copy "$temp/zip-check"
cd "$temp"
for file in *.dmg *.zip; do shasum -a 256 "$file" >"$file.sha256"; done
shasum -a 256 -c *.sha256
echo "Release directory  $temp"
