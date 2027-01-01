#!/bin/bash
# Stage only local release data. Neither the website nor Node is needed at runtime.
set -euo pipefail
root="$1"
out="$2"
assets="$root/角色素材"
index="$assets/角色清单.json"
gallery="$root/vdesk-website/dist/assets"
brand="$root/品牌/VDesk/正式标识"
readkey() { /usr/bin/plutil -extract "$1" raw "$index"; }
mkdir -p "$out"
cp -X "$index" "$out/characters.json"
cp -X "$brand/VDesk-横排.png" "$out/wordmark.png"
cp -X "$brand/VDesk-横排深底.png" "$out/wordmark-dark.png"
cp -X "$assets/选角场景/海边花店/花店.png" "$out/seaside.png"
cp -X "$assets/选角场景/海边花店/空景.png" "$out/seaside-clean.png"
cp -X "$assets/选角场景/海边花店/灯具.png" "$out/seaside-lamps.png"
cp -X "$assets/选角场景/海边花店/绣球小径.png" "$out/seaside-path.png"
cp -X "$assets/选角场景/海边花店/窄木阶.png" "$out/seaside-porch.png"
cp -X "$assets/选角场景/海边花店/帆船与绣球.png" "$out/seaside-breeze.png"
cp -X "$assets/选角场景/海边花店/浇花.wav" "$out/watering.wav"
walk="$assets/选角场景/海边花店/穿过花店"
if [[ -f "$walk/小径远景-v7.png" && -f "$walk/理花与拍照.png" && -f "$walk/下午茶.png" ]]; then
  cp -X "$walk/小径远景-v7.png" "$out/entrance.png"
  # Only the two garden borders. The five-person storyboard stays outside the bundle.
  if [[ -f "$walk/阶下花径.png" ]]; then
    cp -X "$walk/阶下花径.png" "$out/entrance-verge.png"
  fi
  cp -X "$walk/理花与拍照.png" "$out/flowers-camera.png"
  cp -X "$walk/下午茶.png" "$out/teatime.png"
  cp -X "$walk/音效/理花.wav" "$out/bouquet.wav"
  cp -X "$walk/音效/拍照.wav" "$out/shutter.wav"
  cp -X "$walk/音效/喝茶.wav" "$out/teacup.wav"
  cp -X "$walk/音效/草莓蛋糕.wav" "$out/shortcake.wav"
fi
count="$(readkey characters)"
for ((i=0;i<count;++i)); do
  key="characters.$i"
  id="$(readkey "$key.id")"
  [[ "$id" =~ ^[a-z][a-z0-9_-]*$ && ! -e "$out/$id" ]]
  mkdir "$out/$id"
  cp -X "$gallery/$(readkey "$key.landscape")" "$out/$id/landscape.webp"
  cp -X "$assets/$(readkey "$key.directory")/$(readkey "$key.portrait")" "$out/$id/portrait.png"
  case "$(readkey "$key.runtime")" in
    nailv) ;; # Model and stage already supplied by the standalone build.
    artmesh)
      folder="$assets/$(readkey "$key.directory")"
      if [[ -f "$folder/06-预览/选择页全身-眼镜.png" ]]; then
        cp -X "$folder/06-预览/选择页全身-眼镜.png" "$out/$id/portrait-glasses.png"
      fi
      rig="$folder/02-拆分与绑定"
      model="$folder/$(readkey "$key.model")"
      cp -RX "$(dirname "$model")" "$out/$id/Model"
      # Share the author's actual solver, cue tracks, grasp order and prop artwork.
      sed -e 's/^export //' "$rig"/idle/{mesh,motion}.mjs "$rig"/daily/{sample,return-arms}.mjs \
          "$rig/scenes/props.mjs" > "$out/$id/rig.js"
      ;;
    *) echo "无法识别的角色类型 $id" >&2; exit 1;;
  esac
done
cp -X "$(dirname "$0")/ArtMesh.js" "$out/player.js"
