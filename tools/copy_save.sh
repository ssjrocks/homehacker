#!/usr/bin/env bash
# A copy of the player's garage to try things on: tools/copy_save.sh DIR, then run with XDG_DATA_HOME=DIR.
# Only reads the real one.
set -euo pipefail
from=~/.local/share/godot/app_userdata/Homehacker; to="${1:?give a folder}/godot/app_userdata/Homehacker"
[[ ! -e $1 ]] || { echo "$1 is already there"; exit 1; }
mkdir -p "$to"
for f in save.json chips sketches libraries circuits shapes builds videos; do [[ ! -e $from/$f ]] || cp -r "$from/$f" "$to/"; done
