#!/bin/bash
set -euo pipefail
for f in test_scenes test_actions test_life test_flow test_hop tracking test_motion taptest;do
  clang++ -O3 -std=c++17 "$f.cpp" -o "$f"
  "./$f" >"$f.log"
  tail -1 "$f.log"
done
