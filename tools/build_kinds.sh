#!/usr/bin/env bash
# Compiles the small hello sketch for each kind of board that no example is written for, for tests/devkits.gd.
# Needs arduino-cli with the esp32:esp32 and arduino:avr cores.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
one() {
	arduino-cli compile --jobs 4 -b "$2" --build-path "$PWD/build/kinds/$1" tests/sketches/hello > "build/kinds/$1.log" 2>&1 \
		&& echo "ok    $1" || { echo "FAIL  $1"; grep -m5 error "build/kinds/$1.log"; return 1; }
}
export -f one
mkdir -p build/kinds
xargs -P 5 -L 1 bash -c 'one "$0" "$1"' <<'K'
uno arduino:avr:uno
xiao_c3 esp32:esp32:XIAO_ESP32C3
xiao_s3 esp32:esp32:XIAO_ESP32S3:USBMode=hwcdc
esp32c6 esp32:esp32:esp32c6:CDCOnBoot=cdc
esp32s3 esp32:esp32:esp32s3
K
