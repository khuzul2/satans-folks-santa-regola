"""Animals and voices from recordings (not synthesis): 67 CC0 and US public-domain originals, each approved by ear.

Originals (untouched, never imported by Godot): assets/library/freesound-fsd50k/<key>.ogg and
assets/library/nps-yellowstone/<key>.mp3. Derivatives: assets/audio/voices/<cue>_<n>.ogg, 48 kHz mono Ogg Vorbis, one
file per row of the CUES table (source key, start s, end s, pitch factor). Windows were picked from the envelope and
spectrogram (the agent cannot hear): cut in the gaps between calls, faded, high-passed or denoised only where the noise
floor is high. One-shots are levelled by their loudest 400 ms window, loops (beds) by integrated loudness; nothing
passes -6 dBFS true peak.

Run: python tools/audio/make_voices.py
     -> assets/audio/voices/*.ogg, content_src/assets/manifest/voices_audio.json, content/audio/cue_*.tres
     Deterministic. make_cues.py merges cue_table(), and its entries win over the older tables.
     Beds need `loop=true` in their .import file.
Once, to bring the originals in (the list and files of the listening round):
     python tools/audio/make_voices.py --import-picks <approved.json> <originals dir>
"""
from __future__ import annotations

import hashlib
import json
import shutil
import sys
from pathlib import Path

import numpy as np

import common as C
import make_combat as MC
import make_library as ML

SR = C.SR
OUT = C.ROOT / "assets" / "audio" / "voices"
RES = "res://assets/audio/voices/"
LIB = C.ROOT / "assets" / "library"
FSD = "freesound-fsd50k"
NPS = "nps-yellowstone"
CUE_DIR = C.ROOT / "content" / "audio"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "voices_audio.json"
SCRIPT = "tools/audio/make_voices.py"
DATE_READ = "2026-12-23"
DATASET_CREDIT = ("FSD50K v1.0 by Eduardo Fonseca, Xavier Favory, Jordi Pons, Frederic Font and Xavier Serra, "
                  "https://zenodo.org/records/4060432, CC0 subset, audio edited; dataset labels and curation "
                  "CC BY 4.0, https://creativecommons.org/licenses/by/4.0/")


class Cue:
    def __init__(self, cuts: list[tuple[str, float, float, float]], purpose: str, lufs: float, max_distance: float,
                 bus: str, pitch: float, fade_in: float, fade_out: float, hp: float, denoise: bool, loop_xf: float):
        self.cuts, self.purpose, self.lufs, self.max_distance, self.bus = cuts, purpose, lufs, max_distance, bus
        self.pitch, self.fade_in, self.fade_out, self.hp, self.denoise, self.loop_xf = pitch, fade_in, fade_out, hp, denoise, loop_xf


CUES: dict[str, Cue] = {}
DENOISE = {"YELLWolvesDec252013", "5280cd6b", "ced5190d", "4b465dc5"}    # only these have a high noise floor


def add(name: str, purpose: str, cuts: list[tuple], lufs: float = -20.0, max_distance: float = 40.0, bus: str = "World",
        pitch: float = 0.04, fade_in: float = 0.008, fade_out: float = 0.08, hp: float = 60.0, loop_xf: float = 0.0) -> None:
    """A cut is (source key, start s, end s[, pitch factor]). With loop_xf > 0 the cue is a cross-faded loop."""
    rows = [(c[0], c[1], c[2], c[3] if len(c) > 3 else 1.0) for c in cuts]
    CUES[name] = Cue(rows, purpose, lufs, max_distance, bus, pitch, fade_in, fade_out, hp, any(r[0] in DENOISE for r in rows), loop_xf)


# ---------------------------------------------------------------- replacements of placeholders already played

add("wolf_growl", "Wolf growl (recorded dog growls, pitched down)", [
    ("d09a5eec", 2.40, 4.30, 0.85), ("cc45ba1b", 1.58, 2.90, 0.85), ("062013bc", 11.00, 12.28, 0.82)],
    max_distance=55, bus="Combat", pitch=0.06, fade_in=0.04, fade_out=0.3)
add("wolf_snarl", "Wolf snarl (recorded dog snarls, pitched down)", [
    ("062013bc", 5.57, 6.80, 0.85), ("cc45ba1b", 5.28, 6.38, 0.85), ("062013bc", 12.66, 13.80, 0.88)],
    max_distance=50, bus="Combat", pitch=0.06, fade_out=0.2)
