#!/usr/bin/env bash
# Everything there is to test: all game tests without graphics, eight at a time, and the simulator's own.
# Takes 5 to 8 minutes and 5 GB. Results: build/logs/all.txt, and one log per test in build/logs/.
# Compiles the example sketches that changed. Needs the others once: tools/build_kinds.sh, tools/build_test_sketches.sh.
cd "$(dirname "$0")/.." || exit 1
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH" HH_HEADLESS=1
out=build/logs/all; rm -rf "$out" "$out.txt"; mkdir -p "$out"
all="mower:whole flight rocketry:at_bench rocketry:bottles rocketry:stages rocketry:nozzles rocketry:motors rocketry:roofs telemetry network server
start:play start:keep manual:pages manual:code share:board share:circuit share:rocket share:vehicle share:bad libraries shop_parts more_parts devkits radios:altitude radios:parts radios:doorbell radios:lora radios:lamp radios:module radios:values
pcb:plans pcb:editor pcb:keep pcb:mistakes pcb:logger pcb:packs pcb:drawn pcb:plugs bare:adapter bare:module bare:buttons bare:gerber
shed:build shed:work shed:fan shed:keep benches:use jobs:mishap jobs:mow jobs:gadgets jobs:repair jobs:greenhouse jobs:cat jobs:rolls jobs:eating mining:bill mining:heat mining:old mining:price
shapes:starts shapes:drawing shapes:files printer:first printer:fails printer:keep
printed:bench printed:contest printed:cases printed:own
printed_frames:kinds printed_frames:fit printed_frames:drive printed_frames:robot printed_frames:hover printed_frames:burst printed_frames:snap printed_frames:corner printed_frames:own
cameras:onboard cameras:crash cameras:hands cameras:keep cameras:cut cameras:upload cameras:income cameras:board cameras:live
frame:build frame:arm frame:crash frame:save frame:table mower:kit mower:bump mower:roses mower:keep vehicles:rc vehicles:robot vehicles:auto vehicles:clash vehicles:sketches drone:laptop drone:hover drone:lost drone:crash plane:fly plane:auto plane:crash airfield:rent airfield:power airfield:land airfield:drone track
contraptions:run contraptions:catapult contraptions:sorter contraptions:film contraptions:keep contraptions:cups contraptions:conveyor contraptions:loop home:box home:web home:mqtt
bots:kits bots:chip bots:ants bots:beetles bots:spinners bots:mantises bots:ring bots:repair bots:film bots:day bots:guests bots:alone bots:glass bots:crowd
gamepad:walk gamepad:hands gamepad:hints gamepad:unplugged gamepad:settings gamepad:shaking gamepad_drive:car gamepad_drive:bot gamepad_drive:fly gamepad_drive:power gamepad_drive:ride
gamepad_desk:laptop gamepad_desk:sketch gamepad_desk:bench gamepad_desk:whole gamepad_desk:frame gamepad_desk:shapes
scooter:trip scooter:bumps scooter:finder scooter:keep scooter:look
scrap:models scrap:strip scrap:used scrap:keep scrap:radio scrap:laptop scrap:pc scrap:street scraprobot:build scraprobot:keep
bench extras hands ears beeps:notes beeps:freed beeps:tune look shop yard yard_look joined scope updates"
start=$SECONDS
heavy -m 16G -- tools/build_examples.sh --changed || exit 1  # an old one fails in misleading ways
{ tools/test_native.sh > "$out/simulator.txt" 2>&1; echo "code $?" >> "$out/simulator.txt"; } &
printf '%s\n' $all | xargs -P 8 -I{} bash -c 't={}; f="$0/${t//:/-}.txt"; tools/test_game.sh "$t" > "$f" 2>&1; echo "code $?" >> "$f"' "$out"
wait
# With this much going on a few that watch the clock can fail. Those get another try, one at a time.
again=()
for t in $all; do
  f="$out/${t//:/-}.txt"
  grep -q '^code 0' "$f" && continue
  again+=("$t: $(grep -m1 -E "FAIL|SCRIPT ERROR|STOPPED" "$f" | cut -c1-150)")
  tools/test_game.sh "$t" > "$f" 2>&1; echo "code $?" >> "$f"
done
bad=$(grep -L '^code 0' "$out"/*.txt)
{
  echo "$(grep -l '^code 0' "$out"/*.txt | wc -l) of $(ls "$out" | wc -l) passed in $((SECONDS - start)) s, with $(cat "$out"/*.txt | grep -c '^ok') checks in the game"
  for t in "${again[@]}"; do echo "needed a second try: $t"; done
  for f in $bad; do echo "NOT PASSED: $f"; grep -E "FAIL|SCRIPT ERROR|STOPPED|panicked" "$f" | cut -c1-250 | head -5; done
} | tee "$out.txt"
[[ -z $bad ]]
