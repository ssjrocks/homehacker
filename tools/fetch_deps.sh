#!/usr/bin/env bash
# Fetches the pinned chip emulators into vendor/ (not committed). Checks each download's SHA-256.
set -euo pipefail
cd "$(dirname "$0")/.."
ESP_EMU=1.6.0
SIMAVR=v1.8
mkdir -p vendor/dl
base=https://github.com/espressif/esp-emulator/releases/download/v$ESP_EMU
for f in esp-emu-$ESP_EMU-x86_64-unknown-linux-gnu.tar.gz esp-emu-$ESP_EMU-examples.tar.gz; do
  [ -s vendor/dl/$f ] || curl -fsSL -o vendor/dl/$f "$base/$f"
done
curl -fsSL -o vendor/dl/SHA256SUMS "$base/SHA256SUMS"
(cd vendor/dl && sha256sum -c --ignore-missing SHA256SUMS)
rm -rf vendor/esp-emu && mkdir -p vendor/esp-emu/examples
tar -xzf vendor/dl/esp-emu-$ESP_EMU-x86_64-unknown-linux-gnu.tar.gz -C vendor/esp-emu --strip-components=1
tar -xzf vendor/dl/esp-emu-$ESP_EMU-examples.tar.gz -C vendor/esp-emu/examples
[ -d vendor/simavr ] || git -c advice.detachedHead=false clone -q --depth 1 -b $SIMAVR https://github.com/buserror/simavr.git vendor/simavr
echo "esp-emu $ESP_EMU and simavr $SIMAVR are in vendor/"
