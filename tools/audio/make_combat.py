"""The combat sound set (M2-14, art-direction.md 11, game-design.md 8.1, 8.5).

Every hit, swing, breath and beast cry of a fight, as 48 kHz mono Ogg Vorbis in assets/audio/combat/<cue>_<n>.ogg.
Two kinds of source, both deterministic (fixed seeds, byte-identical reruns):
  library   recorded CC0 originals (kenney-impact-sounds, kenney-rpg-audio, owlishmedia, pixelboy) fetched into
            assets/library by tools/import/fetch_assets.py: trimmed, layered, levelled, lightly pitched
  synth     numpy: swept-noise whooshes, bow and crossbow mechanics, blood, heartbeat, the Ire surge, wolf and
            villager voices (formant synthesis; placeholders until the CC0 recordings of AD 11.3 are in)
Levels (AD 11.2): one-shots are levelled by their loudest 400 ms window (momentary) to the table below, voices
-20, and nothing passes -6 dBFS true peak. No gunpowder, ever: nothing here is a bang.

Run: python tools/audio/make_combat.py     (after tools/import/fetch_assets.py; needs numpy and ffmpeg)
     -> assets/audio/combat/*.ogg, manifest entries (script = this file), content/audio/COMBAT_CUES.md
     then python tools/audio/make_cues.py writes content/audio/cue_*.tres from CUE_SPECS below.
"""
from __future__ import annotations

import json
import sys
import zlib
from typing import Callable

import numpy as np

import common as C
import make_library as ML

SR = C.SR
OUT = C.ROOT / "assets" / "audio" / "combat"
RES = "res://assets/audio/combat/"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "audio.json"
DOC = C.ROOT / "content" / "audio" / "COMBAT_CUES.md"
SCRIPT = "tools/audio/make_combat.py"

KIM, KRA, OWL, PXB = "kenney-impact-sounds", "kenney-rpg-audio", "owlishmedia-sound-effects", "pixelboy-western-fps-2d"
SRC: list[tuple[str, str]] = []     # library originals read by the sound being built (for the manifest)


# ---------------------------------------------------------------- library readers

def imp(fam: str, i: int) -> np.ndarray:
    s = (KIM, f"sound_effects/impacts/{KIM}/recorded_sfx-impact_{KIM}_impact-{fam}-00{i}_oneshot.ogg")
    SRC.append(s)
    return ML.read(s)


def rpg(kind: str, name: str) -> np.ndarray:
    folder = "foley" if kind == "foley" else "weapons"
    s = (KRA, f"sound_effects/{folder}/{KRA}/recorded_sfx-{'foley' if kind == 'foley' else 'weapon'}_{KRA}_{name}_oneshot.ogg")
    SRC.append(s)
    return ML.read(s)


def owl(name: str) -> np.ndarray:
    s = (OWL, f"sound_effects/voices/{OWL}/recorded_sfx-voice_{OWL}_{name}_oneshot.ogg")
    SRC.append(s)
    return ML.read(s)


def pix(i: int) -> np.ndarray:
    s = (PXB, f"sound_effects/voices/{PXB}/recorded_sfx-voice_{PXB}_scream-{i}_oneshot.ogg")
    SRC.append(s)
    return ML.read(s)


# ---------------------------------------------------------------- DSP

def tt(n: int) -> np.ndarray:
    return np.arange(n) / SR


def fx(x: np.ndarray, fn: Callable[[np.ndarray], np.ndarray]) -> np.ndarray:
    n = len(x)
    nfft = 1 << int(np.ceil(np.log2(n + 4096)))
    f = np.fft.rfftfreq(nfft, 1 / SR)
    return np.fft.irfft(np.fft.rfft(x, nfft) * fn(np.maximum(f, 1e-3)), nfft)[:n]


def lp(x: np.ndarray, hz: float, order: int = 2) -> np.ndarray:
    return fx(x, lambda f: 1 / np.sqrt(1 + (f / hz) ** (2 * order)))


def hp(x: np.ndarray, hz: float, order: int = 2) -> np.ndarray:
    return fx(x, lambda f: 1 / np.sqrt(1 + (hz / f) ** (2 * order)))


def bp(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    return hp(lp(x, hi, order), lo, order)


def nz(g: np.random.Generator, n: int) -> np.ndarray:
    return g.standard_normal(n)


def edecay(n: int, tau: float, attack: float = 0.002) -> np.ndarray:
    t = tt(n)
    return (1 - np.exp(-t / max(attack / 3, 1e-5))) * np.exp(-t / tau)


def swell(n: int, peak: float = 0.5, power: float = 2.0) -> np.ndarray:
    """Smooth bump 0..1..0 with its top at `peak` (fraction of the length)."""
    u = np.linspace(0, 1, n)
    k = np.log(0.5) / np.log(max(peak, 1e-3))
    return np.sin(np.pi * u ** k) ** power


def pad(x: np.ndarray, n: int) -> np.ndarray:
    return np.pad(x, (0, max(n - len(x), 0)))[:n] if n > 0 else x


def mix(*parts: tuple[np.ndarray, float, float]) -> np.ndarray:
    """Sum of (signal, start_s, gain_db)."""
    n = max(int(s * SR) + len(x) for x, s, _ in parts)
    out = np.zeros(n)
    for x, s, db in parts:
        i = int(s * SR)
        out[i:i + len(x)] += x * 10 ** (db / 20)
    return out


def norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + 1e-9)


