#!/bin/sh
# Films the flock with the software Vulkan device and joins the pictures: village_flock.sh <out dir> [extra args].
GODOT="${GODOT:-/opt/godot/Godot_v4.7-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${1:?out dir}"
shift
mkdir -p "$OUT"
VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}" timeout 3600 xvfb-run -a -s "-screen 0 1280x720x24" \
	"$GODOT" --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$ROOT" \
	res://tools/playtest/village_flock.tscn -- --out="$OUT" "$@" >"$OUT/film.log" 2>&1
echo "exit $?"
grep -E "SCRIPT ERROR|Parse Error|\[FILM\] [a-z]+:" "$OUT/film.log"
for s in wide near fright drive; do
	[ -f "$OUT/${s}_000.png" ] && ffmpeg -y -loglevel error -framerate 10 -i "$OUT/${s}_%03d.png" -pix_fmt yuv420p "$OUT/$s.mp4"
done
exit 0
