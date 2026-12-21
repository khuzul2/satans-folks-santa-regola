#!/usr/bin/env python3
"""Writes content/actors/*.tres: the four ActorDefs (en_dummy, en_villager, en_watchman, en_wolf) and their
ArchetypeDefs (arch_*). Run: python tools/ai/gen_content.py   (from the repository root). Numbers live here, not in code."""
from pathlib import Path

OUT = Path("content/actors")
OUT.mkdir(parents=True, exist_ok=True)

LIB = "res://assets/forged/characters/humanoid_animations.res"


def sstr(v):
    return '&"%s"' % v


def gd(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, str):
        return '"%s"' % v
    return repr(v)


class Atk:
    def __init__(self, **kw):
        self.kw = kw


def attack_block(idx, a):
    lines = ['[sub_resource type="Resource" id="Atk%d"]' % idx, 'script = ExtResource("atk")']
    for k, v in a.kw.items():
        if k in ("id", "clip", "weapon_move", "start_cue", "hit_cue"):
            lines.append("%s = %s" % (k, sstr(v)))
        else:
            lines.append("%s = %s" % (k, gd(v)))
    return "\n".join(lines) + "\n"


def archetype(aid, brain, models, clips, attacks, unarmed=None, **fields):
    ext = ['[gd_resource type="Resource" script_class="ArchetypeDef" format=3]', "",
           '[ext_resource type="Script" path="res://src/ai/archetype_def.gd" id="arch"]',
           '[ext_resource type="Script" path="res://src/ai/attack_def.gd" id="atk"]']
    for i, m in enumerate(models):
        ext.append('[ext_resource type="PackedScene" path="%s" id="m%d"]' % (m, i))
    body = "\n".join(ext) + "\n\n"
    allatk = list(attacks) + ([unarmed] if unarmed else [])
    for i, a in enumerate(allatk):
        body += attack_block(i, a) + "\n"
    body += "[resource]\nscript = ExtResource(\"arch\")\n"
    body += "id = %s\n" % sstr(aid)
    body += "brain = %d\n" % brain
    if models:
        body += "models = Array[PackedScene]([%s])\n" % ", ".join('ExtResource("m%d")' % i for i in range(len(models)))
    body += "clips = Dictionary[StringName, StringName]({%s})\n" % ", ".join('&"%s": &"%s"' % (k, v) for k, v in clips.items())
    body += "attacks = Array[ExtResource(\"atk\")]([%s])\n".replace('ExtResource("atk")', "Resource") % ""
    refs = ", ".join('SubResource("Atk%d")' % i for i in range(len(attacks)))
    body = body.replace("attacks = Array[Resource]([])\n", "attacks = Array[ExtResource(\"atk\")]([%s])\n" % refs)
    if unarmed:
        body += 'unarmed_attack = SubResource("Atk%d")\n' % len(attacks)
    for k, v in fields.items():
        if k.startswith("cue_") or k in ("hand_bone", "hit_flesh_cue"):
            body += "%s = %s\n" % (k, sstr(v))
        elif isinstance(v, tuple):
            body += "%s = Vector3(%s)\n" % (k, ", ".join(repr(x) for x in v))
        else:
            body += "%s = %s\n" % (k, gd(v))
    (OUT / ("%s.tres" % aid)).write_text(body, encoding="utf-8", newline="\n")


def actor(aid, **kw):
    s = '[gd_resource type="Resource" script_class="ActorDef" format=3]\n\n'
    s += '[ext_resource type="Script" path="res://src/contracts/actor_def.gd" id="1"]\n'
    scene = kw.pop("scene")
    s += '[ext_resource type="PackedScene" path="%s" id="2"]\n\n[resource]\nscript = ExtResource("1")\n' % scene
    s += "id = %s\nname_key = %s\n" % (sstr(aid), sstr(aid.upper() + "_NAME"))
    s += 'scene = ExtResource("2")\n'
    for k, v in kw.items():
        if k in ("brain", "combat_profile", "weapon_id", "voice_id"):
            s += "%s = %s\n" % (k, sstr(v))
        else:
            s += "%s = %s\n" % (k, gd(v))
    (OUT / ("%s.tres" % aid)).write_text(s, encoding="utf-8", newline="\n")


HUM_CLIPS = {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "stagger": "Hit_Chest", "stagger_head": "Hit_Head", "knockdown": "Hit_Knockback",
             "cower": "Cower", "block": "Sword_Block", "flinch": "Hit_Chest", "death": "Death01"}
V = "res://assets/forged/characters/en_villager/en_villager.glb"
VF = "res://assets/forged/characters/en_villager_f/en_villager_f.glb"
W = "res://assets/forged/characters/en_watchman/en_watchman.glb"

PUNCH = Atk(id="punch", clip="Melee_Hook", clip_hit_start_s=0.2, clip_hit_end_s=0.34, kind=0, windup_s=0.5, recover_floor_s=0.3, min_range=0.0, max_range=1.1,
            reach_m=1.0, arc_deg=70.0, damage=6.0, stagger=15.0, severity=1, weight=1.0, melee_token=True,
            start_cue="swing_knife_light", hit_cue="hit_flesh_blunt")

archetype("arch_dummy", 0, [V], dict(HUM_CLIPS), [], block_chance=0.4, block_hold_s=0.7, block_cooldown_s=1.0,
          immortal=True, ragdoll=True, cue_pain="villager_pain", hit_flesh_cue="hit_flesh_blunt", turn_rate_deg=240.0)

