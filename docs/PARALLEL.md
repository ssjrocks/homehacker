# Several sessions at once

From 2026-12-25 on, the rest of the [plan](BUILD_PLAN.md) is built by several Claude sessions side by side. Each has a git worktree and
a branch of its own, and lands its work on `main` through pull requests. This page is what they have in common. Start with
[HANDOVER.md](HANDOVER.md), then this.

## Who builds what

| Session | From the plan | Its own ground |
|---|---|---|
| `print` | 0.5 3D printing | the modelling program, the printer, filament, printed parts, printed fins, nose cones and bays on rockets |
| `drive` | 0.6 without the scooter | frames and joints, motors, speed controllers, propellers, wheels, RC transmitter and receiver, cars, drones, planes |
| `scooter` | the scooter of 0.6 | riding, charging, the rack for the rocket and its stages |
| `cameras` | 0.7 cameras and the channel | cameras that strap to things, recording, cutting, uploading, views, sponsors |
| `scrap` | 0.8 without the robot | small ads, flea market, bins, things that open up, desoldering, testing parts, PCs from parts |
| `jobs` | 0.9 without mower robots and bots | neighbours and their jobs, reputation, mining with heat, noise and power bills |
| `welcome` | from 1.0 | the gentle start, the manual on the laptop, sharing builds and sketches as files |

**2026-12-26:** all of these have landed and are finished.

All of it came out as release 0.5.0.

## The second round, from 2026-12-26

| Session | From the plan | Its own ground |
|---|---|---|
| `mower` | the mower of 0.9 that follows GPS | `jobs/` (lawns, `job_mow.gd`), a mowing deck, GPS and compass in `hh-sim/src/devices`, its kit and sketch |
| `bots` | battle bots of 0.9 | `craft.rs`, `strain.rs`, `frame.gd` (what frames do to each other), weapons, the arena, opponents, prizes |
| `wheels` | printed wheels, propellers and brackets, left over from 0.5 and 0.6 | `framing.gd`, `frame_editor.gd`, `shape_kit.gd`, `printed.rs`, `printed_part.gd` |

What stands in the same file as somebody else's ground (a new kind of piece in `Framing.KINDS`, a kit in `ready_made.gd`) goes in one block of your
own, with nothing around it changed. Need more than that there? Tell the session that owns it, or do it your own way and write it down.

**2026-12-27:** all three have landed and are finished.

All of it came out as release 0.6.0.

## The third round, from 2026-12-27

| Session | From the plan | Its own ground |
|---|---|---|
| `contraptions` | contraptions, the last piece of 0.9 | a folder of its own, `game/scripts/contraptions/`: conveyor belts, catapults, marble runs, things around the house that a board can move or switch |
| `scrapbot` | what is left of 0.8 and 0.9 | a robot entirely from scrap (`gadgets.gd`, `used_*.gd`, what `framing.gd` takes from the crate), the cat watched by a camera (`jobs/job_cat.gd`), an electricity price that moves (`power.gd`, `mint.gd`), the scooter's charger and the 3D printer on the power bill |
| `gamepad` | controller support, from 1.0 | a new file for the gamepad, and what reads keys and the mouse: `player.gd`, `transmitter.gd`, `scooter.gd`, `main.gd`'s hints, menus, the laptop's mouse |

The rules of the second round hold. Whoever adds a new key for the player writes it so that `gamepad` finds it: an entry in the README's table of
controls and in the pull request. `gamepad` lands last of the three if it can choose, and takes the others' keys along.

**2026-12-29:** `scrapbot` and `gamepad` have landed and are finished. `contraptions` has its last step to go.

## The fourth round, from 2026-12-29

| Session | From the plan | Its own ground |
|---|---|---|
| `shed` | workshop upgrades, from 1.0 | a shed for the yard and what makes it a second workshop, more land: `furniture.gd`, `power.gd` (sockets), `world.gd` (one block), new files of its own |
| `cup` | the rest of the robot fights, from 0.9 | `bots/`: a tournament day with a table, a sketch that fights alone, spectators |

The rules of the rounds before hold. A new key also needs its line for the controller, see "Playing with a controller" in [DESIGN.md](DESIGN.md).

