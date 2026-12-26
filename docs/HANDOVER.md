# Handover, 2026-12-26

For whoever carries on, person or Claude session. What the game should become is in [BUILD_PLAN.md](BUILD_PLAN.md), how it
works in [DESIGN.md](DESIGN.md), and why it is the way it is in [decisions.md](decisions.md). This page says where things
stand, what is left, and what is good to know before the first change.

## Where it stands

The last release is **0.4.5**. `main` is far ahead of it: nearly all of 0.5 to 0.9 and part of 1.0 is in, built by seven sessions side by
side ([PARALLEL.md](PARALLEL.md)), and **none of that is released yet**. All seven are finished.

| | |
|---|---|
| 0.1 to 0.4 | Protoboard and emulated chips, bottle rockets, money and the Parts Bin, Wi-Fi and radios, your own circuit boards |
| 0.4.5 | Flight computer and altitude display, zoom, a repair to the router |
| 0.5 | Shapes, the 3D printer, printed fins, noses, bays and boxes ([3](https://github.com/ssjrocks/homehacker/pull/3), [12](https://github.com/ssjrocks/homehacker/pull/12), [14](https://github.com/ssjrocks/homehacker/pull/14)) |
| 0.6 | An electric scooter; frames from parts, an RC car, a robot, a self-driving car; a drone that a sketch flies; planes, a gravel track, tyres ([9](https://github.com/ssjrocks/homehacker/pull/9), [15](https://github.com/ssjrocks/homehacker/pull/15), [20](https://github.com/ssjrocks/homehacker/pull/20), [21](https://github.com/ssjrocks/homehacker/pull/21)) |
| 0.7 | Cameras that strap on, cutting, income and sponsors, a board with a live camera ([2](https://github.com/ssjrocks/homehacker/pull/2), [8](https://github.com/ssjrocks/homehacker/pull/8), [19](https://github.com/ssjrocks/homehacker/pull/19)) |
| 0.8 | Small ads, things that open up, repairing, PCs from parts, flea market, collection day ([6](https://github.com/ssjrocks/homehacker/pull/6), [11](https://github.com/ssjrocks/homehacker/pull/11), [17](https://github.com/ssjrocks/homehacker/pull/17)) |
| 0.9 | Neighbours, lawns, repairs, a greenhouse, a cat, mining with bills, heat and noise ([4](https://github.com/ssjrocks/homehacker/pull/4), [7](https://github.com/ssjrocks/homehacker/pull/7), [13](https://github.com/ssjrocks/homehacker/pull/13), [18](https://github.com/ssjrocks/homehacker/pull/18)) |
| 1.0 | First steps, the manual, sharing builds as files ([5](https://github.com/ssjrocks/homehacker/pull/5), [10](https://github.com/ssjrocks/homehacker/pull/10), [16](https://github.com/ssjrocks/homehacker/pull/16)) |

Each pull request says what a player gets, what was checked, what wasn't, and which matters of taste are the owner's to overrule.

## Left to do

### The next release

Ask the owner first. The notes can be put together from the pull requests. They must say: a rocket that already carries a flight
computer needs its sketch uploaded again before it sends its position to the scooter.

### The plan

These were waiting for vehicles and printing, and can start now:

- **A mower that follows GPS.** `job_mow.gd` has the lawns. Missing is a mowing deck as a piece of a frame that tells `Lawn.cut(from, to, ...)`
  each physics step where its blades went. Flower beds, pay and the grudge follow by themselves.
- **Battle bots.** `Frame.sim.events()` has every bump with its speed, and `strain.rs` breaks joints. Two frames that hit each other
  hard are not right yet: each sees the other as a solid that moves.
- **Printed wheels, propellers and brackets on frames.** `frame.add_piece({"kind": "print", ...})`; with `"wheel": {"r", "w", "tyre"}` in its
  `info` and a hole marked `"bore"` it rolls. Its model is a Callable and isn't saved: set it again after loading.
- **A robot entirely from scrap**, contraptions, the cat watched by a camera, an electricity price that moves.
- **1.0**: controller support, a bigger field, translations, a Windows version.

`Vehicles.of(main).frames` lists all frames. A new job is one file in `jobs/` and a line in `Neighbourhood.KINDS`. A new setting of a part must
be added to `_settings` in `shared.gd`, or it silently stays behind when a board is shared.

### Small

- `MeshKit.tube` builds its surfaces inside out, so wires, cables and hoses are lit from the wrong side. Swapping two corners fixes it;
  look at pictures of boards afterwards.
- The scooter's charger and the 3D printer aren't on the power bill (`Power.use`).
- Printed fins and noses don't travel with a shared rocket. A repaired laptop can't be opened again. Torn-off fins can't be picked up.
- The lists of tests, and `EXAMPLES` and `LIBRARY` in `app_ide.gd`, conflict on nearly every merge. They could be read from the folders.

### Not checked yet

- **Nobody has played anything newer than 0.4.5 by hand.** All of it was tested by scripts and in pictures: not how steering, scooter,
  drone and plane feel, not one sound, and not whether money and prices stay in balance over many hours.
- Speed on a modest computer. Everything was measured on one with 24 threads and a fast graphics card.
- No real factory has made a board from the game's Gerber files. They were compared with KiCad's.
- Third-party libraries for nRF24, LoRa and MQTT (RF24, LoRa, PubSubClient) were never tried against the game's modules.
  Downloading them needs the owner's OK.

### Seen often, not explained

- Drawn at 30 pictures a second, the altitude display skips numbers in flight and stays blank for up to a second. `radios:altitude` fails on that
  nearly every time it runs by itself, but passes in full runs and without graphics. Nobody has looked into why.

### Seen once, not explained

- `radios:altitude`: the web page was 34 m behind, once in a full run. The display itself is right since the pause in `MakerNrf.h`. It may have been
  the lost radio below, whose first sign was a chip that stood still for three seconds. Not proven.
- The simulator test `an_esp32_calls_a_module`: the emulator closed the connection while starting. It passed every time since.

### Mended on 2026-12-26

- **Radios that went dead.** When many messages came in for an ESP32, its board could freeze for three seconds and then lose the game's
  Wi-Fi and ESP-NOW until it was started again. This was in all releases since 0.3. The game talks to the emulator's debug port, and a
  "stop" sent right behind a "go on" got lost there, and its late answer put all others out of step (`Gdb::halt` in `gdb.rs`). The test is `many_messages` in `air.rs`:
  the same messages took the radio from 6 of 8 pairs of chips before, and from none now. Should it happen again, the game's output says
  "lost the emulator's debug port".
- **A game that froze, or never closed, with one core busy.** Godot 4.7.2 reads the speed of an `AudioStreamGenerator` once more after it was
  freed, and a wrong number there sends the sound thread into an endless loop. The game freed one at every change to a board with a beeping
  or humming part. This was in all releases. `game/scripts/beeper.gd` plays a looped wave instead; don't use an `AudioStreamGenerator`. Godot 4.8 has mended it.
  The test `beeps:freed` hangs at once with the old way.
- **Beeps that never ended**, also in all releases. `tone(pin, hz, ms)` went on for ever on ESP32 boards, so the parking sensor and the doorbell did too. The chip
  leaves its PWM running with nothing in it, and the simulated buzzer looked only at how fast it runs. Test: `beeps:tune`.

### Known limits

- The ESP emulator reports pin levels at once, but whether a pin is an input or an output only every 400 ms. Charlieplexing and
  other tricks with fast changing directions don't work on ESP32s.
- Digits lit in turn straight from a chip's pins show faint shadows. With shift registers they don't.
- `Serial2` of the classic ESP32 doesn't reach parts (esp-emu 1.6.0). Not reported to its developers yet.
- A sketch's function for ESP-NOW messages runs on whichever task of the chip is in `delay()`, not on the Wi-Fi task. If that one has only
  2 KB of stack and the function prints, the chip can crash, about once in tens of thousands of messages. The game's examples aren't affected.
- The check of sketches in shared files is a hurdle and no wall, see [16](https://github.com/ssjrocks/homehacker/pull/16).

## How to work on it

In a fresh git worktree, run `tools/setup_copy.sh` first.

Godot 4.7, Rust (version in `native/rust-toolchain.toml`), arduino-cli. `tools/fetch_deps.sh` gets the chip emulators.

```bash
tools/build_native.sh debug
```

builds the simulator, about 5 seconds after a change. After changing scripts or adding a `class_name`, let Godot read them:

```bash
godot --headless --path game --import
```

Then test. All of it takes 5 to 8 minutes, without a window or the graphics card. A game test that hangs is stopped after ten minutes and
counts as failed (`HH_LIMIT`):

```bash
tools/test_all.sh
```

With everything running at once, a few miss their time limits (seen so far: `scope`, `network`, `radios:altitude`, `pcb:logger`, `bare:buttons`). Tests that fail get a second try alone, and
the summary names them.

One test, or a part of one: `HH_HEADLESS=1 tools/test_game.sh radios:altitude`. Without `HH_HEADLESS` it also draws, off-screen, and
leaves pictures in `build/shots/`. After changing an example sketch, compile it first: `tools/build_examples.sh NAME`.

### Rules of the house

- **Sketches are for beginners**: short, plain words, settings and wiring at the top, hard parts in a second file.
- When an example changes, add the checksum of the old one to `OLD_EXAMPLES` or `OLD_FILES` in `app_ide.gd`. Otherwise players keep
  the old one for good.
- Tests play in garages of their own under `build/homes/`. The player's real save is only ever read. Before a release, load a copy
  of it: `tools/copy_save.sh DIR`.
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
