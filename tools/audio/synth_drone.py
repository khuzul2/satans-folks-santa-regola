"""Hurdy-gurdy style drones for the six Satan's Shadow levels, plus a sub-60 Hz rumble.

A bowed string is additive: band-limited sawtooth harmonics whose roll-off follows a slow
bow-pressure curve. The "trompette" is the buzzing bridge: rhythmic bursts of band-passed noise
and a hard-clipped copy of the string. Every loop is exactly periodic (string frequencies sit on
the 1/T grid, noise is shaped in the FFT domain), so the wrap point has no seam.

Layers are STEMS that stack: play layers 1..S together for Shadow S. All are LOOP_S long, so
they stay phase-locked. Run: python tools/audio/synth_drone.py
"""
from __future__ import annotations

import numpy as np

import common as C

SCRIPT = "tools/audio/synth_drone.py"
LOOP_S = 40.0
N = int(LOOP_S * C.SR)
T = np.arange(N) / C.SR
ROOT = 73.416            # D2
SEMI = 2 ** (1 / 12)


def grid(f: float) -> float:
    """Snap a frequency so that it completes a whole number of cycles in the loop."""
    return round(f * LOOP_S) / LOOP_S


def bowed(g: np.random.Generator, f: float, dark: float, press_cycles: int, vib_cycles: int = 0,
          vib_depth: float = 0.0, noise: float = 0.03) -> np.ndarray:
    """One bowed string. dark: 0 bright (1/n roll-off) .. 1 dark (1/n^2)."""
    f = grid(f)
    nh = int(min(48, 0.45 * C.SR / f))
    press = 0.5 + 0.5 * np.sin(2 * np.pi * press_cycles * T / LOOP_S + g.uniform(0, 6.28))
    vib = vib_depth * np.sin(2 * np.pi * vib_cycles * T / LOOP_S) if vib_cycles else 0.0
    out = np.zeros(N)
    for n in range(1, nh + 1):
        expo = 1.0 + dark + 0.7 * (1.0 - press)          # lighter bow -> darker tone
        amp = n ** (-expo)
        out += amp * np.sin(2 * np.pi * n * f * T + n * vib + g.uniform(0, 6.28))
    # bow noise follows the pressure curve
    out += noise * (0.4 + 0.6 * press) * C.shaped_noise(g, N, C.band(f * 1.5, 2500, 12)) * 0.3
    return out / (np.sqrt(np.mean(out * out)) + 1e-12)


def trompette(g: np.random.Generator, string: np.ndarray, rate_hz: float, jitter: float,
              accent: float, decay_s: float = 0.075) -> np.ndarray:
    """Buzzing bridge: rhythmic bursts of noise plus the clipped string. Periodic."""
    count = max(1, int(round(rate_hz * LOOP_S)))
    step = N / count
    starts = (np.arange(count) * step + g.uniform(-jitter, jitter, count) * step) % N
    # strong/weak pattern: every 4th burst is an accent
    amps = np.where(np.arange(count) % 4 == 0, 1.0, 1.0 - accent) * g.uniform(0.75, 1.0, count)
    L = int(0.35 * C.SR)
    tk = np.arange(L) / C.SR
    kern = (1 - np.exp(-tk / 0.003)) * np.exp(-tk / decay_s)
    env = C.place_events(N, starts, lambda: kern, amps)
    buzz = np.clip(string * 4.0, -0.6, 0.6)
    buzz = np.fft.irfft(np.fft.rfft(buzz) * C.band(700, 6000, 12)(np.fft.rfftfreq(N, 1 / C.SR)), N)
    hiss = C.shaped_noise(g, N, C.band(1500, 7000, 12))
    return env * (0.6 * hiss + 0.8 * buzz / (np.std(buzz) + 1e-12))


def sub_rumble(g: np.random.Generator, depth: float, tone_hz: float = 36.7) -> np.ndarray:
    """Everything below 60 Hz: tone with slow beating pair plus shaped noise, slow swell."""
    noise = C.shaped_noise(g, N, lambda fr: (fr < 55) / np.sqrt(1 + (24 / fr) ** 4) * (fr > 14))
    swell = 0.7 + 0.3 * np.sin(2 * np.pi * 2 * T / LOOP_S)
    f1, f2 = grid(tone_hz), grid(tone_hz * 1.0145)
    tone = np.sin(2 * np.pi * f1 * T) + 0.8 * np.sin(2 * np.pi * f2 * T + 1.0)
    y = swell * (0.6 * noise + 0.7 * tone)
    return depth * y / np.sqrt(np.mean(y * y))


def mix(parts: list[tuple[float, np.ndarray]]) -> np.ndarray:
    out = np.zeros(N)
    for gain, p in parts:
        out += gain * p
    return out