def rs(x: np.ndarray, factor: float) -> np.ndarray:
    """Resample: factor > 1 plays faster and higher."""
    n = int(len(x) / factor)
    return np.interp(np.arange(n) * factor, np.arange(len(x)), x)


def thud(f: float, dur: float, drop: float = 1.8, tau: float | None = None) -> np.ndarray:
    n = int(dur * SR)
    t = tt(n)
    fr = f * (1 + (drop - 1) * np.exp(-t / 0.03))
    return np.sin(2 * np.pi * np.cumsum(fr) / SR) * edecay(n, tau or dur / 4, 0.003)


def click(g: np.random.Generator, dur: float, lo: float, hi: float) -> np.ndarray:
    n = int(dur * 6 * SR)
    return bp(nz(g, n), lo, hi) * edecay(n, dur, 0.0005)


def ring(freqs: list[float], amps: list[float], decays: list[float], dur: float) -> np.ndarray:
    n = int(dur * SR)
    t = tt(n)
    y = np.zeros(n)
    for f, a, d in zip(freqs, amps, decays):
        y += a * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
    return y * (1 - np.exp(-t / 0.0005))


def whoosh(g: np.random.Generator, dur: float, f0: float, f1: float, peak: float = 0.45, sigma: float = 0.22,
           low: float = 0.0) -> np.ndarray:
    """Swept band-pass noise: the pass-by of something fast. Bands are log-spaced from f0 to f1 and each is
    opened by a Gaussian bump when the sweep reaches it. `low` adds a body below f0 (heavy weapons)."""
    n = int(dur * SR)
    x = nz(g, n)
    u = np.linspace(0, 1, n)
    y = np.zeros(n)
    centers = np.geomspace(min(f0, f1), max(f0, f1), 14)
    for fc in centers:
        pos = np.log(fc / f0) / np.log(f1 / f0) if f1 != f0 else 0.5
        y += bp(x, fc / 1.35, fc * 1.35) * np.exp(-((u - pos) / sigma) ** 2)
    if low > 0:
        y += low * lp(nz(g, n), 260) * 4
    return y * swell(n, peak, 1.5)


def wet_burst(g: np.random.Generator, dur: float = 0.18, lo: float = 250, hi: float = 2600) -> np.ndarray:
    n = int(dur * 4 * SR)
    return bp(nz(g, n), lo, hi) * edecay(n, dur, 0.002)


def pop(f: float, dur: float = 0.04) -> np.ndarray:
    n = int(dur * SR)
    t = tt(n)
    return np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * t / dur)) / SR) * np.exp(-t / (dur / 3))


# ---- voice (formant synthesis for placeholders)

def formant_filter(x: np.ndarray, formants: list[tuple[float, float, float]]) -> np.ndarray:
    def shape(f: np.ndarray) -> np.ndarray:
        y = np.full_like(f, 0.03)
        for fc, bw, a in formants:
            y += a / (1 + ((f - fc) / bw) ** 2)
        return y / np.sqrt(1 + (f / 4500) ** 4)
    return fx(x, shape)


def voice(g: np.random.Generator, f0: np.ndarray, vowels: list[list[tuple[float, float, float]]], amp: np.ndarray,
          breath: float = 0.1, rough: float = 0.0, jitter: float = 0.01) -> np.ndarray:
    """Glottal-ish pulse train at the pitch curve `f0` through one or two formant sets, crossfaded over the length."""
    n = len(f0)
    wob = 1 + jitter * lp(nz(g, n), 30) * 8
    phase = np.cumsum(f0 * wob / SR)
    src = 1 - 2 * (phase % 1.0)
    src = src - lp(src, 120, 1) * 0.0
    if rough > 0:
        src = src * (1 - rough * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(np.full(n, 26.0)) / SR)))
    src = lp(src, 3500, 1)
    outs = [formant_filter(src, v) for v in vowels]
    u = np.linspace(0, 1, n)
    y = outs[0] * (1 - u) + outs[-1] * u if len(outs) > 1 else outs[0]
    y = norm(y)
    if breath > 0:
        y = y + breath * norm(bp(nz(g, n), 500, 4500)) * (0.5 + 0.5 * amp)
    return y * amp


# ---------------------------------------------------------------- the cue table

class Spec:
    def __init__(self, bus: str, volume_db: float, max_distance: float, pitch: float, lufs: float, purpose: str,
                 count: int, build: Callable[[int, np.random.Generator], np.ndarray], max_s: float = 3.0,
                 fade: float = 0.04):
        self.bus, self.volume_db, self.max_distance, self.pitch = bus, volume_db, max_distance, pitch
        self.lufs, self.purpose, self.count, self.build, self.max_s, self.fade = lufs, purpose, count, build, max_s, fade


SPECS: dict[str, Spec] = {}


def add(name: str, count: int, build: Callable[[int, np.random.Generator], np.ndarray], purpose: str, lufs: float = -17.0,
        max_distance: float = 40.0, pitch: float = 0.05, volume_db: float = 0.0, max_s: float = 3.0, fade: float = 0.04,
        bus: str = "Combat") -> None:
    SPECS[name] = Spec(bus, volume_db, max_distance, pitch, lufs, purpose, count, build, max_s, fade)


def trimmed(x: np.ndarray, lead_db: float = -40.0) -> np.ndarray:
    return ML.trim_lead(x, lead_db)