add("villager_pain", "Villager hurt: a short grunt", [
    ("3aa5523a", 0.26, 0.92), ("48206b23", 0.54, 1.08), ("5748f5bc", 2.76, 3.28), ("12997e8e", 2.63, 3.02),
    ("eaeacfd4", 2.28, 2.66), ("eaeacfd4", 4.03, 4.52)],
    max_distance=40, bus="Combat", pitch=0.06)
add("villager_pain_f", "Village woman hurt: a short cry", [
    ("f8a0b83e", 0.44, 1.10), ("8a9583f8", 2.40, 2.86), ("8a9583f8", 3.28, 3.68), ("8a9583f8", 5.72, 6.32)],
    max_distance=40, bus="Combat", pitch=0.06, fade_out=0.15, hp=120)
add("villager_death", "Villager dying: a falling cry", [("29049918", 0.07, 1.75), ("b8243a12", 0.92, 2.90)],
    max_distance=45, bus="Combat", pitch=0.05, fade_out=0.5)
add("villager_flee", "Villager flees: a scream of fear", [("403afc21", 0.37, 2.90), ("f0f75875", 0.29, 2.34)],
    lufs=-19.0, max_distance=70, bus="Combat", pitch=0.06, fade_out=0.3)
add("dog_bark", "A dog barking", [
    ("43bf4b9c", 4.04, 5.90), ("43bf4b9c", 6.42, 7.52), ("43bf4b9c", 7.76, 8.90), ("0e1c9cc5", 1.33, 2.80)],
    lufs=-22.0, max_distance=120, pitch=0.06, fade_out=0.12, hp=100)
add("ambush_whisper", "Red Eyes in the Night: whispering voices from the dark", [
    ("1890aa76", 2.10, 4.70), ("1890aa76", 4.75, 7.40), ("0fdc4995", 2.00, 4.60), ("0fdc4995", 8.55, 11.25),
    ("1459e688", 10.15, 12.90)],
    lufs=-16.0, max_distance=60, bus="Combat", pitch=0.05, fade_in=0.25, fade_out=0.45, hp=150)

# ---------------------------------------------------------------- animals (no caller yet)

add("goat", "Goat bleat", [
    ("b9299685", 1.30, 2.25), ("b9299685", 4.75, 5.62), ("aac264e6", 0.44, 1.65), ("aac264e6", 5.74, 6.75),
    ("88117b3a", 0.00, 0.95)], max_distance=70, pitch=0.06, fade_out=0.1, hp=200)
add("sheep", "Sheep bleat", [
    ("d5c472c1", 0.80, 2.62), ("d5c472c1", 6.86, 8.12), ("d5c472c1", 13.60, 14.86), ("d5c472c1", 16.90, 18.15),
    ("4b465dc5", 0.08, 1.26)], max_distance=70, pitch=0.06, fade_out=0.15, hp=120)
add("pig_grunt", "Pig grunting", [
    ("a174c3d4", 0.06, 0.95), ("a2db79ed", 0.17, 0.56), ("a2db79ed", 0.66, 1.60), ("27b217ea", 0.45, 1.25),
    ("27b217ea", 1.92, 2.92), ("bce7907e", 4.78, 5.45)], max_distance=35, pitch=0.06, fade_out=0.1)
add("pig_squeal", "Pig squealing", [
    ("27b217ea", 3.04, 4.42), ("27b217ea", 4.47, 5.62), ("bce7907e", 0.02, 1.48), ("bce7907e", 2.28, 3.92),
    ("5280cd6b", 0.12, 2.58), ("5280cd6b", 19.72, 22.58)], max_distance=80, pitch=0.05, fade_out=0.15, hp=150)
add("hen", "Hens clucking", [
    ("1d0dede3", 2.00, 4.20), ("1d0dede3", 5.70, 7.75), ("1d0dede3", 12.40, 14.52), ("d6bae097", 0.27, 1.34)],
    max_distance=30, pitch=0.06, fade_in=0.03, fade_out=0.12, hp=300)
add("hen_alarm", "A hen's alarm call", [("21132fb3", 0.00, 1.05), ("21132fb3", 0.00, 1.05, 1.06)],
    max_distance=50, pitch=0.05, hp=200)
add("rooster", "Rooster crow", [("fe6a2d48", 1.32, 3.32), ("4b827536", 0.42, 2.14)],
    max_distance=150, pitch=0.03, fade_out=0.12, hp=200)
add("cow", "Cow lowing", [("5b5c4191", 0.00, 2.00), ("353b35b5", 0.20, 1.98), ("571d1772", 0.22, 1.15)],
    max_distance=90, pitch=0.05, fade_in=0.03, fade_out=0.2)
