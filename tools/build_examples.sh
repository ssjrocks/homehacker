#!/usr/bin/env bash
# Compiles the game's example sketches for the board they are written for, for tests/shop_parts.gd.
# Needs arduino-cli with the esp32:esp32 core. Give names to compile only those, or --changed
# for the ones that are not what was compiled last (test_all.sh does that by itself).
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
mkdir -p build/examples
# What a compiled sketch was made from: its own files and the parts library.
sum() { find "game/examples/$1" game/libraries/MakerParts -type f ! -name '*.import' ! -name '*.uid' -print0 | sort -z | xargs -0 md5sum | md5sum; }
export -f sum
if [[ ${1:-} == --changed ]]; then
	names=()
	for n in $(ls game/examples); do [[ $(sum "$n") == "$(cat "build/examples/$n.sum" 2> /dev/null)" ]] || names+=("$n"); done
	[[ ${#names[@]} == 0 ]] && exit 0
else
	names=("$@"); [[ ${#names[@]} == 0 ]] && names=($(ls game/examples))
fi
one() {
	local board=esp32:esp32:nologo_esp32c3_super_mini; [[ $1 == bluetooth_module ]] && board=arduino:avr:nano
	[[ $1 == live_camera || $1 == cat_camera ]] && board=esp32:esp32:XIAO_ESP32S3:USBMode=hwcdc,PSRAM=opi
	arduino-cli compile --jobs 4 -b "$board" --library game/libraries/MakerParts \
		--build-path "$PWD/build/examples/$1" "game/examples/$1" > "build/examples/$1.log" 2>&1 \
		&& sum "$1" > "build/examples/$1.sum" && echo "ok    $1" || { echo "FAIL  $1"; grep -m5 error "build/examples/$1.log"; return 1; }
}
export -f one
printf '%s\n' "${names[@]}" | xargs -P 5 -I{} bash -c 'one {}'
