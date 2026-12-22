#!/bin/bash
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
bin="$(mktemp -d)/Welcome"
trap 'rm -f "$bin"; rmdir "$(dirname "$bin")"' EXIT
clang++ -O2 -Wall -std=c++17 -fobjc-arc -arch arm64 -mmacosx-version-min=13.0 \
    -framework AppKit -framework QuartzCore -framework Metal -framework MetalKit -framework ImageIO \
    -framework CoreGraphics -framework AVFoundation -framework CoreMedia -framework CoreVideo \
    "$dir/Welcome.mm" -o "$bin"
"$bin" "$1" "$2"