add("cow_far", "A cow lowing far off", [("35985de3", 0.80, 2.45), ("35985de3", 3.25, 5.20)],
    lufs=-22.0, max_distance=200, pitch=0.04, fade_in=0.05, fade_out=0.3, hp=80)
add("horse_snort", "A horse snorting", [("b8deb5e8", 0.42, 0.90), ("b8deb5e8", 1.90, 2.38)], max_distance=30, pitch=0.06)
add("wolf_howl", "Wolves howling", [
    ("YELLWolvesDec252013", 1.60, 8.80), ("YELLWolvesDec252013", 16.30, 23.30), ("12591d72", 2.30, 7.95),
    ("12591d72", 8.00, 13.40), ("12591d72", 17.38, 23.40)],
    max_distance=300, pitch=0.03, fade_in=0.15, fade_out=0.8, hp=200)
add("bear_growl", "Grizzly huffing and growling", [
    ("YELLGrizzlyBearVocalizations", 16.25, 20.05), ("YELLGrizzlyBearVocalizations", 33.00, 36.15),
    ("YELLGrizzlyBearVocalizations", 42.45, 46.90), ("YELLGrizzlyBearVocalizations", 54.45, 57.60),
    ("YELLGrizzlyBearVocalizations", 66.22, 69.90)],
    max_distance=60, bus="Combat", pitch=0.04, fade_in=0.05, fade_out=0.3)
add("bear_roar", "Bear roaring", [
    ("YELLgrizzlyC20160626SM303143", 8.70, 14.20), ("YELLgrizzlyC20160626SM303143", 24.55, 28.35),
    ("YELLgrizzlyC20160626SM303143", 47.15, 50.75), ("98f289ad", 1.10, 4.60)],
    max_distance=100, bus="Combat", pitch=0.04, fade_in=0.08, fade_out=0.5, hp=80)

# ---------------------------------------------------------------- people (no caller yet)

add("scream_f", "A woman screaming", [("e87f3742", 0.36, 1.95), ("8a9583f8", 0.30, 2.10), ("8a9583f8", 5.68, 6.95)],
    max_distance=110, pitch=0.04, fade_out=0.25, hp=120)
add("weep", "A woman weeping", [
    ("1a7d28b3", 2.58, 5.38), ("213f37b3", 1.95, 5.10), ("8fd61da9", 4.42, 6.40), ("8fd61da9", 9.90, 13.15),
    ("0af022b8", 0.00, 2.18)], max_distance=30, pitch=0.03, fade_in=0.04, fade_out=0.25, hp=100)
add("cough", "A man coughing (plague)", [("9420ce0a", 1.98, 3.82), ("411ce168", 0.48, 3.45), ("1e458ea0", 0.35, 2.02)],
    max_distance=30, pitch=0.05, hp=80)
add("cough_f", "A woman coughing (plague)", [
    ("a3b1ff3a", 0.62, 1.30), ("a3b1ff3a", 4.42, 5.14), ("a3b1ff3a", 7.02, 8.42), ("a3b1ff3a", 10.82, 11.45)],
    max_distance=30, pitch=0.05, hp=100)
add("wheeze", "Wheezing breath (plague)", [
    ("52402e46", 1.36, 2.76), ("52402e46", 2.86, 4.98), ("52402e46", 6.28, 8.08), ("52402e46", 8.22, 9.70)],
    max_distance=18, pitch=0.04, fade_out=0.15, hp=80)
add("laugh_witch", "An old woman's laugh", [("ced5190d", 0.10, 3.35), ("ced5190d", 3.80, 5.45), ("6310cd89", 0.00, 3.55)],
    max_distance=45, pitch=0.04, fade_out=0.25, hp=150)
add("laugh_old_man", "An old man's laugh", [("8881537c", 0.07, 2.55), ("d9cd6009", 0.22, 3.15)],
    max_distance=45, pitch=0.04, fade_out=0.2)
add("greet", "A man's greeting", [("77fcb998", 0.10, 0.85), ("68e17fd5", 0.72, 2.20)], max_distance=25, pitch=0.03, hp=100)
add("shout_stop", "A man shouts Stop", [("59bf1324", 0.18, 0.90)], max_distance=70, pitch=0.04, hp=80)
add("chant", "Church chanting", [("d5951e72", 0.00, 12.85), ("d5951e72", 13.05, 25.90)],
    max_distance=90, pitch=0.0, fade_in=0.4, fade_out=1.5)