def lay(base: np.ndarray, *layers: np.ndarray) -> np.ndarray:
    n = max([len(base)] + [len(a) for a in layers])
    out = np.zeros(n)
    out[:len(base)] += base
    for a in layers:
        out[:len(a)] += a
    return out


# ---- swings: swept noise, per weapon class. (f0, f1, dur light, dur heavy, body)
SWING = {
    "knife": (1800.0, 6500.0, 0.20, 0.30, 0.0),
    "pole": (260.0, 2200.0, 0.38, 0.60, 0.5),
    "club": (180.0, 1500.0, 0.30, 0.52, 0.8),
    "axe": (320.0, 2800.0, 0.28, 0.50, 0.6),
    "sword": (900.0, 5200.0, 0.26, 0.44, 0.1),
}
for wc, (a, b, dl, dh, body) in SWING.items():
    for kind, dur, heavy in (("light", dl, False), ("heavy", dh, True)):
        def _b(i: int, g: np.random.Generator, a=a, b=b, dur=dur, body=body, heavy=heavy) -> np.ndarray:
            j = 1 + 0.07 * (i - 1.5)
            return whoosh(g, dur * (1.0 + 0.05 * i), a * j * (0.7 if heavy else 1.0), b * j * (0.8 if heavy else 1.0),
                          peak=0.55 if heavy else 0.4, low=body * (1.4 if heavy else 0.6))
        add(f"swing_{wc}_{kind}", 4 if not heavy else 3, _b, f"{wc.capitalize()} {kind} swing (whoosh through the air)",
            lufs=-21.0 if heavy else -23.0, max_distance=28.0, pitch=0.05, max_s=1.0, fade=0.05)

# ---- hits by material (library impacts layered with a synthesised body)

def _flesh_blade(i: int, g: np.random.Generator) -> np.ndarray:
    wet = wet_burst(g, 0.12, 300, 2400)
    body = thud(95 + 12 * i, 0.16, 1.5)
    if i < 2:
        k = trimmed(rpg("weapon", ("knife-slice", "knife-slice-2")[i]))[:int(0.45 * SR)]
        return mix((norm(k) * 0.8, 0.0, 0.0), (norm(wet), 0.01, -3.0), (body, 0.0, -9.0))
    return mix((norm(wet), 0.0, 0.0), (hp(norm(nz(g, int(0.05 * SR))) * edecay(int(0.05 * SR), 0.012), 2500), 0.0, -8.0),
               (body, 0.0, -8.0), (norm(wet_burst(g, 0.2, 150, 900)), 0.03, -8.0))


def _flesh_blunt(i: int, g: np.random.Generator) -> np.ndarray:
    k = trimmed(imp(("punch-medium", "punch-medium", "soft-heavy", "soft-heavy")[i], (0, 1, 0, 2)[i]))[:int(0.5 * SR)]
    return mix((norm(k), 0.0, 0.0), (thud(72 + 8 * i, 0.22, 1.7), 0.0, -4.0), (norm(wet_burst(g, 0.07, 200, 1500)), 0.0, -9.0))


def _bone(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.18 * SR)
    crack = np.zeros(n)
    for _ in range(3 + i % 3):
        s = int(g.uniform(0.0, 0.08) * SR)
        c = click(g, 0.012, 1200, 6000)
        crack[s:s + len(c)] += c[:n - s] * g.uniform(0.5, 1.0)
    k = trimmed(imp("punch-heavy", i))[:int(0.45 * SR)]
    return mix((norm(crack), 0.0, 0.0), (norm(lp(k, 900)), 0.0, -2.0), (thud(110, 0.2, 1.6), 0.0, -3.0))


def _wood(i: int, g: np.random.Generator) -> np.ndarray:
    fam, k = (("wood-heavy", 0), ("wood-light", 1), ("plank-medium", 2), ("wood-heavy", 3))[i]
    return norm(trimmed(imp(fam, k))[:int(0.6 * SR)])


def _stone(i: int, g: np.random.Generator) -> np.ndarray:
    x = trimmed(imp("mining", i))[:int(0.7 * SR)]
    return mix((norm(x), 0.0, 0.0), (norm(click(g, 0.01, 2000, 8000)), 0.0, -9.0))


def _metal(i: int, g: np.random.Generator) -> np.ndarray:
    fam, k = (("metal-heavy", 0), ("metal-medium", 1), ("plate-medium", 2), ("metal-heavy", 3))[i]
    return norm(trimmed(imp(fam, k))[:int(1.0 * SR)])


def _shield_wood(i: int, g: np.random.Generator) -> np.ndarray:
    return mix((norm(trimmed(imp("plank-medium", i))[:int(0.7 * SR)]), 0.0, 0.0),
               (norm(lp(trimmed(imp("wood-heavy", i))[:int(0.4 * SR)], 700)), 0.0, -3.0))


def _shield_metal(i: int, g: np.random.Generator) -> np.ndarray:
    return mix((norm(trimmed(imp("plate-heavy", i))[:int(0.9 * SR)]), 0.0, 0.0), (thud(90, 0.25, 1.4), 0.0, -8.0))


