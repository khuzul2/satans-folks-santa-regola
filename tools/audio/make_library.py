"""Derive the placed M1 sounds from the library originals (art-direction.md 11, content_src/assets/audio_selection_m1.md).

Reads the untouched originals fetched by tools/import/fetch_assets.py into assets/library/<pack>/..., writes
48 kHz mono Ogg Vorbis derivatives to assets/audio/library/<id>.ogg and records each as a `made` entry in
content_src/assets/manifest/audio.json that names its library source files.

  beds    (loop = True): trimmed, cross-faded into a seamless loop, integrated -30 LUFS
  shots   : leading silence trimmed, fades, loudest 400 ms window levelled to a target, soft-limited so the true peak stays <= -6 dBFS
  slices  : calls cut out of a longer recording by energy (crow, raven, dog)

Run: python tools/audio/make_library.py   (needs numpy, ffmpeg; run tools/import/fetch_assets.py first)
"""
from __future__ import annotations

import json
import subprocess
import sys

import numpy as np

import common as C

LIB = C.ROOT / "assets" / "library"
OUT = C.ROOT / "assets" / "audio" / "library"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "audio.json"
SCRIPT = "tools/audio/make_library.py"
S = "sound_effects/"
AUL = "auldhame"
KIM = "kenney-impact-sounds"
KRA = "kenney-rpg-audio"
R100 = "rubberduck-100-sfx-2"
R80 = "rubberduck-80-rpg-sfx"
PXB = "pixelboy-western-fps-2d"
OWL = "owlishmedia-sound-effects"


def amb(name: str, ext: str = "mp3") -> tuple[str, str]:
    return AUL, f"{S}ambience/{AUL}/recorded_sfx-ambience_{AUL}_{name}_ambient.{ext}"


def mech(name: str) -> tuple[str, str]:
    return AUL, f"{S}mechanisms/{AUL}/recorded_sfx-mechanism_{AUL}_{name}_oneshot.mp3"


def crea(name: str) -> tuple[str, str]:
    return AUL, f"{S}creatures/{AUL}/recorded_sfx-creature_{AUL}_{name}_oneshot.mp3"


def kdoor(name: str) -> tuple[str, str]:
    return KRA, f"{S}mechanisms/{KRA}/recorded_sfx-mechanism_{KRA}_{name}_oneshot.ogg"


def kstep(kind: str, i: int) -> tuple[str, str]:
    return KIM, f"{S}footsteps/{KIM}/recorded_sfx-footstep_{KIM}_footstep-{kind}-00{i}_oneshot.ogg"


def wet(i: int) -> tuple[str, str]:
    return R100, f"{S}footsteps/{R100}/recorded_sfx-footstep_{R100}_footstep-wet-0{i}_oneshot.ogg"


def lockfx(i: int) -> tuple[str, str]:
    return R80, f"{S}foley/{R80}/recorded_sfx-foley_{R80}_lock-0{i}_oneshot.ogg"


def raven(i: int) -> tuple[str, str]:
    return PXB, f"{S}creatures/{PXB}/recorded_sfx-creature_{PXB}_raven-{i}_oneshot.ogg"


CRICKETS = (OWL, f"{S}ambience/{OWL}/recorded_sfx-ambience_{OWL}_night-crickets-ambience-on-rural-property_ambient.ogg")

# ---- beds: id -> (source, start_s, length_s, crossfade_s, purpose)
BEDS = {
    "bed_forest_day": (amb("forest-1"), 0.0, 39.6, 3.0, "Daytime forest bed (main)."),
    "bed_forest_quiet": (amb("forest-2"), 0.0, 60.0, 4.0, "Quieter forest bed, second layer for day and dusk."),
    "bed_outdoor_day": (amb("outdoor-2"), 0.0, 60.0, 4.0, "Windier outdoor bed for open ground, day."),
    "bed_outdoor_dusk": (amb("outdoor-1"), 0.0, 35.9, 3.0, "Calm outdoor bed for dusk."),
    "bed_night_crickets": (CRICKETS, 4.0, 60.0, 4.0, "Night crickets on a rural property."),
    "bed_storm": (amb("storm-2"), 0.0, 45.3, 4.0, "Storm wind layer, for bad weather."),
    "bed_birds_day": (crea("bird-in-tree"), 0.0, 45.0, 4.0, "Birds in a tree, daytime sparse layer."),
}
BED_LUFS = -30.0

# ---- one-shots: id -> (source, target_momentary_lufs, max_seconds, fade_out_s, purpose)
SHOTS: dict[str, tuple[tuple[str, str], float, float, float, str]] = {}


def shot(id_: str, src: tuple[str, str], lufs: float, max_s: float, fade: float, purpose: str) -> None:
    SHOTS[id_] = (src, lufs, max_s, fade, purpose)


