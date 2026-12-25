#!/bin/bash
# Runs all tests of the simulator, each group of them as a program of its own, some side by side.
#   tools/test_native.sh [names...]
cd "$(dirname "$0")/../native" || exit 1
export PATH=$HOME/.cargo/bin:$HOME/.local/bin:$PATH
logs=../build/logs/native; mkdir -p "$logs"
heavy -m 14G -- cargo test --offline -p hh-sim -p hh-gdext --no-run > "$logs/build.log" 2>&1 || { grep -A9 "^error" "$logs/build.log" | head -60; exit 1; }
grep -A6 "^warning: unused\|^warning: .*never" "$logs/build.log"
grep -oE "target/debug/deps/[a-z_0-9-]+" "$logs/build.log" | sort -u > "$logs/programs"
one() {
  local name; name=$(basename "$1" | sed 's/-[0-9a-f]*$//')
  # libraries.rs needs downloaded libraries, and has its own command.
  heavy -m 6G -- "$1" > "../build/logs/native/$name.log" 2>&1; local code=$?
  echo "$name: $(grep '^test result' "../build/logs/native/$name.log" || echo "ended with $code")"
  grep -A12 "panicked at" "../build/logs/native/$name.log" | grep -v "invalid header" | cut -c1-200 | head -40
  return $code
}
export -f one
pick=$(IFS='|'; echo "${*:-.}")
exec 9> "${XDG_RUNTIME_DIR:-/tmp}/homehacker-native"; flock 9  # one copy of the project at a time
start=$SECONDS
grep -E "/($pick)" "$logs/programs" | xargs -P 4 -I{} bash -c 'one {}' 9>&-
code=$?
echo "done in $((SECONDS - start)) s"
exit $code
