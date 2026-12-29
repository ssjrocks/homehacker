#!/usr/bin/env bash
# Plays the game by script, each test in a garage of its own: tools/test_game.sh [bench] [flight] [extras] [hands] [ears] [beeps] [look] [shop_parts] [more_parts] [shop] [devkits] [yard] [yard_look] [joined] [scope] [libraries] [network] [telemetry] [rocketry] [updates] [server] [radios] [pcb] [bare] [start] [manual] [share] [cameras] [shapes] [jobs] [scrap] [scraprobot] [printer] [mining] [scooter] [printed] [printed_frames] [frame] [vehicles] [drone] [plane] [airfield] [track] [mower] [bots] [contraptions] [home] [vehicles_look] [gamepad] [gamepad_drive] [gamepad_desk] [shed] [benches]
# A test in parts can run them side by side: rocketry:at_bench rocketry:bottles rocketry:stages rocketry:nozzles rocketry:motors rocketry:roofs, radios:parts radios:doorbell radios:lora radios:altitude radios:lamp radios:module radios:values, pcb:plans pcb:editor pcb:keep pcb:mistakes pcb:logger pcb:packs pcb:drawn pcb:plugs, bare:adapter bare:module bare:buttons bare:gerber, start:play start:keep start:light start:sensor start:rocket, manual:pages manual:code manual:look, share:board share:circuit share:rocket share:vehicle share:bad share:look, cameras:onboard cameras:crash cameras:hands cameras:keep cameras:cut cameras:upload cameras:income cameras:board cameras:live cameras:cost, shapes:starts shapes:drawing shapes:files shapes:look, jobs:mishap, jobs:mow, scrap:models scrap:strip scrap:used scrap:keep scrap:radio scrap:laptop scrap:pc scrap:street, scraprobot:build scraprobot:keep scraprobot:look, jobs:gadgets, mining:bill mining:heat mining:old mining:price, jobs:repair, jobs:greenhouse jobs:cat jobs:eating jobs:eating_look, printer:first printer:fails printer:keep printer:look, scooter:trip scooter:bumps scooter:finder scooter:keep scooter:look, printed:bench printed:contest printed:cases printed:own printed:look, printed_frames:kinds printed_frames:fit printed_frames:drive printed_frames:robot printed_frames:hover printed_frames:burst printed_frames:snap printed_frames:own printed_frames:look, frame:build frame:arm frame:crash frame:save frame:table, vehicles:rc vehicles:robot vehicles:auto vehicles:clash vehicles:sketches, drone:laptop drone:hover drone:lost drone:crash, plane:fly plane:auto plane:crash plane:look, airfield:rent airfield:land airfield:drone airfield:look, mower:kit mower:whole mower:bump mower:roses mower:keep mower:look, contraptions:run contraptions:catapult contraptions:keep contraptions:sorter contraptions:film contraptions:look, home:box home:web home:mqtt home:look, bots:kits bots:chip bots:ants bots:beetles bots:spinners bots:mantises bots:ring bots:repair bots:film bots:cup_look bots:day bots:guests bots:alone bots:glass bots:crowd bots:look bots:view, gamepad:walk gamepad:hands gamepad:hints gamepad:unplugged gamepad:settings gamepad:shaking gamepad:look, gamepad_drive:car gamepad_drive:bot gamepad_drive:fly gamepad_drive:power gamepad_drive:ride gamepad_drive:drive_look, gamepad_desk:laptop gamepad_desk:sketch gamepad_desk:bench gamepad_desk:whole gamepad_desk:frame gamepad_desk:shapes gamepad_desk:desk_look, shed:build shed:work shed:keep shed:look, benches:use benches:look
# bench, extras, hands, look, shop, devkits, shop_parts and more_parts draw off-screen (no window, needs the GPU); flight, ears and beeps run without graphics.
# Set HH_HEADLESS=1 to run everything without graphics or pictures, while the graphics card is busy.
# Set HH_SOFTWARE=1 to draw on the processor instead of the graphics card (slow: for pictures).
# Without graphics a test that takes longer than HH_LIMIT seconds (600) is stopped and counts as failed.
# HH_PAD: the number of the controller that tests pretend to have. A real one that is plugged in is ignored.
# Set HH_DRAW=1 to draw flight as well and save its pictures in build/shots.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
tests=("$@"); [[ ${#tests[@]} == 0 ]] && tests=(bench flight extras hands ears)
mkdir -p build/shots build/logs
# Tests watch the clock, so only so many may run on this computer at once, whichever copy of the project
# they belong to. Each takes a place and gives it back when it ends.
places="${XDG_RUNTIME_DIR:-/tmp}/homehacker-tests"; mkdir -p "$places"
take_place() {
  local i
  while true; do
    for i in $(seq "${HH_PLACES:-12}"); do
      exec {place}> "$places/$i"
      flock -n "$place" && return
      exec {place}>&-
    done
    sleep 0.5
  done
}
# A game that hangs would hold up everything after it. No test takes longer than about two minutes.
end_in_time() {
  local i
  for ((i = 0; i < ${HH_LIMIT:-600}; i++)); do
    sleep 1
    kill -0 "$1" 2>/dev/null || return
  done
  echo "STOPPED: still running after ${HH_LIMIT:-600} s, it hangs" >> "$2"
  kill -KILL "$1"
}
run() {
  local place; take_place
  local name="${1//:/-}" part=; [[ $1 == *:* ]] && part="${1#*:}"
  set -- "${1%%:*}"
  local home="$PWD/build/homes/$name" log="build/logs/$name.log"
  rm -f "$home/godot/app_userdata/Homehacker/save.json"
  rm -rf "$home/godot/app_userdata/Homehacker/"{sketches,chips,downloads,circuits,shapes,prints}  # compiled files stay, for speed
  mkdir -p "$home"
  local set=(env XDG_DATA_HOME="$home" HH_PAD=77 HH_EMU_LOG="$PWD/build/logs/$name-emulator.log" ${part:+HH_PART=$part})
  if [[ $1 == libraries ]]; then  # an index of its own, and no way to the internet
    rm -rf "$home/arduino" "$home/godot/app_userdata/Homehacker/arduino"
    tools/make_test_libraries.py "$home/arduino"
    set+=(ARDUINO_DIRECTORIES_DATA="$home/arduino/data" ARDUINO_DIRECTORIES_DOWNLOADS="$home/arduino/downloads" ARDUINO_NETWORK_PROXY=http://127.0.0.1:9)  # arduino-cli ignores HTTP_PROXY
  fi
  if [[ -n ${HH_HEADLESS:-} || $1 == ears || $1 == beeps || ( $1 == flight && -z ${HH_DRAW:-} ) ]]; then
    "${set[@]}" nice -n 10 godot --headless --max-fps 60 --path game -s "tests/$1.gd" > "$log" 2>&1 {place}>&- &
    local game=$!
    end_in_time $game "$log" {place}>&- &
    wait $game
  elif [[ -n ${HH_SOFTWARE:-} ]]; then
    heavy -m 8G -- tools/offscreen.sh --software -- "${set[@]}" godot --audio-driver Dummy --max-fps 10 --path game -s "tests/$1.gd" > "$log" 2>&1 {place}>&-
  else
    tools/offscreen.sh -- "${set[@]}" godot --audio-driver Dummy --max-fps 30 --path game -s "tests/$1.gd" > "$log" 2>&1 {place}>&-
  fi
}
for t in "${tests[@]}"; do run "$t" & done
wait
bad=0
for t in "${tests[@]}"; do
  echo "== $t"
  grep -E "^(ok|FAIL|STOPPED|  [a-z])|SCRIPT ERROR|^ERROR: frame:|res://" "build/logs/${t//:/-}.log"
  grep -q "^DONE, 0 failures" "build/logs/${t//:/-}.log" && ! grep -qE "SCRIPT ERROR|^STOPPED|^ERROR: frame:" "build/logs/${t//:/-}.log" || { echo "$t: FAILED, see build/logs/${t//:/-}.log"; bad=1; }
done
exit $bad
