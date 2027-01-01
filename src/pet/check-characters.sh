#!/bin/bash
# Both the authoring workspace and a standalone checkout must ship the
# complete 2.5 gallery. Runtime fallbacks must not mask missing build inputs.
set -euo pipefail
cd "${1:?expected the staged Characters folder}"
die() { echo "双角色资源检查失败，$*" >&2; exit 1; }
need() { [[ -f "$1" && -s "$1" ]] || die "缺少 $1"; }
readkey() { /usr/bin/plutil -extract "$2" raw -o - "$1"; }
for file in characters.json player.js wordmark{,-dark}.png \
    seaside{,-clean,-lamps,-path,-porch,-breeze}.png \
    {entrance,entrance-verge,flowers-camera,teatime}.png \
    {bouquet,shutter,watering,teacup,shortcake}.wav \
    {nailv,lulu}/{landscape.webp,portrait.png} lulu/{portrait-glasses.png,rig.js}; do
    need "$file"
done
[[ "$(readkey characters.json selectionMode)" = single &&
   "$(readkey characters.json defaultCharacter)" = nailv &&
   "$(readkey characters.json characters)" = 2 &&
   "$(readkey characters.json characters.0.id)" = nailv &&
   "$(readkey characters.json characters.0.runtime)" = nailv &&
   "$(readkey characters.json characters.1.id)" = lulu &&
   "$(readkey characters.json characters.1.runtime)" = artmesh ]] || die '角色清单与双人选角场景不符'
cd lulu/Model
model=Lulu.model3.json
need "$model"
for key in Moc DisplayInfo Textures.0 Motions.Idle.0.File; do
    need "$(readkey "$model" "FileReferences.$key")"
done
for group in daily scenes expressions; do
    case "$group" in
        daily) track=Daily; count=13 ;;
        scenes) track=Scene; count=9 ;;
        expressions) track=Expression; count=4 ;;
    esac
    manifest="$group.json"
    need "$manifest"
    ref="FileReferences.Motions.$track"
    [[ "$(readkey "$model" "$ref")" = "$count" ]] || die "$manifest 动作数量异常"
    for ((i=0; i<count; i++)); do
        id="$(readkey "$manifest" "$i.id")"
        file="$(readkey "$manifest" "$i.file")"
        [[ "$file" = "motions/$id.motion3.json" && "$file" = "$(readkey "$model" "$ref.$i.File")" ]] ||
            die "$manifest 中的 $id 路径异常"
        if [[ "$group" = expressions ]]; then
            need "$(readkey "$model" "FileReferences.Expressions.$i.File")"
        fi
        need "$file"
    done
done
echo '双角色资源已核对，含三处选角场景与露露全部 26 个动作。'
