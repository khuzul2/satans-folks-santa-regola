"""The sound of each melee weapon on a body (P3-D, game-design.md 8.1): one cue per weapon, so that blind a player knows what is in the hand.

Every sound is synthesised here (numpy, fixed seeds, byte-identical reruns) with the helpers of make_combat.py, 48 kHz mono
Ogg Vorbis in assets/audio/weapons/<cue>_<n>.ogg, levelled like the combat set (loudest 400 ms window, true peak under -6 dBFS).

    hit_knife   a quick wet slice and a tick: short, high, no body
    hit_club    a dull thud with a low body and a crack of bone under it: long, low, nothing bright
    hit_axe     a chop: the bite of the edge, then a hollow thunk, a creak as the blade is pulled free
    hit_sword   a clean cut of the blade with a thin steel ring after it
    hit_pole    a haft thump, iron tines punching in, a short wooden rattle

Run: python tools/audio/make_weapon_hits.py   (needs numpy and ffmpeg)
     -> assets/audio/weapons/*.ogg, manifest content_src/assets/manifest/weapon_hits_audio.json, content/audio/cue_hit_*.tres
make_cues.py merges cue_table() so a rerun of it keeps these cues.
"""
from __future__ import annotations

import json
import sys
import zlib
from typing import Callable

import numpy as np

import common as C
import make_combat as MC
import make_library as ML

SR = C.SR
OUT = C.ROOT / "assets" / "audio" / "weapons"
RES = "res://assets/audio/weapons/"
CUE_DIR = C.ROOT / "content" / "audio"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "weapon_hits_audio.json"
SCRIPT = "tools/audio/make_weapon_hits.py"


class Spec:
    def __init__(self, bus: str, volume_db: float, max_distance: float, pitch: float, lufs: float, purpose: str,
                 count: int, build: Callable[[int, np.random.Generator], np.ndarray], max_s: float, fade: float):
        self.bus, self.volume_db, self.max_distance, self.pitch = bus, volume_db, max_distance, pitch
        self.lufs, self.purpose, self.count, self.build, self.max_s, self.fade = lufs, purpose, count, build, max_s, fade


SPECS: dict[str, Spec] = {}


def add(name: str, count: int, build: Callable[[int, np.random.Generator], np.ndarray], purpose: str, lufs: float,
        max_distance: float, pitch: float = 0.05, volume_db: float = 0.0, max_s: float = 1.0, fade: float = 0.12,
        bus: str = "Combat") -> None:
    SPECS[name] = Spec(bus, volume_db, max_distance, pitch, lufs, purpose, count, build, max_s, fade)


nz, bp, lp, hp, norm, mix, thud, click, ring, wet_burst, edecay = (MC.nz, MC.bp, MC.lp, MC.hp, MC.norm, MC.mix, MC.thud, MC.click,
                                                                   MC.ring, MC.wet_burst, MC.edecay)


def _knife(i: int, g: np.random.Generator) -> np.ndarray:
    slice_ = hp(wet_burst(g, 0.06, 1200, 5200), 900)
    tick = click(g, 0.006, 3000, 9000)
    tail = wet_burst(g, 0.09, 400, 1800)
    return mix((norm(slice_), 0.0, 0.0), (norm(tick), 0.004, -6.0), (norm(tail), 0.03, -10.0), (thud(150 + 14 * i, 0.07, 1.3), 0.0, -14.0))


def _club(i: int, g: np.random.Generator) -> np.ndarray:
    body = thud(54 + 5 * i, 0.34, 1.9, 0.11)
    knock = lp(norm(click(g, 0.02, 120, 700)), 800)
    crack = click(g, 0.012, 900, 3200)
    mid = lp(thud(110 + 9 * i, 0.16, 1.5), 400)
    return mix((norm(body), 0.0, 0.0), (norm(knock), 0.0, -3.0), (norm(crack), 0.012, -12.0), (norm(mid), 0.0, -5.0),
               (norm(lp(wet_burst(g, 0.16, 100, 500), 600)), 0.02, -8.0))


def _axe(i: int, g: np.random.Generator) -> np.ndarray:
    bite = hp(click(g, 0.012, 1500, 6500), 1200)
    thunk = thud(88 + 8 * i, 0.2, 1.6, 0.06)
    hollow = bp(nz(g, int(0.5 * SR)), 300, 700) * edecay(int(0.5 * SR), 0.05, 0.002)
    creak_n = int(0.22 * SR)
    t = np.arange(creak_n) / SR
    creak = np.sin(2 * np.pi * np.cumsum(420 - 220 * t / 0.22) / SR) * np.exp(-t / 0.08) * (0.6 + 0.4 * np.sin(2 * np.pi * 55 * t))
    return mix((norm(bite), 0.0, 0.0), (norm(thunk), 0.004, -2.0), (norm(hollow), 0.006, -6.0), (norm(creak), 0.07 + 0.01 * i, -15.0))


