# Decisions

**2026-12-24, engine: Godot 4.7.** First-person 3D with good physics, light builds, and a clean way to bind native code.

**2026-12-24, simulation in Rust, outside the engine.** It is tested without graphics and could move to another engine.

**2026-12-24, run real firmware instead of imitating Arduino.** An interpreter for "Arduino-like" code would be quicker to
build and wrong in a hundred small ways. With emulated chips, libraries, timers, flash and Wi-Fi come along by themselves.
The price is that players need arduino-cli, and each ESP32 is a separate process.

**2026-12-24, first playable: "Bench to rocket".** One thread through everything that matters (circuit, code, cable, physics,
wireless, data) instead of a little of each feature.

**2026-12-24, public and GPL-3.0-or-later.** simavr is GPL-3 and is linked into the game, so the game has to be too.

**2026-12-24, invented names for shops, sites and coins; real ones for parts.** A sketch needs to know it is talking to a
BMP280. Nobody needs a real shop's name.

**2026-12-24, updates from GitHub releases, no error reporting.** The game asks GitHub for the newest release at start and
sends nothing else.

**2026-12-24, a self-check in the release.** `--self-check` compiles, flashes and watches a blinking LED, so a packed or
installed copy is proven by what it does.

**2026-12-24, stock is counted by the board editor, not by the board.** Boards can be laid out freely by saves, tests and
ready-made plans. Only the player's own hands take from the drawers.

**2026-12-24, a video earns by what the webcam really saw.** It checks what is in the picture (a flying rocket, a lit LED, a
moving servo, smoke, the player), so pointing it well matters. Repeating a subject pays less each time.
