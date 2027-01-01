"""The sounds of the first rite (studio task CR-3): the chant, the wind, the flame going out, the root's scream,
the far dogs. Made here; the scream and the howls are shaped from the CC0 recordings in assets/audio/voices.

Run: python tools/audio/make_rite.py
     -> assets/audio/rite/*.ogg, manifest content_src/assets/manifest/rite_audio.json, content/audio/cue_*.tres
make_cues.py merges cue_table() so a rerun of it keeps these cues. The chant has no cue: rites.tres names the file.
"""
from __future__ import annotations

import json
import sys

import numpy as np

import common as C

SR = C.SR
OUT = C.ROOT / "assets" / "audio" / "rite"
RES = "res://assets/audio/rite/"
VOICES = C.ROOT / "assets" / "audio" / "voices"
CUE_DIR = C.ROOT / "content" / "audio"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "rite_audio.json"
SCRIPT = "tools/audio/make_rite.py"

# cue: (variants, bus, volume_db, max_distance_m, pitch_variation, momentary LUFS, purpose)
CUES: dict[str, tuple[int, str, float, float, float, float, str]] = {
    "cue_mandrake_scream": (1, "World", 0.0, 90.0, 0.02, -10.0, "The mandrake screams as it leaves the ground"),
    "cue_rite_gust": (2, "World", 0.0, 20.0, 0.06, -15.0, "A gust that comes for the flame"),
    "cue_rite_out": (1, "World", 0.0, 16.0, 0.03, -18.0, "The flame drowns in its own fat"),
    "cue_dog_howl": (3, "World", 0.0, 140.0, 0.08, -16.0, "A dog howls far off after a rite"),
}
CHANT_LUFS = -24.0
CHANT_S = 12.0


def voice_file(name: str) -> np.ndarray:
    return C.decode(VOICES / f"{name}.ogg")


def resample(x: np.ndarray, ratio: float) -> np.ndarray:
    """ratio > 1: higher and shorter."""
    n = int(len(x) / ratio)
    return np.interp(np.arange(n) * ratio, np.arange(len(x)), x)


def shape(x: np.ndarray, fn) -> np.ndarray:
    spec = np.fft.rfft(x)
    spec *= fn(np.maximum(np.fft.rfftfreq(len(x), 1.0 / SR), 1e-9))
    return np.fft.irfft(spec, len(x))


def envelope(n: int, attack_s: float, release_s: float) -> np.ndarray:
    e = np.ones(n)
    a, r = min(n, int(attack_s * SR)), min(n, int(release_s * SR))
    e[:a] *= np.linspace(0, 1, a)
    e[n - r:] *= np.linspace(1, 0, r) ** 1.6
    return e


def chant() -> np.ndarray:
    """One man singing low under his breath, closed vowels only, no word. Exactly periodic, so it loops."""
    g = C.rng(3101)
    n = int(CHANT_S * SR)
    t = np.arange(n) / SR
    # four short phrases of a narrow tune, each on a whole number of cycles of the loop
    notes = np.array([87.0, 87.0, 98.0, 92.0, 87.0, 82.0, 87.0, 78.0])
    step = (t / CHANT_S * len(notes))
    idx = step.astype(int) % len(notes)
    frac = step - np.floor(step)
    glide = np.clip((frac - 0.8) / 0.2, 0.0, 1.0)
    f0 = notes[idx] * (1 - glide) + notes[(idx + 1) % len(notes)] * glide
    f0 *= 1.0 + 0.009 * np.sin(2 * np.pi * 58 * t / CHANT_S) + 0.012 * (C.slow_mod(g, n, 1.0, 9.0) - 0.5)
    phase = 2 * np.pi * np.cumsum(f0) / SR
    phase += t / CHANT_S * (2 * np.pi * np.round(phase[-1] / (2 * np.pi)) - phase[-1])
    mouth = 0.5 - 0.5 * np.cos(2 * np.pi * 5 * t / CHANT_S)          # between "m" and a dark "o"
    body = np.zeros(n)
    for k in range(1, 28):
        f = k * 86.0
        closed = np.exp(-((f - 260.0) / 130.0) ** 2) + 0.05 * np.exp(-((f - 900.0) / 200.0) ** 2)
        opened = np.exp(-((f - 430.0) / 150.0) ** 2) + 0.55 * np.exp(-((f - 780.0) / 180.0) ** 2) + 0.06 * np.exp(-((f - 2400.0) / 400.0) ** 2)
        body += np.sin(k * phase) * ((1 - mouth) * closed + mouth * opened + 0.02 / k) / k ** 0.6
    body /= np.max(np.abs(body))
    breath = C.shaped_noise(g, n, C.band(350.0, 2600.0, 12.0)) * 0.07
    pulse = 0.65 + 0.35 * np.maximum(0.0, np.sin(phase)) ** 2        # the breath rides the voice
    # two breaths in each half: the voice stops, air is drawn
    line = (t / CHANT_S * 4) % 1.0
    sing = np.clip(line / 0.08, 0, 1) * np.clip((0.86 - line) / 0.14, 0, 1)
    drawn = np.where(line > 0.86, np.sin(np.pi * (line - 0.86) / 0.14) ** 2, 0.0)
    air = C.shaped_noise(g, n, C.band(900.0, 4200.0, 12.0)) * 0.05
    return body * sing + breath * pulse * (0.3 + 0.7 * sing) + air * drawn


