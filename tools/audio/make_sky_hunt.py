"""The hunt in the sky (game-design.md 8.7): far-off hounds baying, high overhead. Three passes of 26 s.

Made only from the two CC0 dog recordings already in the library (assets/library/freesound-fsd50k/43bf4b9c, 0e1c9cc5; see
voices_audio.json): single barks are cut out by their envelope, then played as short yelps or drawn out into falling bays
(overlapping grains), as many hounds at different distances, with open-air echoes and a little wind. No wolf recording is used.

Run: python3 tools/audio/make_sky_hunt.py
     -> assets/audio/sky_hunt/*.ogg, content/audio/cue_sky_hunt.tres, content_src/assets/manifest/sky_hunt_audio.json
     Deterministic.
"""
from __future__ import annotations

import json

import numpy as np

import common as C
import make_combat as MC

SR = C.SR
OUT = C.ROOT / "assets" / "audio" / "sky_hunt"
CUE = C.ROOT / "content" / "audio" / "cue_sky_hunt.tres"
MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "sky_hunt_audio.json"
SOURCES = {"43bf4b9c": [(4.04, 5.90), (6.42, 7.52), (7.76, 8.90)], "0e1c9cc5": [(1.33, 2.80)]}
LIB = "assets/library/freesound-fsd50k/"
SECONDS = 26.0
PEAK_DB = -9.0            # well under the wolf's howl and the bell (both -6 dBFS)
VOLUME_DB = -7.0
SEEDS = [8701, 8702, 8703]


def barks() -> list[np.ndarray]:
    """Each single bark of the windows: stretches whose 10 ms envelope is within 22 dB of the window's loudest."""
    out: list[np.ndarray] = []
    hop = SR // 100
    for key, windows in SOURCES.items():
        src = C.decode(C.ROOT / f"{LIB}{key}.ogg")
        for start, end in windows:
            x = MC.hp(src[int(start * SR):int(end * SR)], 180.0)
            env = np.array([np.sqrt(np.mean(x[i:i + hop] ** 2)) for i in range(0, len(x) - hop, hop)])
            on = env > env.max() * 10 ** (-22 / 20)
            i = 0
            while i < len(on):
                if not on[i]:
                    i += 1
                    continue
                j = i
                while j < len(on) and on[j]:
                    j += 1
                if j - i >= 8:
                    b = x[i * hop:(j + 2) * hop].copy()[: int(0.45 * SR)]
                    fade(b, 0.008, 0.04)
                    out.append(b / np.max(np.abs(b)))
                i = j
    return out


def fade(x: np.ndarray, a: float, b: float) -> None:
    na, nb = min(int(a * SR), len(x)), min(int(b * SR), len(x))
    x[:na] *= np.linspace(0, 1, na)
    x[len(x) - nb:] *= np.linspace(1, 0, nb)


def bay(g: np.random.Generator, bark: np.ndarray, seconds: float, pitch: float) -> np.ndarray:
    """A bark drawn out: grains read slowly through its loudest part, the pitch lifting and then falling away."""
    grain = int(0.06 * SR)
    hop = grain // 4
    n = int(seconds * SR)
    win = np.hanning(grain)
    out = np.zeros(n + grain)
    norm = np.zeros(n + grain)
    peak = int(np.argmax(np.convolve(bark ** 2, np.ones(grain), "same")))
    lo = max(peak - int(0.05 * SR), 0)
    hi = max(min(peak + int(0.07 * SR), len(bark) - int(grain * 1.6)), lo + 1)
    period = SR / 500.0
    for k in range(0, n, hop):
        t = k / n
        bend = pitch * (0.78 + 0.5 * np.sin(np.pi * min(t / 0.45, 1.0) * 0.5) - 0.55 * (max(t - 0.4, 0.0) / 0.6) ** 1.3)
        at = lo + (hi - lo) * t
        at = int(at + g.uniform(-period, period) * 0.5)
        idx = np.clip(at + np.arange(grain) * bend, 0, len(bark) - 1)
        out[k:k + grain] += np.interp(idx, np.arange(len(bark)), bark) * win
        norm[k:k + grain] += win
    y = out[:n] / np.maximum(norm[:n], 0.3)
    y *= np.minimum(np.linspace(0, 6, n), 1.0) * np.linspace(1, 0, n) ** 0.6
    return y / (np.max(np.abs(y)) + 1e-9)


def air(x: np.ndarray, g: np.random.Generator) -> np.ndarray:
    """Open air over a valley: a few late echoes off the walls and a short diffuse tail."""
    y = np.concatenate([x, np.zeros(SR * 2)])
    out = y.copy()
    for delay, gain, cut in ((0.31, 0.28, 1800.0), (0.57, 0.18, 1200.0), (1.02, 0.1, 800.0)):
        d = int(delay * SR)
        out[d:] += MC.lp(y, cut)[:-d] * gain
    n = int(1.4 * SR)
    ir = g.standard_normal(n) * np.exp(-np.arange(n) / (0.35 * SR))
    ir = MC.lp(ir, 2500.0)
    ir /= np.sqrt(np.sum(ir ** 2))
    size = 1 << int(np.ceil(np.log2(len(y) + n)))
    wet = np.fft.irfft(np.fft.rfft(y, size) * np.fft.rfft(ir, size), size)[: len(y)]
    return (out + wet * 0.35)[: len(x)]


