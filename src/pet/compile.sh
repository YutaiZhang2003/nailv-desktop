#!/bin/bash
set -eu
cd "$(dirname "$0")"
OPTS=(-O3 -Wall -std=c++17 -fobjc-arc -arch arm64 -mmacosx-version-min=13.0 -framework AppKit -framework QuartzCore -framework Metal -framework MetalKit -framework ImageIO -framework CoreGraphics -framework Foundation)
clang++ "${OPTS[@]}" Preview.mm -o preview
if [ -f App.mm ]; then
  clang++ "${OPTS[@]}" -framework JavaScriptCore App.mm -o NailvApp
fi
