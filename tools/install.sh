#!/usr/bin/env bash
# Installs this copy of Homehacker for the current user: ~/.local/opt/homehacker, an app-menu entry
# and a desktop shortcut. Your garage (~/.local/share/godot/app_userdata/Homehacker) is left alone.
set -euo pipefail
from=$(cd "$(dirname "$0")" && pwd)
to="$HOME/.local/opt/homehacker"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"
for exe in /proc/[0-9]*/exe; do
  if [[ $(readlink "$exe" 2>/dev/null) == "$to/homehacker.x86_64" ]]; then
    echo "Homehacker is open. Close it, then run this again." >&2
    exit 1
  fi
done
if [[ $from != "$to" ]]; then
  mkdir -p "$to"
  for f in "$from"/*; do
    # Written beside the old file, then renamed over it, so a full disk can't leave half a file.
    cp -p "$f" "$to/.new" && mv -f "$to/.new" "$to/$(basename "$f")"
  done
fi
mkdir -p "$apps" "$icons"
cp "$to/homehacker.svg" "$icons/homehacker.svg"
entry="[Desktop Entry]
Type=Application
Name=Homehacker
Comment=A maker's sandbox: solder circuits, flash real firmware, fly bottle rockets
Exec=\"$to/homehacker.x86_64\"
Path=$to
Icon=$icons/homehacker.svg
Terminal=false
Categories=Game;Simulation;
Keywords=arduino;esp32;electronics;rocket;
StartupWMClass=Homehacker"
printf '%s\n' "$entry" > "$apps/homehacker.desktop"
update-desktop-database "$apps" 2>/dev/null || true
desktop=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
if [[ -d $desktop && $desktop != "$HOME" ]]; then
  printf '%s\n' "$entry" > "$desktop/homehacker.desktop"
  chmod +x "$desktop/homehacker.desktop"
  # GNOME asks before starting a shortcut it wasn't told to trust.
  gio set "$desktop/homehacker.desktop" metadata::trusted true 2>/dev/null || true
fi
echo "Installed $(cat "$to/VERSION") in $to"
