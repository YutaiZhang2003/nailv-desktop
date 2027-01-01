#!/bin/bash
# Build entirely from local source and the model and icons in the shipped app.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-app}" in
    app|test|preview|app-path) mode="${1:-app}" ;;
    *) echo 'usage: bash build.sh [app|test|preview|app-path]' >&2; exit 2 ;;
esac
# The packager needs exactly the path from this invocation, never the
# newest directory found on disk. Keep build diagnostics on stderr.
if [[ "$mode" = app-path ]]; then exec 3>&1 1>&2; fi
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
if [[ -f "$PWD/../角色素材/角色清单.json" ]]; then
    echo "角色来源  本地制作工程"
    bash "$job/pet/characters.sh" "$PWD/.." "$job/pet/Characters"
elif [[ -f "$pet/Characters/characters.json" ]]; then
    echo "角色来源  仓库 Mac 应用内的双角色资源"
    cp -RX "$pet/Characters" "$job/pet/Characters"
    cp -X "$job/pet/ArtMesh.js" "$job/pet/Characters/player.js"
else
    echo "缺少双角色资源。请保留完整的 Mac 目录，确认内含雫露露模型和选角场景。" >&2
    exit 1
fi
bash "$job/pet/check-characters.sh" "$job/pet/Characters"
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
if [[ "$mode" = app-path ]]; then printf '%s\n' "$job/dist/花店桌宠与弹幕机.app" >&3; fi