add("hit_flesh_blade", 4, _flesh_blade, "A blade into flesh: wet slice over a short thud", max_distance=38, max_s=0.7)
add("hit_flesh_blunt", 4, _flesh_blunt, "A club, fist or haft into flesh: dull thud", max_distance=38, max_s=0.7)
add("hit_bone", 4, _bone, "Bone crunch: head, joint or limb struck hard", lufs=-15.5, max_distance=42, max_s=0.7)
add("hit_wood", 4, _wood, "A weapon into wood: door, shutter, table", max_distance=40, max_s=0.7)
add("hit_stone", 4, _stone, "A weapon on stone: wall, step", max_distance=40, max_s=0.9)
add("hit_metal", 4, _metal, "Steel on steel or mail: clang", lufs=-16.0, max_distance=48, max_s=1.2, fade=0.2)
add("hit_shield_wood", 4, _shield_wood, "A blow on a wooden shield", max_distance=40, max_s=0.9)
add("hit_shield_metal", 4, _shield_metal, "A blow on a metal-faced shield", lufs=-16.0, max_distance=46, max_s=1.1, fade=0.15)


# ---- block, parry, shove, dodge, fall
def _block(i: int, g: np.random.Generator) -> np.ndarray:
    return mix((norm(lp(trimmed(imp("plate-light", i))[:int(0.5 * SR)], 3500)), 0.0, 0.0),
               (norm(trimmed(imp("wood-light", i))[:int(0.25 * SR)]), 0.0, -4.0), (thud(120, 0.12, 1.4), 0.0, -6.0))


def _parry(i: int, g: np.random.Generator) -> np.ndarray:
    f = (2150.0, 2480.0, 1960.0)[i]
    r = ring([f, f * 2.76, f * 5.4, f * 0.5], [1.0, 0.55, 0.25, 0.3], [0.55, 0.3, 0.12, 0.25], 1.2)
    return mix((norm(trimmed(imp("metal-light", i))[:int(0.3 * SR)]), 0.0, -1.0), (norm(r), 0.002, -3.0))


def _shove(i: int, g: np.random.Generator) -> np.ndarray:
    k = lp(trimmed(imp("soft-heavy", (1, 3, 4)[i]))[:int(0.5 * SR)], 1200)
    return mix((norm(k), 0.0, 0.0), (thud(65, 0.25, 1.6), 0.0, -3.0),
               (norm(bp(nz(g, int(0.3 * SR)), 300, 2500) * edecay(int(0.3 * SR), 0.08)), 0.0, -9.0))


def _dodge(i: int, g: np.random.Generator) -> np.ndarray:
    x = trimmed(rpg("foley", f"cloth-{i + 1}"))[:int(0.5 * SR)]
    return mix((norm(x), 0.0, 0.0), (norm(whoosh(g, 0.25, 500, 2200, 0.4)), 0.0, -8.0))


def _fall(i: int, g: np.random.Generator) -> np.ndarray:
    k = lp(trimmed(imp("soft-heavy", (0, 2, 3)[i]))[:int(0.6 * SR)], 1500)
    rust = bp(nz(g, int(0.5 * SR)), 200, 2200) * swell(int(0.5 * SR), 0.3, 2)
    return mix((norm(k), 0.0, 0.0), (thud(48 + 6 * i, 0.4, 1.7, 0.12), 0.0, -2.0), (norm(rust), 0.12, -12.0),
               (norm(trimmed(rpg("foley", f"cloth-{i + 2}"))[:int(0.4 * SR)]), 0.18, -10.0))


add("block", 3, _block, "A blow caught on the guard (weapon or forearm)", lufs=-18.0, max_distance=36, max_s=0.7)
add("parry_ring", 3, _parry, "Parry: bright steel ring", lufs=-17.0, max_distance=52, max_s=1.4, fade=0.3)
add("shove", 3, _shove, "Shove or kick: body thud with cloth", lufs=-19.0, max_distance=30, max_s=0.8)
add("dodge", 4, _dodge, "Dodge: cloth and a short rush of air", lufs=-26.0, max_distance=22, max_s=0.6)
add("body_fall", 3, _fall, "A body hits the ground", lufs=-16.5, max_distance=40, max_s=1.0, fade=0.12)


# ---- ranged
def _bow_draw(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.3 + 0.1 * i) * SR)
    rate = np.linspace(15 + 2 * i, 6, n)
    ph = np.cumsum(rate) / SR
    stick = (0.5 + 0.5 * np.sin(2 * np.pi * ph)) ** 3
    body = bp(nz(g, n), 200, 1100) * stick
    squeal = np.sin(2 * np.pi * np.cumsum(np.linspace(380, 520 + 30 * i, n) * (1 + 0.02 * lp(nz(g, n), 20) * 6)) / SR)
    return (body + 0.15 * squeal * stick) * swell(n, 0.7, 1.2)


def _bow_release(i: int, g: np.random.Generator) -> np.ndarray:
    f = (170.0, 190.0, 155.0)[i]
    tw = ring([f * k for k in (1, 2, 3, 4, 5)], [1.0, 0.6, 0.35, 0.2, 0.1], [0.22, 0.14, 0.09, 0.06, 0.04], 0.6)
    slap = hp(norm(nz(g, int(0.04 * SR))) * edecay(int(0.04 * SR), 0.008), 1500)
    return mix((norm(tw), 0.0, 0.0), (slap, 0.0, -6.0), (norm(whoosh(g, 0.25, 1500, 5000, 0.3)), 0.02, -12.0))


