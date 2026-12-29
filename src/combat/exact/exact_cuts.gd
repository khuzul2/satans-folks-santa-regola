class_name ExactCuts
extends Resource
## "Exact cuts": the one switch and the numbers. On by default; with `enabled` false the game shows the round stains and cuts of before.
## On: every weapon of the player leaves its wound where it struck an adult human enemy (ExactWoundClass), and the arming
## sword's and the hand axe's blows sever along the plane of the drawn blade or edge. Off: project setting `sfsr/trial/exact_cuts` = false; the user argument `--exact-cuts` puts it on again for one run.

const SETTING: String = "sfsr/trial/exact_cuts"
const ARG: String = "--exact-cuts"

static var enabled: bool = _read_switch()
static var _tuning: ExactCuts = null

@export var weapon_id: StringName = &"wpn_sword"        # severs along the plane of its drawn blade
@export var chop_weapon_ids: Array[StringName] = [&"wpn_handaxe"]   # sever along the plane of their drawn edge and its motion
@export var chop_parts_torso: bool = true                # ... and may part a torso in Ire, as the sword does
@export var chop_edge_m: float = 0.04                    # vertices this near the farthest one from the haft are the edge
# who takes exact wounds: the adult human enemies (never children; not the straw man, shade, demon, wolves or dummy)
@export var actor_ids: Array[StringName] = [&"en_brigand", &"en_elite_brigand", &"en_villager", &"en_watchman", &"en_zealot",
		&"en_penitent", &"en_sister", &"en_thrall", &"en_cross_bearer", &"en_struck", &"en_elite_struck", &"en_revived",
		&"en_elite_revived", &"en_elite_proto", &"en_fodder_proto"]
@export var classes: Array[ExactWoundClass] = ExactWoundClass.defaults()

