#!/usr/bin/env bash
# Compiles the sketches the simulation tests run. Needs arduino-cli with the arduino:avr and esp32:esp32 cores.
set -euo pipefail
cd "$(dirname "$0")/.."
# The same boards the game compiles for (game/scripts/parts.gd), side by side.
c() { arduino-cli compile --jobs 6 -b "$1" --build-path "build/proof/$2.tmp" --output-dir "build/proof/$2" "tests/sketches/$3"; }
c arduino:avr:nano avr avr_proof &
c esp32:esp32:nologo_esp32c3_super_mini c3 esp_proof &
c esp32:esp32:esp32doit-devkit-v1 esp32 esp_proof &
for job in $(jobs -p); do wait "$job"; done
