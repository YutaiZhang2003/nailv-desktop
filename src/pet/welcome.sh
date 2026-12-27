#!/bin/bash
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
bin="$scratch/Welcome"
trap 'rm -f "$bin" "$scratch/Nailv" "$scratch/Costume.png" "$scratch/Stage.png"; rmdir "$scratch"' EXIT
# Pair the supplied rig with the matching source atlases, even when the
# bundled app still has the previous costume and prop layout.
ln -s "$(cd "$1" && pwd)" "$scratch/Nailv"
ln -s "$dir/Costume.png" "$dir/Stage.png" "$scratch/"
clang++ -O2 -Wall -std=c++17 -fobjc-arc -arch arm64 -mmacosx-version-min=13.0 \
    -framework AppKit -framework QuartzCore -framework Metal -framework MetalKit -framework ImageIO \
    -framework CoreGraphics -framework AVFoundation -framework CoreMedia -framework CoreVideo \
    "$dir/Welcome.mm" -o "$bin"
"$bin" "$scratch/Nailv" "$2"