# What takes no flesh wound, per forged body: its loose pieces (not the body mesh) with these triangle counts. Hats, helms,
# shields, crosses, armour, belts, straps, ropes, strapped weapons, hanging tatters. Hoods, veils, cloaks, skirts, bandages,
# scarves, hair and growths are not listed: they take wounds. Pieces under gear_tiny_m (eyes, studs) are gear on every body.
# tests/unit/combat/test_exact_wounds.gd fails when a body has no entry or a count matches nothing (a rebuilt asset).
@export var gear_tris: Dictionary[StringName, PackedInt32Array] = {
	&"en_brigand": PackedInt32Array([238, 100, 80, 48, 28, 108, 12]),           # hat, shield, pauldron, band, belt, boxes
	&"en_brigand_b": PackedInt32Array([132, 100, 80, 40, 48, 60, 108, 12]),     # helm, chest and shield, pauldrons, axe
	&"en_brigand_c": PackedInt32Array([100, 24, 56, 18, 28, 108, 12]),          # bow, quiver, arrows, band
	&"en_elite_brigand": PackedInt32Array([100, 80, 40, 108, 12]),              # chest plates, pauldrons
	&"en_elite_revived": PackedInt32Array([12, 108]),                           # crosses, stoles
	&"en_elite_struck": PackedInt32Array([12, 6, 24, 48, 20, 108]),             # yoke, chains, nails, tatters
	&"en_cross_bearer": PackedInt32Array([12, 28, 40, 108]),                    # the cross, ropes
	&"en_penitent": PackedInt32Array([28, 40, 30, 42, 18, 108, 12]),            # ropes, flail
	&"en_revived": PackedInt32Array([20, 108, 12]),
	&"en_revived_b": PackedInt32Array([20, 28, 40, 108, 12]),
	&"en_revived_c": PackedInt32Array([56, 108, 12]),                           # roots
	&"en_sister": PackedInt32Array([30, 90, 108, 12]),                          # hooks
	&"en_struck": PackedInt32Array([20, 108, 12]),
	&"en_struck_b": PackedInt32Array([20, 108, 12]),
	&"en_struck_c": PackedInt32Array([20, 48, 108, 12]),
	&"en_thrall": PackedInt32Array([48, 108, 12]),
	&"en_villager": PackedInt32Array([108, 12]),
	&"en_villager_b": PackedInt32Array([108, 12]),
	&"en_villager_c": PackedInt32Array([108, 12]),
	&"en_villager_f": PackedInt32Array([108, 12]),
	&"en_villager_f_b": PackedInt32Array([108, 12]),
	&"en_watchman": PackedInt32Array([108, 12]),
	&"en_villager_film_light": PackedInt32Array([165, 42]),                     # belt and its hanging tail, on the light body that is cut
	&"en_folk_f_light": PackedInt32Array([191]),                                # belt and what hangs from it
	&"en_folk_watch_light": PackedInt32Array([156, 110, 44, 40, 16]),           # belt and what hangs from it
	&"en_folk_oldw_light": PackedInt32Array([192]),                             # belt and what hangs from it
	&"en_folk_keeper_light": PackedInt32Array([192, 136, 74, 52, 50, 48, 44, 20, 12]), # belt and what hangs from it
	&"en_folk_priest_light": PackedInt32Array([191, 50]),                       # belt and what hangs from it
	&"en_folk_maid_light": PackedInt32Array([192, 50]),                         # belt and what hangs from it
	&"en_folk_host_light": PackedInt32Array([192, 156]),                        # belt and what hangs from it
	&"en_folk_herbs_light": PackedInt32Array([118, 114, 108, 68, 44, 40, 16, 2, 1]), # belt and what hangs from it
	&"en_folk_lad_light": PackedInt32Array([144, 50]),                          # belt and what hangs from it
	&"en_folk_oldm_light": PackedInt32Array([138, 48]),                         # belt and what hangs from it
	&"en_folk_smith_light": PackedInt32Array([174, 44]),                        # belt and what hangs from it
	&"en_folk_f_b_light": PackedInt32Array([191]),                              # belt and what hangs from it
	&"en_folk_f_c_light": PackedInt32Array([191]),                              # belt and what hangs from it
	&"en_folk_lad_b_light": PackedInt32Array([144, 50]),                        # belt and what hangs from it
	&"en_folk_lad_c_light": PackedInt32Array([144, 50]),                        # belt and what hangs from it
	&"en_folk_maid_b_light": PackedInt32Array([192, 50]),                       # belt and what hangs from it
	&"en_folk_maid_c_light": PackedInt32Array([192, 50]),                       # belt and what hangs from it
	&"en_brigand_film_light": PackedInt32Array([904, 306, 152, 142, 132, 104, 94, 50, 48, 42, 40, 36, 34, 33, 28, 24, 22, 20, 19, 18, 17, 12]), # belt and what hangs from it
	&"en_child_b1_light": PackedInt32Array([]),                                 # belt and what hangs from it
	&"en_child_g1_light": PackedInt32Array([]),                                 # belt and what hangs from it
	&"en_child_b2_light": PackedInt32Array([146, 142, 50]),                     # belt and what hangs from it
	&"en_child_g2_light": PackedInt32Array([192, 50]),                          # belt and what hangs from it
	&"en_child_b3_light": PackedInt32Array([191, 130, 54, 50, 22, 20]),         # belt and what hangs from it
	&"en_child_g3_light": PackedInt32Array([192]),                              # belt and what hangs from it
	&"en_brigand_hat_light": PackedInt32Array([704, 152, 142, 134, 124, 114, 102, 94, 50, 46, 44, 42, 40, 36, 30, 28, 26, 20, 12]), # belt and what hangs from it
	&"en_brigand_bow_light": PackedInt32Array([140, 138, 104, 86, 48, 44, 38, 36, 26, 24, 22, 18, 12]), # belt and what hangs from it
	&"en_brigand_cap_light": PackedInt32Array([306, 142, 140, 110, 106, 102, 94, 60, 50, 40, 38, 36, 33, 32, 30, 28, 26, 24, 23, 22, 20, 19, 18, 17, 12, 8, 6]), # belt and what hangs from it
	&"en_folk_madman_light": PackedInt32Array([120, 110, 106, 78, 74, 42, 40, 36, 28, 24, 18]), # belt and what hangs from it
	&"en_penitent_film_light": PackedInt32Array([116, 114, 64, 60, 40, 36, 28, 14]), # belt and what hangs from it
	&"en_cross_bearer_film_light": PackedInt32Array([116, 114, 94, 68, 66, 64, 46, 42, 40, 38]), # belt and what hangs from it
	&"en_sister_film_light": PackedInt32Array([116, 114, 40, 32, 30]),          # belt and what hangs from it
	&"en_struck_film_light": PackedInt32Array([116, 114, 40]),                  # belt and what hangs from it
	&"en_thrall_film_light": PackedInt32Array([128, 18, 16]),                   # belt and what hangs from it
	&"en_revived_film_light": PackedInt32Array([116, 114, 40]),                 # belt and what hangs from it
	&"en_revived_digger_light": PackedInt32Array([760, 192, 136, 118, 112, 40, 16]), # belt and what hangs from it
	&"en_elite_struck_film_light": PackedInt32Array([118, 112, 78, 62, 60, 58, 54, 42, 40, 34, 28, 26]), # belt and what hangs from it
	&"en_struck_sack_light": PackedInt32Array([116, 114, 40]),                  # belt and what hangs from it
	&"en_elite_revived_film_light": PackedInt32Array([274, 117, 44, 42, 24, 20]), # belt and what hangs from it
	&"en_struck_linen_light": PackedInt32Array([398, 326, 310, 304, 302, 300, 298, 292, 192, 116, 114, 40]), # belt and what hangs from it
	&"en_revived_bound_light": PackedInt32Array([342, 234, 194, 180, 172, 128, 120, 116, 114, 42, 40, 22, 18]), # belt and what hangs from it
	&"en_straw_film_light": PackedInt32Array([480, 116, 114, 94, 76, 74, 72, 52, 50, 48, 42, 40, 16, 14]), # belt and what hangs from it
	&"en_shade_film_light": PackedInt32Array([116, 114, 40]),                   # belt and what hangs from it
	&"en_shade_hair_light": PackedInt32Array([116, 114, 40]),                   # belt and what hangs from it
	&"en_folk_captain_light": PackedInt32Array([156, 110, 44, 40, 16]),         # belt and what hangs from it
	&"en_folk_sacristan_light": PackedInt32Array([138, 48]),                    # belt and what hangs from it
	&"en_folk_baker_light": PackedInt32Array([165, 42]),                        # belt and what hangs from it
	&"en_folk_carter_light": PackedInt32Array([165, 42]),                       # belt and what hangs from it
	&"en_folk_hunter_light": PackedInt32Array([165, 42]),                       # belt and what hangs from it
	&"en_zealot_film_light": PackedInt32Array([116, 114, 40]),                  # belt and what hangs from it
	&"en_demon_film_light": PackedInt32Array([118, 112, 40, 30]),               # belt and what hangs from it
	&"en_player_light": PackedInt32Array([165, 116, 58, 44, 42, 32, 28, 26, 22, 16]), # belt and what hangs from it
}
@export var gear_tiny_m: float = 0.07
@export var gear_reach_m: float = 0.08          # a point struck gear this far off the flesh leaves no wound on what lies behind
# A wound that fell wholly under gear moves to where it shows, or is not made (the round stain at the contact instead).
@export var gear_cover_m: float = 0.14          # gear this near over a point (off the bone, or toward the eye) hides it
@export var gear_move_max_m: float = 0.13       # a wound moves at most this far (its middle, on the skin)
@export var gear_move_tries: int = 8            # places looked at for it, the nearest first ...
@export var gear_move_apart_m: float = 0.03     # ... this far from each other
@export var gear_sight_m: float = 0.3           # flesh this near in front of a place hides it