Left for later: translations and a Windows version. The first touches nearly every file, the second needs downloads that the owner hasn't approved.

## Set up

```bash
tools/setup_copy.sh
```

Half a minute, and the copy builds and tests. `vendor`, `build/proof`, `build/kinds` and `build/thirdparty` are links to the main
folder: only read them. If you need to change one, replace the link with a copy first. The rest of `build/` is yours, and gone
when the session is archived. What anyone will need again belongs in the repository.

After merging `main`, the compiled example sketches can be older than their source, and tests fail in misleading ways.
`tools/test_all.sh` compiles what changed; before running a single test, do it with `tools/build_examples.sh --changed`.

## Staying out of each other's way

- **New things go in new files.** `game/scripts/addon.gd` is made for that: a script that extends `Addon` starts with the garage, saves
  and loads its own data, and brings programs for the laptop. `main.gd` only gets one line, in `ADDONS`.
- In the files everybody needs (`main.gd`, `world.gd`, `player.gd`, `parts.gd`, `goods.gd`, `board.rs`, `lib.rs`), add as little as you can, in one block
  of your own, not at the end of a list where the next one adds too. Don't tidy up what isn't yours.
- Native code: a module of its own in `hh-sim/src`, and a class of its own in `hh-gdext`.
- The laptop's taskbar is nearly full. Shops, markets and channels are pages in the Browser, cutting videos belongs in the Camera program.
  Only `print` adds a program.
- Old garages must load. What isn't in a save has a sensible value.
- Things that can be mounted on others describe their holes the same way: `func holes() -> Array` with
  `{"at": Vector3, "out": Vector3, "wide": float}`, in metres in the thing's own space, `out` pointing out of the hole, `wide` its
  diameter. `print` and `drive` both do that, so that printed parts fit on frames later.
- Need something from another session? Land yours without it, with a simple version of your own, and write it down.

## On this computer

All sessions share one computer, and its owner may be playing on it.

- Tests wait for a place in a queue that all copies share, so they can take longer than you expect. That is no hang. Run what
  you need while you work, and `tools/test_all.sh` before you land.
- Heavy work goes through `heavy -m …`. Units started with `-n` need a name with your session in it, because all sessions share them.
- **Only stop what you started, by its process id.** `pkill godot` or `pkill esp-emu` would end the tests of all others.
- Before each run that draws: `tools/gpu_free.sh`, and no windows, ever (`tools/offscreen.sh`). While the owner plays, work without pictures.
- The owner's garage is only read: `tools/copy_save.sh DIR` makes a copy to try things on.
- Never use an `AudioStreamGenerator`: it can freeze the whole game (`decisions.md`, 2026-12-26). `Beeper` makes beeps and hums.
- No new downloads (libraries, models, sounds, textures) without the owner's OK. Everything so far is made by code.

## Landing

Land early, in steps that are fun by themselves, as the releases of 0.4 were. `main` can be played at any time.

1. Commit, then `git fetch` and merge `origin/main` into your branch. Build, import, `tools/test_all.sh`.
2. Look at pictures of what you made, at the size the player sees it. Play it by script the way a player would, with real keys and clicks.
3. Push the branch and open a pull request. Its text starts with what a player gets, written like the notes of a release. Then:
   what was checked and how, what wasn't, and **Your call**: the choices of taste you made, for the owner to overrule.
4. When everything passes and `main` hasn't moved on, merge it (`gh pr merge --merge`). If it has, merge `origin/main` again and repeat the
   tests of what both touched. The owner allows this; don't delete branches and never force-push.
5. Tick off your lines in `BUILD_PLAN.md`, add your reasons at the end of `decisions.md` and how it works to `DESIGN.md`, in the same pull request.

**Don't change the version, and don't publish.** Releases are made from the session that started the others, for all of you together.
It also keeps `HANDOVER.md` current, from your pull requests.

Decide matters of taste yourself, in the spirit of `DESIGN.md` and `decisions.md`, and list them. Ask the owner only when you can't go on
without an answer. When everything of yours has landed, end with: the pull requests, what isn't checked, what you left out.