add("crowd_panic", "A crowd screaming in panic", [("c9650c17", 0.10, 5.60), ("c9650c17", 5.60, 10.60), ("c9650c17", 10.60, 16.10)],
    max_distance=120, pitch=0.03, fade_in=0.15, fade_out=0.8, hp=100)

# ---------------------------------------------------------------- beds (loops, not positional)

add("bed_mob", "An angry mob (loop)", [("0b071d1c", 0.00, 12.07)], lufs=-30.0, max_distance=0.0, bus="Ambience", pitch=0.0, loop_xf=1.0)
add("bed_murmur_large", "Murmur of a large group indoors (loop)", [("63624237", 0.80, 21.80)],
    lufs=-30.0, max_distance=0.0, bus="Ambience", pitch=0.0, loop_xf=2.0)
add("bed_murmur_medium", "Murmur of a medium group indoors (loop)", [("bda64400", 0.20, 20.20)],
    lufs=-30.0, max_distance=0.0, bus="Ambience", pitch=0.0, loop_xf=2.0)
add("bed_murmur_small", "Murmur of a small group (loop)", [("df66a1de", 0.50, 7.90)],
    lufs=-30.0, max_distance=0.0, bus="Ambience", pitch=0.0, loop_xf=1.5)


# ---------------------------------------------------------------- originals and manifest

def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_entry(clip: dict) -> dict:
    nps = clip["ext"] == "mp3"
    pack = NPS if nps else FSD
    path = f"assets/library/{pack}/{clip['k']}.{clip['ext']}"
    e = {"id": f"voice_src_{clip['k']}", "source": "web_cc0", "page": clip["src"], "author": clip["by"],
         "license": "Public domain (US government work)" if nps else "CC0 1.0", "date_read": DATE_READ,
         "downloads": [{"url": clip["u"], "path": path, "sha256": sha256(C.ROOT / path)}],
         "purpose": f"Original recording ({clip['g']}), approved by ear; the source of files in assets/audio/voices/."}
    if not nps:
        e["dataset_credit"] = DATASET_CREDIT
    return e


def import_picks(approved: Path, originals: Path) -> list[dict]:
    entries: list[dict] = []
    for clip in json.loads(approved.read_text(encoding="utf-8")):
        pack = NPS if clip["ext"] == "mp3" else FSD
        dst = LIB / pack / f"{clip['k']}.{clip['ext']}"
        dst.parent.mkdir(parents=True, exist_ok=True)
        (dst.parent / ".gdignore").write_text("", encoding="utf-8")
        shutil.copyfile(originals / dst.name, dst)
        entries.append(source_entry(clip))
    return entries


def source_paths(entries: list[dict]) -> dict[str, Path]:
    out: dict[str, Path] = {}
    for e in entries:
        d = e["downloads"][0]
        path = C.ROOT / d["path"]
        if sha256(path) != d["sha256"]:
            raise SystemExit(f"{d['path']}: differs from the manifest hash (git lfs pull?)")
        out[path.stem] = path
    return out


# ---------------------------------------------------------------- DSP

def denoise(x: np.ndarray, noise_src: np.ndarray, amount: float = 1.6, floor: float = 0.2) -> np.ndarray:
    """Gentle spectral gate: the noise is each bin's 10th percentile over the whole recording."""
    n, hop = 1024, 256
    win = np.hanning(n)

    def frames(a: np.ndarray) -> np.ndarray:
        a = np.pad(a, (n, n))
        idx = np.arange(0, len(a) - n + 1, hop)
        return np.fft.rfft(np.stack([a[i:i + n] * win for i in idx]), axis=1)

    noise = np.percentile(np.abs(frames(noise_src)), 10, axis=0)
    spec = frames(x)
    gain = np.clip(1.0 - amount * noise / (np.abs(spec) + 1e-12), floor, 1.0)
    for k in range(1, len(gain)):                      # release: no chirping of single bins
        gain[k] = np.maximum(gain[k], gain[k - 1] * 0.7)
    out = np.zeros(len(x) + 3 * n)
    norm = np.zeros_like(out)
    for k, f in enumerate(np.fft.irfft(spec * gain, n, axis=1)):
        out[k * hop:k * hop + n] += f * win
        norm[k * hop:k * hop + n] += win * win
    return (out / np.maximum(norm, 1e-9))[n:n + len(x)]


def cut(cue: Cue, src: np.ndarray, key: str, start: float, end: float, factor: float) -> np.ndarray:
    x = src[int(start * SR):int(end * SR)].copy()
    if key in DENOISE:
        x = denoise(x, src)
    x = MC.hp(x, cue.hp)
    if factor != 1.0:
        x = MC.rs(x, factor)
    return x - x.mean()


