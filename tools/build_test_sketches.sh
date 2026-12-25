#!/usr/bin/env bash
# Compiles the sketches the simulation tests run. Needs arduino-cli with the arduino:avr and esp32:esp32 cores.
set -euo pipefail
cd "$(dirname "$0")/.."
# The same boards the game compiles for (game/scripts/parts.gd), side by side.
c() {
	arduino-cli compile --jobs 6 -b "$1" --library game/libraries/MakerParts \
		--build-path "build/proof/$2.tmp" --output-dir "build/proof/$2" "tests/sketches/$3"
}
c arduino:avr:nano avr avr_proof &
c esp32:esp32:nologo_esp32c3_super_mini c3 esp_proof &
c esp32:esp32:esp32doit-devkit-v1 esp32 esp_proof &
c esp32:esp32:esp32s3 s3 esp_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc c6 esp_proof &
for job in $(jobs -p); do wait "$job"; done
c arduino:avr:nano parts_avr parts_proof &
c esp32:esp32:nologo_esp32c3_super_mini parts_c3 parts_proof &
c esp32:esp32:esp32doit-devkit-v1 parts_esp32 parts_proof &
c esp32:esp32:esp32s3 parts_s3 parts_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc parts_c6 parts_proof &
for job in $(jobs -p); do wait "$job"; done
c arduino:avr:nano spi_avr spi_proof &
c esp32:esp32:nologo_esp32c3_super_mini spi_c3 spi_proof &
c esp32:esp32:esp32doit-devkit-v1 spi_esp32 spi_proof &
c esp32:esp32:esp32s3 spi_s3 spi_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc spi_c6 spi_proof &
c esp32:esp32:nologo_esp32c3_super_mini lcd_c3 lcd_proof &
c esp32:esp32:nologo_esp32c3_super_mini pin_c3 pin_proof &
for job in $(jobs -p); do wait "$job"; done
c esp32:esp32:nologo_esp32c3_super_mini wifi_c3 wifi_proof &
c esp32:esp32:esp32doit-devkit-v1 wifi_esp32 wifi_proof &
c esp32:esp32:esp32s3 wifi_s3 wifi_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc wifi_c6 wifi_proof &
for job in $(jobs -p); do wait "$job"; done
c arduino:avr:nano radio_avr radio_proof &
c esp32:esp32:nologo_esp32c3_super_mini radio_c3 radio_proof &
c esp32:esp32:esp32doit-devkit-v1 radio_esp32 radio_proof &
c esp32:esp32:esp32s3 radio_s3 radio_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc radio_c6 radio_proof &
for job in $(jobs -p); do wait "$job"; done
c esp32:esp32:nologo_esp32c3_super_mini bt_c3 bt_proof &
c esp32:esp32:esp32s3 bt_s3 bt_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc bt_c6 bt_proof &
for job in $(jobs -p); do wait "$job"; done
c esp32:esp32:esp32doit-devkit-v1 bt_esp32 bt_proof &
c esp32:esp32:esp32doit-devkit-v1 spp_esp32 spp_proof &
c esp32:esp32:nologo_esp32c3_super_mini both_c3 ble_both &
for job in $(jobs -p); do wait "$job"; done
ota() {
	arduino-cli compile --jobs 6 -b "$1" --build-property "compiler.cpp.extra_flags=-DVERSION=$3" \
		--build-path "build/proof/$2_$3.tmp" --output-dir "build/proof/$2_$3" tests/sketches/ota_proof
}
ota esp32:esp32:nologo_esp32c3_super_mini ota_c3 1 &
ota esp32:esp32:nologo_esp32c3_super_mini ota_c3 2 &
ota esp32:esp32:esp32doit-devkit-v1 ota_esp32 1 &
ota esp32:esp32:esp32doit-devkit-v1 ota_esp32 2 &
for job in $(jobs -p); do wait "$job"; done
ota esp32:esp32:esp32s3 ota_s3 1 &
ota esp32:esp32:esp32s3 ota_s3 2 &
ota esp32:esp32:esp32c6:CDCOnBoot=cdc ota_c6 1 &
ota esp32:esp32:esp32c6:CDCOnBoot=cdc ota_c6 2 &
for job in $(jobs -p); do wait "$job"; done
c esp32:esp32:nologo_esp32c3_super_mini mqtt_c3 mqtt_proof &
c esp32:esp32:esp32doit-devkit-v1 mqtt_esp32 mqtt_proof &
c esp32:esp32:esp32s3 mqtt_s3 mqtt_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc mqtt_c6 mqtt_proof &
for job in $(jobs -p); do wait "$job"; done
c arduino:avr:nano hc05_avr hc05_proof &
c esp32:esp32:nologo_esp32c3_super_mini hc05_c3 hc05_proof &
c esp32:esp32:esp32doit-devkit-v1 hc05_esp32 hc05_proof &
c esp32:esp32:esp32s3 hc05_s3 hc05_proof &
c esp32:esp32:esp32c6:CDCOnBoot=cdc hc05_c6 hc05_proof &
for job in $(jobs -p); do wait "$job"; done
