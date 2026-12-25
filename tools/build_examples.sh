#!/usr/bin/env bash
# Compiles the game's example sketches for the board they are written for, for tests/shop_parts.gd.
# Needs arduino-cli with the esp32:esp32 core. Give names to compile only those.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
names=("$@"); [[ ${#names[@]} == 0 ]] && names=($(ls game/examples))
mkdir -p build/examples
one() {
	local board=esp32:esp32:nologo_esp32c3_super_mini; [[ $1 == bluetooth_module ]] && board=arduino:avr:nano
	[[ $1 == live_camera ]] && board=esp32:esp32:XIAO_ESP32S3:USBMode=hwcdc,PSRAM=opi
	arduino-cli compile --jobs 4 -b "$board" --library game/libraries/MakerParts \
		--build-path "$PWD/build/examples/$1" "game/examples/$1" > "build/examples/$1.log" 2>&1 \
		&& echo "ok    $1" || { echo "FAIL  $1"; grep -m5 error "build/examples/$1.log"; return 1; }
}
export -f one
printf '%s\n' "${names[@]}" | xargs -P 5 -I{} bash -c 'one {}'
