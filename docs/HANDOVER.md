# Handover, 2026-12-25

For whoever carries on, person or Claude session. What the game should become is in [BUILD_PLAN.md](BUILD_PLAN.md), how it
works in [DESIGN.md](DESIGN.md), and why it is the way it is in [decisions.md](decisions.md). This page says where things
stand, what is left, and what is good to know before the first change.

## Where it stands

Versions 0.1 to 0.4 of the plan are done and released, the last one as 0.4.4. **0.4.5 is finished and tested on `main`, but
not published.**

| | |
|---|---|
| 0.1 | Protoboard, real sketches on emulated chips, a bottle rocket with a flight logger and parachute |
| 0.2 | Money, the Parts Bin with delivery, webcam videos, mining, furniture, more parts (87 kinds by now) |
| 0.3 | Wi-Fi with walls and distance, access points, MQTT, ESP-NOW, LoRa, nRF24, Bluetooth, uploads over Wi-Fi; rocket workbench with stages, liquids and hobby motors |
| 0.4 | Your own circuit boards: layout, router, ordering, soldering, tiny parts with paste and hot air, bare chips, Gerber files; nozzles; solid roofs |
| 0.4.5 | Flight computer and altitude display (below), zoom, a repair to the router |

### What 0.4.5 adds

- **Flight computer**, a ready-made board with the sketch `flight_computer`: the logger with parachute, GPS and buzzer, plus an
  nRF24 that sends `news height highest` ten times a second (`telemetry.h`). Its `rocket_tools.h` is an exact copy of the
  logger's, and a test checks that both stay the same.
- **Altitude display**, sketch `altitude_display`: four digits on two 74HC595, lit by a task of their own (`digits.h`). It passes
  on what it hears to a web page that loads itself again every second. So the display is a relay: radio in, Wi-Fi out.
- **Zoom** with Shift and the right mouse button, 2 to 24 times with the wheel (`player.gd`, `_look_closer`).
- **Lights as an eye sees them**: `board.rs` averages LEDs and digits over 20 ms before they are drawn.
- **Router**: a track could cut a GND pin off from the copper fill, and nobody came back for it. Fixed in `copper.rs`, with a test.

Checked by `radios:altitude` with a real flight: the digits were never more than 0.3 m off, the page never more than 0.2 m.

## Left to do

### Right away

1. **Publish 0.4.5**, once the owner says so: `tools/publish.sh release/notes-0.4.5.md`. The notes are written. (`release/` isn't in
   the repository, only on the owner's computer.)
2. **Wire the owner's own two boards** in their garage. A script for it is ready, and tried on copies only:
   `build/own_boards/README.md` on the owner's computer. It changes their save, so ask first. After it, both sketches still
   have to be uploaded in the game.

### Small

- Players who started with an early version still have its `web_switch` and `rocket_live`, which can't take uploads over Wi-Fi.
  Adding their checksums to `OLD_EXAMPLES` in `app_ide.gd` replaces them, unless the player changed them:
  `572e890acc5f7e610a52ded1e58e2d5d` and `ac55a01a051bf2b316b4f2fb19fa3265`.
- **A scooter** to fetch rockets that came down far away. The owner asked for it. It is listed under 0.6 but needs nothing from it.

### The plan

0.5 3D printing, 0.6 things that drive and fly, 0.7 cameras and the channel, 0.8 second-hand and scrap, 0.9 neighbours and battle
bots, 1.0 the whole garage. Each has a list and a "done when" in the build plan. 0.5 is next.

### Not checked yet

- Nobody has played 0.4.5 by hand. The zoom was tested with scripted keys and in pictures, not for how it feels.
- No real factory has made a board from the game's Gerber files. They were compared with KiCad's.
- Speed on a modest computer. Everything was measured on one with 24 threads and a fast graphics card.
- Third-party libraries for nRF24, LoRa and MQTT (RF24, LoRa, PubSubClient) were never tried against the game's modules.
  Downloading them needs the owner's OK.

### Known limits

- The ESP emulator reports pin levels at once, but whether a pin is an input or an output only every 400 ms. Charlieplexing and
  other tricks with fast changing directions don't work on ESP32s.
- Digits lit in turn straight from a chip's pins show faint shadows. With shift registers they don't.
- `Serial2` of the classic ESP32 doesn't reach parts (esp-emu 1.6.0). Not reported to its developers yet.

## How to work on it

Godot 4.7, Rust (version in `native/rust-toolchain.toml`), arduino-cli. `tools/fetch_deps.sh` gets the chip emulators.

```bash
tools/build_native.sh debug
```

builds the simulator, about 5 seconds after a change. After changing scripts or adding a `class_name`, let Godot read them:

```bash
godot --headless --path game --import
```

Then test. All of it takes 2.5 to 3.5 minutes, without a window or the graphics card:

```bash
tools/test_all.sh
```

With everything running at once, a few miss their time limits (seen so far: `scope`, `network`, `pcb:logger`, `bare:buttons`). Tests that fail get a second try alone, and
the summary names them.

One test, or a part of one: `HH_HEADLESS=1 tools/test_game.sh radios:altitude`. Without `HH_HEADLESS` it also draws, off-screen, and
leaves pictures in `build/shots/`. After changing an example sketch, compile it first: `tools/build_examples.sh NAME`.

### Rules of the house

- **Sketches are for beginners**: short, plain words, settings and wiring at the top, hard parts in a second file.
- When an example changes, add the checksum of the old one to `OLD_EXAMPLES` or `OLD_FILES` in `app_ide.gd`. Otherwise players keep
  the old one for good.
- Tests play in garages of their own under `build/homes/`. The player's real save is only ever read. Before a release, load a copy
  of it: `build/scratch/copy_home.sh DIR`.
- Never open a window for a test: the owner may be playing. `tools/offscreen.sh` draws where nobody sees it, and
  `tools/gpu_free.sh` says whether the graphics card is free. Ask it right before each run.
- No error reporting in this game. Updates come from the GitHub releases.
- Every release is also installed on the owner's computer, with its desktop shortcut. `publish.sh` does that, and stops if the
  game is open.
- Before a release: `git fetch`, and look at `gh release list`. Two sessions once raced for the same number.

### Traps that cost time

- A test that ends early because of a script error used to count as passed. `test_game.sh` now fails on it.
- `heavy -o FILE` adds to the file. Delete it first, or you read the results of the last run.
- Moving a board pulls its USB cable out. Without a battery it is simply dark.
- A chip needs a moment before `looks` knows it. Wait with `until(...)`, not for a fixed time.
- Flights are random. To judge a check that fails now and then takes dozens of runs.
- A board keeps the access point it joined first, as real ones do.
