"""Render a scripted 60-second fight offline and measure it (M2-14; art-direction.md 11.2).

The mix the game would play, in numpy: the day beds at the levels of audio_tuning.tres, the bell stroke, and ~90 combat
cues placed at distances and behind walls; variants picked by the same no-repeat rule as the game (AudioRules.pick_no_repeat),
pitch and volume jitter from the tuning, inverse-distance attenuation (unit_size = max_distance * ratio), occlusion (level cut
and low-pass per wall), the "in combat" duck of AudioRules (attack/release/hold from the tuning) on beds and bell, and the Combat
bus limiter (ceiling -6 dBFS) before the master.

  python tools/audio/render_combat.py [out_dir]       default captures/combat (not committed)

Writes combat_fight_60s.ogg (stereo), combat_fight_spectrogram.png (the whole fight), combat_cues_spectrograms.png (one panel
per cue), combat_measurements.md and .json: loudness and peak of the whole mix, of the Combat bus alone, of every cue file, and
the checks against AD 11.2 (ambience -30 LUFS, voices -20, combat peaks at -6 dBFS).
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import common as C
import make_combat as MC
import make_voices as MV
import measure as M
import render_tg5 as R

SR = C.SR
TOTAL = 60.0
LIB = C.ROOT / "assets" / "audio" / "library"
SYN = C.ROOT / "assets" / "audio" / "synth"
COMBAT = C.ROOT / "assets" / "audio" / "combat"
TUNING = C.ROOT / "content" / "audio" / "audio_tuning.tres"
# cue -> (variations, folder): the synthesised set plus the recorded voices on the Combat bus
CUES: dict[str, tuple[int, Path]] = {name: (sp.count, COMBAT) for name, sp in MC.SPECS.items()}
CUES.update({name: (len(c.cuts), MV.OUT) for name, c in MV.CUES.items() if c.bus == "Combat" and name.startswith(("wolf_", "villager_"))})

# ---- the fight, t in seconds: (cue, distance m, azimuth -1..1, walls). distance 0 = flat. Listener at the origin.
FIGHT: list[tuple[float, str, float, float, int]] = [
    (5.0, "wolf_growl", 22.0, -0.5, 0), (9.0, "wolf_snarl", 12.0, -0.3, 0),
    (11.0, "swing_knife_light", 0.8, 0.3, 0), (11.2, "swing_knife_light", 0.8, 0.3, 0),   # the player is in combat from 11 s
    (11.5, "hit_flesh_blade", 2.0, -0.2, 0), (11.55, "blood_splat", 2.0, -0.2, 0), (11.9, "wolf_yelp", 2.2, -0.2, 0),
    (13.0, "wolf_bite", 1.5, 0.2, 0), (13.1, "pain_breath_minor", 0, 0, 0), (13.5, "blood_drip", 1.0, 0.1, 0),
    (14.5, "dodge", 0.5, 0.0, 0), (15.2, "swing_knife_heavy", 0.8, 0.3, 0), (15.6, "hit_flesh_blade", 2.0, -0.2, 0),
    (15.7, "hit_bone", 2.0, -0.2, 0), (16.4, "wolf_death", 2.5, -0.2, 0), (17.5, "body_fall", 2.5, -0.2, 0),
    (18.5, "blood_drip", 1.0, 0.1, 0), (19.5, "blood_drip", 1.0, 0.1, 0),
    # a bell stroke from the tower while ducked (heard far away, through the Bells bus) is placed in main()
    (21.0, "villager_flee", 28.0, 0.7, 1), (22.0, "villager_pain", 30.0, 0.8, 1), (23.0, "villager_flee", 34.0, 0.8, 2),
    (24.0, "swing_pole_light", 1.0, 0.0, 0), (24.4, "hit_wood", 2.5, 0.0, 0), (25.0, "swing_pole_heavy", 1.0, 0.0, 0),
    (25.5, "hit_stone", 2.5, 0.1, 0), (26.5, "swing_sword_light", 0.9, 0.2, 0), (26.8, "hit_metal", 1.8, 0.0, 0),
    (27.0, "parry_ring", 1.5, 0.0, 0), (27.9, "swing_sword_heavy", 0.9, 0.2, 0), (28.3, "hit_shield_metal", 1.8, 0.0, 0),
    (29.0, "hit_shield_wood", 1.8, 0.1, 0), (29.8, "block", 0.5, 0.0, 0), (30.2, "block", 0.5, 0.0, 0),
    (30.8, "shove", 1.0, 0.0, 0), (31.6, "swing_club_light", 0.9, -0.2, 0), (31.9, "hit_flesh_blunt", 2.0, 0.0, 0),
    (32.4, "swing_club_heavy", 0.9, -0.2, 0), (32.8, "hit_flesh_blunt", 2.0, 0.0, 0), (33.0, "villager_death", 3.0, 0.1, 0),
    (34.5, "swing_axe_light", 0.9, 0.2, 0), (34.8, "hit_wood", 2.0, 0.2, 0), (35.6, "swing_axe_heavy", 0.9, 0.2, 0),
    (35.9, "hit_shield_wood", 2.0, 0.2, 0), (36.3, "hit_wood", 2.0, 0.2, 0),
    (38.0, "bow_draw", 0.6, 0.0, 0), (39.4, "bow_release", 0.8, 0.0, 0), (39.9, "arrow_hit", 18.0, 0.1, 0),
    (41.0, "crossbow_crank_1", 0.6, 0.0, 0), (42.0, "crossbow_crank_2", 0.6, 0.0, 0), (43.0, "crossbow_crank_3", 0.6, 0.0, 0),
    (44.0, "crossbow_crank_4", 0.6, 0.0, 0), (45.2, "crossbow_release", 0.8, 0.0, 0), (45.5, "arrow_hit", 25.0, 0.1, 0),
    (46.5, "throwing_knife_throw", 0.6, 0.0, 0), (46.8, "throwing_knife_hit", 9.0, 0.1, 0),
    (47.5, "wolf_growl", 14.0, 0.4, 0), (48.2, "wolf_bite", 1.2, 0.3, 0), (48.3, "pain_breath_major", 0, 0, 0),
    (48.5, "blood_splat", 1.5, 0.3, 0), (49.0, "pain_breath_grievous", 0, 0, 0), (50.2, "ire_surge", 0, 0, 0),
    (51.0, "swing_sword_heavy", 0.9, 0.2, 0), (51.3, "hit_flesh_blade", 2.0, 0.0, 0), (51.35, "hit_bone", 2.0, 0.0, 0),
    (51.4, "blood_splat", 2.0, 0.0, 0), (51.6, "wolf_death", 2.5, 0.0, 0), (52.5, "body_fall", 2.5, 0.0, 0),
    (53.5, "bandage", 0, 0, 0),
]
COMBAT_START, COMBAT_END = 8.5, 53.0       # set_combat(true) at the first growl heard close, false at the bandage
LIMITER_CEILING_DB = -6.5                  # default_bus_layout.tres, Combat bus: sample ceiling; true peak stays under -6
HEARTBEAT = (49.0, 57.0)                   # Grievous from the wolf's bite to the bandage taking effect
BELL_AT = 19.0


def tuning() -> dict[str, float]:
    txt = TUNING.read_text()

    def num(name: str) -> float:
        return float(re.search(r"^%s = (-?[\d.]+)" % name, txt, re.M).group(1))

    out = {k: num(k) for k in ("combat_volume_jitter_db", "duck_ambience_db", "duck_bells_db", "duck_attack_db_per_s",
                               "duck_release_db_per_s", "combat_release_hold_s", "heartbeat_interval_s", "unit_size_ratio",
                               "occlusion_min_distance_m")}
    out["occ_db"] = [float(v) for v in re.search(r"^occlusion_db = Array\[float\]\(\[(.*?)\]\)", txt, re.M).group(1).split(",")]
    out["occ_hz"] = [float(v) for v in re.search(r"^occlusion_cutoff_hz = Array\[float\]\(\[(.*?)\]\)", txt, re.M).group(1).split(",")]
    return out


def cue_info(name: str) -> tuple[float, float, float]:
    if name in MC.SPECS:
        sp = MC.SPECS[name]
        return sp.volume_db, sp.max_distance, sp.pitch
    c = MV.CUES[name]
    return 0.0, c.max_distance, c.pitch


def pick_no_repeat(count: int, last: int, g: np.random.Generator) -> int:
    """AudioRules.pick_no_repeat."""
    if count <= 1:
        return 0
    idx = int(g.integers(0, count - 1))
    if last >= 0 and idx >= last:
        idx += 1
    return idx


def duck_curve(T: dict, n: int, target_db: float) -> np.ndarray:
    """Linear gain per sample of a bus ducked by `target_db` while in combat (AudioRules.duck_step, 100 Hz control)."""
    ctl = 0.01
    steps = int(TOTAL / ctl) + 1
    cur, hold = 0.0, 0.0
    out = np.zeros(steps)
    was = False
    for i in range(steps):
        t = i * ctl
        inside = COMBAT_START <= t < COMBAT_END
        if was and not inside:
            hold = T["combat_release_hold_s"]
        was = inside
        if not inside and hold > 0:
            hold -= ctl
        tgt = target_db if (inside or hold > 0) else 0.0
        cur = max(cur - T["duck_attack_db_per_s"] * ctl, tgt) if tgt < cur else min(cur + T["duck_release_db_per_s"] * ctl, tgt)
        out[i] = 10 ** (cur / 20)
    return np.interp(np.arange(n) / SR, np.arange(steps) * ctl, out)


def limiter(x: np.ndarray, ceil_db: float, look_ms: float = 4.0, rel_ms: float = 60.0) -> np.ndarray:
    """Look-ahead brick-wall limiter of the Combat bus (stereo array 2 x n)."""
    ceil = 10 ** (ceil_db / 20)
    peak = np.max(np.abs(x), axis=0)
    need = np.minimum(1.0, ceil / np.maximum(peak, 1e-9))
    look = int(look_ms * 1e-3 * SR)
    # hold the minimum over the look-ahead window, then smooth with a release
    g = need.copy()
    for s in range(1, look + 1):
        g[:-s] = np.minimum(g[:-s], need[s:])
    rel = np.exp(-1.0 / (rel_ms * 1e-3 * SR))
    out = np.empty_like(g)
    cur = 1.0
    for i in range(len(g)):
        cur = g[i] if g[i] < cur else cur * rel + (1.0 - rel)
        out[i] = min(cur, g[i])
    return x * np.minimum(out, need)


def lufs_stereo(x: np.ndarray) -> float:
    """BS.1770 integrated loudness of a 2 x n array (channel energies summed, gated)."""
    ys = [C.k_weight(c) for c in x]
    block, hop = int(0.4 * SR), int(0.1 * SR)
    cs = [np.concatenate([[0.0], np.cumsum(y * y)]) for y in ys]
    starts = np.arange(0, len(ys[0]) - block + 1, hop)
    ms = sum((c[starts + block] - c[starts]) / block for c in cs)
    keep = ms > 10 ** ((-70 + 0.691) / 10)
    rel = -0.691 + 10 * np.log10(np.mean(ms[keep])) - 10
    keep &= ms > 10 ** ((rel + 0.691) / 10)
    return float(-0.691 + 10 * np.log10(np.mean(ms[keep])))


def momentary_stereo(x: np.ndarray) -> float:
    ys = [C.k_weight(c) for c in x]
    block, hop = int(0.4 * SR), int(0.1 * SR)
    cs = [np.concatenate([[0.0], np.cumsum(y * y)]) for y in ys]
    starts = np.arange(0, len(ys[0]) - block + 1, hop)
    ms = sum((c[starts + block] - c[starts]) / block for c in cs)
    return float(-0.691 + 10 * np.log10(ms.max()))


def pan_gains(az: float) -> tuple[float, float]:
    return float(np.sqrt(0.5 * (1 - az))), float(np.sqrt(0.5 * (1 + az)))


def main() -> int:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else C.ROOT / "captures" / "combat"
    out_dir.mkdir(parents=True, exist_ok=True)
    T = tuning()
    n = int(TOTAL * SR)
    g = C.rng(2014)
    rng_pitch = C.rng(2015)

    files: dict[str, list[np.ndarray]] = {}
    for name, (count, folder) in CUES.items():
        files[name] = [C.decode(folder / f"{name}_{i + 1}.ogg") for i in range(count)]

    # ---- beds (day, clear) at the levels of audio_tuning.tres, ducked on the Ambience bus
    day = R.tuning()["mix"]["day"]
    bed_files = {"cue_bed_forest_day": "bed_forest_day", "cue_bed_birds_day": "bed_birds_day", "cue_bed_outdoor_day": "bed_outdoor_day"}
    amb = np.zeros(n)
    for lid, db in day.items():
        amb += R.tile(C.decode(LIB / f"{bed_files[lid]}.ogg"), n) * 10 ** (db / 20)
    amb_duck = duck_curve(T, n, T["duck_ambience_db"])
    amb_l = amb * amb_duck
    # ---- the bell: one Compline-like stroke at BELL_AT, 90 m away, on the Bells bus (ducked)
    bell = C.decode(SYN / "bell_full.ogg") * 10 ** ((-4.0 - 20 * np.log10(90.0 / (450.0 * T["unit_size_ratio"]))) / 20)
    bells = np.zeros(n)
    s = int(BELL_AT * SR)
    bells[s:s + len(bell)] += bell[:n - s]
    bells *= duck_curve(T, n, T["duck_bells_db"])

    # ---- the combat bus
    bus = np.zeros((2, n))
    last: dict[str, int] = {}
    placed: list[dict] = []
    events = list(FIGHT)
    b0, b1 = HEARTBEAT
    t = b0
    while t < b1:
        events.append((t, "heartbeat_grievous", 0, 0.0, 0))
        t += T["heartbeat_interval_s"]
    for t, name, dist, az, walls in sorted(events):
        vol, maxd, pv = cue_info(name)
        idx = pick_no_repeat(CUES[name][0], last.get(name, -1), g)
        last[name] = idx
        x = files[name][idx]
        pitch = 1.0 + (rng_pitch.uniform(-pv, pv) if pv > 0 else 0.0)
        if pitch != 1.0:
            x = MC.rs(x, pitch)
        db = vol + float(g.uniform(-T["combat_volume_jitter_db"], T["combat_volume_jitter_db"]))
        if dist > 0 and maxd > 0:
            unit = max(maxd * T["unit_size_ratio"], 1.0)
            db += -20 * np.log10(max(dist / unit, 1.0))
            if dist > maxd:
                continue
            if dist >= T["occlusion_min_distance_m"] and walls > 0:
                w = min(walls, len(T["occ_db"]) - 1)
                db += T["occ_db"][w]
                x = R.lowpass(x, T["occ_hz"][w])
            elif dist > 8.0:
                x = R.lowpass(x, 5000.0)       # the player's own distance filter (attenuation_filter_cutoff_hz default)
        l, r = pan_gains(az if dist > 0 else 0.0)
        s = int(t * SR)
        e = min(s + len(x), n)
        y = x[:e - s] * 10 ** (db / 20)
        bus[0, s:e] += y * l
        bus[1, s:e] += y * r
        placed.append({"t": t, "cue": name, "variant": idx + 1, "dist_m": dist, "walls": walls, "db": round(db, 2)})
    bus_pre = bus.copy()
    bus = limiter(bus, LIMITER_CEILING_DB)

    mix = np.zeros((2, n))
    mix[0] += amb_l + bells
    mix[1] += amb_l + bells
    mix += bus

    # ---- measurements
    res: dict = {"tuning": {k: v for k, v in T.items() if not isinstance(v, list)}}
    res["fight_events"] = len(placed)
    res["no_immediate_repeat"] = all(
        a["variant"] != b["variant"] or CUES[a["cue"]][0] == 1
        for cue in CUES for a, b in zip(*(lambda ev: (ev[:-1], ev[1:]))([p for p in placed if p["cue"] == cue])))
    res["mix"] = {"integrated_lufs": lufs_stereo(mix), "momentary_max_lufs": momentary_stereo(mix),
                  "sample_peak_db": float(20 * np.log10(np.max(np.abs(mix)))),
                  "true_peak_db": max(C.true_peak_db(mix[0]), C.true_peak_db(mix[1]))}
    res["combat_bus_before_limiter"] = {"sample_peak_db": float(20 * np.log10(np.max(np.abs(bus_pre)))),
                                        "limiter_gain_reduction_db_max": float(20 * np.log10(np.max(np.abs(bus_pre)) / np.max(np.abs(bus))))}
    res["combat_bus"] = {"integrated_lufs": lufs_stereo(bus), "momentary_max_lufs": momentary_stereo(bus),
                         "sample_peak_db": float(20 * np.log10(np.max(np.abs(bus)))),
                         "true_peak_db": max(C.true_peak_db(bus[0]), C.true_peak_db(bus[1]))}
    calm = (slice(0, int(4.0 * SR)), slice(int(55.0 * SR), n))
    fight = slice(int(24.0 * SR), int(36.0 * SR))
    res["ambience"] = {"lufs_beds_unducked_whole_minute": C.lufs(amb), "lufs_same_window_unducked_24_36s": C.lufs(amb[fight]),
                       "lufs_in_fight_24_36s": C.lufs(amb_l[fight]), "lufs_after_57_60s": C.lufs(amb_l[int(57.0 * SR):]),
                       "lufs_same_window_unducked_57_60s": C.lufs(amb[int(57.0 * SR):]),
                       "duck_db_at": {f"{tt}s": float(20 * np.log10(amb_duck[int(tt * SR)])) for tt in (4, 9, 12, 30, 52, 54, 56, 59)}}
    res["bell_duck_db_at_19s"] = float(20 * np.log10(duck_curve(T, n, T["duck_bells_db"])[int(BELL_AT * SR)]))

    rows: list[dict] = []
    ok_peak, ok_voice = True, True
    for name in CUES:
        for i, x in enumerate(files[name]):
            tp, mom = C.true_peak_db(x), C.momentary_max(x)
            rows.append({"file": f"{name}_{i + 1}", "momentary_lufs": round(mom, 2), "true_peak_db": round(tp, 2), "seconds": round(len(x) / SR, 2)})
            ok_peak &= tp <= -6.0
    voice_rows = [r for r in rows if re.match(r"(wolf_(growl|snarl|yelp|death)|villager_(pain|death))", r["file"])]
    ok_voice = all(-22.0 <= r["momentary_lufs"] <= -18.0 for r in voice_rows)
    res["checks"] = {
        "every_cue_file_true_peak_at_most_-6_dBFS": bool(ok_peak),
        "fight_mix_true_peak_at_most_-6_dBFS": bool(res["mix"]["true_peak_db"] <= -6.0),
        "combat_bus_true_peak_at_most_-6_dBFS": bool(res["combat_bus"]["true_peak_db"] <= -6.0),
        "voices_momentary_within_-22..-18_LUFS_(target_-20)": bool(ok_voice),
        "ambience_beds_in_the_-30_LUFS_family_(-34..-24)": bool(-34.0 <= res["ambience"]["lufs_beds_unducked_whole_minute"] <= -24.0),
        "ambience_ducked_by_the_tuning_in_the_fight": bool(abs(res["ambience"]["lufs_in_fight_24_36s"] - res["ambience"]["lufs_same_window_unducked_24_36s"] - T["duck_ambience_db"]) < 0.5),
        "ambience_recovered_after_the_fight_(within_1_dB_of_unducked)": bool(abs(res["ambience"]["lufs_after_57_60s"] - res["ambience"]["lufs_same_window_unducked_57_60s"]) < 1.0),
        "no_variant_repeats_twice_in_the_scripted_fight": bool(res["no_immediate_repeat"]),
    }
    res["files"] = rows
    res["placed"] = placed
    (out_dir / "combat_measurements.json").write_text(json.dumps(res, indent=1))

    # ---- audio file
    pcm = np.round(np.clip(mix, -1, 1).T * 32767).astype("<i2")
    out = out_dir / "combat_fight_60s.ogg"
    with tempfile.TemporaryDirectory() as td:
        wav = f"{td}/t.wav"
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", str(out)], check=True)

    # ---- spectrogram of the fight
    W = 1800
    mono = mix.mean(axis=0)
    img, _ = M.panel(mono, W)
    sheet = Image.new("RGB", (W, M.ROWS_H + 70), (20, 20, 20))
    sheet.paste(img, (0, 50))
    d = ImageDraw.Draw(sheet)
    d.text((4, 2), "Scripted fight, 60 s, 30 Hz-12 kHz. Beds and the bell stroke (19 s) sink while in combat (8.5-53 s), return after", fill=(230, 230, 230))
    for tt, label in ((5, "wolf"), (11, "knife"), (19, "bell (ducked)"), (21, "villagers behind walls"), (27, "parry"), (41, "crossbow crank 1-4"),
                      (45, "release"), (50, "Ire"), (53, "bandage")):
        x = int(tt / TOTAL * W)
        d.line([(x, 38), (x, 50 + M.ROWS_H)], fill=(0, 255, 255))
        d.text((x + 3, 24 + 12 * (tt % 2 == 0)), "%d s %s" % (tt, label), fill=(0, 255, 255))
    sheet.save(out_dir / "combat_fight_spectrogram.png")

    # ---- one panel per cue (variant 1)
    names = list(CUES)
    cols, pw, ph = 4, 440, 90
    rows_n = (len(names) + cols - 1) // cols
    big = Image.new("RGB", (cols * pw, rows_n * (ph + 14)), (20, 20, 20))
    db_ = ImageDraw.Draw(big)
    for k, name in enumerate(names):
        x = files[name][0]
        im, _ = M.panel(x, pw - 8)
        im = im.resize((pw - 8, ph))
        cx, cy = (k % cols) * pw, (k // cols) * (ph + 14)
        big.paste(im, (cx + 4, cy + 12))
        r = next(rr for rr in rows if rr["file"] == f"{name}_1")
        db_.text((cx + 4, cy), "%s  %.2fs  %.1f LUFS  pk %.1f" % (name, r["seconds"], r["momentary_lufs"], r["true_peak_db"]), fill=(230, 230, 230))
    big.save(out_dir / "combat_cues_spectrograms.png")

    # ---- table
    md = ["# Combat fight render, measurements", "",
          f"Events: {len(placed)}. Mix integrated {res['mix']['integrated_lufs']:.1f} LUFS, loudest 400 ms {res['mix']['momentary_max_lufs']:.1f} LUFS, "
          f"sample peak {res['mix']['sample_peak_db']:.2f} dBFS, true peak {res['mix']['true_peak_db']:.2f} dBFS.",
          f"Combat bus alone: integrated {res['combat_bus']['integrated_lufs']:.1f} LUFS, true peak {res['combat_bus']['true_peak_db']:.2f} dBFS; "
          f"before the limiter the sample peak was {res['combat_bus_before_limiter']['sample_peak_db']:.2f} dBFS "
          f"(max gain reduction {res['combat_bus_before_limiter']['limiter_gain_reduction_db_max']:.2f} dB).",
          f"Ambience beds: {res['ambience']['lufs_same_window_unducked_24_36s']:.1f} LUFS unducked, {res['ambience']['lufs_in_fight_24_36s']:.1f} in the fight (24-36 s), "
          f"{res['ambience']['lufs_after_57_60s']:.1f} at 57-60 s ({res['ambience']['lufs_same_window_unducked_57_60s']:.1f} unducked). Bell duck at its stroke: {res['bell_duck_db_at_19s']:.1f} dB.", "", "## Checks", ""]
    for k, v in res["checks"].items():
        md.append(f"- {'PASS' if v else 'FAIL'}: {k}")
    md += ["", "## Cue files (momentary = loudest 400 ms)", "", "| file | momentary LUFS | true peak dBFS | s |", "|---|---:|---:|---:|"]
    for r in rows:
        md.append(f"| {r['file']} | {r['momentary_lufs']} | {r['true_peak_db']} | {r['seconds']} |")
    (out_dir / "combat_measurements.md").write_text("\n".join(md) + "\n")
    print("\n".join(md[:20]))
    return 0 if all(res["checks"].values()) else 1


if __name__ == "__main__":
    sys.exit(main())
