#!/usr/bin/env bash
# Makes a fresh git worktree of this project ready to build and test: tools/setup_copy.sh
# Git doesn't carry the emulators and the compiled sketches, and without them tests fail in misleading ways.
# What only gets read is linked to the main folder, what gets written is copied. Takes a minute or two.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
main=$(dirname "$(realpath "$(git rev-parse --git-common-dir)")")
[[ $main == "$PWD" ]] && { echo "this is the main folder, nothing to do"; exit 0; }
mkdir -p build/logs build/shots build/homes/import
for d in vendor build/proof build/kinds build/thirdparty; do
  [[ -e $d || ! -e $main/$d ]] || ln -s "$main/$d" "$d"
done
[[ -d build/examples ]] || cp -a "$main/build/examples" build/examples
heavy -m 12G -- tools/build_native.sh debug > build/logs/setup.log 2>&1 || { tail -20 build/logs/setup.log; exit 1; }
XDG_DATA_HOME="$PWD/build/homes/import" godot --headless --path game --import > build/logs/import.log 2>&1 || true  # it ends with an abort of its own
if grep -E "SCRIPT ERROR|Parse Error" build/logs/import.log; then exit 1; fi
echo "ready: $PWD"
