#!/usr/bin/env bash
# Robots of the club fight each other, twelve fights at a time, to see who is stronger: tools/ring_tryout.sh N FILE
# Each line of FILE is LABEL;A|B;JSON, fought N times. JSON may be empty, or change a driver: {"Tin Opener": {"way": "patient", "sure": 0.6}}
# A fight takes up to 45 seconds and one core. Stops when a game is running (tools/gpu_free.sh). Say a difference from 12 fights or more.
cd "$(dirname "$0")/.."
file=$(realpath "${2:?how often, and a file with the pairs}"); out=build/logs/tryout; rm -rf $out; mkdir -p $out; i=0
for _ in $(seq "$1"); do while IFS=';' read -r label pair like; do
  tools/gpu_free.sh > /dev/null || { echo "a game is running, stopping here"; break 2; }
  i=$((i + 1)); while [ "$(jobs -rp | wc -l)" -ge 12 ]; do wait -n; done; mkdir -p build/homes/try_$i
  (XDG_DATA_HOME=$PWD/build/homes/try_$i HH_PAD=77 HH_HEADLESS=1 HH_NO_UPDATE=1 HH_PART=duel HH_DUEL="$pair" HH_LIKE="$like" nice -n 10 \
    godot --headless --audio-driver Dummy --max-fps 60 --path game -s tests/bots.gd > "$out/$i.txt" 2>&1 < /dev/null
    echo "PAIR $label: $pair code $?" >> "$out/$i.txt"; rm -rf "build/homes/try_$i") &
done < "$file"; done
wait
python3 - <<'P'
import collections, glob, re
seen = collections.defaultdict(lambda: [0, 0, 0, 0.0, 0.0, 0])
for f in glob.glob("build/logs/tryout/[0-9]*.txt"):
    t = open(f).read()
    m = re.search(r"PAIR (.*?): (.*)\|(.*) code (\d+)", t)
    r = re.search(r"RESULT (.*?): .* after \d+ s, (-?\d+):(-?\d+)", t)
    q = seen[m.groups()[:3]]
    if m[4] != "0" or not r:
        q[5] += 1
        continue
    a, b = float(r[2]), float(r[3])  # time was up: the referee's points decide
    q[3] += a; q[4] += b
    q[0 if r[1] == m[2] else 1 if r[1] == m[3] else 0 if a > b else 1 if b > a else 2] += 1
for (label, a, b), q in sorted(seen.items()):
    print(f"{label:14} {a} {q[0]} : {q[1]} {b}   even {q[2]}, points {q[3]:.0f} : {q[4]:.0f}, failed {q[5]}")
P
