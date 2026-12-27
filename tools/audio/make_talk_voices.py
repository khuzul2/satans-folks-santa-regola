"""The spoken words of the main talks, recorded with ElevenLabs (text to speech, model eleven_v4).

The words come from content_src/dialogue/*.json, the acting from tools/audio/voices/directions.json, the voices from
tools/audio/voices/cast.json: designed from descriptions, nobody's voice is cloned. A recording is named after its voice
and its words, assets/audio/talk/<voice>/<first 12 of the words' md5>.ogg, so a line whose words change has no recording
until it is made anew, and never a wrong one. Nobody under age has a voice here.

Run: python tools/audio/make_talk_voices.py                        what is missing, and what no talk says any more
     python tools/audio/make_talk_voices.py --record --takes DIR    records what is missing, checks its words, levels it
     ... --only npc_priest satan                                   these voices only
     ... --again "Mice."                                           these words once more
     python tools/audio/make_talk_voices.py --level --takes DIR     writes the game's files anew from the kept takes
     ... --prune                                                   removes what no talk says any more
Recording costs characters of the ElevenLabs plan. The API key is not read here: the machine's proxy adds it.
DIR keeps the takes as they came (not in the repository). -> also content_src/assets/manifest/talk_voices_audio.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import numpy as np

import common as C

OUT = C.ROOT / "assets" / "audio" / "talk"
TALKS = C.ROOT / "content_src" / "dialogue"
DATA = C.ROOT / "tools" / "audio" / "voices"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "talk_voices_audio.json"
SCRIPT = "tools/audio/make_talk_voices.py"
API = "https://api.elevenlabs.io/v1"
MODEL = "eleven_v4"
PLAYER = ("player_man", "player_woman")
SATAN = "satan"
LUFS = -20.0
LUFS_SATAN = -23.0          # a whisper at the ear
PEAK_DB = -3.0
TRIES = 3                   # takes of a line whose words come out wrong
AT_ONCE = 3
UNITS = ("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen "
         "seventeen eighteen nineteen twenty").split()
FIGURES = {str(i): w for i, w in enumerate(UNITS)} | {"30": "thirty", "40": "forty"}
SPELT = {"offense": "offence", "honor": "honour", "color": "colour", "gray": "grey", "honorable": "honourable"}
TAG = re.compile(r"\[[^\]]*\]")


@dataclass(frozen=True)
class Line:
    voice: str
    words: str
    directed: str

    @property
    def name(self) -> str:
        return hashlib.md5(self.words.encode()).hexdigest()[:12]

    @property
    def path(self) -> Path:
        return OUT / self.voice / f"{self.name}.ogg"


def direct(directions: dict, voice: str, words: str, manner: str = "") -> str:
    """The words with their acting tags: the longest beginning that is listed, or else the voice's usual manner."""
    listed = directions["lines"].get(voice, {})
    starts = [s for s in listed if words.startswith(s)]
    how = listed[max(starts, key=len)] if starts else directions["defaults"].get(f"{voice}:{manner}" if manner else voice, "")
    if isinstance(how, str):
        return f"{how} {words}".strip()
    out = words
    for after, tag in how[1:]:
        if after not in out:
            raise SystemExit(f"directions of {voice}: {after!r} is not in {words!r}")
        out = out.replace(after, f"{after} {tag}", 1)
    return f"{how[0]} {out}"


def script(cast: dict[str, str]) -> list[Line]:
    """Every line of the talks whose person has a voice, each voice and wording once."""
    directions = json.loads((DATA / "directions.json").read_text(encoding="utf-8"))
    said: dict[tuple[str, str], Line] = {}

    def add(voice: str, words: str | None, manner: str = "") -> None:
        if not words:
            return
        directed = direct(directions, voice, words, manner)
        for v in PLAYER if voice == "player" else (voice,):
            said.setdefault((v, words), Line(v, words, directed))

    for f in sorted(TALKS.glob("*.json")):
        talk = json.loads(f.read_text(encoding="utf-8"))
        npc = talk.get("npc", "")
        if npc not in cast or talk.get("box") or talk.get("dream"):
            continue
        add(npc, talk.get("enough"))
        add(npc, talk.get("shut"))
        for node in talk["nodes"]:
            add(npc, node.get("say"))
            for v in node.get("voice", []):
                add(SATAN, v["say"])
            for c in node.get("choices", []):
                add("player", c.get("say"), c.get("cede", ""))
                add(SATAN, c.get("whisper"))
                for sin, words in c.get("as", {}).items():
                    add("player", words, sin)
    return list(said.values())


def curl(args: list[str], stdin: bytes | None = None) -> tuple[str, bytes]:
    r = subprocess.run(["curl", "-sS", "-m", "90", "-w", "%{stderr}%{http_code}", *args], input=stdin, capture_output=True)
    return r.stderr.decode(errors="replace")[-3:], r.stdout


def record(voice_id: str, directed: str) -> bytes:
    body = json.dumps({"text": directed, "model_id": MODEL, "language_code": "en"}).encode()
    code, data = curl(["-H", "Content-Type: application/json", "-d", "@-",
                       f"{API}/text-to-speech/{voice_id}?output_format=mp3_44100_192"], body)
    if code != "200":
        raise RuntimeError(f"{code} {data[:300]!r}")
    return data


def heard(take: Path) -> str:
    code, data = curl(["-F", "model_id=scribe_v2", "-F", "language_code=en", "-F", "tag_audio_events=false",
                       "-F", f"file=@{take}", f"{API}/speech-to-text"])
    if code != "200":
        raise RuntimeError(f"{code} {data[:300]!r}")
    return str(json.loads(data).get("text", ""))


