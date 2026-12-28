"""Shared helpers for the audio synthesis tools: DSP, loudness-leveled .ogg export.

All synthesis is deterministic: every random source is a numpy Generator with a fixed seed,
and every loop is exactly periodic (frequencies on a 1/T grid, noise shaped in the FFT domain
over exactly N samples), so loop points need no crossfade and have no seam.
"""
from __future__ import annotations

import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

SR = 48000
ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "audio" / "synth"

# ---------------------------------------------------------------- loudness (BS.1770 / R128)

_PRE_B = (1.53512485958697, -2.69169618940638, 1.19839281085285)
_PRE_A = (1.0, -1.69065929318241, 0.73248077421585)
_RLB_B = (1.0, -2.0, 1.0)
_RLB_A = (1.0, -1.99004745483398, 0.99007225036621)


def _biquad_mag(b: tuple, a: tuple, n_bins: int) -> np.ndarray:
    w = np.linspace(0.0, np.pi, n_bins)
    z = np.exp(-1j * w)
    num = b[0] + b[1] * z + b[2] * z * z
    den = a[0] + a[1] * z + a[2] * z * z
    return np.abs(num / den)


def k_weight(x: np.ndarray) -> np.ndarray:
    """K-weighted signal (zero-phase magnitude response of the two BS.1770 biquads, 48 kHz)."""
    n = len(x)
    nfft = 1 << int(np.ceil(np.log2(n + 8192)))
    spec = np.fft.rfft(x, nfft)
    mag = _biquad_mag(_PRE_B, _PRE_A, len(spec)) * _biquad_mag(_RLB_B, _RLB_A, len(spec))
    return np.fft.irfft(spec * mag, nfft)[:n]


def lufs(x: np.ndarray) -> float:
    """Integrated loudness (mono, BS.1770-4 with absolute -70 and relative -10 LU gating)."""
    x = np.asarray(x, dtype=np.float64)
    y = k_weight(x)
    block = int(0.4 * SR)
    hop = int(0.1 * SR)
    if len(y) < block:
        y = np.pad(y, (0, block - len(y)))
    cs = np.concatenate([[0.0], np.cumsum(y * y)])
    starts = np.arange(0, len(y) - block + 1, hop)
    ms = (cs[starts + block] - cs[starts]) / block
    keep = ms > 10 ** ((-70 + 0.691) / 10)
    if not keep.any():
        return -120.0
    rel = -0.691 + 10 * np.log10(np.mean(ms[keep])) - 10
    keep &= ms > 10 ** ((rel + 0.691) / 10)
    if not keep.any():
        return -120.0
    return float(-0.691 + 10 * np.log10(np.mean(ms[keep])))


def sample_peak_db(x: np.ndarray) -> float:
    return float(20 * np.log10(max(np.max(np.abs(x)), 1e-12)))


def true_peak_db(x: np.ndarray, over: int = 4) -> float:
    """True-peak estimate: 4x oversampling by FFT zero-padding."""
    n = len(x)
    spec = np.fft.rfft(x)
    up = np.fft.irfft(spec, n * over) * over
    return float(20 * np.log10(max(np.max(np.abs(up)), 1e-12)))


# ---------------------------------------------------------------- noise / filters

def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def shaped_noise(g: np.random.Generator, n: int, shape) -> np.ndarray:
    """Exactly periodic noise: white noise shaped in the FFT domain over n samples.

    shape(freqs_hz) -> linear magnitude. Result is normalised to unit RMS.
    """
    spec = np.fft.rfft(g.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / SR)
    spec *= shape(np.maximum(f, 1e-9))
    spec[0] = 0.0
    y = np.fft.irfft(spec, n)
    return y / (np.sqrt(np.mean(y * y)) + 1e-12)


def band(lo: float, hi: float, slope_db_oct: float = 24.0):
    """Band-pass magnitude shape with smooth skirts."""
    k = slope_db_oct / 6.0206

    def f(fr: np.ndarray) -> np.ndarray:
        fr = np.maximum(fr, 1e-9)
        hp = 1.0 / np.sqrt(1.0 + (lo / fr) ** (2 * k))
        lp = 1.0 / np.sqrt(1.0 + (fr / hi) ** (2 * k))
        return hp * lp

    return f


