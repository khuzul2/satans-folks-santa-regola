"""Everything that is said aloud in the village, recorded with ElevenLabs (text to speech, model eleven_v4); who is under 17
with the open model Qwen3-TTS on this machine (child_voices.py), because ElevenLabs makes no children's voices.

The words come from content_src/dialogue/*.json (talks, the confessional, the dream, last words), small_talk.json, voice.json,
rumours.json and regola.json; the acting from tools/audio/voices/directions.json, the voices from
tools/audio/voices/cast.json: designed from descriptions, nobody's voice is cloned. A recording is named after its voice
and its words, assets/audio/talk/<voice>/<first 12 of the words' md5>.ogg, so a line whose words change has no recording
until it is made anew, and never a wrong one. Who has no name speaks with one of the voices of their kind (KINDS): what all
of a kind may say is recorded in each of its voices.

Run: python tools/audio/make_talk_voices.py                        what is missing, and what no talk says any more
     python tools/audio/make_talk_voices.py --record --takes DIR    records what is missing, checks its words, levels it
     ... --only npc_priest satan                                   these voices only
     ... --again "Mice."                                           these words once more
     python tools/audio/make_talk_voices.py --level --takes DIR     writes the game's files anew from the kept takes
     ... --model DIR                                               the folder of Qwen3-TTS-12Hz-1.7B-Base: the children too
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
UNHOLY = "npc_unholy"       # he again, in the confessional
GUEST = "npc_box_guest"     # who confesses to the player: another voice for each of the four
KINDS = {"folk_m": ("folk", "man"), "folk_f": ("folk", "woman"), "old_m": ("folk", "old", "man"),
         "old_f": ("folk", "old", "woman"), "watch": ("watch",)}       # the classes of SmallTalkRules
VOICES_OF_A_KIND = {"folk_m": 3, "folk_f": 3, "old_m": 1, "old_f": 2, "watch": 3}     # as in src/audio/talk_voice.gd
CHILDREN = {"small_m": "small", "small_f": "small", "child_m": "child", "child_f": "child", "youth_m": "youth", "youth_f": "youth"}
KIND_RATE = 24000           # Hz: many recordings of few words, heard in passing, kept small
UNSPOKEN = ("...", "Push the Baron's letter through the lattice...")      # silence, and a thing done
LUFS = -20.0
LUFS_SATAN = -23.0          # a whisper at the ear
PEAK_DB = -3.0
TRIES = 3                   # takes of a line whose words come out wrong
KIND_TRIES = 2
CHILD_TRIES = 4
AT_ONCE = 3
UNITS = ("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen "
         "seventeen eighteen nineteen twenty").split()
FIGURES = {str(i): w for i, w in enumerate(UNITS)} | {"30": "thirty", "40": "forty"}
SPELT = {"practiced": "practised", "practicing": "practising", "apologized": "apologised", "neighbor": "neighbour", "neighbors": "neighbours",
         "plowshare": "ploughshare", "offense": "offence", "honor": "honour", "color": "colour", "gray": "grey", "honorable": "honourable"}
PASSING = (*KINDS, *CHILDREN)
TAG = re.compile(r"\[[^\]]*\]")


@dataclass(frozen=True)
class Line:
    voice: str
    words: str
    directed: str
    voice_id: str           # of a child: the recording that the voice is taken from, designed from a description like the others

    @property
    def child(self) -> bool:
        return self.voice.startswith(tuple(CHILDREN))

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
    how = listed[max(starts, key=len)] if starts else directions["defaults"].get(f"{voice}:{manner}", directions["defaults"].get(voice, ""))
    if isinstance(how, str):
        return f"{how} {words}".strip()
    out = words
    for after, tag in how[1:]:
        if after not in out:
            raise SystemExit(f"directions of {voice}: {after!r} is not in {words!r}")
        out = out.replace(after, f"{after} {tag}", 1)
    return f"{how[0]} {out}"


class Script:
    """Every line that somebody with a voice may say, each voice and wording once."""

    def __init__(self, cast: dict) -> None:
        self.cast = cast
        self.directions = json.loads((DATA / "directions.json").read_text(encoding="utf-8"))
        self.said: dict[tuple[str, str], Line] = {}

    def add(self, voice: str, words: str | None, manner: str = "", part: str = "") -> None:
        """`part`: which of the voices of a cast entry that has several."""
        if not words or words in UNSPOKEN:
            return
        directed = direct(self.directions, voice, words, manner)
        for v in PLAYER if voice == "player" else (voice,):
            voice_id = self.cast[v][part] if part else self.cast[v]
            self.said.setdefault((v, words), Line(v, words, directed, voice_id))

    def add_for(self, who: list[str], words: str | None, manner: str = "") -> None:
        """`who`: named people and classes, as in the content."""
        for w in who:
            if w in self.cast:
                self.add(w, words, manner)
        for kind, classes in KINDS.items():
            if not set(classes).isdisjoint(who) and words and words not in self.directions["not_by"].get(kind, []):
                directed = direct(self.directions, "shared", words, manner)
                for i in range(1, VOICES_OF_A_KIND[kind] + 1):
                    v = f"{kind}_{i}"
                    self.said.setdefault((v, words), Line(v, words, directed, self.cast[v]))
        for kind, age in CHILDREN.items():
            v = f"{kind}_1"
            if age in who and words and v in self.cast:
                self.said.setdefault((v, words), Line(v, words, words, self.cast[v]))      # no acting tags: the manner is the voice's

    def talk(self, talk: dict) -> None:
        npc = talk.get("npc", "")
        if npc not in self.cast:
            return
        manner = "box" if talk.get("box") else ""
        self.add(npc, talk.get("enough"))
        self.add(npc, talk.get("shut"))
        for row in talk.get("last", []):
            self.add(npc, row["say"], "last")
        for words in talk.get("fallout", {}).values():
            self.add(npc, words)
        for node in talk["nodes"]:
            self.add(npc, node.get("say"), manner, node["id"].split("_")[0] if npc == GUEST else "")
            for v in node.get("voice", []):
                self.add(SATAN, v["say"])
            for c in node.get("choices", []):
                self.add("player", c.get("say"), c.get("cede", "") or manner)
                self.add(SATAN, c.get("whisper"))
                for sin, words in c.get("as", {}).items():
                    self.add("player", words, sin)

    def passing(self) -> None:
        """Small talk, Satan through somebody's mouth, rumours."""
        for row in content("small_talk.json")["lines"]:
            self.add_for(row["who"], row["say"])
        for row in content("voice.json")["lines"]:
            self.add_for(row["who"], row["before"])
            self.add_for(row["who"], row["say"], "mouth")
            self.add_for(row["who"], row["after"])
        for rumour in content("rumours.json")["rumours"]:
            for words in rumour["tells"]:
                self.add_for(["folk"], words, "rumour")
            for words in rumour.get("greets", []):
                self.add_for(["folk"], words)
            self.add("player", rumour.get("ask"))
            self.add("npc_baker", rumour.get("baker"))

    def regola(self) -> None:
        d = content("regola.json")
        callers = d["callers"]
        self.add_for(["npc_innkeeper", "folk"], d["eve"])
        for words in d["none"]:
            self.add_for(["folk"], words)
        for part in ("open", "consent", "refusal"):
            for row in d[part]:
                self.add_for([row["who"]] if "who" in row else callers, row["say"], "square")
        self.add_for(callers, d["hands"], "square")
        speakers = sorted({row["who"] for row in d["statements"]})
        for row in d["statements"]:
            self.add_for([row["who"]], row["say"], "square")
            if own := row.get("answer"):
                self.add_for([row["who"]], own["line"], "square")
                for given in (own["true"], own["deny"]):
                    self.add("player", given["say"])
                    self.add_for([row["who"]], given["reply"], "square")
        for sin, given in d["answer"]["as"].items():
            self.add("player", given["say"], sin)
            self.add_for(speakers, given["reply"], "square")
        ceded = d["answer"]["cede"]
        self.add("player", ceded["say"], "pride")
        for words in (ceded["reply"], ceded["after"], d["answer"]["silence"]):
            self.add_for(speakers, words, "square")
        named = [v for v in self.cast if v.startswith("npc_") and v not in (UNHOLY, GUEST, "npc_madman")]
        for words in d["during"]["murmur"]:
            self.add_for([*named, "folk", "watch"], words, "murmur")
        self.add_for(["folk"], d["during"]["gone"])
        after = d["afterwards"]
        for row in after["guest"] + after["stranger"]:
            self.add_for(row["who"], row["say"])
        for who, words in after["why"].items():
            self.add_for([who], words)


