"""Large bronze church bell by additive synthesis (art-direction.md 11.2).

Partials follow a real bell's inharmonic series (hum, prime, tierce, quint, nominal, upper partials),
each a pair of slightly detuned sines (so they beat), each with its own decay. A short strike transient
(clapper noise) is added. Deterministic. Run: python tools/audio/synth_bell.py
"""
from __future__ import annotations

import numpy as np

import common as C

SCRIPT = "tools/audio/synth_bell.py"

# ratio to prime, amplitude, T60 seconds, beat Hz between the pair, "strike weight" (how much the
# partial is over-excited right at the impact and dies off fast)
PARTIALS = [
    (0.500, 1.00, 24.0, 0.35, 0.0),   # hum
    (1.000, 0.95, 17.0, 0.55, 0.0),   # prime
    (1.183, 0.70, 12.0, 0.90, 0.2),   # tierce (minor third)
    (1.506, 0.55, 10.0, 1.30, 0.3),   # quint
    (2.000, 0.80, 8.0, 0.70, 0.4),    # nominal
    (2.514, 0.35, 6.0, 1.60, 0.8),
    (2.662, 0.30, 5.5, 1.10, 0.8),
    (3.011, 0.30, 5.0, 1.90, 1.0),
    (4.166, 0.22, 3.6, 2.40, 1.4),
    (5.433, 0.16, 2.6, 3.10, 1.6),
    (6.796, 0.11, 1.9, 2.70, 1.8),
    (8.215, 0.07, 1.3, 3.50, 2.0),
]


def bell(prime_hz: float, dur: float, softness: float, seed: int) -> np.ndarray:
    """softness 0 = full stroke, 1 = very soft: fewer upper partials, slower attack, softer clapper."""
    g = C.rng(seed)
    n = int(dur * C.SR)
    t = np.arange(n) / C.SR
    out = np.zeros(n)
    for ratio, amp, t60, beat, strike in PARTIALS:
        f = prime_hz * ratio
        if f > 0.45 * C.SR:
            continue
        tau = t60 / 6.9078
        a = amp * (1.0 - softness * min(0.65, 0.18 * ratio))      # soft strokes excite upper partials less
        attack = 0.002 + 0.012 * softness + 0.0004 * ratio      # soft strokes rise slower
        env = (1 - np.exp(-t / attack)) * np.exp(-t / tau)
        env *= 1.0 + strike * (1.0 - 0.6 * softness) * np.exp(-t / 0.22)
        for sign, w in ((-1, 0.55), (1, 0.45)):
            ph = g.uniform(0, 2 * np.pi)
            out += a * w * env * np.sin(2 * np.pi * (f + sign * beat / 2) * t + ph)
    # clapper: a bright click and a lower metallic thunk
    clap = C.shaped_noise(g, n, C.band(900, 5200, 12))
    thunk = C.shaped_noise(g, n, C.band(120, 700, 12))
    clap_amp = 0.55 * (1 - 0.8 * softness)
    out += 0.45 * (1 - 0.7 * softness) * thunk * np.exp(-t / 0.045) * (1 - np.exp(-t / 0.001))
    out += clap_amp * 0.8 * clap * np.exp(-t / 0.012) * (1 - np.exp(-t / 0.0006))
    # fade the very end
    fade = int(0.8 * C.SR)
    out[-fade:] *= np.linspace(1, 0, fade) ** 2
    return out


VARIANTS = {
    # name: (prime Hz, seconds, softness, seed, target LUFS, purpose)
    "bell_full": (196.0, 16.0, 0.0, 1101, -20.0,
                  "Full church-bell stroke: hours, Mass, Vespers, Compline, alarm. Long inharmonic tail."),
    "bell_midnight": (196.0, 14.0, 0.7, 1102, -20.0,
                      "Single softer stroke for midnight and for every Shadow rise (one bell stroke)."),
}


def build() -> tuple[list[dict], list[dict]]:
    results, entries = [], []
    for name, (prime, dur, soft, seed, target, purpose) in VARIANTS.items():
        x = bell(prime, dur, soft, seed)
        results.append(C.export(name, x, target, peak_ceiling_db=-6.0))
        entries.append(C.entry(name, SCRIPT, {
            "prime_hz": prime, "seconds": dur, "softness": soft, "seed": seed,
            "partial_ratios": [p[0] for p in PARTIALS], "target_lufs": target, "peak_ceiling_dbfs": -6.0,
            "encode": "libvorbis q6, 48 kHz mono"}, purpose))
    return results, entries


if __name__ == "__main__":
    for r in build()[0]:
        print(r)