def _sword(i: int, g: np.random.Generator) -> np.ndarray:
    cut = bp(wet_burst(g, 0.09, 700, 4200), 700, 4200)
    base = 1250.0 + 90 * i
    ringing = ring([base, base * 2.76, base * 5.4], [0.5, 0.28, 0.12], [0.18, 0.1, 0.05], 0.5)
    return mix((norm(cut), 0.0, 0.0), (norm(ringing), 0.012, -13.0), (thud(120 + 10 * i, 0.1, 1.4), 0.0, -9.0),
               (norm(wet_burst(g, 0.1, 300, 1500)), 0.02, -9.0))


def _pole(i: int, g: np.random.Generator) -> np.ndarray:
    thump = thud(70 + 6 * i, 0.26, 1.7, 0.08)
    punch = hp(click(g, 0.01, 800, 4200), 600)
    rattle = bp(nz(g, int(0.3 * SR)), 500, 1800) * edecay(int(0.3 * SR), 0.03, 0.001) * (np.sin(2 * np.pi * 38 * np.arange(int(0.3 * SR)) / SR) > 0)
    return mix((norm(thump), 0.0, 0.0), (norm(punch), 0.0, -3.0), (norm(rattle), 0.04, -14.0), (norm(wet_burst(g, 0.12, 250, 1600)), 0.01, -8.0))


add("hit_knife", 4, _knife, "A knife into a body: a quick wet slice and a tick", lufs=-19.5, max_distance=34, max_s=0.4)
add("hit_club", 4, _club, "A club into a body: a long low thud with bone under it", lufs=-15.5, max_distance=42, max_s=0.8, fade=0.2)
add("hit_axe", 4, _axe, "A handaxe into a body: the bite, a hollow thunk and a creak as it is pulled free", lufs=-16.5, max_distance=40, max_s=0.6)
add("hit_sword", 4, _sword, "A sword into a body: a clean cut and a thin steel ring", lufs=-18.0, max_distance=40, max_s=0.7, fade=0.2)
add("hit_pole", 4, _pole, "A pitchfork into a body: haft thump, tines punching in, a wooden rattle", lufs=-17.0, max_distance=38, max_s=0.6)


def seed_for(name: str, i: int) -> int:
    return zlib.crc32(f"weapons/{name}/{i}".encode()) & 0x7FFFFFFF


def finish(x: np.ndarray, sp: Spec) -> np.ndarray:
    x = np.nan_to_num(x[:int(sp.max_s * SR)])
    x = x - x.mean() if len(x) else x
    x = ML.fades(x, 0.002, sp.fade)
    return ML.level_shot(x, sp.lufs)


def cue_streams(name: str) -> list[str]:
    return [f"{RES}{name}_{i + 1}.ogg" for i in range(SPECS[name].count)]


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {f"cue_{name}": (cue_streams(name), sp.bus, float(sp.volume_db), float(sp.max_distance), float(sp.pitch)) for name, sp in SPECS.items()}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    entries: list[dict] = []
    rows: list[tuple[str, float, float, float]] = []
    for name, sp in SPECS.items():
        for i in range(sp.count):
            g = C.rng(seed_for(name, i))
            y = finish(sp.build(i, g), sp)
            path = OUT / f"{name}_{i + 1}.ogg"
            C._encode(y, path)
            d = C.decode(path)
            for _ in range(4):
                if C.true_peak_db(d) <= -6.0:
                    break
                y = y * 10 ** (-1.0 / 20)
                C._encode(y, path)
                d = C.decode(path)
            rows.append((f"{name}_{i + 1}", C.momentary_max(d), C.true_peak_db(d), len(d) / C.SR))
            entries.append({"id": f"weapons_{name}_{i + 1}", "source": "made", "script": SCRIPT, "purpose": sp.purpose,
                            "recipe": {"cue": f"cue_{name}", "variant": i + 1, "seed": seed_for(name, i),
                                       "target_momentary_lufs": sp.lufs, "peak_ceiling_dbfs": -6.0,
                                       "encode": "libvorbis q6, 48 kHz mono"},
                            "files": [f"assets/audio/weapons/{name}_{i + 1}.ogg"]})
    MANIFEST.write_text(json.dumps({"role": "gameplay", "entries": entries}, indent=2) + "\n", newline="\n")
    import make_cues
    CUE_DIR.mkdir(parents=True, exist_ok=True)
    for id_, spec in cue_table().items():
        (CUE_DIR / f"{id_}.tres").write_text(make_cues.tres(id_, spec), encoding="utf-8", newline="\n")
    print(f"{'file':26} {'mom.LUFS':>8} {'truepk':>7} {'sec':>5}")
    for r in rows:
        print(f"{r[0]:26} {r[1]:8.2f} {r[2]:7.2f} {r[3]:5.2f}")
    print(len(rows), "files in", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
