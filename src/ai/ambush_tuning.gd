class_name AmbushTuning
extends Resource
## The numbers of a night ambush in the combat yard (game-design.md 8.8, "Hordes in combat"; M2-18). Lives in
## content/rules/ambush_tuning.tres. Nothing here is code: the director, the coordinator and the player's multi-hit read it.

const PATH: String = "res://content/rules/ambush_tuning.tres"

@export_group("Tokens")
@export var fodder_pool: int = 4                     # melee tokens of the fodder tier, separate from the 2 melee and 1 ranged of 8.6
@export_group("Wave")
@export var fodder_min: int = 14                     # the total: two bursts of burst_fodder_min..max, plus the stragglers
@export var fodder_max: int = 20
@export var burst_fodder_min: int = 6                # fodder in each of the two bursts
@export var burst_fodder_max: int = 8
@export var burst_gap_min_s: float = 4.0             # first burst to the second
@export var burst_gap_max_s: float = 6.0
@export var straggler_min: int = 2                   # the loose ones that come after the second burst
@export var straggler_max: int = 4
@export var straggler_delay_s: float = 7.0           # second burst to the stragglers
@export var elite_min: int = 1
@export var elite_max: int = 2
@export var alive_max: int = 16                      # wave actors alive at once
@export var bursts_min: int = 3                     # two bursts and the stragglers
@export var bursts_max: int = 3
@export var spawn_min_m: float = 25.0                # from the player; clamped to what the yard allows
@export var spawn_max_m: float = 40.0
@export var ring_min_m: float = 11.0                  # P3-L: the bursts stand this far from the player (a ring inside the thick mist), not at the yard's walls
@export var ring_max_m: float = 13.0
@export var spawn_fallback_min_m: float = 16.0       # when the yard has no spot as far as spawn_min_m
@export var edge_inset_m: float = 2.0                # spawns keep this far from the yard walls
@export var yard_min_x: float = -19.4
@export var yard_max_x: float = 19.4
@export var yard_min_z: float = -14.0
@export var yard_max_z: float = 19.4
@export var cluster_radius_m: float = 3.0            # a burst stands scattered in a ring this wide
@export var cluster_gap_m: float = 1.3
@export var first_wave_fodder_scale: float = 1.0     # the first meeting with a wave type (8.8): a smaller wave
@export_group("Tell")
@export var tell_s: float = 20.0                     # prototype 20 s (GD 20 to 60 s); the mist closes in over the last mist_in_s of it
@export var tell_moan_every_s: float = 2.6
@export var tell_moan_start_m: float = 38.0          # the first moan comes from this far, the last from tell_moan_end_m
@export var tell_moan_end_m: float = 20.0
@export var tell_moan_pitch: float = 1.0
@export var tell_moan_db: float = 0.0
@export var far_mark_rise_m: float = 2.5            # P3-L: marks beyond the yard walls stand this high (the eyes of Red Eyes loom over the wall tops)
@export var mark_min_m: float = 12.0                 # the extra marks of a tell (eyes, torches, graves) stand at least this far from the player
@export var mark_seen_min_m: float = 14.0            # in the valley the marks (graves, straw men, candles) come in to between these: 30 m off they are lost in the night
@export var mark_seen_max_m: float = 19.0
@export var tell_fog_in_s: float = 5.0               # the weather's fog rolls in over this long
@export var subtitle_s: float = 3.2
@export_group("Mist")
@export var mist_in_s: float = 10.0                  # the local mist thickens over this long, the last part of the tell
@export var mist_out_s: float = 6.0                  # ...and thins this long after the wave
@export var mist_radius_m: float = 24.0              # the ellipsoid of fog round the player (half the size)
@export var mist_height_m: float = 2.5
@export var mist_density: float = 0.2                # FogMaterial density at full strength. P3-P: measured in the render (tools/capture/mist_posts), it is the real extinction: a man-shape is clear at 6 m, faint at 8, gone by 10
@export var mist_edge_fade: float = 0.35
@export var mist_ground_height_m: float = 1.0       # P3-L: a ground layer this deep under the player's knees..., twice the density: the mist pools at the feet
@export var mist_ground_density_x: float = 1.5
@export var mist_emission: float = 0.8              # P3-P: the self-light of the mist: the grey-blue backdrop (display luma about 0.22) a dark man-shape stands out against; the lantern lights the rest
@export var mist_lantern_scale: float = 0.55         # the held light reaches this share of its range at full mist
@export var mist_albedo_scale: float = 0.5           # the mist's colour is darkened by this: night mist is dim grey-blue, it is not a lit backdrop
@export var mist_flame_fog_energy: float = 0.18     # how much the held flame scatters in the mist (1 = a full lamp; far less, or a halo fills the screen)
@export var mist_extinction_k: float = 1.0            # P3-P: sight in the mist = ln(4) / (k * density * strength): 6.9 m at full strength, the distance where a man-shape has lost three quarters of its contrast; k fitted to the rendered image (mist_posts capture: the rolling noise and the ground layer make the real extinction about the density)
@export var mist_thick_min_m: float = 6.0            # P3-L: the mist is "thick" when the player sees between these (AmbushMist.is_thick)
@export var mist_thick_max_m: float = 8.0
@export var mist_noise_floor: float = 0.5            # the noise of the mist never thins below this share of its density
@export var mist_noise_frequency: float = 0.07       # of the 3D noise that makes the mist roll
@export var mist_swirl_rad_s: float = 0.12           # the volume turns on its axis at this speed: the density rolls past the eye
@export var mist_visibility_m: float = 7.5           # the mist is "thick" when the player sees this far: tests and the proof harness read it
@export_group("Darkness")
@export var darkness_in_s: float = 8.0               # "Darkness falls deeper...": closes in over this long
@export var darkness_start_m: float = 3.5            # at full darkness the dark starts this far from the player...
@export var darkness_black_m: float = 10.0           # ...and is near pitch black from here
@export var darkness_open_inner_m: float = 1600.0      # before it begins, the dark is out beyond this
@export var darkness_open_outer_m: float = 2400.0
@export var darkness_sky_horizon_m: float = 12.0     # P3-P: the sky counts as this far at the horizon and this far overhead (the yard's walls stand 20 to 40 m off): the sky and the ground go dark by the same ramp, so no hard band stands between a lit yard and a black sky. The dark takes the horizon first and climbs
@export var darkness_sky_zenith_m: float = 7.0
@export var darkness_mist_lift: float = 0.6          # P3-L: at full mist the veil is this much thinner, so the mist rising shows through it
@export var darkness_max_alpha: float = 0.985
@export var darkness_glow_lo: float = 0.25           # pixels brighter than this are spared (eyes, lamp flames)
@export var darkness_glow_hi: float = 0.55
@export var darkness_out_s: float = 6.0              # after the mist has gone, the dark lifts over this long
@export_group("Reveal")                              # LOOK-8: one enemy in a shaft of moonlight before the attack (AmbushReveal)
@export var reveal_distance_min_m: float = 8.5
@export var reveal_distance_max_m: float = 10.5
@export var reveal_half_angle_deg: float = 35.0      # within this of where the player looks when the stage starts
@export var reveal_clearance_m: float = 0.9          # open ground round the figure
@export var reveal_tries: int = 120
@export var reveal_darkness_in_s: float = 3.0          # in a night ambush the dark closes in over this long before the shaft (it lifts over the rest of the tell)
@export var reveal_apart_m: float = 3.5              # no post and no other body this near the spot
@export var reveal_fade_in_s: float = 1.4
@export var reveal_hold_min_s: float = 2.0
@export var reveal_hold_max_s: float = 4.0
@export var reveal_fade_out_s: float = 1.2
@export var reveal_break_m: float = 6.0              # the player this near ends it at once
@export var reveal_leave_m: float = 30.0             # ...and so does the player this far off (he has left)
@export var reveal_break_fade_s: float = 0.25        # the light's fade when it is ended early
@export var reveal_turn_deg: float = 125.0           # the figure's facing, turned this far from the player (half turned away)
@export var reveal_light_color: Color = Color(0.56, 0.68, 0.95, 1.0)
@export var reveal_light_energy: float = 8.0
@export var reveal_light_fog_energy: float = 2.0     # the SpotLight's volumetric fog energy (the fade is its light energy alone)
@export var reveal_light_back_m: float = 6.0         # the light stands this far beyond the figure...
@export var reveal_light_side_m: float = 6.0         # ...this far to one side...
@export var reveal_light_height_m: float = 13.0       # ...and this high
@export var reveal_light_aim_m: float = 1.5          # it aims at this height on the figure
@export var reveal_light_angle_deg: float = 13.0
@export var reveal_light_edge: float = 2.0           # the cone's soft rim (spot_angle_attenuation): no crisp pool on the ground
@export var reveal_light_shift_k: float = 0.8        # the shaft's middle is this share of reveal_fog_back_m behind the figure
@export var reveal_rim_strength: float = 0.35         # the edge of light on the figure (shaders/reveal_rim)...
@export var reveal_rim_power: float = 2.5             # ...higher is thinner
@export var reveal_fog_density: float = 1.1
@export var reveal_fog_albedo: Color = Color(0.6, 0.68, 0.82, 1.0)
@export var reveal_fog_emission: Color = Color(0.0, 0.0, 0.0, 1.0)
@export var reveal_fog_radius_m: float = 4.5         # the cone of local mist at its foot
@export var reveal_fog_foot_m: float = 3.0           # ...which reaches this far under the ground...
@export var reveal_fog_back_m: float = 5.5           # ...which stands this far behind the figure
@export var reveal_veil_inner_m: float = 1.6         # where the darkness veil is down: the hole round the beam, whole within this...
@export var reveal_veil_outer_m: float = 6.5         # ...and gone from this
@export var reveal_veil_k: float = 1.0               # 1 = the hole is wholly clear
@export var reveal_veil_back_k: float = 0.35         # ...but only this much on walls and sky well behind the figure

