#!/bin/sh
# The whole village day (05:00 to 05:00) in parts, two Godot processes at a time: village_day.sh <out dir> [extra args].
GODOT="${GODOT:-/opt/godot/Godot_v4.7-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${1:?out dir}"
shift
export EXTRA="$*"
mkdir -p "$OUT"
printf '%s\n' "5 8" "8 11" "11 14" "14 17" "17 19" "19 23" "23 5" | xargs -P 2 -n 2 sh -c '
	timeout 900 "$0" --headless --audio-driver Dummy --fixed-fps 60 --path "$1" res://tools/playtest/village_day.tscn -- \
		--from="$3" --to="$4" --out="$2/day_$3_$4.json" $EXTRA >"$2/day_$3_$4.log" 2>&1
' "$GODOT" "$ROOT" "$OUT"
grep -h -E "^\[DAY\]|SCRIPT ERROR|Parse Error" "$OUT"/day_*.log
