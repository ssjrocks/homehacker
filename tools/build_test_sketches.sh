#!/usr/bin/env bash
# Compiles the sketches the simulation tests run. Needs arduino-cli with the arduino:avr and esp32:esp32 cores.
set -euo pipefail
cd "$(dirname "$0")/.."
c() { arduino-cli compile --jobs 8 -b "$1" --output-dir "build/proof/$2" "tests/sketches/$3"; }
c arduino:avr:nano avr avr_proof
c esp32:esp32:esp32c3 c3 esp_proof
c esp32:esp32:esp32 esp32 esp_proof