# on a head: a face takes a smaller wound
@export var head_length: float = 0.3
@export var head_width: float = 0.45
@export var head_soak: float = 0.4
@export var head_depth: float = 0.4

# more than ExactWounds.MAX_WOUNDS: two gashes this near and this alike become one deeper one
@export var merge_distance_m: float = 0.045
@export var merge_along_dot: float = 0.85
@export var merge_depth_add: float = 0.25
@export var merge_width: float = 1.2

# The club (ExactWoundClass crush). Its force, 0 a tap .. 1 the worst, of a light and of a heavy swing:
@export var crush_force: Vector2 = Vector2(0.25, 0.8)
@export var crush_split_force: float = 0.6      # from this force the skin splits where bone lies under it
@export var crush_again_m: float = 0.12         # a blow this near an older wound lands on a wounded spot ...
@export var crush_again_force: float = 0.25     # ... hits this much harder to look at, and splashes this much more
@export var crush_again_blood: float = 2.6
@export var spikes: Vector2i = Vector2i(3, 6)   # punctures of the club's iron spikes (a seeded pattern)
@export var spike_spread_m: float = 0.045
# the dent is real geometry (ExactDent): metres pushed in, and how wide the bowl is
@export var dent_light_m: Vector2 = Vector2(0.010, 0.018)
@export var dent_heavy_m: float = 0.028
@export var dent_kill_m: float = 0.05           # a killing blow to the skull or the ribs
@export var dent_limb_max_m: float = 0.024
@export var dent_late_s: float = 0.25          # a club's dent not ready this long after the blow is not shown
@export var dent_radius_m: float = 0.08
@export var dent_head_radius_m: float = 0.09
# a broken limb, for looks (ExactBrokenLimb): a killing or a limb-threshold blow to an arm or a leg
@export var broken_deg: Vector2 = Vector2(24.0, 45.0)
@export var broken_along: Vector2 = Vector2(0.3, 0.7)    # the break, as a share of the struck bone
# a killing blow's break hangs at a plainly wrong angle, in the lower bone of the struck limb, this far down it
@export var broken_kill_deg: Vector2 = Vector2(62.0, 80.0)
@export var broken_kill_along: float = 0.52
# a fork's holes are drawn out the way it was pulled
@export var tine_stretch: Vector2 = Vector2(1.15, 1.5)
@export var tine_wait_ticks: int = 4            # the fork's holes are read this long after the blow is counted: it lands then
@export var tine_length_m: float = 0.25         # how much of the drawn shaft, back from the tip, is a tine
@export var thrust_soak: float = 1.5            # a slit bleeds this much more into the cloth than a sweep's gash
# outside Ire a killing blow severs when it is strong (CombatActor.is_strong_blow); 0: from the damage that ends a Revived
# (AmbushTuning.revive_head_blow_damage), so that there is one number. Tests set their own.
@export var sever_min_damage: float = 0.0
# A strong killing blow to a Revived's head ends it for good (P3-61). true: an edged one takes the head off with it;
# false: outside Ire the head stays on.
@export var behead_revived_outside_ire: bool = true
@export var stab_dot: float = 0.8               # motion this much along the blade is a thrust
# The gash is centred on the struck part where the drawn blade crossed it: on the middle of its bone, between these shares
# (torso: of hips to neck, so that a torso blow never marks the neck)
@export var anchor_torso: Vector3 = Vector3(0.3, 0.72, 0.55)   # lowest, highest, preferred
@export var anchor_limb: Vector3 = Vector3(0.2, 0.8, 0.5)
@export var gash_torso_top: float = 0.84        # no torso gash above this share of hips to neck
@export var gash_limb_min_deg: float = 45.0     # across a limb the gash makes at least this angle with its bone, as seen
@export var max_tilt_deg: float = 55.0          # a severing plane is turned at most this far from square across the bone
# ... and crosses the bone between these shares of it, per segment 0..12 (the thigh's own skin starts 40% down it)
@export var cut_along_min: PackedFloat32Array = PackedFloat32Array([0.2, 0.3, 0.2, 0.3, 0.18, 0.2, 0.3, 0.18, 0.2, 0.5, 0.18, 0.5, 0.18])
@export var cut_along_max: PackedFloat32Array = PackedFloat32Array([0.8, 0.6, 0.8, 0.82, 0.82, 0.8, 0.82, 0.82, 0.8, 0.85, 0.82, 0.85, 0.82])
@export var joint_radius_m: float = 0.18        # neighbouring segments are cut too this near the cut
@export var neck_radius_m: float = 0.22
@export var torso_tilt_min_deg: float = 25.0    # a torso parts diagonally: its plane's normal this far from upright ...
@export var torso_tilt_max_deg: float = 60.0    # ... and no farther
@export var part_push: float = 18.0             # impulse on the upper half of a parted torso: with the blow ...
@export var part_lift: float = 22.0             # ... and off along the cut's normal

