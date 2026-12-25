#!/usr/bin/env bash
# Compiles tests/sketches/libs_proof with unmodified third-party libraries, for the ignored tests in
# native/hh-sim/tests/libraries.rs. Fetches them with arduino-cli into build/thirdparty the first time.
set -euo pipefail
cd "$(dirname "$0")/.."
export ARDUINO_DIRECTORIES_USER="$PWD/build/thirdparty"
if [ ! -d build/thirdparty/libraries/AccelStepper ]; then
	arduino-cli lib install OneWire DallasTemperature "Adafruit ST7735 and ST7789 Library" AccelStepper SD
fi
L=build/thirdparty/libraries
c() {
	# The ESP32's core has an SD library of its own, which has to win over the one for the Nano.
	local sd=()
	[ "$2" = libs_avr ] && sd=(--library "$L/SD")
	arduino-cli compile --jobs 6 -b "$1" "${sd[@]}" --library "$L/OneWire" --library "$L/DallasTemperature" \
		--library "$L/Adafruit_BusIO" --library "$L/Adafruit_GFX_Library" --library "$L/Adafruit_ST7735_and_ST7789_Library" \
		--library "$L/AccelStepper" --build-path "build/proof/$2.tmp" --output-dir "build/proof/$2" tests/sketches/libs_proof
}
c arduino:avr:nano libs_avr &
c esp32:esp32:nologo_esp32c3_super_mini libs_c3 &
c esp32:esp32:esp32doit-devkit-v1 libs_esp32 &
c esp32:esp32:esp32s3 libs_s3 &
c esp32:esp32:esp32c6:CDCOnBoot=cdc libs_c6 &
for job in $(jobs -p); do wait "$job"; done
