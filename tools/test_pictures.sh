#!/usr/bin/env bash
# Draws the shop's pictures (build/shots/new_*.png) on the processor, three runs side by side.
# HH_SOFTWARE=full leaves nothing out, and takes three times as long.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
mkdir -p build/shots build/logs
for p in door pages bench; do
  home="$PWD/build/homes/pictures_$p"
  mkdir -p "$home"
  rm -f "$home/godot/app_userdata/Homehacker/save.json"
  heavy -m 6G -- tools/offscreen.sh --software -- env XDG_DATA_HOME="$home" HH_SOFTWARE="${HH_SOFTWARE:-1}" HH_PART="$p" \
    godot --audio-driver Dummy --max-fps 10 --path game -s tests/shop_look.gd > "build/logs/pictures_$p.log" 2>&1 &
done
wait
grep -hE "SCRIPT ERROR|^DONE|FAIL|   at:" build/logs/pictures_*.log