@export var pile_calm_after_s: float = 6.0     # a fallen body still moving after this long is damped ...
@export var pile_linear_damp: float = 3.0
@export var pile_angular_damp: float = 8.0
@export var part_away: float = 8.0             # impulse on the upper half away from the eyes, with the push turned off them

# blood that goes on moving (none of it under reduced gore)
@export var trickle_from_depth: float = 0.6    # a wound this deep, or a stump, goes on running ...
@export var trickle_m: float = 0.22            # ... this much farther (at depth 1) ...
@export var trickle_tau_s: float = 12.0        # ... 63% of it in this time (done after three of them)
@export var seep_half_width_m: float = 0.016   # the soaked ring round a stump
@export var drip_every_s: Vector2 = Vector2(0.45, 1.6)   # between drops off a standing enemy: stump, shallowest wound that drips
@export var drip_for_s: float = 30.0           # a wound older than this drips no more
@export var feed_after_s: float = 2.0          # the pool under the fallen starts this long after death (it has landed)
@export var feed_radius_m: Vector2 = Vector2(0.28, 0.6)  # one wound .. three deep ones
@export var feed_grow_s: float = 20.0

@export var gash_damage_full: float = 42.0      # damage at which a gash is longest and deepest
@export var wound_wait_ticks: int = 6           # a club's wound not ready this many ticks after the blow (0.1 s, inside the hit-stop) is waited for
@export var wait_ticks_max: int = 8             # a slice not ready this many ticks after the blow is given up (joint cut)
# 0 in play: a slice, a dent and a break show as soon as the worker has them, so when depends on how fast the machine is. For a
# fight that must run the same every time (DuelBot): they show this many ticks after the blow, waited for if need be.
@export var steady_ticks: int = 0