def _arrow_hit(i: int, g: np.random.Generator) -> np.ndarray:
    k = lp(trimmed(imp("wood-light", i))[:int(0.3 * SR)], 3000)
    shaft = ring([260 + 20 * i, 520 + 30 * i], [0.5, 0.2], [0.16, 0.08], 0.4)
    return mix((norm(k), 0.0, 0.0), (norm(shaft), 0.004, -9.0), (thud(100, 0.1, 1.4), 0.0, -8.0))


def _crank(stage: int) -> Callable[[int, np.random.Generator], np.ndarray]:
    def b(i: int, g: np.random.Generator) -> np.ndarray:
        n_clicks = 5 + stage
        gap = 0.17 - 0.015 * stage
        tone = 800.0 * (1.0 + 0.16 * stage)
        parts: list[tuple[np.ndarray, float, float]] = []
        for k in range(n_clicks):
            c = mix((norm(click(g, 0.006, 1800, 5500)), 0.0, 0.0), (norm(ring([tone, tone * 1.5], [1, 0.4], [0.02, 0.012], 0.06)), 0.0, -7.0))
            parts.append((c, k * gap + g.uniform(-0.008, 0.008) + 0.01, -0.5 * (k % 2)))
        dur = n_clicks * gap + 0.1
        creak = bp(nz(g, int(dur * SR)), 110, 520) * swell(int(dur * SR), 0.8, 1.5)
        parts.append((norm(creak), 0.0, -9.0 + 1.5 * stage))
        return mix(*parts)
    return b


def _xbow_release(i: int, g: np.random.Generator) -> np.ndarray:
    f = (118.0, 105.0, 132.0)[i]
    tw = ring([f * k for k in (1, 2, 3, 4)], [1.0, 0.7, 0.4, 0.2], [0.25, 0.16, 0.1, 0.06], 0.7)
    return mix((thud(70, 0.25, 2.0), 0.0, 0.0), (norm(tw), 0.0, -2.0), (hp(norm(nz(g, int(0.05 * SR))) * edecay(int(0.05 * SR), 0.01), 1200), 0.0, -4.0),
               (norm(whoosh(g, 0.2, 1200, 4200, 0.3)), 0.02, -10.0))


def _knife_throw(i: int, g: np.random.Generator) -> np.ndarray:
    return whoosh(g, 0.17 + 0.02 * i, 2200 + 200 * i, 7000, 0.4)


def _knife_stick(i: int, g: np.random.Generator) -> np.ndarray:
    k = lp(trimmed(imp("wood-light", 3 - i))[:int(0.25 * SR)], 3500)
    tink = ring([3150.0 + 150 * i, 6200.0], [0.5, 0.2], [0.05, 0.03], 0.2)
    return mix((norm(k), 0.0, 0.0), (norm(tink), 0.002, -8.0))


add("bow_draw", 3, _bow_draw, "Bow drawn: limb creak", lufs=-26.0, max_distance=22, pitch=0.04, max_s=2.0, fade=0.15)
add("bow_release", 3, _bow_release, "Bowstring release: twang and the arrow's rush", lufs=-20.0, max_distance=45, max_s=0.9, fade=0.2)
add("arrow_hit", 4, _arrow_hit, "An arrow or bolt sticks: thunk and shaft quiver", lufs=-18.0, max_distance=40, max_s=0.6)
for s in range(1, 5):
    add(f"crossbow_crank_{s}", 2, _crank(s), f"Crossbow crank, stage {s} of 4: ratchet clicks climbing in pitch, spring creak",
        lufs=-21.0, max_distance=58, pitch=0.03, max_s=2.0, fade=0.1)
add("crossbow_release", 3, _xbow_release, "Crossbow release: heavy twang and thump", lufs=-16.5, max_distance=70, max_s=1.0, fade=0.2)
add("throwing_knife_throw", 3, _knife_throw, "Throwing knife leaves the hand", lufs=-24.0, max_distance=30, pitch=0.06, max_s=0.5, fade=0.05)
add("throwing_knife_hit", 3, _knife_stick, "Throwing knife sticks: thunk and steel tink", lufs=-18.0, max_distance=36, max_s=0.5)


# ---- blood
def _splat(i: int, g: np.random.Generator) -> np.ndarray:
    parts: list[tuple[np.ndarray, float, float]] = [(norm(wet_burst(g, 0.09 + 0.02 * i, 250, 2600)), 0.0, 0.0), (thud(120, 0.1, 1.5), 0.0, -8.0)]
    for _ in range(3 + i):
        parts.append((pop(float(g.uniform(300, 900)), 0.05), float(g.uniform(0.04, 0.35)), float(g.uniform(-14, -7))))
    return mix(*parts)


def _drip(i: int, g: np.random.Generator) -> np.ndarray:
    f = float(g.uniform(650, 1100))
    return mix((pop(f, 0.035), 0.0, 0.0), (norm(wet_burst(g, 0.03, 1500, 5000)), 0.006, -16.0))


add("blood_splat", 4, _splat, "Blood spatter: wet burst and pops", lufs=-24.0, max_distance=26, max_s=0.8)
add("blood_drip", 4, _drip, "A drop of blood falls (wound trail, bleeding)", lufs=-32.0, max_distance=14, pitch=0.12, max_s=0.3, fade=0.04)