archetype("arch_villager", 1, [V, VF], dict(HUM_CLIPS, flee="Jog_Fwd"),
          [Atk(id="thrust", clip="Pole_Thrust", weapon_move="mv_pitchfork_light_1", kind=0, windup_s=0.7,
               recover_floor_s=0.55, clip_hit_start_s=0.4, clip_hit_end_s=0.52, min_range=0.6, max_range=2.0,
               reach_m=2.2, arc_deg=50.0, weight=1.0, start_cue="swing_pole_light", hit_cue="hit_flesh_blade")],
          unarmed=PUNCH, walk_speed=1.3, run_speed=3.4, flee_speed=4.6, circle_radius=3.0, circle_speed=1.4,
          attack_cooldown_s=1.6, cooldown_jitter_s=0.8, block_chance=0.0, flee_health_frac=0.5, flee_on_ally_death=True,
          flee_on_disarm=True, cue_pain="villager_pain", cue_death="villager_death", cue_flee="villager_flee",
          hand_bone="hand_r", hand_offset=(0.0, 0.0, 0.0), hand_rotation_deg=(0.0, 0.0, 0.0))

archetype("arch_watchman", 1, [W], dict(HUM_CLIPS),
          [Atk(id="slash", clip="Sword_Regular_C", weapon_move="mv_sword_light_1", kind=0, windup_s=0.5,
               recover_floor_s=0.5, min_range=0.0, max_range=1.5, reach_m=1.5, arc_deg=100.0, weight=3.0,
               start_cue="swing_sword_light", hit_cue="hit_flesh_blade"),
           Atk(id="overhead", clip="Sword_Attack", weapon_move="mv_sword_heavy", kind=1, windup_s=0.85,
               recover_floor_s=0.6, min_range=0.0, max_range=1.5, reach_m=1.5, arc_deg=90.0, weight=1.0,
               start_cue="swing_sword_heavy", hit_cue="hit_flesh_blade")],
          unarmed=PUNCH, walk_speed=1.4, run_speed=3.6, flee_speed=4.2, circle_radius=2.6, circle_speed=1.5,
          attack_cooldown_s=1.0, cooldown_jitter_s=0.5, block_chance=0.75, spacing_m=1.9, guard_range_m=2.6, guard_roll_s=0.5, guard_hold_s=1.0, combo_chance=0.5, block_react_min_s=0.08,
          block_react_max_s=0.32, block_hold_s=0.9, block_cooldown_s=1.1, block_budget=4.0, parry_window_s=0.22,
          cue_pain="villager_pain", cue_death="villager_death", hand_bone="hand_r", hand_rotation_deg=(0.0, 0.0, 0.0))

archetype("arch_wolf", 2, [], {"idle": "Idle", "walk": "Walk", "run": "Run", "stagger": "Hit", "knockdown": "Hit_Heavy",
                                "death": "Death", "flinch": "Hit"},
          [Atk(id="wolf_bite", clip="Attack", kind=0, windup_s=0.55, recover_floor_s=0.8, clip_hit_start_s=0.292,
               clip_hit_end_s=0.417, active_min_s=0.28, min_range=0.0, max_range=2.8, reach_m=1.3, arc_deg=90.0,
               damage=10.0, stagger=25.0, severity=1, weight=1.0, lunge_speed=8.0, start_cue="wolf_snarl",
               hit_cue="wolf_bite")],
          walk_speed=1.6, run_speed=6.2, flee_speed=6.5, accel=30.0, turn_rate_deg=540.0, circle_radius=4.2,
          circle_speed=3.0, circle_flip_s=4.0, engage_range=30.0, lose_range=50.0, attack_cooldown_s=0.8,
          cooldown_jitter_s=0.5, lone_aggression=0.6, lunge_gap_s=0.4, lunge_max_at_once=2, lit_lunge_max_at_once=1, lit_ring_bonus_m=1.5, lit_cooldown_mult=1.25, retreat_after_hits=1, retreat_s=0.9, ragdoll=False, perception_beast=True,
          sight_cone_deg=140.0, eye_height=0.7, body_radius=0.35, body_height=0.9, cue_pain="wolf_yelp",
          cue_death="wolf_death", cue_alert="wolf_growl", torch_hold_m=5.0, trail_follow_m=30.0, torch_hold_s=6.0, pack_flank=True,
          lunge_from_m=2.8, knockdown_s=1.6, hit_flesh_cue="wolf_bite")

actor("en_dummy", scene="res://scenes/actors/en_dummy.tscn", brain="dummy", combat_profile="en_dummy", health=120.0,
      armour=0.0, severity=0, poise_max=100.0, faction=0)
actor("en_villager", scene="res://scenes/actors/en_villager.tscn", brain="villager", combat_profile="en_villager",
      health=40.0, armour=0.0, severity=1, poise_max=100.0, weapon_id="wpn_pitchfork", faction=0)
actor("en_watchman", scene="res://scenes/actors/en_watchman.tscn", brain="watchman", combat_profile="en_watchman",
      health=60.0, armour=0.1, severity=1, poise_max=100.0, weapon_id="wpn_sword", from_shadow=1, faction=0)
actor("en_wolf_timber", scene="res://scenes/actors/en_wolf.tscn", brain="wolf", combat_profile="en_wolf_timber", health=35.0,
      armour=0.0, severity=1, poise_max=60.0, faction=3, age_group=2, from_shadow=1, aggression_on_blood=0.5)
print("ok")
