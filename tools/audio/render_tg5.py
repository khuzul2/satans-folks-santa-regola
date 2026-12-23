"""Render the TG5 sound recording offline (art-direction.md 11, implementation-plan.md TG5): 3 minutes of the
M1 mix as the game would play it, using the levels in content/audio/audio_tuning.tres.

  0:00-0:50  day: forest, outdoor, birds; crows; a few steps on mud
  0:50-1:40  dusk: outdoor, quiet forest, wind; Vespers bell (7 strokes) at 1:10
  1:40-3:00  night: crickets, wind; a far dog; Shadow 1 drone, Shadow 2 at 2:20 and Shadow 3 at 2:40
             (each rise is announced by one bell stroke inside the head; the sub-60 Hz rumble joins at Shadow 3)

Writes captures/tg5/tg5_mix_v1.ogg (stereo, 48 kHz) and captures/tg5/tg5_mix_v1_spectrogram.png. Not committed.
Run: python tools/audio/render_tg5.py
"""
from __future__ import annotations

import re
import subprocess
import sys
import tempfile
import wave

import numpy as np
from PIL import Image, ImageDraw

import common as C
import measure as M

SR = C.SR
TOTAL = 180.0
LIB = C.ROOT / "assets" / "audio" / "library"
SYN = C.ROOT / "assets" / "audio" / "synth"
OUT = C.ROOT / "captures" / "tg5"
TUNING = C.ROOT / "content" / "audio" / "audio_tuning.tres"

PHASES = [(0.0, "day"), (50.0, "dusk"), (100.0, "night")]
SHADOW = [(0.0, 1), (140.0, 2), (160.0, 3)]
SHADOW_STROKES = [140.0, 160.0]
VESPERS_AT = 70.0
CROWS = [(8.0, "crow_1", 30.0, -0.6), (23.0, "raven_2", 45.0, 0.5), (38.0, "crow_3", 38.0, -0.3)]
DOG_AT = [(128.0, "../voices/dog_bark_1", 70.0, 0.6), (141.5, "../voices/dog_bark_2", 80.0, 0.6)]
STEPS = (6.0, 16.0, 0.56)       # start, end, spacing (s): a slow walk on mud
LISTENER_TO_TOWER_M = 90.0


def tuning() -> dict:
    txt = TUNING.read_text()

    def table(name: str) -> dict[str, float]:
        m = re.search(name + r" = Dictionary\[StringName, float\]\(\{(.*?)\}\)", txt, re.S)
        return {k: float(v) for k, v in re.findall(r'&"(\w+)": (-?[\d.]+)', m.group(1))}

    def num(name: str) -> float:
        return float(re.search(r"^%s = (-?[\d.]+)" % name, txt, re.M).group(1))

    return {"mix": {"day": table("mix_day"), "dusk": table("mix_dusk"), "night": table("mix_night")},
            "fade": num("fade_db_per_s"), "xfade": num("crossfade_s"), "sum": num("drone_sum_db"), "rumble_db": num("rumble_db"),
            "rumble_min": int(num("rumble_min_shadow")), "interval": num("stroke_interval_s"),
            "silent": num("silent_db")}


def load(path) -> np.ndarray:
    return C.decode(path)


def tile(x: np.ndarray, n: int, offset: int = 0) -> np.ndarray:
    idx = (offset + np.arange(n)) % len(x)
    return x[idx]


def layer_gain(points: list[tuple[float, float]], T: dict, n: int) -> np.ndarray:
    """Linear gain per sample, the AmbienceDirector model: `presence` moves 0..1 over crossfade_s and the
    level is sin(presence*pi/2) (equal power); a present layer glides to a new level at fade_db_per_s."""
    ctl = 0.01
    steps = int(TOTAL / ctl) + 1
    silent = T["silent"]
    out = np.zeros(steps)
    presence, db, k = 0.0, silent, 0
    for i in range(steps):
        t = i * ctl
        while k + 1 < len(points) and points[k + 1][0] <= t:
            k += 1
        tgt = points[k][1]
        wanted = tgt > silent + 0.5
        if wanted:
            db = tgt if presence <= 0.0 else db + np.clip(tgt - db, -T["fade"] * ctl, T["fade"] * ctl)
        presence = presence + np.clip((1.0 if wanted else 0.0) - presence, -ctl / T["xfade"], ctl / T["xfade"])
        out[i] = 10 ** (db / 20) * np.sin(presence * np.pi / 2) if presence > 0 else 0.0
    return np.interp(np.arange(n) / SR, np.arange(steps) * ctl, out)


