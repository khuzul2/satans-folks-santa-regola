"""Writes content/audio/music_table.json from the music.json that comes with the (private, uncommitted)
tracks. Only names, loop points and mix numbers go into the repository; never a sample.

usage: python tools/audio/make_music_table.py <path to music.json>
"""
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "content" / "audio" / "music_table.json"

# Mix: dB on top of the file's own level. The first prefix that matches wins.
GAINS = [("03_shadow", 0.0), ("06_sin", -4.0), ("05_inn", -4.0), ("18_ballad", -4.0), ("15_penitents", -3.0),
         ("16_three", -2.0), ("17_mass", -3.0), ("01_main", 0.0), ("12_grey_wolf_base", -12.0), ("", -6.0)]


def entry(f: dict) -> dict:
    tid = f["file"].removesuffix(".ogg")
    out = {"id": tid, "file": f["file"], "seconds": f["seconds"], "loop": f["loop"],
           "loop_start_sample": f.get("loop_start_sample", 0), "group": f.get("group", ""),
           "layer": f.get("layer", ""), "positional": f["channels"] == 1,
           "bus": "Drone" if tid.startswith("03_shadow") else "Music",
           "gain_db": next(g for p, g in GAINS if tid.startswith(p))}
    if "reward_seconds" in f:
        out["reward_seconds"] = f["reward_seconds"]
        out["collapse_from_sample"] = f["collapse_from_sample"]
    return out


def main() -> None:
    data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    rows = [json.dumps(entry(f)) for f in data["files"]]
    OUT.write_text('{"sample_rate": 48000, "tracks": [\n' + ",\n".join(rows) + "\n]}\n", encoding="utf-8")
    print(f"{OUT}: {len(rows)} tracks")


if __name__ == "__main__":
    main()
