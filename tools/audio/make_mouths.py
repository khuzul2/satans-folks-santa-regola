"""How the lips move to every recorded line of a villager: content/audio/mouths/<voice>.json, read by src/audio/mouth_track.gd.

Rhubarb Lip Sync 1.14 (MIT, https://github.com/DanielSWolf/rhubarb-lip-sync) listens to the recording and says which mouth is seen from
when on. For those one talks to face to face it is given the words as well (two seconds of work for each second of speech); what is said
in passing it only hears (ten times as fast). Its letters are kept: A lips shut (m, b, p), B teeth nearly together (ee, s, t), C open (eh),
D wide open (ah), E a little round (o, er), F pursed (oo, w), G lower lip under the teeth (f, v), H tongue up (l), X at rest.
A track is one letter and two figures a mouth: how long it lasts in hundredths of a second ("X12B07D21"; longer ones take several).
The file's keys are the names of the recordings (tools/audio/make_talk_voices.py), so a line whose words change has no track.

Run: python tools/audio/make_mouths.py --rhubarb PATH      makes what is missing, drops what has no recording any more
     python tools/audio/make_mouths.py                      only says what is missing
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import common as C
from make_talk_voices import DATA, OUT, PLAYER, SATAN, Line, script

TRACKS = C.ROOT / "content" / "audio" / "mouths"
UNSEEN = (*PLAYER, SATAN, "npc_unholy", "npc_box_guest")      # voices without a face: the player's, his in the ear, those behind the lattice
FACE_TO_FACE = "npc_"
LONGEST = 99


def track(cues: list[dict]) -> str:
    """Rounded from the start of the recording, so that no error adds up."""
    out, at = "", 0
    for c in cues:
        end = round(c["end"] * 100)
        while end > at:
            n = min(end - at, LONGEST)
            out += f"{c['value']}{n:02d}"
            at += n
    return out


def listen(rhubarb: Path, line: Line) -> str:
    with tempfile.NamedTemporaryFile("w", suffix=".txt", encoding="utf-8") as words:
        words.write(line.words)
        words.flush()
        how = ["-d", words.name] if line.voice.startswith(FACE_TO_FACE) else ["-r", "phonetic"]
        r = subprocess.run([rhubarb, "-q", "-f", "json", "--threads", "1", *how, line.path], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(f"{line.path}: {r.stderr.strip()}")
    return track(json.loads(r.stdout)["mouthCues"])


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rhubarb", type=Path)
    ap.add_argument("--jobs", type=int, default=3)
    a = ap.parse_args()
    voices: dict[str, list[Line]] = {}
    for ln in script(json.loads((DATA / "cast.json").read_text(encoding="utf-8"))):
        if ln.voice not in UNSEEN and ln.path.exists():
            voices.setdefault(ln.voice, []).append(ln)
    missing = 0
    TRACKS.mkdir(parents=True, exist_ok=True)
    for voice, lines in sorted(voices.items()):
        path = TRACKS / f"{voice}.json"
        had: dict[str, str] = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
        todo = [ln for ln in lines if ln.name not in had]
        missing += len(todo)
        if todo and a.rhubarb:
            with ThreadPoolExecutor(a.jobs) as pool:
                had.update(zip((ln.name for ln in todo), pool.map(lambda ln: listen(a.rhubarb, ln), todo)))
        kept = {ln.name: had[ln.name] for ln in sorted(lines, key=lambda ln: ln.name) if ln.name in had}
        if kept:
            path.write_text(json.dumps(kept, indent=0) + "\n", encoding="utf-8")
        print(f"{voice}: {len(kept)} tracks, {len(todo)} {'made' if a.rhubarb else 'missing'}", flush=True)
    return 1 if missing and not a.rhubarb else 0


if __name__ == "__main__":
    sys.exit(main())