def place(buf: np.ndarray, x: np.ndarray, at: float, gain_db: float, pan: float = 0.0) -> None:
    s = int(at * SR)
    e = min(s + len(x), buf.shape[1])
    if e <= s:
        return
    g = 10 ** (gain_db / 20)
    l, r = np.sqrt(0.5 * (1 - pan)), np.sqrt(0.5 * (1 + pan))
    buf[0, s:e] += x[:e - s] * g * l
    buf[1, s:e] += x[:e - s] * g * r


def lowpass(x: np.ndarray, hz: float) -> np.ndarray:
    a = np.exp(-2 * np.pi * hz / SR)
    from numpy.fft import irfft, rfft
    n = len(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    mag = 1.0 / np.sqrt(1.0 + (f / hz) ** 2)
    return irfft(rfft(x) * mag, n) if a > 0 else x


def valley(x: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The Bells bus: delay taps 560/1180 ms (pan -/+0.4) then a long dark reverb (predelay 120 ms, wet .35, dry .8)."""
    g = C.rng(77)
    n_ir = int(3.2 * SR)
    t = np.arange(n_ir) / SR
    ir = g.standard_normal(n_ir) * np.exp(-t / 0.85)
    ir = lowpass(ir, 2800.0)
    ir[: int(0.12 * SR)] *= np.linspace(0, 1, int(0.12 * SR))
    ir = np.concatenate([np.zeros(int(0.12 * SR)), ir])
    ir /= np.sqrt(np.sum(ir ** 2)) * 1.0
    taps = [(0.56, -12.0), (1.18, -18.0)]
    n = len(x) + len(ir)
    wet = np.fft.irfft(np.fft.rfft(x, 1 << int(np.ceil(np.log2(n)))) * np.fft.rfft(ir, 1 << int(np.ceil(np.log2(n)))))[:n]
    outL = np.zeros(n)
    outR = np.zeros(n)
    outL[:len(x)] += x * 0.8
    outR[:len(x)] += x * 0.8
    for (d, db), pan in zip(taps, (-0.4, 0.4)):
        s = int(d * SR)
        a = 10 ** (db / 20)
        outL[s:s + len(x)] += x * a * np.sqrt(0.5 * (1 - pan))
        outR[s:s + len(x)] += x * a * np.sqrt(0.5 * (1 + pan))
    outL += wet * 0.35
    outR += np.roll(wet, 37) * 0.35
    return outL, outR


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    T = tuning()
    n = int(TOTAL * SR)
    mix = np.zeros((2, n))
    silent = T["silent"]

    # ---- beds: per-layer target timeline from the phase tables
    layers: dict[str, list[tuple[float, float]]] = {}
    for start, ph in PHASES:
        table = T["mix"][ph]
        for lid in set(k for t in T["mix"].values() for k in t):
            layers.setdefault(lid, [(0.0, silent)])
            layers[lid].append((start, table.get(lid, silent)))
    files = {"cue_bed_forest_day": "bed_forest_day", "cue_bed_forest_quiet": "bed_forest_quiet",
             "cue_bed_outdoor_day": "bed_outdoor_day", "cue_bed_outdoor_dusk": "bed_outdoor_dusk",
             "cue_bed_night_crickets": "bed_night_crickets", "cue_bed_birds_day": "bed_birds_day"}
    for lid, pts in layers.items():
        src = (LIB / f"{files[lid]}.ogg") if lid in files else (SYN / "wind_bed.ogg")
        x = tile(load(src), n)
        mix += 0  # (mono beds, centred)
        y = x * layer_gain(sorted(pts), T, n)
        mix[0] += y
        mix[1] += y

    # ---- Shadow drone: stems 1..S, each lowered by 10 log10(S); rumble from Shadow 3
    stems = {i: tile(load(SYN / f"drone_layer_{i}.ogg"), n) for i in range(1, 4)}
    rumble = tile(load(SYN / "rumble.ogg"), n)
    for i in range(1, 4):
        pts: list[tuple[float, float]] = [(0.0, silent)]
        for t, s in SHADOW:
            pts.append((t, T["sum"] - 10 * np.log10(s) if i <= s else silent))
        y = stems[i] * layer_gain(pts, T, n)
        mix[0] += y
        mix[1] += y
    pts = [(0.0, silent)] + [(t, T["rumble_db"] if s >= T["rumble_min"] else silent) for t, s in SHADOW]
    y = rumble * layer_gain(pts, T, n)
    mix[0] += y
    mix[1] += y
    stroke = load(SYN / "bell_midnight.ogg")
    for t in SHADOW_STROKES:
        place(mix, stroke, t, -6.0)

    # ---- accents: far calls, a little filtered for distance
    for t, name, dist, pan in CROWS + DOG_AT:
        x = lowpass(load(LIB / f"{name}.ogg"), 5000.0 - dist * 20.0)
        place(mix, x, t, -20 * np.log10(max(dist / 35.0, 1.0)), pan)

    # ---- footsteps: mud, never the same file twice
    g = C.rng(5)
    steps = [load(LIB / f"step_mud_{i}.ogg") for i in (1, 2, 3)]
    last, t = -1, STEPS[0]
    while t < STEPS[1]:
        idx = int(g.integers(0, 2))
        idx = idx + 1 if idx >= last >= 0 else idx
        place(mix, steps[idx], t, 0.0, 0.0)
        last = idx
        t += STEPS[2] + g.uniform(-0.04, 0.04)

    # ---- Vespers: 7 strokes at the tower through the valley bus
    bell = load(SYN / "bell_full.ogg")
    gain = 10 ** (min(0.0, 20 * np.log10(112.5 / LISTENER_TO_TOWER_M)) / 20)
    bell_l, bell_r = valley(bell * gain * 10 ** (-4.0 / 20))   # cue_bell_full volume_db
    for k in range(7):
        s = int((VESPERS_AT + k * T["interval"]) * SR)
        e = min(s + len(bell_l), n)
        mix[0, s:e] += bell_l[:e - s]
        mix[1, s:e] += bell_r[:e - s]

    peak = float(np.max(np.abs(mix)))
    print("raw peak %.2f dBFS" % (20 * np.log10(peak)))
    if peak > 10 ** (-1.0 / 20):
        mix *= 10 ** (-1.0 / 20) / peak
    mono = mix.mean(axis=0)
    print("integrated LUFS (mono sum) %.1f, true peak %.1f dBFS" % (C.lufs(mono), C.true_peak_db(mono)))

    pcm = np.round(np.clip(mix, -1, 1).T * 32767).astype("<i2")
    out = OUT / "tg5_mix_v1.ogg"
    with tempfile.TemporaryDirectory() as td:
        wav = f"{td}/t.wav"
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", str(out)], check=True)
    print("wrote", out, round(out.stat().st_size / 1e6, 2), "MB")

    # ---- spectrogram sheet with the timeline
    W = 1800
    img, _ = M.panel(mono, W)
    sheet = Image.new("RGB", (W, M.ROWS_H + 60), (20, 20, 20))
    sheet.paste(img, (0, 40))
    d = ImageDraw.Draw(sheet)
    d.text((4, 2), "TG5 mix v1, 0:00-3:00, 30 Hz-12 kHz. Day | dusk (Vespers bell x7) | night | Shadow 1, 2, 3 (drone, strokes)", fill=(230, 230, 230))
    marks = [(0, "day"), (50, "dusk"), (VESPERS_AT, "Vespers x7"), (100, "night"), (128, "dog"), (140, "Shadow 2"), (160, "Shadow 3")]
    for t, label in marks:
        x = int(t / TOTAL * W)
        d.line([(x, 28), (x, 40 + M.ROWS_H)], fill=(0, 255, 255))
        d.text((x + 3, 16), "%d:%02d %s" % (t // 60, t % 60, label), fill=(0, 255, 255))
    sheet.save(OUT / "tg5_mix_v1_spectrogram.png")
    print("wrote", OUT / "tg5_mix_v1_spectrogram.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
