"""The sounds of the night ambushes (P2-D, game-design.md 8.8): the tells and the bodies of the four waves.

Every sound is synthesised here (numpy, fixed seeds, byte-identical reruns) with the helpers of make_combat.py, 48 kHz mono
Ogg Vorbis in assets/audio/ambush/<cue>_<n>.ogg, and levelled the way the combat set is (loudest 400 ms window, true peak under -6 dBFS)
but about 6 LU louder than the old villager groan: the first moan of the Struck is heard from 38 m over the beds, which sit near -25 dBFS.

    moan        the Struck: a chorus of low groans (tell of the Struck, their voice in the fight)
    whisper     Red Eyes in the Night: breathy sibilants from the dark
    blink       a pair of eyes that went out and came back elsewhere (short rustle and a low huff)
    wail        the shades: thin cry (pain and death)
    roar        the lesser demon: a low rough growl
    horn        the Brigands: a hunting horn, two calls
    shout       the Brigands: a far shout
    rustle      the Straw Men: dry straw moving where nobody looks
    whip        the Penitents: a scourge on a bare back
    miserere    the Penitents: a chanted Miserere
    sinner      the Penitents: "Sinner!" "Repent!" screamed (the words are in the subtitles)
    lullaby     the Three Sisters: a lullaby in three voices
    dig         the Revived: a spade in earth, three bites
    rise        the Revived: earth giving way, a body coming up

Run: python tools/audio/make_ambush.py [cue ...]   (needs numpy and ffmpeg; with cue names only those are rebuilt)
     -> assets/audio/ambush/*.ogg, manifest content_src/assets/manifest/ambush_audio.json, content/audio/cue_ambush_*.tres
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
OUT = C.ROOT / "assets" / "audio" / "ambush"
RES = "res://assets/audio/ambush/"
CUE_DIR = C.ROOT / "content" / "audio"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "ambush_audio.json"
SCRIPT = "tools/audio/make_ambush.py"


class Spec:
    def __init__(self, bus: str, volume_db: float, max_distance: float, pitch: float, lufs: float, purpose: str,
                 count: int, build: Callable[[int, np.random.Generator], np.ndarray], max_s: float, fade: float):
        self.bus, self.volume_db, self.max_distance, self.pitch = bus, volume_db, max_distance, pitch
        self.lufs, self.purpose, self.count, self.build, self.max_s, self.fade = lufs, purpose, count, build, max_s, fade


SPECS: dict[str, Spec] = {}


def add(name: str, count: int, build: Callable[[int, np.random.Generator], np.ndarray], purpose: str, lufs: float,
        max_distance: float, pitch: float = 0.04, volume_db: float = 0.0, max_s: float = 4.0, fade: float = 0.3,
        bus: str = "Combat") -> None:
    SPECS[name] = Spec(bus, volume_db, max_distance, pitch, lufs, purpose, count, build, max_s, fade)


tt, nz, bp, lp, hp, norm, swell, voice, mix = MC.tt, MC.nz, MC.bp, MC.lp, MC.hp, MC.norm, MC.swell, MC.voice, MC.mix


# ---------------------------------------------------------------- the Struck: a chorus of groans

def _moan(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((2.6 + 0.35 * i) * SR)
    u = np.linspace(0, 1, n)
    t = tt(n)
    out = np.zeros(n)
    for k, (base, det) in enumerate(((118.0, 1.0), (96.0, 1.013), (140.0, 0.987))):
        f0 = base * det * (1.12 - 0.3 * u ** 0.9 + 0.05 * np.sin(2 * np.pi * (4.6 + k * 0.7) * t + k))
        f0 = f0 * (1.0 + 0.08 * (i % 2) * np.sin(2 * np.pi * 0.7 * t))
        amp = swell(n, 0.35 + 0.08 * k, 0.8) * (0.8 + 0.2 * np.sin(2 * np.pi * (5.1 + k) * t + 2 * k))
        vow = [[(520, 110, 1.0), (850, 160, 0.9), (2300, 280, 0.35)], [(380, 100, 1.0), (760, 150, 0.8), (2200, 260, 0.3)]]
        if i % 2:
            vow = vow[::-1]
        y = voice(g, f0, vow, amp, breath=0.45, rough=0.35, jitter=0.04)
        out += y * (1.0, 0.75, 0.6)[k] * np.roll(np.ones(n), 0)
    out = hp(out, 70.0)
    return np.tanh(1.6 * norm(out)) * swell(n, 0.4, 0.5)


add("ambush_moan", 4, _moan, "The Struck moan in the mist: a chorus of three low groans", lufs=-12.0, max_distance=95.0, pitch=0.05, max_s=3.6, fade=0.5)


# ---------------------------------------------------------------- Red Eyes in the Night

def _whisper(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((2.0 + 0.3 * i) * SR)
    u = np.linspace(0, 1, n)
    t = tt(n)
    syl = 0.5 + 0.5 * np.sin(2 * np.pi * (5.0 + 1.3 * i) * t + 3 * np.sin(2 * np.pi * 0.9 * t))
    air = bp(nz(g, n), 1800, 7000) * syl ** 1.5
    body = bp(nz(g, n), 450, 1400) * syl * 0.5
    voiced = voice(g, np.full(n, 180.0 + 30 * i) * (1 + 0.1 * np.sin(2 * np.pi * 0.6 * t)), [[(700, 130, 1.0), (1700, 220, 0.6)]], syl * 0.4, breath=0.0, jitter=0.05)
    return (air + body + 0.25 * voiced) * swell(n, 0.45, 0.8)


add("ambush_whisper", 3, _whisper, "Red Eyes in the Night: whispers from the dark (breathy sibilants)", lufs=-16.0, max_distance=60.0, pitch=0.05, max_s=3.0, fade=0.4)


def _blink(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.55 * SR)
    t = tt(n)
    hiss = bp(nz(g, n), 2500, 9000) * MC.edecay(n, 0.07, 0.003)
    huff = MC.pad(MC.thud(70 + 8 * i, 0.5, drop=2.4, tau=0.12), n)
    sweep = np.sin(2 * np.pi * np.cumsum(900 * np.exp(-t / 0.08)) / SR) * MC.edecay(n, 0.05, 0.002)
    return 0.7 * hiss + 0.9 * huff + 0.25 * sweep


add("ambush_blink", 2, _blink, "A pair of red eyes goes out and comes back elsewhere", lufs=-18.0, max_distance=40.0, pitch=0.05, max_s=0.6, fade=0.05)


def _wail(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.0 + 0.15 * i) * SR)
    u = np.linspace(0, 1, n)
    t = tt(n)
    f0 = (520 - 260 * u ** 0.7) * (1 + 0.04 * np.sin(2 * np.pi * 7 * t)) * (1.0 + 0.1 * i)
    y = voice(g, f0, [[(900, 140, 1.0), (1600, 200, 0.8), (3000, 350, 0.4)], [(500, 120, 1.0), (1100, 160, 0.6), (2500, 300, 0.3)]],
              swell(n, 0.25, 0.7), breath=0.5, rough=0.2, jitter=0.05)
    return lp(y, 3800)


add("ambush_wail", 3, _wail, "A shade cries out (pain and death): a thin wail", lufs=-18.0, max_distance=50.0, pitch=0.06, max_s=1.5, fade=0.2)


def _roar(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.5 + 0.2 * i) * SR)
    u = np.linspace(0, 1, n)
    t = tt(n)
    f0 = (70 - 18 * u) * (1 + 0.05 * np.sin(2 * np.pi * 9 * t))
    y = voice(g, f0, [[(300, 90, 1.0), (700, 140, 0.8), (1800, 260, 0.35)]], swell(n, 0.3, 0.6), breath=0.5, rough=0.7, jitter=0.06)
    grit = bp(nz(g, n), 150, 1200) * swell(n, 0.3, 1.0) * 0.6
    return np.tanh(2.2 * norm(y + grit))


add("ambush_roar", 2, _roar, "The lesser demon: a low rough growl", lufs=-16.0, max_distance=60.0, pitch=0.04, max_s=2.0, fade=0.3)


# ---------------------------------------------------------------- the Brigands

def _horn(i: int, g: np.random.Generator) -> np.ndarray:
    notes = [(196.0, 0.5), (293.7, 1.6)] if i == 0 else [(220.0, 0.4), (220.0, 0.4), (329.6, 1.5)]
    total = sum(d for _, d in notes) + 0.9
    n = int(total * SR)
    out = np.zeros(n)
    at = 0.0
    for f, d in notes:
        m = int((d + 0.5) * SR)
        t = tt(m)
        env = np.minimum(t / 0.06, 1.0) * np.exp(-np.maximum(t - d, 0.0) / 0.25) * np.minimum(1.0, 1.0 + 0.25 * np.sin(2 * np.pi * 5.2 * t))
        fr = f * (1 + 0.006 * np.sin(2 * np.pi * 5.0 * t)) * (1 - 0.03 * np.exp(-t / 0.05))
        ph = np.cumsum(fr) / SR
        y = sum(np.sin(2 * np.pi * ph * (h + 1)) * a for h, a in enumerate((1.0, 0.8, 0.9, 0.5, 0.45, 0.25, 0.18, 0.1)))
        y = lp(y * env, 2200) + 0.05 * bp(nz(g, m), 600, 2500) * env
        s = int(at * SR)
        out[s:s + m] += y
        at += d
    echo = np.zeros(n)
    for dly, gain in ((0.34, 0.45), (0.71, 0.3), (1.2, 0.18)):
        k = int(dly * SR)
        echo[k:] += lp(out, 1600)[:n - k] * gain
    return out + echo


add("ambush_horn", 2, _horn, "The Brigands' hunting horn (two calls, an echo off the valley)", lufs=-15.0, max_distance=140.0, pitch=0.02, max_s=4.0, fade=0.6)


def _shout(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((0.7 + 0.1 * i) * SR)
    u = np.linspace(0, 1, n)
    f0 = (120 + 70 * np.sin(np.pi * np.minimum(u * 1.3, 1.0)) - 25 * u) * (1.0 + 0.1 * i)
    y = voice(g, f0, [[(700, 130, 1.0), (1150, 190, 0.8), (2600, 320, 0.35)], [(500, 120, 1.0), (900, 160, 0.7), (2400, 300, 0.3)]],
              swell(n, 0.3, 0.55), breath=0.25, rough=0.3, jitter=0.03)
    return np.tanh(2.0 * norm(y)) * swell(n, 0.3, 0.55)


add("ambush_shout", 3, _shout, "A brigand shouts to another across the dark", lufs=-17.0, max_distance=110.0, pitch=0.05, max_s=1.0, fade=0.15)


# ---------------------------------------------------------------- the Revived

def _dig(i: int, g: np.random.Generator) -> np.ndarray:
    parts: list[tuple[np.ndarray, float, float]] = []
    for k in range(3):
        at = 0.0 + k * (0.85 + 0.1 * i)
        crunch = bp(nz(g, int(0.5 * SR)), 300, 3200) * MC.edecay(int(0.5 * SR), 0.09, 0.004)
        thunk = MC.thud(110 + 15 * k, 0.35, drop=2.0, tau=0.07)
        scrape = bp(nz(g, int(0.45 * SR)), 1200, 5000) * swell(int(0.45 * SR), 0.5, 1.5) * 0.35
        parts += [(crunch, at, 0.0), (thunk, at, 0.0), (scrape, at + 0.18, -3.0)]
        # the earth thrown aside
        parts.append((bp(nz(g, int(0.4 * SR)), 500, 2500) * MC.edecay(int(0.4 * SR), 0.12, 0.01), at + 0.4, -6.0))
    return mix(*parts)


add("ambush_dig", 3, _dig, "A spade biting earth three times, soil thrown aside (the Revived tell)", lufs=-15.0, max_distance=70.0, pitch=0.05, max_s=3.4, fade=0.2)


def _rise(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.7 + 0.15 * i) * SR)
    u = np.linspace(0, 1, n)
    rumble = lp(nz(g, n), 180) * swell(n, 0.45, 1.2) * 3.0
    crack = bp(nz(g, n), 250, 2600) * (np.abs(nz(g, n)) > 2.4) * swell(n, 0.5, 0.6) * 2.0
    crumble = bp(nz(g, n), 700, 4500) * swell(n, 0.6, 1.0) * 0.5 * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * tt(n)))
    breath = bp(nz(g, n), 200, 1200) * np.clip(u - 0.55, 0, 1) * 0.9
    return rumble + crack + crumble + breath


add("ambush_rise", 3, _rise, "Earth giving way: one of the Revived comes up out of the ground", lufs=-15.0, max_distance=60.0, pitch=0.05, max_s=2.2, fade=0.35)


# ---------------------------------------------------------------- P3-F: the Straw Men, the Penitents, the Three Sisters

def _rustle(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((0.9 + 0.2 * i) * SR)
    t = tt(n)
    crackle = bp(nz(g, n), 1500, 7500) * (np.abs(nz(g, n)) > 1.7) * 2.5
    dry = bp(nz(g, n), 700, 4200) * (0.35 + 0.65 * np.abs(np.sin(2 * np.pi * (7.0 + 2 * i) * t))) * 0.6
    return (crackle + dry) * swell(n, 0.4, 0.7)


add("ambush_rustle", 2, _rustle, "Dry straw rustling: a straw man moving where nobody looks", lufs=-18.0, max_distance=40.0, pitch=0.06, max_s=1.2, fade=0.15)


def _whip(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.7 * SR)
    t = tt(n)
    lash = MC.whoosh(g, 0.22, 600 + 200 * i, 3800, peak=0.7)
    crack = hp(nz(g, int(0.12 * SR)), 2500) * MC.edecay(int(0.12 * SR), 0.012, 0.0005) * 2.5
    flesh = MC.thud(95 + 10 * i, 0.3, drop=1.6, tau=0.07) * 0.8
    tail = bp(nz(g, n), 800, 5000) * MC.edecay(n, 0.09, 0.002) * 0.25
    return MC.mix((lash, 0.0, -2.0), (crack, 0.2, 0.0), (flesh, 0.21, -4.0), (tail, 0.2, 0.0))


add("ambush_whip", 3, _whip, "A penitent's scourge: the lash, the crack and the blow on a bare back", lufs=-16.0, max_distance=80.0, pitch=0.05, max_s=0.9, fade=0.1)


def _miserere(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((4.2 + 0.3 * i) * SR)
    t = tt(n)
    base = (110.0, 130.8, 164.8)[i % 3]
    out = np.zeros(n)
    vows = [[(450, 100, 1.0), (800, 140, 0.8), (2400, 260, 0.25)], [(650, 110, 1.0), (1100, 150, 0.7), (2500, 260, 0.2)]]
    for k, ratio in enumerate((1.0, 1.2, 1.5, 2.0)):
        f0 = base * ratio * (1.0 + 0.006 * np.sin(2 * np.pi * (4.4 + 0.5 * k) * t + k)) * (1.0 + 0.02 * (swell(n, 0.5, 1.0) - 0.5))
        amp = swell(n, 0.5 + 0.06 * k, 0.6) * (0.85 + 0.15 * np.sin(2 * np.pi * (0.5 + 0.1 * k) * t))
        out += voice(g, f0, vows if k % 2 else vows[::-1], amp, breath=0.25, rough=0.1, jitter=0.03) * (1.0, 0.8, 0.7, 0.5)[k]
    out = lp(hp(out, 80.0), 3200)
    echo = np.zeros(n)
    for dly, gain in ((0.28, 0.4), (0.6, 0.25), (1.1, 0.15)):
        k = int(dly * SR)
        echo[k:] += out[:n - k] * gain
    return out + echo


add("ambush_miserere", 3, _miserere, "The Penitents' chant: a chorus of low voices intoning in a minor mode, with the echo of a stone church", lufs=-15.0, max_distance=90.0, pitch=0.03, max_s=5.0, fade=0.6)


def _sinner(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((0.85 + 0.12 * i) * SR)
    u = np.linspace(0, 1, n)
    f0 = (260 + 160 * np.sin(np.pi * np.minimum(u * 1.4, 1.0)) - 60 * u) * (1.0 + 0.12 * i)
    y = voice(g, f0, [[(350, 90, 1.0), (2300, 250, 0.7), (3000, 300, 0.4)], [(550, 110, 1.0), (1850, 220, 0.8), (2800, 300, 0.4)]],
              swell(n, 0.3, 0.5), breath=0.35, rough=0.4, jitter=0.05)
    return np.tanh(2.4 * norm(y)) * swell(n, 0.3, 0.5)


add("ambush_sinner", 3, _sinner, "A penitent screams at the sinner (Sinner! Repent!): a shrill, cracked shout", lufs=-15.0, max_distance=100.0, pitch=0.06, max_s=1.2, fade=0.12)


def _lullaby(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((5.2 + 0.2 * i) * SR)
    t = tt(n)
    root = (196.0, 220.0, 246.9)[i % 3]
    # three voices a fourth, a fifth and an octave apart singing the same slow falling tune, a little out of time with each other
    tune = [1.0, 1.0, 1.5, 1.5, 1.33, 1.33, 1.5, 1.2]
    out = np.zeros(n)
    vow = [[(320, 80, 1.0), (800, 120, 0.5), (2500, 250, 0.2)], [(400, 90, 1.0), (1000, 130, 0.5), (2600, 250, 0.2)]]
    for k, (mul, lag) in enumerate(((1.0, 0.0), (1.25, 0.11), (2.0, 0.23))):
        idx = np.clip(((t - lag) / (n / SR - 0.3) * len(tune)).astype(int), 0, len(tune) - 1)
        f0 = root * mul * np.array(tune)[idx]
        f0 = lp(f0, 6.0, 1) * (1.0 + 0.008 * np.sin(2 * np.pi * (5.2 + k) * t))
        amp = swell(n, 0.5, 0.5) * (0.7 + 0.3 * np.abs(np.sin(2 * np.pi * (0.9 + 0.1 * k) * t)))
        out += voice(g, f0, vow, amp, breath=0.3, rough=0.0, jitter=0.02) * (1.0, 0.85, 0.7)[k]
    return lp(out, 3600)


add("ambush_lullaby", 3, _lullaby, "The Three Sisters' lullaby: three thin voices singing one slow tune, never quite together", lufs=-16.0, max_distance=80.0, pitch=0.02, max_s=5.6, fade=0.7)


# ---------------------------------------------------------------- building

def seed_for(name: str, i: int) -> int:
    return zlib.crc32(f"ambush/{name}/{i}".encode()) & 0x7FFFFFFF


def finish(x: np.ndarray, sp: Spec) -> np.ndarray:
    x = np.nan_to_num(x[:int(sp.max_s * SR)])
    x = x - x.mean() if len(x) else x
    x = ML.fades(x, 0.004, sp.fade)
    return ML.level_shot(x, sp.lufs)


def cue_streams(name: str) -> list[str]:
    return [f"{RES}{name}_{i + 1}.ogg" for i in range(SPECS[name].count)]


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {f"cue_{name}": (cue_streams(name), sp.bus, float(sp.volume_db), float(sp.max_distance), float(sp.pitch)) for name, sp in SPECS.items()}


def main(only: list[str] | None = None) -> int:
    """`only`: build just these cues and keep the manifest entries and cue files of the others as they are."""
    OUT.mkdir(parents=True, exist_ok=True)
    entries: list[dict] = []
    rows: list[tuple[str, float, float, float]] = []
    if only:
        for old in json.loads(MANIFEST.read_text(encoding="utf-8"))["entries"]:
            if old["recipe"]["cue"][len("cue_"):] not in only:
                entries.append(old)
    for name, sp in SPECS.items():
        if only and name not in only:
            continue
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
            entries.append({"id": f"ambush_{name}_{i + 1}", "source": "made", "script": SCRIPT, "purpose": sp.purpose,
                            "recipe": {"cue": f"cue_{name}", "variant": i + 1, "seed": seed_for(name, i),
                                       "target_momentary_lufs": sp.lufs, "peak_ceiling_dbfs": -6.0,
                                       "encode": "libvorbis q6, 48 kHz mono"},
                            "files": [f"assets/audio/ambush/{name}_{i + 1}.ogg"]})
    MANIFEST.write_text(json.dumps({"role": "gameplay", "entries": entries}, indent=2) + "\n", newline="\n")
    import make_cues
    CUE_DIR.mkdir(parents=True, exist_ok=True)
    for id_, spec in cue_table().items():
        if only and id_[len("cue_"):] not in only:
            continue
        (CUE_DIR / f"{id_}.tres").write_text(make_cues.tres(id_, spec), encoding="utf-8", newline="\n")
    print(f"{'file':26} {'mom.LUFS':>8} {'truepk':>7} {'sec':>5}")
    for r in rows:
        print(f"{r[0]:26} {r[1]:8.2f} {r[2]:7.2f} {r[3]:5.2f}")
    print(len(rows), "files in", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or None))
