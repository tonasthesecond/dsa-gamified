#!/usr/bin/env bash
# Opens the game on a fresh demo save: all levels open, sample code loaded. Your own save is untouched.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/applications/godot/godot}"
export XDG_DATA_HOME="$HOME/.local/share/dsa-rpg-demo"
"$GODOT" --headless --path "$ROOT/client" res://tests/make_demo_save.tscn
exec "$GODOT" --path "$ROOT/client" "$@" -- --unlock-all