def plain(words: str) -> list[str]:
    """For comparing: speech to text writes numbers as figures and spells the American way."""
    out = re.sub(r"[^a-z0-9 ]", "", TAG.sub("", words).lower().replace("-", " ")).split()
    return [FIGURES.get(w, SPELT.get(w, w)) for w in out]


def trimmed(x: np.ndarray) -> np.ndarray:
    """Without the silence round the words; a breath of room is left and both ends are faded."""
    step = C.SR // 100
    level = np.sqrt(np.convolve(x * x, np.ones(step) / step, mode="same"))
    loud = np.nonzero(level > np.max(level) * 10 ** (-45 / 20))[0]
    a, b = max(loud[0] - int(0.04 * C.SR), 0), min(loud[-1] + int(0.12 * C.SR), len(x))
    y = x[a:b].copy()
    n = int(0.02 * C.SR)
    y[:n] *= np.linspace(0, 1, n)
    y[-n:] *= np.linspace(1, 0, n)
    return y


def limited(x: np.ndarray, ceiling: float) -> np.ndarray:
    """Peaks over the ceiling are turned down smoothly, a few milliseconds ahead, so that a voice keeps its sound."""
    half = int(0.004 * C.SR)
    windows = np.lib.stride_tricks.sliding_window_view(np.pad(np.abs(x), 2 * half), 2 * half + 1)
    gain = np.minimum(1.0, ceiling / np.maximum(windows.max(axis=1), 1e-9))
    shape = np.hanning(2 * half + 3)[1:-1]
    return x * np.convolve(gain, shape / shape.sum(), mode="valid")


def loudness(x: np.ndarray) -> float:
    return C.lufs(np.pad(x, (0, max(0, C.SR - len(x)))))


def level(take: Path, line: Line) -> float:
    """Writes the game's file; returns its loudness in LUFS."""
    x = trimmed(C.decode(take))
    target = LUFS_SATAN if line.voice == SATAN else LUFS
    ceiling = 10 ** ((PEAK_DB - 1.0) / 20)
    gain = target - loudness(x)
    for _ in range(4):                       # the limiter takes a little loudness away
        y = limited(x * 10 ** (gain / 20), ceiling)
        gain += target - loudness(y)
    C._encode(y, line.path)
    return loudness(C.decode(line.path))


def make(line: Line, voice_id: str, takes: Path) -> tuple[Line, str, int]:
    """Records until the words are right, at most TRIES times. Returns what was wrong (empty = nothing) and the characters used."""
    take = takes / line.voice / f"{line.name}.mp3"
    take.parent.mkdir(parents=True, exist_ok=True)
    used, got = 0, ""
    for _ in range(TRIES):
        try:
            take.write_bytes(record(voice_id, line.directed))
            used += len(line.directed)
            got = heard(take)
        except RuntimeError as e:
            return line, str(e), used
        if plain(got) == plain(line.words):
            level(take, line)
            return line, "", used
    level(take, line)
    return line, f"heard as: {got}", used


def write_manifest(lines: list[Line], cast: dict[str, str]) -> None:
    entries = []
    for voice in cast:
        files = [ln.path.relative_to(C.ROOT).as_posix() for ln in lines if ln.voice == voice and ln.path.exists()]
        if files:
            entries.append({"id": f"talk_voice_{voice}", "source": "made", "script": SCRIPT,
                            "recipe": {"service": "ElevenLabs text to speech, paid plan", "model": MODEL,
                                       "voice": "designed from a written description, no person's voice"},
                            "files": sorted(files), "purpose": "Spoken lines of the main talks (AI-generated voice)."})
    MANIFEST.write_text(json.dumps({"role": "audio", "entries": entries}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--record", action="store_true")
    ap.add_argument("--takes", type=Path)
    ap.add_argument("--only", nargs="*", default=[])
    ap.add_argument("--again", nargs="*", default=[])
    ap.add_argument("--level", action="store_true")
    ap.add_argument("--prune", action="store_true")
    a = ap.parse_args()
    cast = json.loads((DATA / "cast.json").read_text(encoding="utf-8"))
    lines = script(cast)
    todo = [ln for ln in lines if (not a.only or ln.voice in a.only) and (ln.words in a.again if a.again else not ln.path.exists())]
    known = {ln.path for ln in lines}
    stale = [p for p in sorted(OUT.glob("*/*.ogg")) if p not in known]
    print(f"{len(lines)} recordings wanted, {len(todo)} to make ({sum(len(t.directed) for t in todo)} characters), {len(stale)} no longer said")
    wrong = 0
    if a.record:
        if a.takes is None:
            ap.error("--record needs --takes")
        used = 0
        with ThreadPoolExecutor(AT_ONCE) as pool:
            for line, fault, n in pool.map(lambda ln: make(ln, cast[ln.voice], a.takes), todo):
                used += n
                if fault:
                    wrong += 1
                    print(f"{line.voice} {line.name} | {line.words} | {fault}", flush=True)
        print(f"{used} characters used, {wrong} to look at")
    elif not a.level:
        for ln in todo:
            print(f"  missing {ln.voice} {ln.name} {ln.directed}")
    if a.level:
        if a.takes is None:
            ap.error("--level needs --takes")
        kept = [(t, ln) for ln in lines if (t := a.takes / ln.voice / f"{ln.name}.mp3").exists() and (not a.only or ln.voice in a.only)]
        with ThreadPoolExecutor(AT_ONCE) as pool:
            got = list(pool.map(lambda k: level(*k), kept))
        print(f"{len(got)} levelled, {min(got):.1f} to {max(got):.1f} LUFS")
    for p in stale:
        print(f"  no longer said: {p.relative_to(C.ROOT)}")
        if a.prune:
            p.unlink()
            Path(f"{p}.import").unlink(missing_ok=True)
    if a.record or a.level or a.prune:
        write_manifest(lines, cast)
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
