#!/usr/bin/env bash
# Prints the licences of everything a release contains that isn't Homehacker's own.
set -euo pipefail
cd "$(dirname "$0")/.."
line() { printf '\n%s\n%s\n%s\n\n' "$(printf '=%.0s' {1..78})" "$1" "$(printf '=%.0s' {1..78})"; }
echo "Homehacker is free software under the GNU GPL, version 3 or later (see LICENSE)."
echo "Source: https://github.com/ssjrocks/homehacker"
echo "It is built with or ships the following work of others."
line "esp-emu 1.6.0, Espressif Systems, https://github.com/espressif/esp-emulator (Apache-2.0)"
cat third_party/esp_cosim/LICENSE
line "simavr 1.8, Michel Pollet and others, https://github.com/buserror/simavr (GPL-3.0)
The full licence text is in LICENSE."
line "avr-libc register headers (modified BSD)"
# Each header starts with its own notice.
for f in $(find third_party/avr-libc -name '*.h' | sort); do echo "--- $(basename "$f")"; sed '/\*\//q' "$f"; done
line "Rust libraries"
(cd native && cargo tree --offline -p hh-gdext -e normal --prefix none -f '{p}  {l}  {r}' | sed 's/ (\/.*)//; s/ (proc-macro)//; s/ (\*)//' | grep -v "^hh-" | sort -u)
echo
echo "The Mozilla Public License 2.0 and the source of the godot-rust libraries: https://mozilla.org/MPL/2.0/"
line "Godot Engine and the libraries in it"
godot --headless --path game --max-fps 30 -s "$PWD/tools/godot_licences.gd" 2>/dev/null | sed -n '/^BEGIN$/,/^END$/p' | sed '1d;$d'