def slow_mod(g: np.random.Generator, n: int, lo_hz: float, hi_hz: float) -> np.ndarray:
    """Periodic smooth random curve in [0,1] with energy between lo_hz and hi_hz."""
    y = shaped_noise(g, n, lambda fr: ((fr >= lo_hz) & (fr <= hi_hz)).astype(float))
    y = y / 2.5
    return 0.5 + 0.5 * np.tanh(y)


def place_events(n: int, starts: np.ndarray, kernel_fn, amps: np.ndarray) -> np.ndarray:
    """Add event kernels at integer start positions, wrapping around (periodic)."""
    out = np.zeros(n)
    for s, a in zip(starts, amps):
        k = kernel_fn() * a
        idx = (int(s) + np.arange(len(k))) % n
        np.add.at(out, idx, k)
    return out


# ---------------------------------------------------------------- export

def _encode(x: np.ndarray, path: Path, quality: int = 6, rate: int = SR) -> None:
    pcm = np.clip(x, -1.0, 1.0)
    pcm = np.round(pcm * 32767).astype("<i2")
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wav = Path(td) / "t.wav"
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(
            ["ffmpeg", "-y", "-v", "error", "-i", str(wav), "-map_metadata", "-1",
             "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis",
             "-q:a", str(quality), "-ar", str(rate), "-ac", "1", str(path)],
            check=True)


def decode(path: Path) -> np.ndarray:
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "1",
                        "-ar", str(SR), "-"], check=True, capture_output=True)
    return np.frombuffer(r.stdout, dtype="<f4").astype(np.float64)


def export(name: str, x: np.ndarray, target_lufs: float, peak_ceiling_db: float = -1.0,
           peak_mode: str = "true") -> dict:
    """Level to target LUFS, write assets/audio/synth/<name>.ogg, verify on the decoded file.

    If the target would push the peak over the ceiling, a soft tanh limiter shaves the peaks
    (bells); loops simply never need it. Returns a measurement dict.
    """
    x = np.asarray(x, dtype=np.float64)
    path = OUT_DIR / f"{name}.ogg"
    gain_db = target_lufs - lufs(x)
    for _ in range(4):
        y = x * 10 ** (gain_db / 20)
        ceil = 10 ** ((peak_ceiling_db - 1.0) / 20)   # 1 dB codec-overshoot margin
        if np.max(np.abs(y)) > ceil * 0.98:
            # soft limit above 55% of ceiling, keeps the tail untouched
            th = 0.55 * ceil
            a = np.abs(y)
            over = a > th
            y = np.where(over, np.sign(y) * (th + (ceil - th) * np.tanh((a - th) / (ceil - th))), y)
        _encode(y, path)
        d = decode(path)
        got = lufs(d)
        err = target_lufs - got
        if abs(err) < 0.15:
            break
        gain_db += err
    size = path.stat().st_size
    return {"name": name, "lufs": got, "target": target_lufs, "sample_peak": sample_peak_db(d),
            "true_peak": true_peak_db(d), "seconds": len(d) / SR, "bytes": size}


def entry(name: str, script: str, recipe: dict, purpose: str) -> dict:
    return {"id": name, "source": "made", "script": script, "recipe": recipe, "purpose": purpose}


# ---------------------------------------------------------------- short-term loudness for one-shots

def momentary_max(x: np.ndarray) -> float:
    """Loudest 400 ms K-weighted window (ungated, zero-padded below 400 ms), in LUFS.

    The level measure for placed one-shots (steps, doors, calls), which are too short for gating.
    """
    y = k_weight(np.asarray(x, dtype=np.float64))
    block = int(0.4 * SR)
    hop = int(0.05 * SR)
    y = np.concatenate([np.zeros(block - hop), y, np.zeros(block)])
    cs = np.concatenate([[0.0], np.cumsum(y * y)])
    starts = np.arange(0, len(y) - block + 1, hop)
    ms = (cs[starts + block] - cs[starts]) / block
    return float(-0.691 + 10 * np.log10(max(ms.max(), 1e-14)))


def soft_limit(y: np.ndarray, ceil_db: float) -> np.ndarray:
    ceil = 10 ** (ceil_db / 20)
    th = 0.6 * ceil
    a = np.abs(y)
    return np.where(a > th, np.sign(y) * (th + (ceil - th) * np.tanh((a - th) / (ceil - th))), y)