@export_group("Types")
@export var types: Array[AmbushType] = []
@export var shade_flame_hold_m: float = 4.0          # shades never come this close to a held flame
@export var shade_flame_cone_deg: float = 110.0      # the 4 m ring holds only on the lit side of a held flame: this far either side of where the player looks...
@export var shade_flame_back_m: float = 0.6          # ...behind that the dark side comes to within this of the flame, so a shade can strike from there
@export var shade_nerve_s: float = 2.2              # a shade held off by a held flame this long gathers its nerve...
@export var shade_brave_s: float = 8.0              # ...and ignores that flame (never a lamp's) for this long: it runs in, strikes, and is driven out again
@export var shade_lamp_margin_m: float = 0.0         # ...nor inside a lamp's light plus this much
@export var shade_blink_cone_deg: float = 28.0       # a held light turned on a shade within this angle...
@export var shade_blink_range_m: float = 11.0        # ...and this far, for blink_after_s, makes it blink elsewhere
@export var shade_blink_after_s: float = 0.45
@export var shade_blink_cooldown_s: float = 2.5
@export var shade_blink_min_m: float = 7.0
@export var revive_s: float = 4.5                    # the Revived lie this long, then stand again (unless beheaded, burned or head-struck)
@export var revive_max: int = 1                      # ...at the most this many times (a wave must end)
@export var revive_health_frac: float = 0.6
@export var revive_head_blow_damage: float = 27.0    # a killing melee blow to the head of a Revived ends it for good when heavy, a riposte, or of this damage (HitInfo.damage: before Ire, armour and the head multiplier) and more
@export var rise_announce_db: float = 4.0           # P3-L: the spades are heard from the first grave as the burst is made
@export var rise_s: float = 3.2                      # coming up out of the ground: hands first, then head and torso, then it stands
@export var rise_stagger_s: float = 2.5              # the Revived of one burst begin their rise up to this long apart
@export var rise_spawn_min_m: float = 9.0            # the graves of the Revived are this near to the player, to be seen, at the least...
@export var rise_spawn_max_m: float = 20.0
@export var rise_first_min_m: float = 4.0             # P3-P: the first grave is dug this far ahead of where the player looks (4 to 6 m), inside the thick mist's sight: one full rise is always seen
@export var rise_first_max_m: float = 6.0
@export var rise_first_spread_rad: float = 0.22       # ...within this angle of the line of sight
@export var rise_clear_radius_m: float = 3.0          # P3-P: the mist thins in a sphere of this radius round a rising grave...
@export var rise_clear_k: float = 2.4                 # ...by this many times its own density (the ground layer too; what is left of it is a film)
@export var rise_clear_extra_s: float = 3.0           # ...for the rise and this long after it
@export var rise_glow_energy: float = 2.2             # P3-P: and a faint cold glow of the disturbed earth lights the hands and the head
@export var rise_glow_range_m: float = 5.5
@export var rise_glow_color: Color = Color(0.55, 0.8, 0.62, 1.0)
@export var rise_clearance_m: float = 1.1            # a grave has this much open ground round it (no wall, no crate)
@export var rise_sink_s: float = 1.4                 # a Revived that is struck down is taken by the earth over this long, then rises again
@export var rise_depth_m: float = 1.9                # it starts this far under the ground
@export var grave_burst_keep: int = 24               # earth bursts kept in the yard at once
@export var brigand_rout_frac: float = 0.75          # the band flees when this share of it is down
@export var brigand_escape_m: float = 16.0           # a brigand that flees this far is gone into the dark
@export_group("P3-F waves")
@export var straw_seen_half_deg: float = 42.0         # the Straw Men: seen from this far off the player's line of sight (the view of a wide screen)
@export var straw_free_m: float = 2.6                 # P3-N: nearer than this a straw man is no longer held by the eye: the stare keeps the far ones still, not the ones at your throat
@export var straw_rustle_every_s: float = 1.6         # a straw man that moves unseen rustles this often
@export var straw_crawl_speed: float = 0.7            # a severed piece of a straw man crawls toward the player at this speed...
@export var straw_crawl_s: float = 12.0               # ...for this long
@export var straw_burn_s: float = 2.6                 # P3-N: a straw man set alight burns this long before it falls...
@export var straw_burn_speed_mult: float = 1.35       # ...and runs this much faster at the player meanwhile
@export var straw_flame_margin_m: float = 0.15        # the flame reaches this far past ArchetypeDef.fire_touch_m
@export var straw_pounce_m: float = 9.0              # P3-Q: a straw man held still by the player's eye that is let go (he looks away) from this near springs at him...
@export var straw_pounce_min_held_s: float = 0.4     # ...if it was held at least this long (a glance that never stopped it is no pounce)...
@export var straw_pounce_gap_s: float = 0.5          # ...and no two start within this of each other (a stampede is not a pounce: each one is answerable)
@export var straw_pounce_speed: float = 8.5          # ...at this speed...
@export var straw_pounce_s: float = 0.9              # ...for this long (it goes on into the blow it has been waiting for)
@export var straw_crows: int = 14                     # crows that burst from the field in the tell
@export var penitent_cross_kneel_s: float = 10.0      # the cross-bearer dead: all kneel this long
@export var penitent_notice_stagger_s: float = 0.35   # the penitents turn on the player one after another, this far apart
@export var mob_break_flee: bool = true               # the mob can break: some run when the zealot falls, all when too few still fight
@export var mob_zealot_ring_m: float = 5.5            # the zealot urges the others on from this far behind them...
@export var mob_zealot_engage_m: float = 2.5          # ...until the player is this near, or half of the mob is down or run
@export var mob_falter_s: float = 2.5                 # the zealot downed: the mob wavers this long, no new blow
@export var mob_rage_cooldown_mult: float = 0.7       # ...and those who stay wait this share of their time between blows from then on
@export var mob_zealot_share_less: float = 0.1        # while the zealot lives the mob holds on: the breaking share (DifficultyDef) is this much lower
@export var mob_villager_health: float = 28.0          # a villager of the crowd falls sooner than one alone: the mob is dangerous by its number
@export var mob_flee_health_frac: float = 0.3         # one villager runs below this share of health...
@export var mob_running_max: int = 2                  # ...but only while fewer than this many are running
@export var sister_lullaby_every_s: float = 7.0       # the lullaby while the sisters live
@export var sister_lullaby_rise_db: float = 3.0       # each blow out of order makes it louder by this much...
@export var sister_lullaby_rise_gap_s: float = 0.8      # P3-J: blows out of order within this time raise it once (one swing, two bodies)
@export var sister_lullaby_max_db: float = 9.0        # ...up to this
@export var sister_triangle_m: float = 8.0            # the three lights stand this far from the player
@export var sister_light_next: float = 2.6            # the light of the sister who must die next (the others burn at 0.6)
@export_group("Multi-hit")
@export var light_cleave: int = 2                    # fodder one light swing may hit
@export var weapon_cleave: Dictionary[StringName, int] = {&"wpn_sword": 3}   # the arming sword (the longsword of the design)
@export var heavy_cleave_bonus: int = 1              # a heavy swing hits this many more
@export var shove_line_m: float = 2.5                # a shove knocks fodder down in a line this long
@export var shove_line_half_width_m: float = 0.75
@export_group("Pressure")
@export var pressure_window_s: float = 4.5           # a fodder blow landing this soon after another one hurts the stamina, not the body
@export var pressure_stamina: float = 8.0
@export var stranded_s: float = 6.0                   # a body with a wall between it and the player for this long, and no nearer than stranded_progress_m than it was, is brought round again by a gate
@export var stranded_progress_m: float = 1.5
@export var wave_wound_cap: int = 6                   # a blow of an ambush stops wounding from this many points on: one wave never takes the player to Grievous
@export var pressure_stagger_s: float = 0.35
@export var pressure_stagger_free_s: float = 1.5      # after a stagger of the pressure, none for this long (no stun-lock)


static func load_default() -> AmbushTuning:
	return load(PATH) as AmbushTuning


## The type `id` (`struck`, `red_eyes`, `brigands`, `revived`); the first one when it is unknown.
func type_def(id: StringName) -> AmbushType:
	for t: AmbushType in types:
		if t.id == id:
			return t
	return types[0] if not types.is_empty() else null


## Fodder one swing of `weapon_id` may hit: the weapon's number, plus the bonus for a heavy.
func cleave_for(weapon_id: StringName, heavy: bool) -> int:
	var n: int = weapon_cleave[weapon_id] if weapon_cleave.has(weapon_id) else light_cleave
	return n + (heavy_cleave_bonus if heavy else 0)
