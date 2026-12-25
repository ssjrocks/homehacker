#!/usr/bin/env bash
# Publishes the version in game/project.godot and installs it on this computer: tools/publish.sh NOTES.md
# Packs and self-checks, pushes main, makes the GitHub release, then downloads that release,
# installs it with its desktop shortcut and self-checks the installed copy.
set -euo pipefail
cd "$(dirname "$0")/.."
notes=$(realpath "${1:?give a file with the release notes}")
repo=ssjrocks/homehacker
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
name="homehacker-$version-linux-x86_64"
[[ -z $(git status --porcelain) ]] || { echo "commit your changes first"; exit 1; }
if gh release view "v$version" -R $repo >/dev/null 2>&1; then echo "v$version is already published"; exit 1; fi
tools/release.sh
git push -q origin HEAD:main  # also from a worktree
gh release create "v$version" -R $repo --target "$(git rev-parse HEAD)" -t "$version" -F "$notes" "release/$name.tar.gz" release/SHA256SUMS.txt
rm -rf release/published && mkdir release/published
gh release download "v$version" -R $repo -D release/published
cd release/published
sha256sum -c SHA256SUMS.txt
tar -xzf "$name.tar.gz"
if pgrep -f "^$HOME/.local/opt/homehacker/homehacker.x86_64" >/dev/null; then
  echo "Published, but NOT installed: the game is open. It offers the update itself at its next start."
  exit 3
fi
"./$name/install.sh"
XDG_DATA_HOME="$PWD/home" HH_NO_UPDATE=1 "$HOME/.local/opt/homehacker/homehacker.x86_64" --headless -- --self-check | grep -E "^(ok|FAIL|self|Homehacker)"
