"""Seamless ambience loops by filtered noise: wind, rain on a roof, rain on ground, fire, river.

Noise is shaped in the FFT domain over exactly the loop length and events wrap around, so each
loop is exactly periodic: the last sample flows into the first with no click and no crossfade.
Run: python tools/audio/synth_ambience.py
"""
from __future__ import annotations

import numpy as np

import common as C

SCRIPT = "tools/audio/synth_ambience.py"
LOOP_S = 40.0
N = int(LOOP_S * C.SR)
T = np.arange(N) / C.SR
TARGET = -30.0


def wind_bed(g: np.random.Generator) -> np.ndarray:
    # three bands with their own slow gust curves, plus a faint whistle that drifts
    low = C.shaped_noise(g, N, C.band(60, 320, 12)) * (0.35 + 0.65 * C.slow_mod(g, N, 0.03, 0.12))
    mid = C.shaped_noise(g, N, C.band(200, 1100, 12)) * (0.15 + 0.85 * C.slow_mod(g, N, 0.05, 0.2)) ** 1.5
    hi = C.shaped_noise(g, N, C.band(900, 4200, 12)) * (0.05 + 0.95 * C.slow_mod(g, N, 0.04, 0.15)) ** 3
    whistle = C.shaped_noise(g, N, C.band(520, 640, 24)) * 0.35 * C.slow_mod(g, N, 0.02, 0.07) ** 4
    return 1.0 * low + 0.8 * mid + 0.4 * hi + whistle


def _drops(g, rate_hz: float, f_lo: float, f_hi: float, decay: float, amp_lo: float) -> np.ndarray:
    count = int(rate_hz * LOOP_S)
    starts = g.integers(0, N, count)
    amps = g.uniform(amp_lo, 1.0, count) ** 2
    freqs = g.uniform(f_lo, f_hi, count)
    L = int(decay * 8 * C.SR)
    tk = np.arange(L) / C.SR
    out = np.zeros(N)
    for s, a, f in zip(starts, amps, freqs):
        k = a * np.exp(-tk / decay) * np.sin(2 * np.pi * f * tk)
        out[(s + np.arange(L)) % N] += k
    return out


def rain_roof(g: np.random.Generator) -> np.ndarray:
    hiss = C.shaped_noise(g, N, C.band(1800, 9500, 12)) * (0.8 + 0.2 * C.slow_mod(g, N, 0.05, 0.3))
    body = C.shaped_noise(g, N, C.band(300, 1600, 12)) * 0.35
    ticks = _drops(g, 260, 2200, 6500, 0.004, 0.2)      # small hard patter on tiles and boards
    plinks = _drops(g, 30, 800, 2000, 0.012, 0.3)       # louder drops on a plank
    return hiss + body + 0.55 * ticks / np.std(ticks) + 0.3 * plinks / np.std(plinks)


def rain_ground(g: np.random.Generator) -> np.ndarray:
    soft = C.shaped_noise(g, N, C.band(250, 3200, 12)) * (0.8 + 0.2 * C.slow_mod(g, N, 0.05, 0.3))
    thumps = _drops(g, 140, 150, 600, 0.012, 0.2)       # drops on mud and leaves
    drip = _drops(g, 12, 900, 2400, 0.03, 0.4)          # a few big drops from branches
    return soft + 0.5 * thumps / np.std(thumps) + 0.35 * drip / np.std(drip)


def fire_loop(g: np.random.Generator) -> np.ndarray:
    roar = C.shaped_noise(g, N, C.band(40, 520, 18)) * (0.55 + 0.45 * C.slow_mod(g, N, 0.2, 1.5))
    flutter = C.shaped_noise(g, N, C.band(500, 2400, 12)) * 0.25 * C.slow_mod(g, N, 0.5, 4.0) ** 2
    # crackle: clusters of short band-passed clicks plus occasional pops
    cluster = C.slow_mod(g, N, 0.3, 2.0) ** 3
    count = 520
    starts = g.integers(0, N, count)
    keep = g.uniform(0, 1, count) < cluster[starts] * 1.6
    starts = starts[keep]
    amps = g.uniform(0.15, 1.0, len(starts)) ** 3
    L = int(0.03 * C.SR)
    tk = np.arange(L) / C.SR

    def click() -> np.ndarray:
        f = g.uniform(1500, 5500)
        return np.exp(-tk / g.uniform(0.0008, 0.004)) * np.sin(2 * np.pi * f * tk + g.uniform(0, 6.28))

    crackle = C.place_events(N, starts, click, amps)
    pops = C.place_events(N, g.integers(0, N, 18), lambda: np.exp(-tk / 0.006) * np.sin(2 * np.pi * 420 * tk), g.uniform(0.6, 1.0, 18))
    return roar + flutter + 0.7 * crackle / np.std(crackle) + 0.25 * pops / (np.std(pops) + 1e-9)


def river(g: np.random.Generator) -> np.ndarray:
    base = C.shaped_noise(g, N, C.band(180, 3500, 12))
    out = 0.7 * base
    # gurgle: several bands amplitude-modulated by fast periodic random curves
    for lo, hi, rate in ((300, 700, (3, 9)), (600, 1400, (5, 14)), (1200, 2800, (8, 20)), (2400, 5200, (10, 25))):
        out += 0.5 * C.shaped_noise(g, N, C.band(lo, hi, 18)) * (C.slow_mod(g, N, *rate)) ** 1.5
    out += 0.4 * C.shaped_noise(g, N, C.band(60, 220, 12)) * (0.5 + 0.5 * C.slow_mod(g, N, 0.1, 0.5))
    return out


def waterfall(g: np.random.Generator) -> np.ndarray:
    # a long high fall heard from far off: the air has taken most of the hiss, a heavy low roar is left, surging slowly
    low = C.shaped_noise(g, N, C.band(45, 260, 12)) * (0.75 + 0.25 * C.slow_mod(g, N, 0.15, 0.7))
    mid = C.shaped_noise(g, N, C.band(200, 900, 12)) * (0.6 + 0.4 * C.slow_mod(g, N, 0.4, 2.0))
    hiss = C.shaped_noise(g, N, C.band(900, 3200, 12)) * (0.5 + 0.5 * C.slow_mod(g, N, 0.8, 3.0))
    return 1.0 * low + 0.55 * mid + 0.12 * hiss


LOOPS = {
    "wind_bed": (wind_bed, 3001, "Wind through the valley: gusting low and mid bands, a faint drifting whistle."),
    "rain_roof": (rain_roof, 3002, "Rain on a roof: dense hiss with hard tile patter and a few plank drops."),
    "rain_ground": (rain_ground, 3003, "Rain on mud and leaves: softer patter, low thumps, branch drips."),
    "fire_loop": (fire_loop, 3004, "Hearth or brazier fire: low roar with flutter, clustered crackle and pops."),
    "river": (river, 3005, "River or mill race: broad rush with gurgling bands."),
    "waterfall": (waterfall, 3006, "The Nardis Waterfall from afar: a low surging roar with little hiss."),
}


def build() -> tuple[list[dict], list[dict]]:
    results, entries = [], []
    for name, (fn, seed, purpose) in LOOPS.items():
        x = fn(C.rng(seed))
        results.append(C.export(name, x, TARGET, peak_ceiling_db=-6.0))
        entries.append(C.entry(name, SCRIPT, {
            "loop_seconds": LOOP_S, "seed": seed, "target_lufs": TARGET,
            "method": "FFT-shaped periodic noise, wrapped events", "encode": "libvorbis q6, 48 kHz mono"},
            purpose))
    return results, entries


if __name__ == "__main__":
    for r in build()[0]:
        print(r)
