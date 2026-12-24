#!/usr/bin/env bash
# Packs a release into release/: homehacker-VERSION-linux-x86_64.tar.gz and SHA256SUMS.txt,
# then proves the packed copy works. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
name="homehacker-$version-linux-x86_64"
out="release/$name"
rm -rf "$out" "release/$name.tar.gz"
mkdir -p "$out"
# Messages in the library name source files; keep this computer's folders out of them.
home_src="$HOME/.cargo/registry/src"
export RUSTFLAGS="--remap-path-prefix=$home_src=crates --remap-path-prefix=$PWD=homehacker --remap-path-prefix=$HOME=~"
export CFLAGS="-ffile-prefix-map=$PWD=homehacker"
export CARGO_TARGET_DIR="$PWD/native/target/release-pack"
tools/build_native.sh release
tools/third_party.sh > "$out/THIRD_PARTY.txt"
godot --headless --path game --export-release Linux "$PWD/$out/homehacker.x86_64" > release/export.log 2>&1 \
  || { tail -20 release/export.log; exit 1; }
if grep -E "SCRIPT ERROR|^ERROR" release/export.log; then echo "the export reported errors, see release/export.log"; exit 1; fi
cp vendor/esp-emu/esp-emu "$out/"
cp LICENSE tools/install.sh "$out/"
cp README.md "$out/README.txt"
cp game/icon.svg "$out/homehacker.svg"
echo "$version" > "$out/VERSION"
strip --strip-debug "$out"/libhomehacker.linux.release.x86_64.so
if grep -rlF "$HOME" "$out"; then echo "these files name folders of this computer"; exit 1; fi
tar -C release -czf "release/$name.tar.gz" "$name"
(cd release && sha256sum "$name.tar.gz" > SHA256SUMS.txt)
# The check runs on what was packed, unpacked somewhere new, with a garage of its own.
rm -rf release/check && mkdir -p release/check/home
tar -C release/check -xzf "release/$name.tar.gz"
(cd "release/check/$name" && XDG_DATA_HOME="$OLDPWD/release/check/home" HH_NO_UPDATE=1 ./homehacker.x86_64 --headless -- --self-check) \
  | grep -vE "^(Initialize|Godot Engine|$)"
ls -lh "release/$name.tar.gz"