def encode_under_peak(y: np.ndarray, path: Path) -> np.ndarray:
    C._encode(y, path)
    d = C.decode(path)
    for _ in range(6):
        if C.true_peak_db(d) <= -6.0:
            break
        y = y * 10 ** (-0.5 / 20)
        C._encode(y, path)
        d = C.decode(path)
    return d


def build(cue: Cue, src: np.ndarray, key: str, start: float, end: float, factor: float, path: Path) -> np.ndarray:
    if cue.loop_xf > 0:
        x = MC.hp(src, cue.hp)
        y = ML.level_loop(ML.make_loop(x, start, min(end, len(x) / SR) - start, cue.loop_xf), cue.lufs)
        return encode_under_peak(y, path)
    x = ML.fades(cut(cue, src, key, start, end, factor), cue.fade_in, cue.fade_out)
    ceil = -8.0
    for _ in range(5):                                 # level, limit, and limit harder while the codec overshoots
        y = x
        for _ in range(3):
            y = C.soft_limit(y * 10 ** ((cue.lufs - C.momentary_max(y)) / 20), ceil)
        C._encode(y, path)
        d = C.decode(path)
        if C.true_peak_db(d) <= -6.0:
            return d
        ceil -= 0.7
    return encode_under_peak(y, path)


# ---------------------------------------------------------------- cues

def cue_streams(name: str) -> list[str]:
    return [f"{RES}{name}_{i + 1}.ogg" for i in range(len(CUES[name].cuts))]


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {f"cue_{name}": (cue_streams(name), c.bus, 0.0, float(c.max_distance), float(c.pitch)) for name, c in CUES.items()}


def main(argv: list[str]) -> int:
    if argv and argv[0] == "--import-picks":
        sources = import_picks(Path(argv[1]), Path(argv[2]))
    else:
        sources = [e for e in json.loads(MANIFEST.read_text(encoding="utf-8"))["entries"] if e["source"] == "web_cc0"]
    paths = source_paths(sources)
    used = {c[0] for cue in CUES.values() for c in cue.cuts}
    if used != set(paths):
        raise SystemExit(f"sources and table differ: unused {sorted(set(paths) - used)}, missing {sorted(used - set(paths))}")

    OUT.mkdir(parents=True, exist_ok=True)
    decoded: dict[str, np.ndarray] = {}
    made: list[dict] = []
    rows: list[tuple[str, float, float, float]] = []
    for name, cue in CUES.items():
        for i, (key, start, end, factor) in enumerate(cue.cuts, 1):
            if key not in decoded:
                decoded[key] = C.decode(paths[key])
            path = OUT / f"{name}_{i}.ogg"
            d = build(cue, decoded[key], key, start, end, factor, path)
            loop = cue.loop_xf > 0
            rows.append((f"{name}_{i}", C.lufs(d) if loop else C.momentary_max(d), C.true_peak_db(d), len(d) / SR))
            recipe = {"cue": f"cue_{name}", "variant": i, "start_s": start, "end_s": end, "pitch_factor": factor,
                      "highpass_hz": cue.hp, "denoise": key in DENOISE, "loop": loop, "peak_ceiling_dbfs": -6.0,
                      "target_lufs" if loop else "target_momentary_lufs": cue.lufs, "encode": "libvorbis q6, 48 kHz mono"}
            recipe.update({"crossfade_s": cue.loop_xf} if loop else {"fade_in_s": cue.fade_in, "fade_out_s": cue.fade_out})
            made.append({"id": f"voice_{name}_{i}", "source": "made", "script": SCRIPT, "purpose": cue.purpose,
                         "recipe": recipe, "derived_from": [paths[key].relative_to(C.ROOT).as_posix()],
                         "files": [f"assets/audio/voices/{name}_{i}.ogg"]})
    MANIFEST.write_text(json.dumps({"role": "audio", "entries": sources + made}, indent=2) + "\n", encoding="utf-8", newline="\n")
    import make_cues
    for id_, spec in cue_table().items():
        (CUE_DIR / f"{id_}.tres").write_text(make_cues.tres(id_, spec), encoding="utf-8", newline="\n")
    print(f"{'file':26} {'LUFS':>7} {'truepk':>7} {'sec':>6}")
    for r in rows:
        print(f"{r[0]:26} {r[1]:7.2f} {r[2]:7.2f} {r[3]:6.2f}")
    print(len(rows), "files in", OUT, "from", len(sources), "originals")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
