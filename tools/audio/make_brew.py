"""The sounds of the bench (CR-2, game-design.md 9.1): stone, coals, breath, liquid, glass. All synthesised here (numpy, fixed
seeds, byte-identical reruns) with the helpers of make_combat.py and common.py; 48 kHz mono Ogg Vorbis in assets/audio/brew/.

One-shots are levelled like the weapon sounds, the four loops are exactly periodic.

Run: python tools/audio/make_brew.py   (needs numpy and ffmpeg)
     -> assets/audio/brew/*.ogg, manifest content_src/assets/manifest/brew_audio.json, content/audio/cue_brew_*.tres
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
OUT = C.ROOT / "assets" / "audio" / "brew"
RES = "res://assets/audio/brew/"
CUE_DIR = C.ROOT / "content" / "audio"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "brew_audio.json"
SCRIPT = "tools/audio/make_brew.py"
LOOP_S = 4.0

nz, bp, lp, hp, norm, mix, thud, click, ring, edecay = (MC.nz, MC.bp, MC.lp, MC.hp, MC.norm, MC.mix, MC.thud, MC.click,
                                                        MC.ring, MC.edecay)


def _grains(g: np.random.Generator, dur: float, count: int, lo: float, hi: float, tau: float) -> np.ndarray:
    n = int(dur * SR)
    out = np.zeros(n)
    for _ in range(count):
        s = int(g.uniform(0.0, 0.8) * n)
        k = click(g, tau, lo, hi) * g.uniform(0.3, 1.0)
        out[s:s + len(k)] += k[:n - s]
    return out


def _scrape(g: np.random.Generator, i: int, coarse: bool) -> np.ndarray:
    n = int(0.34 * SR)
    swell = np.sin(np.pi * np.arange(n) / n) ** 1.5
    stone = bp(nz(g, n), 350 if coarse else 700, 2600 if coarse else 4200) * swell
    grit = _grains(g, 0.34, 46 if coarse else 90, 900 if coarse else 2500, 5000 if coarse else 8000, 0.008 if coarse else 0.003)
    return mix((norm(stone), 0.0, -3.0 if coarse else -6.0), (norm(grit), 0.0, -2.0 if coarse else -9.0))


def _knock(i: int, g: np.random.Generator) -> np.ndarray:
    return mix((norm(thud(170 + 16 * i, 0.09, 1.4)), 0.0, 0.0), (norm(click(g, 0.008, 900, 3600)), 0.0, -5.0),
               (norm(_grains(g, 0.12, 18, 1200, 6000, 0.004)), 0.008, -11.0))


def _boil_over(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(1.1 * SR)
    hiss = hp(nz(g, n), 2600) * edecay(n, 0.35, 0.03)
    spit = _grains(g, 1.1, 60, 1500, 7000, 0.006) * edecay(n, 0.5, 0.01)
    return mix((norm(hiss), 0.0, 0.0), (norm(spit), 0.02, -6.0))


def _glass(i: int, g: np.random.Generator) -> np.ndarray:
    base = 2100.0 + 180 * i
    return mix((norm(ring([base, base * 1.53, base * 2.31], [0.6, 0.3, 0.12], [0.14, 0.09, 0.05], 0.4)), 0.0, 0.0),
               (norm(click(g, 0.004, 3000, 9000)), 0.0, -8.0))


def _cork(i: int, g: np.random.Generator) -> np.ndarray:
    return mix((norm(thud(320 + 30 * i, 0.06, 1.8)), 0.0, 0.0), (norm(click(g, 0.012, 500, 2200)), 0.004, -6.0))


def _leaf(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.45 * SR)
    rustle = bp(nz(g, n), 1800, 7000) * np.sin(np.pi * np.arange(n) / n) ** 2
    return mix((norm(rustle), 0.0, 0.0), (norm(_grains(g, 0.45, 30, 2500, 8000, 0.004)), 0.0, -8.0))


def _coals_loop(g: np.random.Generator, n: int) -> np.ndarray:
    bed = C.shaped_noise(g, n, C.band(60, 420)) * (0.6 + 0.4 * C.slow_mod(g, n, 0.25, 3.0))
    starts = g.integers(0, n, 46)
    crackle = C.place_events(n, starts, lambda: click(g, 0.006, 1400, 7000), g.uniform(0.1, 1.0, len(starts)) ** 2)
    return norm(bed) * 0.22 + norm(crackle) * 0.8


def _blow_loop(g: np.random.Generator, n: int) -> np.ndarray:
    t = np.arange(n) / SR
    breath = 0.55 + 0.45 * np.sin(2 * np.pi * t * 3 / LOOP_S) ** 2
    air = C.shaped_noise(g, n, C.band(300, 1800, 12.0)) * breath
    roar = C.shaped_noise(g, n, C.band(80, 600)) * breath
    return norm(air) * 0.7 + norm(roar) * 0.5


def _bubble(f: float, dur: float) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    return np.sin(2 * np.pi * np.cumsum(f * (1.0 + 1.4 * t / dur)) / SR) * np.sin(np.pi * t / dur) ** 2


def _simmer_loop(g: np.random.Generator, n: int) -> np.ndarray:
    starts = g.integers(0, n, 90)
    bubbles = C.place_events(n, starts, lambda: _bubble(g.uniform(220, 620), g.uniform(0.02, 0.07)), g.uniform(0.15, 1.0, len(starts)))
    hiss = C.shaped_noise(g, n, C.band(1800, 6000)) * (0.6 + 0.4 * C.slow_mod(g, n, 0.5, 5.0))
    return norm(bubbles) * 0.85 + norm(hiss) * 0.12


def _pour_loop(g: np.random.Generator, n: int) -> np.ndarray:
    stream = C.shaped_noise(g, n, C.band(500, 3200, 18.0)) * (0.55 + 0.45 * C.slow_mod(g, n, 4.0, 18.0))
    starts = g.integers(0, n, 130)
    drops = C.place_events(n, starts, lambda: _bubble(g.uniform(600, 1900), g.uniform(0.008, 0.025)), g.uniform(0.1, 1.0, len(starts)))
    return norm(stream) * 0.35 + norm(drops) * 0.65


class Spec:
    def __init__(self, count: int, build: Callable, purpose: str, lufs: float, max_distance: float, pitch: float, loop: bool):
        self.count, self.build, self.purpose, self.lufs = count, build, purpose, lufs
        self.max_distance, self.pitch, self.loop = max_distance, pitch, loop


SPECS: dict[str, Spec] = {
    "brew_grind": Spec(4, lambda i, g: _scrape(g, i, True), "The pestle round the mortar, coarse grist", -21.0, 12.0, 0.08, False),
    "brew_grind_fine": Spec(4, lambda i, g: _scrape(g, i, False), "The pestle round the mortar, nearly fine", -23.0, 12.0, 0.06, False),
    "brew_knock": Spec(4, _knock, "The pestle comes down", -21.0, 14.0, 0.06, False),
    "brew_boil_over": Spec(2, _boil_over, "The pan boils over onto the coals", -19.0, 16.0, 0.05, False),
    "brew_glass": Spec(3, _glass, "A vial set down", -25.0, 10.0, 0.04, False),
    "brew_cork": Spec(2, _cork, "A cork or a lid pressed home", -23.0, 10.0, 0.04, False),
    "brew_leaf": Spec(2, _leaf, "A leaf of paper taken up", -25.0, 8.0, 0.06, False),
    "brew_coals": Spec(1, _coals_loop, "Coals in the dish (loop)", -32.0, 9.0, 0.0, True),
    "brew_blow": Spec(1, _blow_loop, "Breath on the coals (loop)", -28.0, 9.0, 0.0, True),
    "brew_simmer": Spec(1, _simmer_loop, "What is in the pan simmers (loop)", -27.0, 9.0, 0.0, True),
    "brew_pour": Spec(1, _pour_loop, "A thin stream into glass or clay (loop)", -27.0, 9.0, 0.0, True),
}


def seed_for(name: str, i: int) -> int:
    return zlib.crc32(f"brew/{name}/{i}".encode()) & 0x7FFFFFFF


def cue_streams(name: str) -> list[str]:
    return [f"{RES}{name}_{i + 1}.ogg" for i in range(SPECS[name].count)]


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {f"cue_{name}": (cue_streams(name), "World", 0.0, float(sp.max_distance), float(sp.pitch)) for name, sp in SPECS.items()}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    entries: list[dict] = []
    for name, sp in SPECS.items():
        for i in range(sp.count):
            g = C.rng(seed_for(name, i))
            if sp.loop:
                y = sp.build(g, int(LOOP_S * SR))
                y = y * 10 ** ((sp.lufs - C.lufs(y)) / 20)
                y = C.soft_limit(y, -7.0)
            else:
                y = np.nan_to_num(sp.build(i, g))
                y = ML.level_shot(ML.fades(y - y.mean(), 0.002, 0.05), sp.lufs)
            path = OUT / f"{name}_{i + 1}.ogg"
            C._encode(y, path)
            d = C.decode(path)
            for _ in range(4):
                if C.true_peak_db(d) <= -6.0:
                    break
                y = y * 10 ** (-1.0 / 20)
                C._encode(y, path)
                d = C.decode(path)
            print(f"{name}_{i + 1:<2} {C.momentary_max(d):7.2f} LUFS {C.true_peak_db(d):7.2f} dBTP {len(d) / SR:5.2f} s")
            entries.append({"id": f"{name}_{i + 1}", "source": "made", "script": SCRIPT, "purpose": sp.purpose,
                            "recipe": {"cue": f"cue_{name}", "variant": i + 1, "seed": seed_for(name, i), "target_lufs": sp.lufs,
                                       "loop": sp.loop, "peak_ceiling_dbfs": -6.0, "encode": "libvorbis q6, 48 kHz mono"},
                            "files": [f"assets/audio/brew/{name}_{i + 1}.ogg"]})
    MANIFEST.write_text(json.dumps({"role": "gameplay", "entries": entries}, indent=2) + "\n", newline="\n")
    import make_cues
    for id_, spec in cue_table().items():
        (CUE_DIR / f"{id_}.tres").write_text(make_cues.tres(id_, spec), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