# ---- player breaths (library recordings sliced by energy; one tier per wound tier of GDD 8.3)
def _slices(x: np.ndarray, n: int, lo: float, hi: float) -> list[np.ndarray]:
    """The n loudest non-overlapping windows of (lo+hi)/2 seconds, edges snapped to the quietest nearby 10 ms."""
    w = int((lo + hi) / 2 * SR)
    hop = int(0.05 * SR)
    e = np.concatenate([[0.0], np.cumsum(x * x)])
    starts = np.arange(0, max(len(x) - w, 1), hop)
    score = (e[np.minimum(starts + w, len(x))] - e[starts]).copy()
    out: list[np.ndarray] = []
    for _ in range(n):
        k = int(np.argmax(score))
        if score[k] <= 0:
            break
        a = ML.snap(x, starts[k] / SR)
        b = ML.snap(x, (starts[k] + w) / SR)
        out.append(x[a:max(b, a + int(0.2 * SR))])
        score[max(k - w // hop, 0):k + w // hop] = 0
    return out


def _breath_from(read: Callable[[], np.ndarray], n_slices: int, lo: float, hi: float, pitches: tuple[float, ...],
                 dark: float = 0.0) -> Callable[[int, np.random.Generator], np.ndarray]:
    cache: list[list[np.ndarray]] = []

    def b(i: int, g: np.random.Generator) -> np.ndarray:
        if not cache:
            cache.append(_slices(read(), n_slices, lo, hi))
        sl = cache[0]
        x = sl[i % len(sl)]
        x = rs(x, pitches[i % len(pitches)])
        if dark > 0:
            x = lp(x, dark)
        return norm(x)
    return b


add("pain_breath_glancing", 3, _breath_from(lambda: owl("gasp-1"), 4, 0.15, 1.4, (1.0, 1.06, 0.95)),
    "Wound tier Glancing (1-2): a sharp breath through the teeth", lufs=-24.0, max_distance=12, max_s=1.6, fade=0.12)
add("pain_breath_minor", 3, _breath_from(lambda: owl("breath-male"), 5, 0.4, 2.2, (1.0, 0.95, 1.05)),
    "Wound tier Minor (3-4): a held, hurt breath", lufs=-23.0, max_distance=12, max_s=2.2, fade=0.2)
add("pain_breath_major", 3, _breath_from(lambda: owl("freakedbreath"), 1, 0.2, 1.3, (1.0, 0.9, 1.1)),
    "Wound tier Major (5-6): a ragged, frightened breath", lufs=-22.0, max_distance=12, max_s=1.5, fade=0.15)
add("pain_breath_grievous", 3, _breath_from(lambda: owl("scared-breathing"), 5, 0.7, 2.8, (0.92, 0.86, 1.0), dark=3800.0),
    "Wound tier Grievous (7-8): labored, wet, slow breathing", lufs=-21.0, max_distance=12, max_s=2.8, fade=0.3)


def _heart(i: int, g: np.random.Generator) -> np.ndarray:
    lub = thud(58 + 3 * i, 0.16, 1.6, 0.05)
    dub = thud(48 + 2 * i, 0.15, 1.5, 0.045)
    y = mix((lub, 0.0, 0.0), (dub, 0.26 + 0.01 * i, -3.5))
    return lp(y, 240, 3)


add("heartbeat_grievous", 3, _heart, "One heartbeat (lub-dub) for Grievous; repeated by Audio.set_heartbeat()", lufs=-21.0,
    max_distance=0.0, pitch=0.02, max_s=0.8, fade=0.1)


def _bandage(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.9 * SR)
    rate = np.linspace(22, 38, n)
    stick = (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate) / SR + g.uniform(0, 6))) ** 2
    rip = hp(nz(g, n), 700) * stick * swell(n, 0.4, 1.0)
    cloth = trimmed(rpg("foley", ("cloth-belt-2", "cloth-3", "cloth-4")[i]))[:int(1.0 * SR)]
    return mix((norm(rip), 0.0, 0.0), (norm(cloth), 0.6 + 0.05 * i, -3.0))


add("bandage", 3, _bandage, "The Emergency Bandage: cloth torn and wound round the wound", lufs=-24.0, max_distance=0.0,
    pitch=0.03, max_s=2.0, fade=0.2)


def _ire(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((4.2 + 0.4 * i) * SR)
    t = tt(n)
    env = swell(n, 0.4, 2.0)
    f = 41.0 + 3 * i
    drone = np.zeros(n)
    for k, a in ((1, 1.0), (2, 0.6), (3.01, 0.35), (4.02, 0.25)):
        ph = np.cumsum(np.full(n, f * k) * (1 + 0.004 * np.sin(2 * np.pi * 0.7 * t))) / SR
        drone += a * (1 - 2 * (ph % 1.0))
    drone = lp(drone, 520, 2) * env
    sub = np.sin(2 * np.pi * 31.0 * t) * env * 0.9
    bn = nz(g, n)
    inhale = swell(int(1.3 * SR), 0.7, 1.5)
    exhale = swell(int(1.6 * SR), 0.3, 1.5)
    benv = np.zeros(n)
    benv[int(0.7 * SR):int(0.7 * SR) + len(inhale)] += inhale
    s2 = int(2.3 * SR)
    benv[s2:s2 + len(exhale)] += exhale[:n - s2]
    breath = np.tanh(6 * norm(formant_filter(bn, [(500, 250, 1.0), (1400, 500, 0.6), (2600, 700, 0.3)])) * benv) * 0.5
    return norm(drone) * 0.9 + norm(sub) * 0.7 + breath


add("ire_surge", 2, _ire, "The Ire surge: a low drone swell with distorted breath (no music)", lufs=-22.0, max_distance=0.0,
    pitch=0.0, max_s=5.0, fade=0.8)


# ---- wolf (formant placeholders)
def _wolf_growl(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.5 + 0.2 * i) * SR)
    f0 = np.linspace(70 + 6 * i, 52 + 4 * i, n) * (1 + 0.04 * lp(nz(g, n), 6) * 8)
    amp = swell(n, 0.35, 0.8) * (0.7 + 0.3 * np.sin(2 * np.pi * 9 * tt(n)))
    return voice(g, f0, [[(430, 120, 1.0), (950, 200, 0.8), (2300, 400, 0.3)]], amp, breath=0.25, rough=0.5, jitter=0.03)


