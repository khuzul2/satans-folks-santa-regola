#!/bin/sh
# P3-103: navigation mesh with the solids, then the places, then the routes, then the dream village. Run from anywhere in the repository after
# the world changes. GODOT points at the console build (default: the cloud container's).
set -u
GODOT="${GODOT:-/opt/godot/Godot_v4.7-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
timeout 600 "$GODOT" --headless --path "$ROOT" --import >"$LOG" 2>&1 || { tail -20 "$LOG"; exit 1; }
for step in bake_nav:"nav ok=true" export_places:"places ok=true" bake_routes:"routes ok=true" bake_dream_town:"dream town=true"; do
	tool="${step%%:*}"
	done_line="[BAKE] ${step#*:}"
	timeout 600 "$GODOT" --headless --audio-driver Dummy --path "$ROOT" "res://tools/world/$tool.tscn" >"$LOG" 2>&1
	grep -E "^\[BAKE\] (nav|places|routes|dream town)[ =]|SCRIPT ERROR|Parse Error|^ERROR: (plc|BakeNav|NavIslands|NavSolids|VillagePlaces)" "$LOG"
	grep -qF "$done_line" "$LOG" || { echo "bake_village: $tool failed"; exit 1; }
done