def layer(i: int) -> np.ndarray:
    g = C.rng(2000 + i)
    r = ROOT
    if i == 1:    # almost nothing: one distant low string, dark, slow
        return mix([(1.0, bowed(g, r, 1.0, 2, 3, 0.15, 0.01)), (0.35, bowed(g, r * 2, 1.0, 3, 0, 0, 0.0))])
    if i == 2:    # a fifth and a second string tuned a hair off the root: slow beating (0.1 Hz)
        return mix([(1.0, bowed(g, r * 1.5, 0.7, 3, 4, 0.2, 0.02)),
                    (0.8, bowed(g, r * 2 + 0.125, 0.7, 2, 3, 0.15, 0.02)),
                    (0.6, bowed(g, r * 2, 0.7, 2, 3, 0.15, 0.02))])
    if i == 3:    # dissonant minor second against the root, and the first sub rumble
        return mix([(1.0, bowed(g, r * SEMI, 0.5, 4, 5, 0.3, 0.03)),
                    (0.7, bowed(g, r * 2 * SEMI + 0.25, 0.5, 3, 4, 0.25, 0.03)),
                    (0.45, sub_rumble(g, 1.0))])
    if i == 4:    # tritone, slower rasp (about 1.5 per second), faster beating (0.3 Hz)
        s = bowed(g, r * 1.41421, 0.3, 5, 6, 0.4, 0.05)
        s2 = bowed(g, r * 1.41421 * 2 + 0.3, 0.3, 4, 5, 0.35, 0.05)
        return mix([(1.0, s), (0.6, s2), (0.9, trompette(g, s, 1.5, 0.08, 0.45)),
                    (0.5, sub_rumble(g, 1.0, 41.2))])
    if i == 5:    # minor-second cluster an octave up, rasp at 3 per second with accents, louder sub
        s = bowed(g, r * 3.0 * SEMI, 0.15, 6, 7, 0.5, 0.06)
        s2 = bowed(g, r * 3.0 + 0.5, 0.15, 5, 6, 0.45, 0.06)
        return mix([(1.0, s), (0.9, s2), (1.1, trompette(g, s, 3.0, 0.12, 0.6)),
                    (0.55, sub_rumble(g, 1.0, 38.9))])
    # 6: a wailing major seventh high above, dense irregular rasp (~5.5 per second), strongest sub
    s = bowed(g, r * 4 * 0.9439, 0.0, 7, 9, 0.7, 0.08)
    s2 = bowed(g, r * 4 + 0.75, 0.0, 6, 8, 0.6, 0.08)
    s3 = bowed(g, r * 1.41421 * 2, 0.1, 5, 7, 0.5, 0.08)
    return mix([(1.0, s), (0.9, s2), (0.8, s3), (1.3, trompette(g, s3, 5.5, 0.35, 0.5, 0.055)),
                (1.0, trompette(g, s, 2.25, 0.2, 0.3, 0.12)), (0.6, sub_rumble(g, 1.0, 34.6))])


LAYER_PURPOSE = {
    1: "Shadow 1 stem: one distant dark low string (D2), almost nothing.",
    2: "Shadow 2 stem: a fifth and a second string a hair off the octave, 0.125 Hz beating.",
    3: "Shadow 3 stem: dissonant minor second against the root, first sub-60 Hz rumble.",
    4: "Shadow 4 stem: tritone string, slow trompette rasp (1.5/s), faster beating, sub rumble.",
    5: "Shadow 5 stem: minor-second cluster, accented rasp (3/s), brighter bowing, stronger sub.",
    6: "Shadow 6 stem: wailing major seventh, dense irregular rasp, strongest sub. Densest layer.",
}


def build() -> tuple[list[dict], list[dict]]:
    results, entries = [], []
    for i in range(1, 7):
        name = f"drone_layer_{i}"
        results.append(C.export(name, layer(i), -30.0, peak_ceiling_db=-6.0))
        entries.append(C.entry(name, SCRIPT, {
            "loop_seconds": LOOP_S, "layer": i, "seed": 2000 + i, "root_hz": ROOT,
            "target_lufs": -30.0, "stacking": "stems; play layers 1..Shadow together",
            "encode": "libvorbis q6, 48 kHz mono"}, LAYER_PURPOSE[i]))
    g = C.rng(2100)
    rum = sub_rumble(g, 1.0, 36.7) + 0.6 * sub_rumble(C.rng(2101), 1.0, 30.9)
    results.append(C.export("rumble", rum, -30.0, peak_ceiling_db=-6.0))
    entries.append(C.entry("rumble", SCRIPT, {
        "loop_seconds": LOOP_S, "seeds": [2100, 2101], "tones_hz": [36.7, 30.9], "band_hz": [14, 55],
        "target_lufs": -30.0, "encode": "libvorbis q6, 48 kHz mono"},
        "Subterranean sub-60 Hz layer, louder near crypts and the cave."))
    return results, entries


if __name__ == "__main__":
    for r in build()[0]:
        print(r)