def _wolf_snarl(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.0 + 0.1 * i) * SR)
    f0 = np.linspace(130, 95, n) * (1 + 0.05 * lp(nz(g, n), 10) * 8)
    amp = swell(n, 0.3, 0.7) * (0.6 + 0.4 * (0.5 + 0.5 * np.sin(2 * np.pi * 16 * tt(n))))
    return voice(g, f0, [[(600, 150, 1.0), (1300, 250, 0.8), (2700, 500, 0.4)], [(750, 150, 1.0), (1600, 250, 0.7), (3000, 500, 0.4)]],
                 amp, breath=0.55, rough=0.6, jitter=0.04)


def _wolf_bite(i: int, g: np.random.Generator) -> np.ndarray:
    snap = hp(nz(g, int(0.05 * SR)), 1800) * edecay(int(0.05 * SR), 0.008)
    n = int(0.28 * SR)
    huff = voice(g, np.linspace(110, 80, n), [[(500, 140, 1.0), (1100, 250, 0.7)]], swell(n, 0.4, 1.0), breath=0.6, rough=0.4)
    return mix((norm(snap), 0.0, 0.0), (norm(snap), 0.07, -5.0), (norm(huff), 0.0, -6.0), (thud(95, 0.15, 1.5), 0.01, -9.0))


def _wolf_yelp(i: int, g: np.random.Generator) -> np.ndarray:
    n = int(0.34 * SR)
    u = np.linspace(0, 1, n)
    f0 = (650 + 260 * np.sin(np.pi * np.minimum(u * 1.4, 1.0)) + 140 * i) * (1 - 0.25 * u) * (1 + 0.02 * np.sin(2 * np.pi * 36 * u))
    return voice(g, f0, [[(900, 160, 1.0), (1900, 300, 0.7), (3100, 500, 0.3)]], swell(n, 0.25, 0.6), breath=0.12, rough=0.0, jitter=0.01)


def _wolf_death(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.5 + 0.2 * i) * SR)
    u = np.linspace(0, 1, n)
    f0 = (600 - 380 * u ** 0.7) * (1 + 0.04 * np.sin(2 * np.pi * 6 * tt(n)))
    amp = swell(n, 0.2, 0.7) * (1 - 0.3 * u)
    return voice(g, f0, [[(850, 160, 1.0), (1700, 300, 0.7), (2900, 500, 0.3)], [(500, 160, 1.0), (1000, 300, 0.6), (2400, 500, 0.3)]],
                 amp, breath=0.3, rough=0.25, jitter=0.02)


add("wolf_growl", 3, _wolf_growl, "Wolf growl (formant placeholder)", lufs=-20.0, max_distance=55, pitch=0.06, max_s=2.0, fade=0.3)
add("wolf_snarl", 3, _wolf_snarl, "Wolf snarl (formant placeholder)", lufs=-20.0, max_distance=50, pitch=0.06, max_s=1.5, fade=0.2)
add("wolf_bite", 3, _wolf_bite, "Wolf snaps and bites", lufs=-18.0, max_distance=40, pitch=0.05, max_s=0.6)
add("wolf_yelp", 3, _wolf_yelp, "Wolf hurt: a short yelp (formant placeholder)", lufs=-20.0, max_distance=55, pitch=0.07, max_s=0.6)
add("wolf_death", 2, _wolf_death, "Wolf dying whine (formant placeholder)", lufs=-20.0, max_distance=60, pitch=0.05, max_s=2.0, fade=0.4)


# ---- villagers (non-verbal placeholders)
def _v_pain(i: int, g: np.random.Generator) -> np.ndarray:
    if i < 2:      # library: a short human cry, pixelboy western fps screams 1, 2 (0.3 s)
        x = trimmed(pix((1, 2)[i]))[:int(0.4 * SR)]
        return norm(rs(x, (1.0, 0.92)[i]))
    n = int(0.34 * SR)
    male = i == 2
    f0 = np.linspace(135, 95, n) * (1 if male else 1.8)
    return voice(g, f0, [[(600, 120, 1.0), (1000, 180, 0.7), (2400, 300, 0.3)] if male else [(800, 120, 1.0), (1300, 200, 0.7), (2800, 300, 0.3)]],
                 swell(n, 0.25, 0.8), breath=0.25, rough=0.2, jitter=0.02)