## The class of the weapon `id` with tags `tags`; null: this blow leaves no wound (a bare hand, a shield).
func class_for(id: StringName, tags: int) -> ExactWoundClass:
	for c: ExactWoundClass in classes:
		if c.weapon_ids.has(id):
			return c
	for c: ExactWoundClass in classes:
		if c.tags != 0 and (tags & c.tags) == c.tags:
			return c
	return null


## The weapon id a class is named for, &"" when it goes by tags.
func chop_id_of(wound_class: ExactWoundClass) -> StringName:
	return wound_class.weapon_ids[0] if not wound_class.weapon_ids.is_empty() else &""


## The class a thrust of an edged weapon takes.
func thrust_class() -> ExactWoundClass:
	return class_for(&"", Enums.TAG_PIERCE)


## The bone a killing blow breaks: the forearm or the shin of the struck limb.
func broken_lower(segment: int) -> int:
	match segment:
		DismemberRules.ARM_UP_L:
			return DismemberRules.ARM_LO_L
		DismemberRules.ARM_UP_R:
			return DismemberRules.ARM_LO_R
		DismemberRules.LEG_UP_L:
			return DismemberRules.LEG_LO_L
		DismemberRules.LEG_UP_R:
			return DismemberRules.LEG_LO_R
	return segment


static func tuning() -> ExactCuts:
	if _tuning == null:
		_tuning = ExactCuts.new()
	return _tuning


static func _read_switch() -> bool:
	if OS.get_cmdline_user_args().has(ARG):
		return true
	var raw: Variant = ProjectSettings.get_setting(SETTING, true)
	return raw == true
