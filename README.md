# Homehacker

A first-person maker's sandbox. Wire up a protoboard, write real Arduino code on the laptop in the garage, flash
it over a USB cable, bolt the board into a water bottle rocket, launch it, find it again and read the telemetry.

The chips are not pretend. Your sketch is compiled by the real Arduino toolchain and the resulting firmware runs,
unmodified, on emulated ESP32, ESP32-C3 and ATmega328P chips. Their pins, I2C, serial, PWM, analog inputs, flash
storage and Wi-Fi connect to a simulated circuit and a simulated world.

![The bench](docs/images/bench.jpg)

| | |
|---|---|
| ![A protoboard with an ESP32-C3 and sensors](docs/images/protoboard.jpg) | ![Writing a sketch on the in-game laptop](docs/images/sketchbook.jpg) |
| ![A bottle rocket under its parachute](docs/images/parachute.jpg) | ![Height and acceleration recorded by the logger](docs/images/telemetry.jpg) |

**Status: 0.1, the first playable slice ("Bench to rocket").** What comes after it is in
[docs/BUILD_PLAN.md](docs/BUILD_PLAN.md), and how it all works is in [docs/DESIGN.md](docs/DESIGN.md).

## Play

Linux, x86-64, with a Vulkan graphics card and glibc 2.39 or newer (Ubuntu 24.04, Fedora 40 and later).

1. Download `homehacker-<version>-linux-x86_64.tar.gz` from the
   [releases](https://github.com/ssjrocks/homehacker/releases), unpack it and run `./install.sh`. It installs for your
   user only (`~/.local/opt/homehacker`) and adds an app-menu entry and a desktop shortcut. You can also just run
   `./homehacker.x86_64`.
2. To compile sketches the game uses [arduino-cli](https://arduino.github.io/arduino-cli/) and these board packages:

   ```bash
   arduino-cli core install arduino:avr
   ```

   ```bash
   arduino-cli core install esp32:esp32 --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
   ```

`./homehacker.x86_64 --headless -- --self-check` builds, compiles, flashes and runs a blinking LED, and says what is
missing if it can't.

### Controls

| Key | |
|---|---|
| WASD, Shift, Space | walk, run, jump |
| E | pick up, put down |
| F | use: open the laptop, the protoboard, the rocket, the launch box |
| C | fly along with the rocket |
| Esc | leave, menu |
| 1 to 6, R, Del | on the protoboard: tools, rotate, remove |

The Notes app on the laptop walks through the first LED and the first flight.

### What is on the bench

ESP32-C3 SuperMini, ESP32 DevKit V1, Arduino Nano, resistors, capacitors, LEDs, push buttons, potentiometers, a piezo
buzzer, a micro servo, BMP280, MPU-6050, NEO-6M GPS, an SSD1306 OLED, a LiPo cell and a 9 V battery. Overload a part and
it burns out. Leave it unsoldered and a launch shakes it off.

### Known limits

- On the ESP32 DevKit a part can't talk to `Serial2` (the emulator doesn't deliver it). Use `Serial1` with the same
  pins; the serial monitor says so when it happens.
- Only libraries installed in your own Arduino setup can be used in sketches.

## What it sends over the network

Once at start, a request to GitHub for the latest release of this game. It sends nothing else: no error reports, no
statistics. Set `HH_NO_UPDATE=1` to switch that off. Updates are installed only when you agree, and only if the
download matches its published checksum. The Wi-Fi in the game stays inside your computer.

## Build it

You need [Godot 4.7](https://godotengine.org), [Rust](https://rustup.rs), a C compiler, arduino-cli and git.

```bash
tools/fetch_deps.sh
```

```bash
tools/build_native.sh
```

```bash
godot --path game
```

Tests: `tools/build_test_sketches.sh`, then `cargo test` in `native/`. `tools/test_game.sh` plays the game by script:
it wires a board with the mouse, types a sketch, flies the rocket and compares the recorded flight with the real one.
`tools/release.sh` packs a release and runs the self-check on the packed copy; `tools/publish.sh` publishes and installs it.

## Licence

GPL-3.0-or-later, because [simavr](https://github.com/buserror/simavr), the ATmega emulator inside it, is GPL-3.
The ESP32 emulator is Espressif's [esp-emu](https://github.com/espressif/esp-emulator) (Apache-2.0). Releases list
everything else in `THIRD_PARTY.txt`. Product names belong to their owners and only say what a part is compatible with;
this project has no connection with them.
