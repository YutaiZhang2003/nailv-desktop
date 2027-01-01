#!/bin/bash
set -euo pipefail
clang++ -std=c++17 -fobjc-arc -framework AppKit test_shortcuts.mm -o test_shortcuts
./test_shortcuts
if [[ -f Characters/characters.json ]]; then
  clang++ -std=c++17 -fobjc-arc -framework AppKit test_picker.mm -o test_picker
  ./test_picker
fi
for f in test_scenes test_shoulders test_actions test_life test_flow test_hop tracking test_motion taptest;do
  clang++ -O3 -std=c++17 "$f.cpp" -o "$f"
  "./$f" >"$f.log"
  tail -1 "$f.log"
done
