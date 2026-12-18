"""Loudness table and spectrogram sheet for assets/audio/synth/*.ogg.

Measures the DECODED .ogg: integrated loudness (BS.1770-4 / EBU R128, K-weighted, gated), sample
peak, true peak (4x oversampled), loop-seam jump. Writes captures/audio/spectrograms.png (not committed).
Run: python tools/audio/measure.py
"""
from __future__ import annotations

import json
import sys

import numpy as np
from PIL import Image, ImageDraw

import common as C

CAP = C.ROOT / "captures" / "audio"
ROWS_H = 150
FMIN, FMAX = 30.0, 12000.0
TARGETS = {"bell_": -20.0}  # prefix -> LUFS; everything else -30


def target_for(name: str) -> float:
    for p, v in TARGETS.items():
        if name.startswith(p):
            return v
    return -30.0


def is_loop(name: str) -> bool:
    return not name.startswith("bell_")


def seam_ratio(x: np.ndarray) -> float:
    """Jump between last and first sample, in units of the typical sample-to-sample step. ~1 = invisible."""
    step = np.std(np.diff(x)) + 1e-12
    return float(abs(x[0] - x[-1]) / step)


def stft_db(x: np.ndarray, cols: int, nfft: int = 4096) -> np.ndarray:
    hop = max(1, (len(x) - nfft) // max(1, cols - 1))
    win = np.hanning(nfft)
    idx = np.arange(cols) * hop
    pad = np.pad(x, (0, nfft))
    frames = np.stack([pad[i:i + nfft] * win for i in idx])
    mag = np.abs(np.fft.rfft(frames, axis=1)).T
    freqs = np.fft.rfftfreq(nfft, 1 / C.SR)
    targets = np.geomspace(FMIN, FMAX, ROWS_H)[::-1]
    out = np.empty((ROWS_H, cols))
    half = (FMAX / FMIN) ** (1.0 / (2 * ROWS_H))
    for r, f in enumerate(targets):
        lo, hi = np.searchsorted(freqs, f / half), np.searchsorted(freqs, f * half)
        if hi > lo:
            out[r] = mag[lo:hi].max(axis=0)
        else:  # low rows: fewer bins than rows, interpolate between neighbours
            k = min(max(np.searchsorted(freqs, f), 1), len(freqs) - 1)
            w = (f - freqs[k - 1]) / (freqs[k] - freqs[k - 1])
            out[r] = mag[k - 1] * (1 - w) + mag[k] * w
    return 20 * np.log10(out + 1e-9)


_STOPS = [(0.0, (0, 0, 8)), (0.25, (60, 10, 100)), (0.5, (190, 40, 70)), (0.75, (250, 160, 20)), (1.0, (255, 255, 220))]


def colorize(db: np.ndarray, ref: float, span: float = 75.0) -> Image.Image:
    v = np.clip((db - (ref - span)) / span, 0, 1)
    rgb = np.zeros(v.shape + (3,))
    for (a, ca), (b, cb) in zip(_STOPS[:-1], _STOPS[1:]):
        m = (v >= a) & (v <= b)
        t = ((v - a) / (b - a))[m][:, None]
        rgb[m] = np.array(ca) * (1 - t) + np.array(cb) * t
    return Image.fromarray(rgb.astype(np.uint8))


def panel(x: np.ndarray, w: int, ref: float | None = None) -> tuple[Image.Image, float]:
    db = stft_db(x, w)
    r = float(np.max(db)) if ref is None else ref
    return colorize(db, r), r


def seam_panel(x: np.ndarray, w: int, secs: float = 2.0) -> Image.Image:
    k = int(secs * C.SR)
    joined = np.concatenate([x[-k:], x[:k]])
    img, _ = panel(joined, w)
    d = ImageDraw.Draw(img)
    for yy in (0, 1, 2, 3, ROWS_H - 4, ROWS_H - 3, ROWS_H - 2, ROWS_H - 1):
        d.point((w // 2, yy), fill=(0, 255, 255))      # tick marks only: the join itself stays visible
    return img


def measure_library() -> bool:
    """Library derivatives: beds integrated -30 LUFS; one-shots by loudest 400 ms (steps/doors/calls -20..-27), true peak <= -6."""
    lib = C.ROOT / "assets" / "audio" / "library"
    ok = True
    print(f"\n{'library file':22} {'LUFS':>7} {'kind':>6} {'truepk':>7} {'sec':>6}")
    for f in sorted(lib.glob("*.ogg")):
        x = C.decode(f)
        bed = f.stem.startswith("bed_")
        lu = C.lufs(x) if bed else C.momentary_max(x)
        tp = C.true_peak_db(x)
        lo, hi = (-31.0, -29.0) if bed else (-28.5, -19.0)
        flag = ""
        if not lo <= lu <= hi:
            flag += "  <-- LEVEL"
        if tp > -6.0:
            flag += "  <-- PEAK"
        ok &= not flag
        print(f"{f.stem:22} {lu:7.2f} {'int' if bed else 'mom':>6} {tp:7.2f} {len(x) / C.SR:6.1f}{flag}")
    return ok


def main() -> int:
    CAP.mkdir(parents=True, exist_ok=True)
    files = sorted(C.OUT_DIR.glob("*.ogg"))
    if not files:
        print("no files in", C.OUT_DIR)
        return 1
    rows, decoded = [], {}
    for f in files:
        x = C.decode(f)
        decoded[f.stem] = x
        name = f.stem
        L, tp, sp = C.lufs(x), C.true_peak_db(x), C.sample_peak_db(x)
        tg = target_for(name)
        rows.append({"name": name, "lufs": round(L, 2), "target": tg, "delta": round(L - tg, 2),
                     "sample_peak": round(sp, 2), "true_peak": round(tp, 2),
                     "seconds": round(len(x) / C.SR, 2), "kb": round(f.stat().st_size / 1024),
                     "seam": round(seam_ratio(x), 2) if is_loop(name) else None})
    print(f"{'file':16} {'LUFS':>7} {'target':>7} {'delta':>6} {'peak':>7} {'truepk':>7} {'sec':>6} {'KB':>5} {'seam':>6}")
    ok = True
    for r in rows:
        flag = "" if abs(r["delta"]) <= 1.0 else "  <-- OUT"
        ok &= not flag
        if r["name"].startswith("bell_") and r["true_peak"] > -6.0:
            flag += "  <-- PEAK"
            ok = False
        if r["kb"] > 2048:
            flag += "  <-- SIZE"
            ok = False
        print(f"{r['name']:16} {r['lufs']:7.2f} {r['target']:7.1f} {r['delta']:6.2f} {r['sample_peak']:7.2f} "
              f"{r['true_peak']:7.2f} {r['seconds']:6.1f} {r['kb']:5d} {'' if r['seam'] is None else r['seam']:>6}{flag}")
    (CAP / "measure.json").write_text(json.dumps(rows, indent=1))

    # ---- sheet
    W, GAP, LABEL = 640, 6, 18
    items: list[tuple[str, Image.Image, Image.Image | None]] = []
    for f in files:
        name = f.stem
        x = decoded[name]
        a, _ = panel(x, W)
        b = seam_panel(x, 320) if is_loop(name) else None
        items.append((name, a, b))
    # cumulative drone stacks 1..N (display only)
    layers = [decoded.get(f"drone_layer_{i}") for i in range(1, 7)]
    if all(l is not None for l in layers):
        acc = np.zeros(len(layers[0]))
        for i, l in enumerate(layers, 1):
            acc = acc + l
            if i >= 2:
                a, _ = panel(acc, W)
                items.append((f"drone stack 1..{i} (sum, display only)", a, seam_panel(acc, 320)))
    cell_w = W + GAP + 320
    cols = 2
    rows_n = (len(items) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (cell_w + GAP), rows_n * (ROWS_H + LABEL + GAP)), (20, 20, 20))
    d = ImageDraw.Draw(sheet)
    for i, (name, a, b) in enumerate(items):
        cx, cy = (i % cols) * (cell_w + GAP), (i // cols) * (ROWS_H + LABEL + GAP)
        d.text((cx + 2, cy + 3), name + ("   | seam: last 2 s + first 2 s, join at cyan ticks" if b else ""), fill=(230, 230, 230))
        sheet.paste(a, (cx, cy + LABEL))
        if b:
            sheet.paste(b, (cx + W + GAP, cy + LABEL))
    ok &= measure_library()
    out = CAP / "spectrograms.png"
    sheet.save(out)
    print("sheet:", out, sheet.size)
    print("ALL WITHIN TARGETS" if ok else "SOME OUT OF TARGET")
    return 0 if ok else 2


if __name__ == "__main__":
    sys.exit(main())