for i in range(1, 4):
    shot(f"step_mud_{i}", wet(i), -23.0, 1.0, 0.02, "Footstep on mud (wet).")
for kind, name in (("grass", "grass"), ("concrete", "stone"), ("wood", "wood"), ("snow", "snow")):
    for i in range(5):
        shot(f"step_{name}_{i + 1}", kstep(kind, i), -23.0, 1.0, 0.03, f"Footstep on {name}.")
for i, n in enumerate(("open-1", "open-2"), 1):
    shot(f"door_open_{i}", kdoor(f"door-{n}"), -21.0, 2.0, 0.05, "Door opening (plain).")
shot("door_open_3", mech("door-1"), -21.0, 3.0, 0.15, "Door opening, older recording.")
shot("door_open_4", mech("door-2"), -21.0, 3.0, 0.15, "Door opening, older recording.")
for i in range(1, 5):
    shot(f"door_close_{i}", kdoor(f"door-close-{i}"), -21.0, 1.5, 0.04, "Door closing.")
shot("door_creaky", mech("door-creaky"), -22.0, 3.0, 0.2, "Creaking door: inn, cottages.")
shot("door_heavy", mech("door-heavy"), -21.0, 4.0, 0.3, "Heavy door: church, rectory.")
shot("door_locked", mech("door-locked"), -22.0, 1.5, 0.05, "Locked door rattled.")
shot("gate_cemetery", mech("gate-cemetery"), -21.0, 4.0, 0.3, "Cemetery gate.")
shot("gate_hall", mech("gate-hall"), -21.0, 4.5, 0.3, "Hall gate.")
shot("trapdoor", mech("trapdoor"), -21.0, 3.5, 0.6, "Trapdoor lifted (first 3.5 s).")
shot("trapdoor_latch", mech("trapdoor-latch"), -22.0, 1.5, 0.08, "Trapdoor latch.")
shot("keys", mech("keys"), -23.0, 1.2, 0.08, "Key ring.")
shot("lock_break", mech("lock-break"), -21.0, 1.6, 0.1, "Lock pick snaps.")
shot("chain_unlock", mech("chain-unlock"), -22.0, 4.5, 0.5, "Chain unlocking (first 4.5 s).")
for i in range(1, 4):
    shot(f"lock_pick_{i}", lockfx(i), -22.0, 0.8, 0.04, "Small lock opening, the lockpick cue.")

# ---- slices out of longer recordings: id prefix -> (source, count, target, purpose)
# prefix -> (source, windows in seconds or None for automatic detection, target, purpose); window edges snap
# to the quietest 10 ms within 0.12 s, the windows were picked from the envelope listing (nobody has listened)
SLICES = {
    "crow": (crea("crow"), None, -24.0, "A single crow call."),
    "raven": (raven(1), [(0.7, 2.2), (2.3, 3.05), (6.3, 7.3)], -24.0, "A raven call."),
    "dog": (crea("dog"), [(0.95, 2.1), (2.1, 3.3), (3.3, 4.5)], -22.0, "A dog barking."),
}


def read(src: tuple[str, str]) -> np.ndarray:
    return C.decode(LIB / src[0] / src[1])


def write(id_: str, x: np.ndarray) -> np.ndarray:
    path = OUT / f"{id_}.ogg"
    C._encode(x, path)
    return C.decode(path)


def trim_lead(x: np.ndarray, floor_db: float = -45.0) -> np.ndarray:
    a = np.abs(x)
    ref = a.max()
    idx = np.nonzero(a > ref * 10 ** (floor_db / 20))[0]
    s = max(int(idx[0]) - int(0.004 * C.SR), 0) if len(idx) else 0
    return x[s:]


def fades(x: np.ndarray, fade_in: float, fade_out: float) -> np.ndarray:
    x = x.copy()
    n_in, n_out = int(fade_in * C.SR), min(int(fade_out * C.SR), len(x))
    if n_in:
        x[:n_in] *= np.linspace(0, 1, n_in)
    if n_out:
        x[-n_out:] *= np.linspace(1, 0, n_out) ** 1.5
    return x


def level_shot(x: np.ndarray, target: float) -> np.ndarray:
    gain = target - C.momentary_max(x)
    y = C.soft_limit(x * 10 ** (gain / 20), -8.0)
    return y


def make_loop(x: np.ndarray, start: float, length: float, xf: float) -> np.ndarray:
    s = int(start * C.SR)
    seg = x[s:s + int(length * C.SR)]
    n = int(xf * C.SR)
    t = np.linspace(0, np.pi / 2, n)
    out = seg[:len(seg) - n].copy()
    out[:n] = seg[:n] * np.sin(t) + seg[len(seg) - n:] * np.cos(t)
    return out - out.mean()