def content(name: str) -> dict:
    return json.loads((C.ROOT / "content_src" / name).read_text(encoding="utf-8"))


def script(cast: dict) -> list[Line]:
    s = Script(cast)
    for f in sorted(TALKS.glob("*.json")):
        s.talk(json.loads(f.read_text(encoding="utf-8")))
    s.passing()
    s.regola()
    return list(s.said.values())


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
    out = re.sub(r"[^a-z0-9 ]", "", TAG.sub("", words).lower().replace("-", " ")
                 .replace("any more", "anymore").replace("light fingers", "lightfingers")).split()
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
    C._encode(y, line.path, *((3, KIND_RATE) if line.voice.startswith(PASSING) else ()))
    return loudness(C.decode(line.path))


def make(line: Line, takes: Path) -> tuple[Line, str, int]:
    """Records until the words are right, at most TRIES times. Returns what was wrong (empty = nothing) and the characters used."""
    take = takes / line.voice / f"{line.name}.mp3"
    take.parent.mkdir(parents=True, exist_ok=True)
    used, got = 0, ""
    for _ in range(KIND_TRIES if line.voice.startswith(tuple(KINDS)) else TRIES):
        try:
            take.write_bytes(record(line.voice_id, line.directed))
            used += len(line.directed)
            got = heard(take)
        except RuntimeError as e:
            return line, str(e), used
        if plain(got) == plain(line.words):
            level(take, line)
            return line, "", used
    level(take, line)
    return line, f"heard as: {got}", used