def _v_death(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((1.8 + 0.2 * i) * SR)
    u = np.linspace(0, 1, n)
    f0 = (150 - 90 * u ** 0.8) * (1.0 if i != 2 else 1.7) * (1 + 0.03 * np.sin(2 * np.pi * 5 * tt(n)))
    amp = swell(n, 0.18, 0.7) * (1 - 0.2 * u)
    y = voice(g, f0, [[(450, 100, 1.0), (800, 150, 0.7), (2500, 300, 0.25)], [(600, 120, 1.0), (1000, 180, 0.5), (2400, 300, 0.2)]], amp,
              breath=0.4, rough=0.45 * u.mean(), jitter=0.03)
    tail = bp(nz(g, n), 400, 3000) * np.clip(u - 0.55, 0, 1) ** 1.5 * (1 - u) * 1.2
    return y + 0.4 * tail


def _v_flee(i: int, g: np.random.Generator) -> np.ndarray:
    n = int((0.85 + 0.1 * i) * SR)
    u = np.linspace(0, 1, n)
    k = (1.0, 1.0, 1.7)[i]
    f0 = (230 + 220 * np.sin(np.pi * np.minimum(u * 1.5, 1.0)) - 60 * u) * k * (1 + 0.015 * np.sin(2 * np.pi * 6.5 * tt(n)))
    y = voice(g, f0, [[(800, 140, 1.0), (1200, 200, 0.8), (2700, 350, 0.4)]], swell(n, 0.3, 0.6), breath=0.2, rough=0.0, jitter=0.02)
    return np.tanh(2.0 * norm(y)) * swell(n, 0.3, 0.6)


add("villager_pain", 4, _v_pain, "Villager hurt: a short non-verbal cry", lufs=-20.0, max_distance=40, pitch=0.06, max_s=0.6)
add("villager_death", 3, _v_death, "Villager dying: a failing groan and breath (placeholder)", lufs=-20.0, max_distance=45, pitch=0.05, max_s=2.4, fade=0.5)
add("villager_flee", 3, _v_flee, "Villager flees: a non-verbal shout (placeholder)", lufs=-19.0, max_distance=70, pitch=0.06, max_s=1.2, fade=0.2)


# ---------------------------------------------------------------- building

def seed_for(name: str, i: int) -> int:
    return zlib.crc32(f"combat/{name}/{i}".encode()) & 0x7FFFFFFF


def finish(x: np.ndarray, sp: Spec) -> np.ndarray:
    x = np.nan_to_num(x[:int(sp.max_s * SR)])
    x = x - x.mean() if len(x) else x
    x = ML.fades(x, 0.002, sp.fade)
    return ML.level_shot(x, sp.lufs)


def cue_streams(name: str) -> list[str]:
    return [f"{RES}{name}_{i + 1}.ogg" for i in range(SPECS[name].count)]


def cue_spec(name: str) -> tuple[list[str], str, float, float, float]:
    sp = SPECS[name]
    return cue_streams(name), sp.bus, float(sp.volume_db), float(sp.max_distance), float(sp.pitch)


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {f"cue_{name}": cue_spec(name) for name in SPECS}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    data = json.loads(MANIFEST.read_text())
    keep = [e for e in data["entries"] if e.get("script") != SCRIPT]
    entries: list[dict] = []
    rows: list[tuple[str, float, float, float]] = []
    for name, sp in SPECS.items():
        for i in range(sp.count):
            SRC.clear()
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
            ent = {"id": f"combat_{name}_{i + 1}", "source": "made", "script": SCRIPT, "purpose": sp.purpose,
                   "recipe": {"cue": f"cue_{name}", "variant": i + 1, "seed": seed_for(name, i),
                              "target_momentary_lufs": sp.lufs, "peak_ceiling_dbfs": -6.0,
                              "encode": "libvorbis q6, 48 kHz mono"}}
            if SRC:
                ent["derived_from"] = sorted({f"{p}:{r}" for p, r in SRC})
            entries.append(ent)
    data["entries"] = keep + entries
    MANIFEST.write_text(json.dumps(data, indent=2) + "\n", newline="\n")
    write_doc()
    print(f"{'file':28} {'mom.LUFS':>8} {'truepk':>7} {'sec':>5}")
    for r in rows:
        print(f"{r[0]:28} {r[1]:8.2f} {r[2]:7.2f} {r[3]:5.2f}")
    print(len(rows), "files in", OUT)
    return 0


def write_doc() -> None:
    lines = ["# Combat cues (M2-14)", "",
             "Generated by `tools/audio/make_combat.py` (`make_cues.py` writes the `.tres`). Play with `Audio.play_cue(id, position)`; the",
             "`cue_` prefix is optional. A position of `Vector3.INF` (the default) plays the cue flat (not positional). Every cue has",
             "several variations; the same file never plays twice in a row. All cues are on the `Combat` bus (peak ceiling -6 dBFS).", "",
             "| Cue id | Variations | Max distance (m) | Purpose |", "|---|---:|---:|---|"]
    for name, sp in SPECS.items():
        dist = "flat" if sp.max_distance == 0 else f"{sp.max_distance:g}"
        lines.append(f"| `{name}` | {sp.count} | {dist} | {sp.purpose} |")
    lines += ["", "Related API: `Audio.set_combat(bool)` ducks Ambience and the Bells bus while true; `Audio.set_heartbeat(bool)` loops",
              "`heartbeat_grievous` while the player is Grievous. Occlusion (walls between the sound and the listener lower and",
              "low-pass it) is applied to every positional cue. All numbers are in `audio_tuning.tres`.", ""]
    DOC.write_text("\n".join(lines), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    sys.exit(main())
