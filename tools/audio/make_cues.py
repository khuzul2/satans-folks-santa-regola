"""Write content/audio/cue_*.tres (AudioCue resources, architecture.md 10) from the table below.

Run: python tools/audio/make_cues.py   (after make_library.py, build_all.py and make_voices.py). Every stream path must exist.
"""
from __future__ import annotations

import sys

import common as C
import make_ambush
import make_brew
import make_weapon_hits
import make_combat
import make_voices
import make_rite

OUT = C.ROOT / "content" / "audio"
LIB = "res://assets/audio/library/"
SYN = "res://assets/audio/synth/"


def lib(prefix: str, n: int) -> list[str]:
    return [f"{LIB}{prefix}_{i}.ogg" for i in range(1, n + 1)]


def one(path: str) -> list[str]:
    return [path]


# id: (streams, bus, volume_db, max_distance_m (0 = not positional), pitch_variation)
CUES: dict[str, tuple[list[str], str, float, float, float]] = {
    # --- beds and drone: looping, not positional
    "cue_bed_forest_day": (one(LIB + "bed_forest_day.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_forest_quiet": (one(LIB + "bed_forest_quiet.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_outdoor_day": (one(LIB + "bed_outdoor_day.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_outdoor_dusk": (one(LIB + "bed_outdoor_dusk.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_night_crickets": (one(LIB + "bed_night_crickets.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_storm": (one(LIB + "bed_storm.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_birds_day": (one(LIB + "bed_birds_day.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_wind": (one(SYN + "wind_bed.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_rain_roof": (one(SYN + "rain_roof.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_bed_rain_ground": (one(SYN + "rain_ground.ogg"), "Ambience", 0.0, 0.0, 0.0),
    "cue_loop_fire": (one(SYN + "fire_loop.ogg"), "World", 0.0, 18.0, 0.0),
    "cue_loop_river": (one(SYN + "river.ogg"), "World", 0.0, 60.0, 0.0),
    "cue_loop_waterfall": (one(SYN + "waterfall.ogg"), "World", 5.0, 225.0, 0.0),
    "cue_drone_rumble": (one(SYN + "rumble.ogg"), "Drone", 0.0, 0.0, 0.0),
    **{f"cue_drone_{i}": (one(f"{SYN}drone_layer_{i}.ogg"), "Drone", 0.0, 0.0, 0.0) for i in range(1, 7)},
    # --- bells: heard over the whole valley, through the Bells bus (delay + reverb)
    "cue_bell_full": (one(SYN + "bell_full.ogg"), "Bells", -4.0, 450.0, 0.0),
    "cue_bell_midnight": (one(SYN + "bell_midnight.ogg"), "Bells", -4.0, 450.0, 0.0),
    "cue_bell_shadow": (one(SYN + "bell_midnight.ogg"), "World", -6.0, 0.0, 0.0),
    # --- footsteps
    "cue_step_mud": (lib("step_mud", 3), "World", 0.0, 22.0, 0.06),
    "cue_step_water": (lib("step_mud", 3), "World", 3.0, 22.0, 0.12),
    "cue_step_grass": (lib("step_grass", 5), "World", 0.0, 20.0, 0.06),
    "cue_step_stone": (lib("step_stone", 5), "World", 0.0, 26.0, 0.06),
    "cue_step_wood": (lib("step_wood", 5), "World", 0.0, 26.0, 0.06),
    "cue_step_snow": (lib("step_snow", 5), "World", 0.0, 20.0, 0.06),
    # --- doors, gates, locks
    "cue_door_open": (lib("door_open", 4), "World", 0.0, 32.0, 0.04),
    "cue_door_close": (lib("door_close", 4), "World", 0.0, 32.0, 0.04),
    "cue_door_creaky": (one(LIB + "door_creaky.ogg"), "World", 0.0, 32.0, 0.03),
    "cue_door_heavy": (one(LIB + "door_heavy.ogg"), "World", 0.0, 40.0, 0.03),
    "cue_door_locked": (one(LIB + "door_locked.ogg"), "World", 0.0, 24.0, 0.03),
    "cue_gate_cemetery": (one(LIB + "gate_cemetery.ogg"), "World", 0.0, 45.0, 0.03),
    "cue_gate_hall": (one(LIB + "gate_hall.ogg"), "World", 0.0, 45.0, 0.03),
    "cue_trapdoor": (one(LIB + "trapdoor.ogg"), "World", 0.0, 30.0, 0.03),
    "cue_trapdoor_latch": (one(LIB + "trapdoor_latch.ogg"), "World", 0.0, 20.0, 0.03),
    "cue_keys": (one(LIB + "keys.ogg"), "World", 0.0, 14.0, 0.05),
    "cue_lock_pick": (lib("lock_pick", 3), "World", -3.0, 10.0, 0.05),
    "cue_lock_break": (one(LIB + "lock_break.ogg"), "World", 0.0, 18.0, 0.03),
    "cue_chain_unlock": (one(LIB + "chain_unlock.ogg"), "World", 0.0, 24.0, 0.03),
    # --- creatures
    "cue_crow": (lib("crow", 3) + lib("raven", 3), "World", 0.0, 140.0, 0.08),
    # --- combat (M2-14): table and files from make_combat.py; bus Combat, max_distance 0 = flat
    **make_combat.cue_table(),
    # --- night ambushes (P2-D): table and files from make_ambush.py
    **make_ambush.cue_table(),
    # --- each melee weapon's own sound on a body (P3-D): table and files from make_weapon_hits.py
    **make_weapon_hits.cue_table(),
    # --- the bench (CR-2): table and files from make_brew.py
    **make_brew.cue_table(),
    # --- the first rite (CR-3): table and files from make_rite.py
    **make_rite.cue_table(),
    # --- animals and voices from recordings: table and files from make_voices.py (last: its entries win)
    **make_voices.cue_table(),
}


def tres(id_: str, spec: tuple[list[str], str, float, float, float]) -> str:
    streams, bus, vol, dist, pitch = spec
    lines = ['[gd_resource type="Resource" script_class="AudioCue" load_steps=%d format=3]' % (len(streams) + 2), "",
             '[ext_resource type="Script" path="res://src/contracts/audio_cue.gd" id="1"]']
    for i, s in enumerate(streams):
        if not (C.ROOT / s.replace("res://", "")).is_file():
            raise SystemExit(f"{id_}: missing stream {s}")
        lines.append(f'[ext_resource type="AudioStream" path="{s}" id="{i + 2}"]')
    refs = ", ".join(f'ExtResource("{i + 2}")' for i in range(len(streams)))
    lines += ["", "[resource]", 'script = ExtResource("1")', f'id = &"{id_}"',
              f"streams = Array[AudioStream]([{refs}])", f'bus = &"{bus}"', f"volume_db = {vol}",
              f"max_distance = {dist}", f"pitch_variation = {pitch}", ""]
    return "\n".join(lines)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("cue_*.tres"):
        old.unlink()
    for id_, spec in CUES.items():
        (OUT / f"{id_}.tres").write_text(tres(id_, spec), encoding="utf-8", newline="\n")
    print(len(CUES), "cues in", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