def make_children(todo: list[Line], takes: Path, model: Path) -> list[tuple[Line, str]]:
    """One after the other: the model has the whole machine. Returns the lines whose words came out wrong."""
    from child_voices import ChildVoices           # needs torch, which nothing else here does
    speaker = ChildVoices(model, DATA / "children")
    out: list[tuple[Line, str]] = []
    for line in todo:
        take = takes / line.voice / f"{line.name}.wav"
        take.parent.mkdir(parents=True, exist_ok=True)
        got = ""
        for n in range(CHILD_TRIES):
            speaker.say(line.voice_id, line.words, take, n)
            got = heard(take)
            if plain(got) == plain(line.words):
                break
        else:
            out.append((line, f"heard as: {got}"))
        level(take, line)
    return out


def write_manifest(lines: list[Line], cast: dict) -> None:
    entries = []
    for voice in cast:
        files = [ln.path.relative_to(C.ROOT).as_posix() for ln in lines if ln.voice == voice and ln.path.exists()]
        if files:
            made = ({"service": "none, run by ourselves (Apache 2.0)", "model": "Qwen3-TTS-12Hz-1.7B"} if voice.startswith(tuple(CHILDREN))
                    else {"service": "ElevenLabs text to speech, paid plan", "model": MODEL})
            entries.append({"id": f"talk_voice_{voice}", "source": "made", "script": SCRIPT,
                            "recipe": made | {"voice": "designed from a written description, no person's voice"},
                            "files": sorted(files), "purpose": "Spoken lines (AI-generated voice)."})
    MANIFEST.write_text(json.dumps({"role": "audio", "entries": entries}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--record", action="store_true")
    ap.add_argument("--takes", type=Path)
    ap.add_argument("--model", type=Path)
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
        young = [ln for ln in todo if ln.child]
        if young and a.model is None:
            print(f"{len(young)} lines of children left out: they need --model")
        for line, fault in make_children(young, a.takes, a.model) if young and a.model else []:
            wrong += 1
            print(f"{line.voice} {line.name} | {line.words} | {fault}", flush=True)
        with ThreadPoolExecutor(AT_ONCE) as pool:
            for line, fault, n in pool.map(lambda ln: make(ln, a.takes), [ln for ln in todo if not ln.child]):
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
        kept = [(t, ln) for ln in lines if (t := a.takes / ln.voice / f"{ln.name}.{'wav' if ln.child else 'mp3'}").exists() and (not a.only or ln.voice in a.only)]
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
