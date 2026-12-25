# Where the session `welcome` stands

Working notes for whoever goes on with it. Delete this file before landing.

**Done, not landed:** the gentle start. `first_steps.gd` (card, pointers, welcome and last panel), `lessons.gd` (the steps, their checks
and what they say), `wiring.gd` (what is wrong with an LED or sensor circuit), the hook `fresh()` in `addon.gd`, the sketch's name on
its chip (`app_ide.gd`, `proto_board.gd`), `newcomer()`, `garage()` and `gone()` in `tests/kit.gd`.

**Tests:** `HH_HEADLESS=1 tools/test_game.sh start:light|sensor|rocket|keep|play`. Never start the same part twice at once: they share a log.
- Rocket passed whole. The light and sketch steps passed as the first half of `play`. `keep` passed its checks, but logged a script
  error from the test's second garage (`Sounds._it` freed); `gone()` in the kit now puts that right, not run again since.
- Open: in `sensor` (and so in `play`) opening `night_light` in the Sketchbook fails, while a shorter test that starts at that step
  works. `upload_night()` in `tests/start.gd` prints a line `DBG` to find out why. Take it out again.
- `play` has never passed from start to finish. `tools/test_all.sh` hasn't been run. No picture has been looked at.

**Next: the manual**, in place of `app_notes.gd`. Planned: one Markdown file per page in `game/manual/`, with a head (title, chapter, order,
find), so that others add one file. Links and pictures as `[text](page:x)`, `part:led`, `board:Blink`, `sketch:blink`, `start:0`. Pages for
parts and ready-made boards come from `Parts.INFO`, `Builds.LIST` and `Builds.plan`; `manual/parts/<kind>.md` adds to them. `Photo` learns
`board:` and `rocket:`. The export needs `manual/*` in `include_filter`. All that `AppNotes.TEXT` says must survive.

**Then:** sharing as files, not begun. Both need their lines in `BUILD_PLAN.md`, `DESIGN.md`, `decisions.md`, the README's sentence about
the Notes program, `tools/test_all.sh` and the head of `tools/test_game.sh`.