def level_loop(x: np.ndarray, target: float) -> np.ndarray:
    for _ in range(3):
        g = 10 ** ((target - C.lufs(x)) / 20)
        x = x * g
        pk = np.max(np.abs(x))
        if pk > 10 ** (-8.0 / 20):
            x = C.soft_limit(x, -8.0)
    return x


def find_calls(x: np.ndarray, n: int, min_s: float = 0.2, max_s: float = 3.5) -> list[tuple[int, int]]:
    hop = int(0.01 * C.SR)
    e = np.sqrt(np.convolve(x * x, np.ones(hop) / hop, mode="same"))[::hop]
    db = 20 * np.log10(e + 1e-9)
    on = db > db.max() - 24
    regs: list[list[int]] = []
    for i, v in enumerate(on):
        if v:
            if regs and i - regs[-1][1] <= 25:
                regs[-1][1] = i
            else:
                regs.append([i, i])
    regs = [r for r in regs if min_s <= (r[1] - r[0]) * 0.01 <= max_s]
    regs.sort(key=lambda r: -np.sum(e[r[0]:r[1] + 1] ** 2))
    pick = sorted(regs[:n])
    return [(max(r[0] * hop - int(0.03 * C.SR), 0), min((r[1] + 15) * hop, len(x))) for r in pick]


def snap(x: np.ndarray, t: float) -> int:
    hop = int(0.01 * C.SR)
    c = int(t * C.SR)
    lo, hi = max(c - int(0.12 * C.SR), 0), min(c + int(0.12 * C.SR), len(x) - hop)
    best, bi = 1e9, c
    for i in range(lo, hi, hop // 2):
        v = float(np.sum(x[i:i + hop] ** 2))
        if v < best:
            best, bi = v, i
    return bi


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    entries: list[dict] = []
    table: list[tuple[str, float, float, float]] = []

    def rec(id_: str, srcs: list[tuple[str, str]], recipe: dict, purpose: str, y: np.ndarray, loop: bool) -> None:
        d = write(id_, y)
        for _ in range(4):          # true peak after encoding must stay <= -6 dBFS
            if C.true_peak_db(d) <= -6.0:
                break
            y = y * 10 ** (-1.0 / 20)
            d = write(id_, y)
        lu = C.lufs(d) if loop else C.momentary_max(d)
        table.append((id_, lu, C.true_peak_db(d), len(d) / C.SR))
        entries.append({"id": id_, "source": "made", "script": SCRIPT, "purpose": purpose,
                        "derived_from": [f"{p}:{r}" for p, r in srcs],
                        "recipe": dict(recipe, encode="libvorbis q6, 48 kHz mono")})

    for id_, (src, start, length, xf, purpose) in BEDS.items():
        x = read(src)
        y = level_loop(make_loop(x, start, min(length, len(x) / C.SR - start), xf), BED_LUFS)
        rec(id_, [src], {"loop": True, "start_s": start, "length_s": round(len(y) / C.SR + xf, 2),
                         "crossfade_s": xf, "target_lufs": BED_LUFS}, purpose, y, True)

    for id_, (src, target, max_s, fade, purpose) in SHOTS.items():
        x = trim_lead(read(src))[:int(max_s * C.SR)]
        y = level_shot(fades(x, 0.002, fade), target)
        rec(id_, [src], {"loop": False, "max_s": max_s, "fade_out_s": fade, "target_momentary_lufs": target},
            purpose, y, False)

    for prefix, (src, wins, target, purpose) in SLICES.items():
        x = read(src)
        spans = find_calls(x, 4) if wins is None else [(snap(x, w0), snap(x, w1)) for w0, w1 in wins]
        for k, (a, b) in enumerate(spans, 1):
            seg = fades(x[a:b], 0.004, 0.12)
            id_ = f"{prefix}_{k}"
            rec(id_, [src], {"loop": False, "slice_s": [round(a / C.SR, 2), round(b / C.SR, 2)],
                             "target_momentary_lufs": target}, purpose, level_shot(seg, target), False)

    # ---- manifest: keep everything that is not one of our derivatives
    data = json.loads(MANIFEST.read_text())
    if isinstance(data, list):
        data = {"role": "audio", "entries": data}
    keep = [e for e in data["entries"] if e.get("script") != SCRIPT]
    data["entries"] = keep + sorted(entries, key=lambda e: e["id"])
    MANIFEST.write_text(json.dumps(data, indent=2) + "\n")

    print(f"{'id':22} {'LUFS':>7} {'truepk':>7} {'sec':>6}")
    for id_, lu, tp, sec in table:
        print(f"{id_:22} {lu:7.2f} {tp:7.2f} {sec:6.2f}")
    print(len(table), "files in", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
