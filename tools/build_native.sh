#!/usr/bin/env bash
# Builds the Rust extension into game/bin. tools/build_native.sh [debug|release|all]
set -euo pipefail
cd "$(dirname "$0")/.."
[ -d vendor/simavr ] || tools/fetch_deps.sh
export PATH="$HOME/.cargo/bin:$PATH"  # rustup's cargo, which honours native/rust-toolchain.toml
profiles=${1:-debug}; [[ $profiles == all ]] && profiles="debug release"
mkdir -p game/bin
for p in $profiles; do
  args=(build -p hh-gdext); [[ $p == release ]] && args+=(--release)
  (cd native && cargo "${args[@]}")
  cp "${CARGO_TARGET_DIR:-native/target}/$p/libhh_gdext.so" "game/bin/libhomehacker.linux.$p.x86_64.so"
  echo "built game/bin/libhomehacker.linux.$p.x86_64.so"
done