def scream(_i: int) -> np.ndarray:
    """A woman's scream and its own echo below and above it, torn: nothing a throat in the ground should do."""
    g = C.rng(3102)
    parts = [(voice_file("scream_f_1"), 1.42, 0.0, 1.0), (voice_file("scream_f_2"), 0.72, 0.06, 0.75),
             (voice_file("scream_f_3"), 1.13, 0.18, 0.6), (voice_file("scream_f_1"), 0.5, 0.1, 0.45)]
    n = int(2.4 * SR)
    out = np.zeros(n)
    for x, ratio, at, amp in parts:
        y = resample(x / (np.max(np.abs(x)) + 1e-9), ratio)
        s = int(at * SR)
        m = min(len(y), n - s)
        out[s:s + m] += y[:m] * amp
    t = np.arange(n) / SR
    out *= 0.72 + 0.28 * np.sin(2 * np.pi * (31.0 * t + 6.0 * t * t))        # the tremble quickens
    out = np.tanh(out * 1.8)
    out += C.shaped_noise(g, n, C.band(2500.0, 7000.0, 12.0)) * np.abs(out) * 0.12
    for delay, amp in ((0.083, 0.3), (0.171, 0.2), (0.293, 0.12)):
        d = int(delay * SR)
        out[d:] += shape(out, C.band(200.0, 3000.0, 12.0))[:-d] * amp
    return out * envelope(n, 0.01, 0.7)


def gust(i: int) -> np.ndarray:
    g = C.rng(3110 + i)
    n = int((1.5 + 0.2 * i) * SR)
    u = np.linspace(0, 1, n)
    rise = np.sin(np.pi * np.minimum(1.0, u * 1.25) ** 1.6 * 0.5 + np.where(u > 0.8, (u - 0.8) * 5 * np.pi / 2, 0.0)) ** 2
    low = C.shaped_noise(g, n, C.band(90.0, 600.0, 18.0))
    high = C.shaped_noise(g, n, C.band(700.0, 2800.0, 18.0))
    flutter = 0.75 + 0.5 * C.slow_mod(g, n, 4.0, 14.0)
    return (low * rise + high * rise ** 2.5 * 0.55) * flutter * envelope(n, 0.05, 0.3)


def out_flame(_i: int) -> np.ndarray:
    g = C.rng(3120)
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    hiss = C.shaped_noise(g, n, C.band(1800.0, 8000.0, 12.0)) * np.exp(-t / 0.16)
    spit = C.place_events(n, g.integers(0, int(0.45 * SR), 14), lambda: g.standard_normal(90) * np.exp(-np.arange(90) / 18.0), g.uniform(0.6, 2.2, 14))
    puff = np.sin(2 * np.pi * np.cumsum(120.0 * np.exp(-t / 0.2) + 45.0) / SR) * np.exp(-t / 0.09)
    return (hiss + spit * np.exp(-t / 0.3) + puff * 2.4) * envelope(n, 0.004, 0.2)


