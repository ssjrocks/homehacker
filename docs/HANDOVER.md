# Handover, 2026-12-30

For whoever carries on, person or Claude session. What the game should become is in [BUILD_PLAN.md](BUILD_PLAN.md), how it
works in [DESIGN.md](DESIGN.md), and why it is the way it is in [decisions.md](decisions.md). This page says where things
stand, what is left, and what is good to know before the first change.

## Where it stands

The last release is **0.6.1**. On `main`, tested and waiting for the next one (0.7.0): the third and the fourth round of [PARALLEL.md](PARALLEL.md).
With them steps 0.5 to 0.9 of the plan are finished, and 1.0 but for translations and a Windows version.

New since 0.6.1: contraptions ([37](https://github.com/ssjrocks/homehacker/pull/37), [40](https://github.com/ssjrocks/homehacker/pull/40), [43](https://github.com/ssjrocks/homehacker/pull/43), [44](https://github.com/ssjrocks/homehacker/pull/44)),
controller support ([33](https://github.com/ssjrocks/homehacker/pull/33), [35](https://github.com/ssjrocks/homehacker/pull/35), [36](https://github.com/ssjrocks/homehacker/pull/36), [39](https://github.com/ssjrocks/homehacker/pull/39)),
a robot entirely from scrap ([34](https://github.com/ssjrocks/homehacker/pull/34)), the cat on camera ([38](https://github.com/ssjrocks/homehacker/pull/38)), an electricity price that moves and a fuller power bill
([41](https://github.com/ssjrocks/homehacker/pull/41), [42](https://github.com/ssjrocks/homehacker/pull/42)), a shed, an airfield, a long bench and a rack ([45](https://github.com/ssjrocks/homehacker/pull/45), [47](https://github.com/ssjrocks/homehacker/pull/47)),
tournaments, a sketch that fights alone and spectators ([46](https://github.com/ssjrocks/homehacker/pull/46), [48](https://github.com/ssjrocks/homehacker/pull/48), [49](https://github.com/ssjrocks/homehacker/pull/49)),
paper cups and repaired computers that open again ([50](https://github.com/ssjrocks/homehacker/pull/50)), a robot of the club whose sketch runs on a chip and a fan for the shed ([51](https://github.com/ssjrocks/homehacker/pull/51)),
a conveyor belt and a neighbour who wants one ([52](https://github.com/ssjrocks/homehacker/pull/52)),
a loop for marble runs ([53](https://github.com/ssjrocks/homehacker/pull/53)), power at the airfield ([54](https://github.com/ssjrocks/homehacker/pull/54)).

| | |
|---|---|
| 0.1 to 0.4 | Protoboard and emulated chips, bottle rockets, money and the Parts Bin, Wi-Fi and radios, your own circuit boards |
| 0.4.5 | Flight computer and altitude display, zoom, a repair to the router |
| 0.5 | Shapes, the 3D printer, printed fins, noses, bays and boxes ([3](https://github.com/ssjrocks/homehacker/pull/3), [12](https://github.com/ssjrocks/homehacker/pull/12), [14](https://github.com/ssjrocks/homehacker/pull/14)) |
| 0.6 | An electric scooter; frames from parts, an RC car, a robot, a self-driving car; a drone that a sketch flies; planes, a gravel track, tyres ([9](https://github.com/ssjrocks/homehacker/pull/9), [15](https://github.com/ssjrocks/homehacker/pull/15), [20](https://github.com/ssjrocks/homehacker/pull/20), [21](https://github.com/ssjrocks/homehacker/pull/21)) |
| 0.7 | Cameras that strap on, cutting, income and sponsors, a board with a live camera ([2](https://github.com/ssjrocks/homehacker/pull/2), [8](https://github.com/ssjrocks/homehacker/pull/8), [19](https://github.com/ssjrocks/homehacker/pull/19)) |
| 0.8 | Small ads, things that open up, repairing, PCs from parts, flea market, collection day ([6](https://github.com/ssjrocks/homehacker/pull/6), [11](https://github.com/ssjrocks/homehacker/pull/11), [17](https://github.com/ssjrocks/homehacker/pull/17)) |
| 0.9 | Neighbours, lawns, repairs, a greenhouse, a cat, mining with bills, heat and noise, robot fights, a robot mower ([4](https://github.com/ssjrocks/homehacker/pull/4), [7](https://github.com/ssjrocks/homehacker/pull/7), [13](https://github.com/ssjrocks/homehacker/pull/13), [18](https://github.com/ssjrocks/homehacker/pull/18), [26](https://github.com/ssjrocks/homehacker/pull/26), [30](https://github.com/ssjrocks/homehacker/pull/30), [31](https://github.com/ssjrocks/homehacker/pull/31)) |
| 1.0 | First steps, the manual, sharing builds as files ([5](https://github.com/ssjrocks/homehacker/pull/5), [10](https://github.com/ssjrocks/homehacker/pull/10), [16](https://github.com/ssjrocks/homehacker/pull/16)) |

Each pull request says what a player gets, what was checked, what wasn't, and which matters of taste are the owner's to overrule.

## Left to do

### The plan

- **1.0**: translations (they touch nearly every file, so nothing else should be going on), and a Windows version (needs the chip emulators and Godot's
  export template for Windows, downloads that the owner hasn't approved).
- **Prizes in the ring don't follow strength**, at least not among the club's robots. Of 12 fights each: Doorstop ($30) beats Pancake Day ($40) 8:3 and
  Ceiling Fan ($55) 9:3, Pancake Day beats Ceiling Fan 12:0, and the champion Last Orders ($120) loses to Tin Opener ($70) 3:9 and to Woodpecker ($85) 4:8,
  mostly in the pit or out of the ring. It was the same before the floor was mended. Other tempers for the two (`way`) made no clear difference.
  How hard they are for a person nobody knows, so nothing was changed. `tools/ring_tryout.sh` measures it.
- **More land**: a launch site for big rockets.

`Vehicles.of(main).frames` lists all frames. A new job is one file in `jobs/` and a line in `Neighbourhood.KINDS`. A new setting of a part must
be added to `_settings` in `shared.gd`, or it silently stays behind when a board is shared.

### Small

- A vehicle with a circuit board of the player's own can't be shared. Parts printed in 0.5.0 from drawn steps go along as an STL and lose their
  screw holes.
- Other vehicles hit a printed piece by its whole box, not by its shape (`FramePrints` has better boxes).
- The lists of tests, and `EXAMPLES` and `LIBRARY` in `app_ide.gd`, conflict on nearly every merge. They could be read from the folders.

### Not checked yet

- **Hardly anybody has played what is new since 0.4.5 by hand.** All of it was tested by scripts and in pictures: not how steering, scooter,
  drone, plane and robot fights feel, not one sound, and not whether money and prices stay in balance over many hours. (The owner has had
  0.5.0 open for a first look, without errors in its log.)
- Speed on a modest computer. Everything was measured on one with 24 threads and a fast graphics card.
- No real factory has made a board from the game's Gerber files. They were compared with KiCad's.
- Third-party libraries for nRF24, LoRa and MQTT (RF24, LoRa, PubSubClient) were never tried against the game's modules.
  Downloading them needs the owner's OK.

### Seen once, not explained

- A headless run of `tests/bots.gd` aborted on 2026-12-29 at 22:34. There is no log of it, and it didn't come back.
- The simulator test `an_esp32_calls_a_module`: the emulator closed the connection while starting. It passed every time since.

### Mended on 2026-12-30

- `radios:altitude` failed when drawn at 30 pictures a second. The display was never wrong: the test wanted three pictures alike, and at 30 a second there are
  only three of each number. It goes by the clock now.
- The web page that was 34 m behind. The first connection to an ESP32 after its start always loses a piece, which the chip sends again after 1 second, and
  now and then after 3 or 7. The browser waited for it for up to 12 seconds, now 2.5 on a page that reloads itself. Why the piece gets lost
  in the emulator nobody has looked into; a first page still takes a second.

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
- The fan of the shed had taken the place of a workbench at the back wall: `shed:build` found it. Whatever hangs on a wall as a `Usable` is solid for furniture.
- The infrared eye and the ultrasonic sensor didn't see marbles and paper cups, which lie on a layer of their own (`Marble.LAYER`). A new kind of loose thing on that layer is seen now.
- **Glass House**, the ring's opponent with a chip of its own: `scripts/bots/club_sketch.gd` compiles its example with the player's arduino-cli as soon as a robot
  without a receiver is in the ring and the club's board is open (6 s here), `arena.gd` `_load` flashes it, and `fight.waits` holds the countdown until then. Its
  strength against the kit's own sketch, 12 fights of one minute: 2 won, 5 lost, 5 even, but mostly ahead on pushes. `HH_FIGHTS` and `HH_LONG` make `bots:glass`
  measure again. Two things a sketch for the ring must do, found by tracing: turn after backing off (beside the pit, with a wall behind, an eye sees the pit for ever),
  and approach at 40 or less (at 45 it can't stop at the pit).

## How to work on it

In a fresh git worktree, run `tools/setup_copy.sh` first.

Godot 4.7, Rust (version in `native/rust-toolchain.toml`), arduino-cli. `tools/fetch_deps.sh` gets the chip emulators.

```bash
tools/build_native.sh debug
```

builds the simulator, about 5 seconds after a change. After changing scripts or adding a `class_name`, let Godot read them, with a data
folder of its own so that it leaves the player's alone (`mkdir -p build/homes/import` once):

```bash
XDG_DATA_HOME=$PWD/build/homes/import godot --headless --path game --import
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