def hunt(seed: int, pool: list[np.ndarray]) -> np.ndarray:
    g = C.rng(seed)
    n = int(SECONDS * SR)
    mix = np.zeros(n)
    for _ in range(6):                                  # one hound after another, each with its own throat and distance
        pitch = g.uniform(0.56, 0.95)
        far = g.uniform(0.0, 1.0)                       # 0 near the head of the pack, 1 far behind
        own = [pool[i] for i in g.choice(len(pool), size=3, replace=False)]
        voice = np.zeros(n)
        t = g.uniform(0.2, 5.0)
        while t < SECONDS - 3.0:
            bark = own[int(g.integers(len(own)))]
            if g.random() < 0.6:                        # a long bay
                call = bay(g, bark, g.uniform(0.6, 1.4), pitch)
            else:                                       # two or three short tongues
                short = MC.rs(bark, pitch * g.uniform(0.95, 1.08))
                gap = np.zeros(int(g.uniform(0.04, 0.12) * SR))
                call = np.concatenate([short, gap] * int(g.integers(2, 4)))
            at = int(t * SR)
            end = min(at + len(call), n)
            voice[at:end] += call[: end - at] * g.uniform(0.6, 1.0)
            t += len(call) / SR + g.uniform(0.8, 4.0)
        voice = MC.hp(MC.lp(voice, 3400.0 - 2300.0 * far), 200.0)
        mix += voice * 10 ** (-11.0 * far / 20)
    mix = air(mix, g)
    swell = 0.45 + 0.55 * np.sin(np.linspace(0.08, np.pi - 0.08, n)) ** 0.8
    mix *= swell
    wind = C.shaped_noise(g, n, C.band(180.0, 900.0, 12.0)) * (0.35 + 0.65 * C.slow_mod(g, n, 0.08, 0.6))
    mix += wind * np.sqrt(np.mean(mix ** 2)) * 10 ** (-13.0 / 20)
    mix = MC.hp(mix, 150.0, 4)
    fade(mix, 2.0, 3.0)
    return mix


def main() -> int:
    pool = barks()
    print(len(pool), "single barks")
    OUT.mkdir(parents=True, exist_ok=True)
    entries = []
    for i, seed in enumerate(SEEDS, 1):
        x = hunt(seed, pool)
        x = MC.hp(C.soft_limit(x / np.max(np.abs(x)) * 10 ** ((PEAK_DB + 2.0) / 20), PEAK_DB - 0.6), 120.0, 4)
        path = OUT / f"sky_hunt_{i}.ogg"
        C._encode(x, path)
        d = C.decode(path)
        while C.true_peak_db(d) > PEAK_DB:
            x = x * 10 ** (-0.4 / 20)
            C._encode(x, path)
            d = C.decode(path)
        print(f"{path.name}: {len(d) / SR:.1f} s, true peak {C.true_peak_db(d):.1f} dBFS, {C.lufs(d):.1f} LUFS")
        entries.append({"id": f"sky_hunt_{i}", "source": "made", "script": "tools/audio/make_sky_hunt.py",
                        "recipe": {"seed": seed, "seconds": SECONDS, "peak_ceiling_dbfs": PEAK_DB, "encode": "libvorbis q6, 48 kHz mono"},
                        "purpose": "The hunt in the sky: far-off hounds overhead (game-design.md 8.7). From CC0 dog recordings.",
                        "derived_from": [f"{LIB}{k}.ogg" for k in SOURCES], "files": [f"assets/audio/sky_hunt/{path.name}"]})
    MANIFEST.write_text(json.dumps({"role": "audio", "entries": entries}, indent=2) + "\n", encoding="utf-8", newline="\n")
    lines = [f'[gd_resource type="Resource" script_class="AudioCue" load_steps={len(SEEDS) + 2} format=3]', "",
             '[ext_resource type="Script" path="res://src/contracts/audio_cue.gd" id="1"]']
    lines += [f'[ext_resource type="AudioStream" path="res://assets/audio/sky_hunt/sky_hunt_{i}.ogg" id="{i + 1}"]'
              for i in range(1, len(SEEDS) + 1)]
    streams = ", ".join(f'ExtResource("{i + 1}")' for i in range(1, len(SEEDS) + 1))
    lines += ["", "[resource]", 'script = ExtResource("1")', 'id = &"cue_sky_hunt"',
              f"streams = Array[AudioStream]([{streams}])", 'bus = &"World"', f"volume_db = {VOLUME_DB}", "max_distance = 600.0",
              "pitch_variation = 0.0", 'subtitle_key = &"SUB_SKY_HUNT"']
    CUE.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