def howl(i: int) -> np.ndarray:
    """A village dog: the wolf of the library, higher, shorter and thinner, heard across fields."""
    x = voice_file(f"wolf_howl_{i + 1}")
    y = resample(x, (1.5, 1.34, 1.66)[i])[:int(3.2 * SR)]
    t = np.arange(len(y)) / SR
    y = y * (1.0 + 0.18 * np.sin(2 * np.pi * (7.0 + i) * t))
    y = shape(y, C.band(350.0, 3200.0, 12.0))
    out = y.copy()
    d = int(0.21 * SR)
    out[d:] += shape(y, C.band(300.0, 1600.0, 12.0))[:-d] * 0.3
    return out * envelope(len(out), 0.03, 0.8)


BUILD = {"cue_mandrake_scream": scream, "cue_rite_gust": gust, "cue_rite_out": out_flame, "cue_dog_howl": howl}


def stem(cue: str) -> str:
    return cue[len("cue_"):]


def cue_table() -> dict[str, tuple[list[str], str, float, float, float]]:
    """For make_cues.py: cue id -> (streams, bus, volume_db, max_distance, pitch_variation)."""
    return {cue: ([f"{RES}{stem(cue)}_{i + 1}.ogg" for i in range(sp[0])], sp[1], float(sp[2]), float(sp[3]), float(sp[4]))
            for cue, sp in CUES.items()}


def write(x: np.ndarray, name: str, target: float, momentary: bool) -> tuple[float, float, float]:
    x = x - np.mean(x)
    y = x * 10 ** ((target - (C.momentary_max(x) if momentary else C.lufs(x))) / 20)
    y = C.soft_limit(y, -7.0)
    path = OUT / f"{name}.ogg"
    C._encode(y, path)
    d = C.decode(path)
    for _ in range(4):
        if C.true_peak_db(d) <= -6.0:
            break
        y = y * 10 ** (-1.0 / 20)
        C._encode(y, path)
        d = C.decode(path)
    return C.momentary_max(d), C.true_peak_db(d), len(d) / SR


def entry(name: str, purpose: str, recipe: dict) -> dict:
    return {"id": f"rite_{name}", "source": "made", "script": SCRIPT, "purpose": purpose,
            "recipe": {**recipe, "peak_ceiling_dbfs": -6.0, "encode": "libvorbis q6, 48 kHz mono"},
            "files": [f"assets/audio/rite/{name}.ogg"]}


def main() -> int:
    import make_cues
    OUT.mkdir(parents=True, exist_ok=True)
    rows: list[tuple[str, tuple[float, float, float]]] = []
    rows.append(("rite_chant", write(chant(), "rite_chant", CHANT_LUFS, False)))
    entries = [entry("rite_chant", "The wordless singing under the breath during a rite; loops", {"target_lufs": CHANT_LUFS})]
    sources = {"cue_mandrake_scream": "assets/audio/voices/scream_f_1..3.ogg", "cue_dog_howl": "assets/audio/voices/wolf_howl_1..3.ogg"}
    for cue, sp in CUES.items():
        for i in range(sp[0]):
            name = f"{stem(cue)}_{i + 1}"
            rows.append((name, write(BUILD[cue](i), name, sp[5], True)))
            recipe: dict = {"cue": cue, "variant": i + 1, "target_momentary_lufs": sp[5]}
            if cue in sources:
                recipe["shaped_from"] = sources[cue]
            entries.append(entry(name, sp[6], recipe))
    MANIFEST.write_text(json.dumps({"role": "gameplay", "entries": entries}, indent=2) + "\n", newline="\n")
    CUE_DIR.mkdir(parents=True, exist_ok=True)
    for id_, spec in cue_table().items():
        (CUE_DIR / f"{id_}.tres").write_text(make_cues.tres(id_, spec), encoding="utf-8", newline="\n")
    print(f"{'file':26} {'mom.LUFS':>8} {'truepk':>7} {'sec':>5}")
    for name, (m, p, s) in rows:
        print(f"{name:26} {m:8.2f} {p:7.2f} {s:5.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
