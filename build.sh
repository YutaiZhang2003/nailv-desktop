#!/bin/bash
# Build entirely from local source and the model and icons in the shipped app.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-app}" in
    app|test|preview) mode="${1:-app}" ;;
    *) echo 'usage: bash build.sh [app|test|preview]' >&2; exit 2 ;;
esac
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "请在 Apple 芯片 Mac 的原生终端中编译。" >&2
    exit 1
fi
xcrun --sdk macosx --show-sdk-path >/dev/null
helpers="$PWD/Mac/花店桌宠与弹幕机.app/Contents/Helpers"
pet="$helpers/明前奶绿.app/Contents/Resources"
overlay="$helpers/花店弹幕机.app/Contents/Resources"
if [[ ! -f "$pet/Nailv/Nailv.moc3" || ! -f "$overlay/Portrait.png" ]]; then
    echo "请保留仓库 Mac 目录中的应用，编译需要其中的运行模型和图标。" >&2
    exit 1
fi
mkdir -p build
job="$(mktemp -d "$PWD/build/run.XXXXXX")"
echo "构建目录  $job"
if [[ "$mode" = preview ]]; then
    cp -RX src/overlay "$job/overlay"
    cp -X "$overlay/Badge.icns" "$overlay/Portrait.png" "$job/overlay/"
    bash "$job/overlay/build.sh" preview
    echo "构建完成  $job/overlay/build/奶绿小管家.app"
    exit 0
fi
cp -RX src/. "$job/"
cp -RX "$pet/Nailv" "$pet/Nailv.icns" "$job/pet/"
cp -X "$overlay/Badge.icns" "$overlay/Portrait.png" "$job/overlay/"
export CLANG_MODULE_CACHE_PATH="$job/modules"
if [[ "$mode" = test ]]; then
    (cd "$job/pet" && bash validate22.sh)
    bash "$job/overlay/build.sh" test
    exit 0
fi
bash "$job/pet/compile.sh"
bash "$job/pet/pack.sh"
bash "$job/overlay/build.sh" app
bash "$job/launcher/build.sh" "$job/pet/明前奶绿.app" "$job/overlay/build/花店弹幕机.app" "$job/dist"
echo "构建完成  $job/dist/花店桌宠与弹幕机.app"
