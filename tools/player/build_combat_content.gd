class_name BuildCombatContent
extends Node
## Writes the M2-04 content: content/weapons/wpn_*.tres, content/moves/mv_*.tres and content/moves/combat_feel.tres.
## Run: python tools/gd.py tool res://tools/player/build_combat_content.tscn   (then python tools/gd.py import)
## Every move is a handful of waypoints (time, grip position and orientation in camera space); `author()` turns them into
## a MoveDef: a smoothed Curve3D, one rotation per point and the timing curve from time to distance along the path.

const MOVES_DIR: String = "res://content/moves/"
const WEAPONS_DIR: String = "res://content/weapons/"
const HELD: String = "res://assets/forged/held/"

## P3-U: how the hands take each handle, WeaponDef.grip (see GripSpec): [pose, slide, roll_deg, shift_x, shift_z, axis] for the right hand, then six more for the other hand of a
## two-handed weapon. `pose` indexes GripSpec.POSES (0 fist_23, 1 fist_30, 2 fist_38, 3 fist_52, 4 pole_38, 5 pole_60, 6 bow_grip, 7 string_pinch, 8 lantern_bail, 9 relaxed,
## 10 carried: P3-V, the arm authored per weapon in assets/forged/fp_arms/fp_arms_carried.json; the other five numbers must be 0. A weapon with an authored
## carried arm gets it whatever is written here (grip_of).
## Also read by build_ranged_content.gd and tools/player/patch_weapon_grips.gd (which rewrites only the grips, on the files as they are).
const GRIPS: Dictionary[String, Array] = {
	"knife": [1, 0.0, 0.0, 0.0, 0.0, 0],
	"pitchfork": [4, 0.0, 0.0, 0.0, 0.0, 0, 4, 0.0, 0.0, 0.0, 0.0, 0],
	"club": [3, 0.0, 20.0, 0.0, -0.04, 0],
	"handaxe": [1, -0.06, 0.0, 0.0, 0.0, 0],
	"sword": [2, 0.0, 0.0, 0.0, -0.02, 0],
	"bow": [6, 0.0, 0.0, 0.0, -0.02, 0, 7, 0.0, 0.0, 0.0, 0.0, 0],
	"crossbow": [5, 0.0, 90.0, 0.0, 0.0, 1, 5, 0.0, -90.0, 0.0, 0.0, 1],
	"throwing_knife": [0, 0.0, 0.0, 0.0, 0.0, 0],
}

# Poses are [x, y, z, pitch_deg, yaw_deg, roll_deg]: metres from the camera (right, up, forward is -z), then the weapon
# turned about X (negative tips the blade forward), Y and Z (positive tips it to the left).
# Keys: idle, cock (end of windup), mid (middle of the active part), end (end of the active part), then idle again.
const STYLES: Dictionary = {
	"knife": {
		"thrust": [0, 3], "rig_idle": [0.23, -0.3, -0.4, -30.0, 0.0, 14.0],
		"model": "knife", "name": "KNIFE", "hands": 1, "reach": 0.9, "light": 9.0, "heavy": 20.0, "ap": 0.0,
		"tags": 37, "tier": 1, "parry_bonus": 0.0,
		"stamina": [8.0, 8.0, 9.0, 20.0],
		"scale": [1.0, 1.0, 1.15, 1.0],
		# P3-N: the quickest hands: 0.20 s a blow, a combo that never stops, a blow that lands is a tick
		"time": [[0.04, 0.06, 0.10], [0.04, 0.06, 0.10], [0.04, 0.06, 0.12], [0.20, 0.10, 0.30]],
		"hit_stop": [0.004, 0.004, 0.006, 0.03],
		"idle": [-0.22, -0.30, -0.42, -42.0, 0.0, 12.0],
		"moves": [
			# stab straight out from the hip
			{"cock": [-0.26, -0.30, -0.22, -14.0, 0.0, 16.0], "mid": [-0.20, -0.20, -0.46, -78.0, 0.0, 6.0], "end": [-0.16, -0.20, -0.58, -86.0, 0.0, 0.0]},
			# back-hand slash, flat, right to left
			{"cock": [0.10, -0.30, -0.36, -60.0, -20.0, -72.0], "mid": [-0.10, -0.26, -0.48, -58.0, 10.0, -8.0], "end": [-0.30, -0.22, -0.40, -48.0, 30.0, 52.0]},
			# rising slash, low right up across to the left
			{"cock": [0.08, -0.44, -0.34, -30.0, 0.0, -42.0], "mid": [-0.18, -0.18, -0.48, -60.0, 0.0, 8.0], "end": [-0.26, -0.06, -0.44, -70.0, 0.0, 46.0]},
			# lunge
			{"cock": [-0.22, -0.34, -0.14, -18.0, 0.0, 14.0], "mid": [-0.20, -0.26, -0.52, -80.0, 0.0, 4.0], "end": [-0.16, -0.22, -0.70, -90.0, 0.0, 0.0]},
		],
		"kick": [[0.1, -0.05, -0.1], [-0.1, 0.1, 0.15], [0.15, 0.0, 0.0], [0.7, 0.0, 0.0]],
		"profile": {"torso": 1.0, "arm": 0.9, "leg": 0.9, "stagger": 0.4, "stagger_time": 0.7, "kb_light": 0.0, "kb_heavy": 0.1, "feel": 0.6,
			"chain": [0.1, 0.1, 0.15, 0.3], "cancel": [0.08, 0.08, 0.12, 0.25],
			"hit_stop_mult": 1.0, "shake": 0.4, "blood": 0.7, "cleave": [1, 1], "bleeds": true, "hit_cue": "hit_knife",
			"move": 1.35, "lunge": [0.0, 0.0, 0.0, 0.9]},
	},
	"pitchfork": {
		"thrust": [0, 1, 2, 3], "keep_idle": true, "rig_idle": [0.15, -0.32, -0.30, -88.0, 24.0, -4.0],
		"model": "pitchfork", "name": "PITCHFORK", "hands": 2, "reach": 2.2, "light": 14.0, "heavy": 28.0, "ap": 0.1,
		"tags": 4, "tier": 1, "parry_bonus": 0.0,
		"stamina": [14.0, 14.0, 14.0, 30.0],
		"scale": [1.0, 0.85, 1.2, 1.0],
		# P3-N: a two-handed jab rhythm: out and back, out and back, and every one pushes the body away
		"time": [[0.11, 0.09, 0.31], [0.11, 0.09, 0.31], [0.13, 0.10, 0.34], [0.30, 0.14, 0.52]],
		"hit_stop": [0.04, 0.04, 0.045, 0.07],
		"idle": [-0.12, -0.38, -0.36, -48.0, 0.0, -4.0],
		"moves": [
			# straight thrust, dead ahead
			{"cock": [-0.14, -0.36, -0.20, -50.0, 0.0, 0.0], "mid": [-0.12, -0.34, -0.38, -76.0, 0.0, 0.0], "end": [-0.10, -0.32, -0.52, -84.0, 0.0, 0.0]},
			# the second jab, a hand's breadth to the left, level
			{"cock": [-0.20, -0.34, -0.22, -60.0, 0.0, 6.0], "mid": [-0.22, -0.32, -0.40, -78.0, 0.0, 3.0], "end": [-0.24, -0.30, -0.52, -86.0, 0.0, 0.0]},
			# lunging thrust from low to high
			{"cock": [-0.16, -0.44, -0.14, -34.0, 0.0, 4.0], "mid": [-0.12, -0.34, -0.40, -72.0, 0.0, 0.0], "end": [-0.10, -0.24, -0.58, -86.0, 0.0, 0.0]},
			# the pinning thrust
			{"cock": [-0.16, -0.40, -0.06, -30.0, 0.0, 6.0], "mid": [-0.12, -0.34, -0.40, -74.0, 0.0, 0.0], "end": [-0.10, -0.30, -0.62, -88.0, 0.0, 0.0]},
		],
		"kick": [[0.5, -0.1, -0.1], [0.5, 0.2, 0.2], [0.9, 0.0, 0.0], [1.8, 0.0, 0.0]],
		"profile": {"torso": 1.0, "arm": 0.9, "leg": 0.9, "stagger": 0.8, "stagger_time": 1.0, "kb_light": 0.35, "kb_heavy": 1.7, "feel": 1.6,
			"chain": [0.25, 0.25, 0.3, 0.5], "cancel": [0.3, 0.3, 0.35, 0.4],
			"hit_stop_mult": 1.3, "shake": 1.1, "drag_s": 0.08, "drag_rate": 0.3, "flinch": [0.28, 0.7], "lunge": [0.0, 0.0, 0.0, 0.4],
			"charge_pose": [0.387, -0.396, 0.132, -54.1, 25.8, -34.4], "charge_drive": 0.1, "windup_kick": [0.8, 0.0, -0.6], "hit_cue": "hit_pole"},
	},
	"club": {
		"keep_idle": true, "rig_idle": [0.26, -0.27, -0.44, 12.0, 0.0, -28.0],
		"model": "club", "name": "CLUB", "hands": 1, "reach": 1.1, "light": 13.0, "heavy": 36.0, "ap": 0.2,
		"tags": 2, "tier": 1, "parry_bonus": 0.0,
		"stamina": [14.0, 14.0, 14.0, 30.0],
		"scale": [1.0, 1.0, 1.15, 1.0],
		# P3-N: wide flat sweeps and one great slam; a long wind-up and a long recovery; every blow is felt in the whole view
		"time": [[0.16, 0.16, 0.44], [0.16, 0.16, 0.44], [0.15, 0.15, 0.50], [0.30, 0.20, 0.85]],
		"hit_stop": [0.13, 0.13, 0.14, 0.16],
		"idle": [-0.24, -0.28, -0.40, -30.0, 0.0, 14.0],
		"moves": [
			# wide sweep, right across to the left, flat
			{"cock": [0.36, -0.24, -0.26, -26.0, 0.0, -62.0], "mid": [-0.06, -0.22, -0.50, -66.0, 0.0, 0.0], "end": [-0.42, -0.18, -0.46, -64.0, 0.0, 56.0]},
			# the sweep back, left across to the right
			{"cock": [-0.40, -0.20, -0.30, -30.0, 0.0, 58.0], "mid": [-0.06, -0.22, -0.50, -66.0, 0.0, 0.0], "end": [0.28, -0.22, -0.46, -64.0, 0.0, -54.0]},
			# the slam: raised high, driven down the middle
			{"cock": [-0.22, 0.20, -0.12, 62.0, 0.0, 12.0], "mid": [-0.12, -0.14, -0.46, -26.0, 0.0, 2.0], "end": [-0.08, -0.46, -0.54, -90.0, 0.0, 0.0]},
			# the great overhead
			{"cock": [-0.16, 0.26, -0.06, 70.0, 0.0, 10.0], "mid": [-0.12, -0.10, -0.46, -24.0, 0.0, 2.0], "end": [-0.08, -0.50, -0.54, -92.0, 0.0, 0.0]},
		],
		"kick": [[1.0, -1.6, -2.2], [1.0, 1.6, 2.2], [3.6, 0.0, 0.0], [6.0, 0.0, -1.0]],
		"profile": {"torso": 1.0, "arm": 0.9, "leg": 1.1, "stagger": 1.3, "stagger_time": 1.5, "kb_light": 0.2, "kb_heavy": 1.4, "feel": 1.5,
			"chain": [0.55, 0.55, 0.6, 0.8], "cancel": [0.4, 0.4, 0.45, 0.55],
			"hit_stop_mult": 1.0, "shake": 2.2, "blood": 1.0, "cleave": [2, 3], "hit_cue": "hit_club",
			"flinch": [0.4, 1.0], "knockdown_heavy": true, "move": 0.9, "lunge": [0.0, 0.0, 0.0, 0.4], "windup_kick": [1.8, 0.0, -1.2]},
	},
	"handaxe": {
		"keep_idle": true, "rig_idle": [0.25, -0.3, -0.4, -38.0, 0.0, 12.0],
		"model": "handaxe", "name": "HANDAXE", "hands": 1, "reach": 1.0, "light": 22.0, "heavy": 38.0, "ap": 0.1,
		"tags": 1, "tier": 1, "parry_bonus": 0.0,
		"stamina": [12.0, 12.0, 13.0, 26.0],
		"scale": [1.0, 1.0, 1.1, 1.0],
		# P3-N: short overhand chops, a deep bite (the hit-stop and the drag) and a slow recovery to work the blade free
		"time": [[0.12, 0.09, 0.40], [0.12, 0.09, 0.40], [0.13, 0.09, 0.44], [0.30, 0.12, 0.60]],
		"hit_stop": [0.083, 0.083, 0.09, 0.10],
		"idle": [-0.24, -0.28, -0.40, -34.0, 0.0, 12.0],
		"moves": [
			# chop down from above the right shoulder
			{"cock": [-0.20, 0.10, -0.24, 34.0, 0.0, 16.0], "mid": [-0.12, -0.14, -0.46, -30.0, 0.0, 4.0], "end": [-0.04, -0.40, -0.52, -88.0, 0.0, -14.0]},
			# the same chop from the other side, down and in
			{"cock": [0.00, 0.10, -0.24, 32.0, 0.0, -16.0], "mid": [-0.12, -0.14, -0.46, -30.0, 0.0, -2.0], "end": [-0.20, -0.40, -0.52, -86.0, 0.0, 16.0]},
			# the hooking chop: the head bites on the way down and is dragged back
			{"cock": [-0.10, 0.14, -0.20, 40.0, 0.0, 0.0], "mid": [-0.10, -0.16, -0.48, -34.0, 0.0, 2.0], "end": [-0.10, -0.40, -0.46, -90.0, 0.0, 0.0]},
			# the cleaving diagonal
			{"cock": [0.22, 0.04, -0.16, 26.0, 0.0, -58.0], "mid": [-0.14, -0.18, -0.46, -30.0, 0.0, 6.0], "end": [-0.26, -0.32, -0.50, -78.0, 0.0, 42.0]},
		],
		"kick": [[-1.0, -0.3, -0.3], [-1.0, 0.3, 0.3], [-1.4, 0.0, 0.0], [3.2, -0.8, -0.8]],
		"profile": {"torso": 1.0, "arm": 1.5, "leg": 1.5, "stagger": 0.9, "stagger_time": 1.0, "kb_light": 0.0, "kb_heavy": -0.35, "feel": 1.15,
			"chain": [0.6, 0.6, 0.65, 0.8], "cancel": [0.35, 0.35, 0.4, 0.5],
			"hit_stop_mult": 1.0, "shake": 1.1, "blood": 1.4, "cleave": [2, 2], "hit_cue": "hit_axe",
			"drag_s": 0.3, "drag_rate": 0.2, "flinch": [0.25, 0.7], "move": 1.0, "lunge": [0.0, 0.0, 0.0, 0.4]},
	},
	"sword": {
		"thrust": [2, 3], "rig_idle": [0.24, -0.3, -0.42, -28.0, 0.0, 16.0],
		"model": "arming_sword", "name": "SWORD", "hands": 1, "reach": 1.3, "light": 24.0, "heavy": 42.0, "ap": 0.2,
		"tags": 1, "tier": 3, "parry_bonus": 0.04,
		"stamina": [9.0, 9.0, 10.0, 24.0],
		"scale": [1.0, 1.0, 1.15, 1.0],
		# P3-N: flowing cuts that pass through the target and run into one another: two diagonals and a thrust, a medium stop (3 frames)
		"time": [[0.10, 0.12, 0.18], [0.08, 0.12, 0.16], [0.09, 0.11, 0.20], [0.22, 0.14, 0.34]],
		"hit_stop": [0.05, 0.05, 0.055, 0.09],
		"idle": [-0.24, -0.30, -0.42, -36.0, 0.0, 10.0],
		"moves": [
			# diagonal cut, high left to low right
			{"cock": [-0.36, -0.06, -0.30, 16.0, 0.0, 54.0], "mid": [-0.08, -0.24, -0.48, -42.0, 0.0, 6.0], "end": [0.12, -0.40, -0.44, -72.0, 0.0, -46.0]},
			# the rising return cut, from where the first ended, low right up across to the high left
			{"cock": [0.12, -0.38, -0.34, -56.0, 0.0, -62.0], "mid": [-0.10, -0.18, -0.48, -40.0, 0.0, 0.0], "end": [-0.36, 0.04, -0.40, -24.0, 0.0, 58.0]},
			# the thrust
			{"cock": [-0.22, -0.30, -0.22, -34.0, 0.0, 10.0], "mid": [-0.14, -0.30, -0.44, -72.0, 0.0, 5.0], "end": [-0.10, -0.28, -0.60, -84.0, 0.0, 0.0]},
			# the heavy thrust: drawn far back, then the whole body goes with it
			{"cock": [-0.26, -0.26, -0.06, -26.0, 0.0, 14.0], "mid": [-0.14, -0.30, -0.44, -72.0, 0.0, 5.0], "end": [0.00, -0.20, -0.62, -88.0, 0.0, -8.0]},
		],
		"kick": [[0.4, -0.9, -1.1], [0.4, 0.9, 1.1], [0.3, -0.6, -1.0], [1.2, 0.0, 0.0]],
		"profile": {"torso": 1.0, "arm": 1.0, "leg": 1.0, "stagger": 1.0, "stagger_time": 1.0, "kb_light": 0.0, "kb_heavy": 0.5, "feel": 0.9,
			"chain": [0.15, 0.15, 0.25, 0.5], "cancel": [0.15, 0.15, 0.2, 0.35],
			"hit_stop_mult": 1.0, "shake": 0.8, "blood": 1.0, "hit_cue": "hit_sword",
			"flinch": [0.2, 0.45], "move": 1.1, "lunge": [0.0, 0.0, 0.0, 0.7]},
	},
}
## The forged arms: the shoulders sit this far either side of CombatFeel.shoulder_mid and an arm is this long before arms_scale
## (tests/integration/combat/test_weapon_reach.gd checks both against the live rig).
const SHOULDER_X: float = 0.265
const ARM_LENGTH_M: float = 0.4947
const CHAIN: Array[String] = ["light_1", "light_2", "light_3", "heavy"]
func _ready() -> void:
	var count: int = 0
	for key: String in STYLES:
		var style: Dictionary = carried_style(key)
		var ids: Array[StringName] = []
		for i: int in range(4):
			var mv: MoveDef = calibrated(key, style, i)
			var path: String = MOVES_DIR + "%s.tres" % mv.id
			var err: Error = ResourceSaver.save(mv, path)
			print("[BUILD] move %s -> %s" % [mv.id, error_string(err)])
			ids.append(mv.id)
			count += 1
		_write_weapon(key, style, ids)
		_write_profile(key, style)
	_write_ranged_grips()
	_write_feel()
	print("[BUILD] done moves=%d" % count)
	get_tree().quit(0)



## P3-V: the wrist offset each melee weapon's hit path is clamped with (FpRig.fit_hit): the values the reach, the hit windows and the knife's aim were balanced on
## before the authored arms moved the drawn hand (measured in the running game).
const HIT_WRIST: Dictionary[String, Vector3] = {
	"knife": Vector3(-0.08850, -0.01837, 0.07043),
	"pitchfork": Vector3(-0.10560, -0.00748, 0.04021),
	"club": Vector3(-0.09457, -0.01837, 0.04162),
	"handaxe": Vector3(-0.09011, -0.07837, 0.06835),
	"sword": Vector3(-0.09143, -0.01837, 0.05517),
}


## WeaponDef.hit_box: the boxes of the first models, which the fights were balanced on.
const HIT_BOX: Dictionary[String, AABB] = {
	"knife": AABB(Vector3(-0.03292, -0.0745, -0.0176), Vector3(0.05892, 0.33949998, 0.0352)),
	"pitchfork": AABB(Vector3(-0.17943697, -0.4745, -0.023300884), Vector3(0.35887393, 1.6965001, 0.04660177)),
	"club": AABB(Vector3(-0.08396072, -0.2185, -0.10383633), Vector3(0.18438809, 0.7965857, 0.19084604)),
	"handaxe": AABB(Vector3(-0.03793432, -0.20386495, -0.022), Vector3(0.21893431, 0.5238649, 0.044)),
	"sword": AABB(Vector3(-0.1, -0.1433, -0.0235), Vector3(0.2, 0.9543, 0.047)),
}


## The style of `key`; with a carried arm authored for the weapon (fp_arms_carried.json) every swing starts and ends in that pose ("carried_idle").
## The waypoints between keep their paths: "rig_idle" / "keep_idle" stay as the pose they were authored from.
static func carried_style(key: String) -> Dictionary:
	var base: Dictionary = STYLES[key]
	var style: Dictionary = base.duplicate()
	var authored: FpPoseTable.CarriedData = FpPoseTable.carried(StringName("wpn_" + key))
	if authored != null:
		style["carried_idle"] = Array(authored.idle_pose)
	return style


static func grip_of(key: String) -> PackedFloat32Array:
	if FpPoseTable.carried(StringName("wpn_" + key)) == null:
		return PackedFloat32Array(GRIPS[key] as Array)
	var out: PackedFloat32Array = PackedFloat32Array([float(GripSpec.POSES.find(GripSpec.CARRIED)), 0.0, 0.0, 0.0, 0.0, 0.0])
	if (GRIPS[key] as Array).size() >= 2 * GripSpec.STRIDE:
		out.append_array(out.duplicate())
	return out


## The pole written after a waypoint's six numbers (`at` 6: the weapon hand, 9: the other), or `fallback`.
## A waypoint pushed `push` metres forward (-z).
static func _pushed(raw: Variant, push: float) -> Array:
	var src: Array = raw
	var p: Array = src.duplicate()
	p[2] = _f(p[2]) - push
	return p


## Pose `a` moved `t` of the way to pose `b` (every component).
static func _mix(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for k: int in range(maxi(a.size(), b.size())):
		var from: float = _f(a[k]) if k < a.size() else _f(b[k])
		out.append(lerpf(from, _f(b[k]) if k < b.size() else from, t))
	return out


static func _f(v: Variant) -> float:
	var x: float = v
	return x


static func _opt(d: Dictionary, key: String, fallback: float) -> float:
	return _f(d[key]) if d.has(key) else fallback


static func _s(v: Variant) -> String:
	var x: String = v
	return x


static func _i(v: Variant) -> int:
	var x: int = v
	return x


static func quat_of(raw: Variant) -> Quaternion:
	var p: Array = raw
	var e: Vector3 = Vector3(deg_to_rad(_f(p[3])), deg_to_rad(_f(p[4])), deg_to_rad(_f(p[5])))
	return Quaternion.from_euler(e)


static func pos_of(raw: Variant) -> Vector3:
	var p: Array = raw
	return Vector3(_f(p[0]), _f(p[1]), _f(p[2]))


## Reach (game-design.md 8.5): the farthest the blade's tip gets from the eye (flat) over the active part of the move, the way
## PlayerCombat.strike_reach measures it. The blade length comes from the held model (CombatFeel.held_scale), grown as WeaponSweep.for_bounds grows it,
## plus how far down the shaft the hand slides (CombatFeel.held_slide_m).
static func tip_reach(mv: MoveDef, blade_top: float, two_hands: bool) -> float:
	var mp: MovePose = MovePose.new(mv)
	var feel: CombatFeel = CombatFeel.new()
	var limit: float = ARM_LENGTH_M * feel.arms_scale * feel.reach_margin * 0.97
	var span: Vector3 = Vector3(0.0, feel.two_hand_span_m, 0.0)
	var best: float = 0.0
	for k: int in range(PlayerCombat.REACH_SAMPLES + 1):
		var u: float = lerpf(mp.active_start(), mp.active_end(), float(k) / float(PlayerCombat.REACH_SAMPLES))
		var tf: Transform3D = FpRig.fit_grip(mp.sample(u), feel.shoulder_mid + Vector3(SHOULDER_X, 0.0, 0.0), limit,
				feel.shoulder_mid - Vector3(SHOULDER_X, 0.0, 0.0), limit, span, two_hands)
		var tip: Vector3 = tf * Vector3(0.0, blade_top, 0.0)
		best = maxf(best, Vector2(tip.x, tip.z).length())
	return best


func blade_top(key: String, style: Dictionary) -> float:
	var feel: CombatFeel = CombatFeel.new()
	var model: Node3D = (load(HELD + _s(style["model"]) + ".glb") as PackedScene).instantiate() as Node3D
	var top: float = 0.0
	var todo: Array = [[model, Transform3D.IDENTITY]]
	while not todo.is_empty():
		var item: Array = todo.pop_back()
		var node: Node3D = item[0]
		var xf: Transform3D = item[1]
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi != null and mi.mesh != null:
			top = maxf(top, (xf * mi.mesh.get_aabb()).end.y)
		for c: Node in node.get_children():
			var c3: Node3D = c as Node3D
			if c3 != null:
				todo.append([c3, xf * c3.transform])
	model.free()
	var wid: StringName = StringName("wpn_" + key)
	var slide: float = feel.held_slide_m[wid] if feel.held_slide_m.has(wid) else 0.0
	var scale_up: float = feel.held_scale[wid] if feel.held_scale.has(wid) else 1.0
	return top * scale_up + slide + feel.sweep_grow


## The move with its active part pushed forward (the hand goes further out, the elbows straighten) until the tip reaches the
## weapon's table reach: bisection on the push. "reach_gap" in the style (negative: short of the table) is for what the arms
## cannot extend to.
func calibrated(key: String, style: Dictionary, i: int) -> MoveDef:
	var top: float = blade_top(key, style)
	var hands: int = _i(style["hands"])
	var target: float = _f(style["reach"]) + (_f(style["reach_gap"][i]) if style.has("reach_gap") else 0.0)
	var lo: float = -0.6
	var hi: float = 1.2
	var farthest: float = tip_reach(author(key, style, i, hi), top, hands == 2)
	if farthest < target:
		target = farthest - 0.004                       # the arms cannot take the tip further: stop at the push that gets there
	for step: int in range(40):
		var mid: float = (lo + hi) * 0.5
		if tip_reach(author(key, style, i, mid), top, hands == 2) < target:
			lo = mid
		else:
			hi = mid
	var push: float = (lo + hi) * 0.5
	var mv: MoveDef = author(key, style, i, push)
	print("[BUILD] reach %s top %.3f push %.3f -> %.3f (table %.2f)" % [mv.id, top, push, tip_reach(mv, top, hands == 2), _f(style["reach"])])
	return mv


func author(key: String, style: Dictionary, i: int, push: float = 0.0) -> MoveDef:
	var heavy: bool = i == 3
	var times: Array = style["time"][i]
	var w: float = _f(times[0])
	var a: float = _f(times[1])
	var r: float = _f(times[2])
	var total: float = w + a + r
	var idle: Array = style["idle"]
	# keep_idle (pitchfork, club, handaxe): a carried pose that holds the tines 2.3 m out front (test_weapon_reach) or the club raised or the axe levelled forward (the swing then pokes
	# 0.11-0.13 m into a wall 0.3 m away, test_melee_solid) cannot also be where every swing starts; they keep their authored guard (waived as chain_continuity)
	if style.has("rig_idle") and not style.has("keep_idle"):
		# AN-2: every move starts and ends in the carried pose (WeaponDef.idle_pose, right hand), reflected to the authored left hand,
		# so a chain and the return to the guard have no jump (art-direction.md 5.6, chain_continuity)
		var carried: Array = style["rig_idle"]
		idle = [-_f(carried[0]), _f(carried[1]), _f(carried[2]), _f(carried[3]), -_f(carried[4]), -_f(carried[5])]
	var move_set: Array = style["moves"]
	var m: Dictionary = move_set[i]
	var cock: Array = _pushed(m["cock"], push * 0.5)
	var mid: Array = _pushed(m["mid"], push)
	var end: Array = _pushed(m["end"], push)
	# anticipation: the weapon first draws back and away from the blow, then comes to the cocked pose; follow-through: it overshoots the end of the
	# strike a little before it returns (fast strike, a visible settle, then the recovery)
	var anticipation: Array = _mix(idle, cock, 0.5)
	anticipation[0] = _f(anticipation[0]) + (_f(idle[0]) - _f(cock[0])) * 0.12
	anticipation[1] = _f(anticipation[1]) + (_f(idle[1]) - _f(cock[1])) * 0.12 + 0.02
	anticipation[2] = _f(anticipation[2]) + 0.05
	var follow: Array = _mix(end, mid, -0.3)
	var ends: Array = style["carried_idle"] if style.has("carried_idle") else idle     # P3-V: only the first and the last blend see the carried pose
	var wp: Array = [
		[0.0, ends],
		[w * 0.5 / total, anticipation],
		[w / total, cock],
		[(w + a * 0.5) / total, mid],
		[(w + a) / total, end],
		[(w + a + r * 0.3) / total, follow],
		[1.0, ends],
	]
	# P3-V: the strike keeps its shape: the tangents at cock, mid and end are those of the path as it was authored (before the carried pose)
	var authored: Array = wp
	if style.has("carried_idle"):
		authored = wp.duplicate()
		authored[0] = [0.0, idle]
		authored[1] = [w * 0.5 / total, anticipation]
		authored[6] = [1.0, idle]
		wp[1] = [wp[1][0], _mix(ends, cock, 0.5)]          # the first blend goes straight from the carried pose to the cock
	var drawn: Array = _bake(wp, authored)
	var curve: Curve3D = drawn[0]
	var timing: Curve = drawn[1]
	var rots: Array[Quaternion] = drawn[2]
	var n: int = wp.size()
	var mv: MoveDef = MoveDef.new()
	if style.has("carried_idle"):
		mv.direction_pivot = pos_of(idle)          # the directed variants keep turning about the point they were authored round
		var swept: Array = _bake(authored, authored)          # the HIT path: the authored waypoints, from and to the guard the game was balanced on
		mv.hit_path = swept[0]
		mv.hit_timing = swept[1]
		mv.hit_rotation = swept[2]
	mv.id = StringName("mv_%s_%s" % [key, CHAIN[i]])
	mv.kind = Enums.MoveKind.HEAVY if heavy else Enums.MoveKind.LIGHT
	mv.windup_s = w
	mv.active_s = a
	mv.recover_s = r
	mv.stamina = _f(style["stamina"][i])
	mv.damage_scale = _f(style["scale"][i])
	mv.severity = 2 if heavy else 1
	var tags: int = _i(style["tags"])
	var base: float = 60.0 if heavy else 25.0
	mv.stagger = base * (1.5 if (tags & Enums.TAG_BLUNT) != 0 else 1.0)
	mv.grip_path = curve
	mv.grip_rotation = rots
	mv.timing = timing
	var kick: Array = style["kick"][i]
	mv.camera_kick = Vector3(_f(kick[0]), _f(kick[1]), _f(kick[2]))
	mv.hit_stop_s = _f(style["hit_stop"][i])
	var next: Array[StringName] = []
	if i < 2:
		next.append(StringName("mv_%s_%s" % [key, CHAIN[i + 1]]))
	mv.next_moves = next
	var thrusts: Array = style["thrust"] if style.has("thrust") else []
	if thrusts.has(i):
		mv.motion_tags = [MotionRules.TAG_THRUST]           # a straight path on purpose: no arc rule
	return mv


## [Curve3D, timing Curve, rotations] of the waypoints [u, [x, y, z, pitch, yaw, roll]]; the tangents of the strike's points (2..4) are taken from `shape`.
func _bake(wp: Array, shape: Array) -> Array:
	var curve: Curve3D = Curve3D.new()
	curve.bake_interval = 0.01
	var n: int = wp.size()
	for k: int in range(n):
		var here: Vector3 = pos_of(wp[k][1])
		var from: Array = shape if k >= 2 and k <= 4 else wp
		var before: Vector3 = pos_of(from[maxi(k - 1, 0)][1])
		var after: Vector3 = pos_of(from[mini(k + 1, n - 1)][1])
		var tangent: Vector3 = (after - before) / 6.0
		curve.add_point(here, -tangent, tangent)
	var length: float = curve.get_baked_length()
	var timing: Curve = Curve.new()
	timing.bake_resolution = 200
	var rots: Array[Quaternion] = []
	var prev_s: float = 0.0
	for k: int in range(n):
		var u: float = _f(wp[k][0])
		var s: float = 0.0
		if k == n - 1:
			s = 1.0
		elif k > 0:
			s = maxf(curve.get_closest_offset(pos_of(wp[k][1])) / length, prev_s)    # a waypoint is never earlier along the path than the one before
		prev_s = s
		timing.add_point(Vector2(u, s), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
		rots.append(quat_of(wp[k][1]))
	return [curve, timing, rots]


## P3-T: the bow, the crossbow and the throwing knife are written by build_ranged_content.gd (stale: later tuned by hand in the .tres); their grips are set here
## on the files as they are.
func _write_ranged_grips() -> void:
	for key: String in ["bow", "crossbow", "throwing_knife"]:
		var path: String = WEAPONS_DIR + "wpn_%s.tres" % key
		var w: WeaponDef = load(path) as WeaponDef
		w.grip = grip_of(key)
		var authored: FpPoseTable.CarriedData = FpPoseTable.carried(w.id)
		if authored != null:
			w.idle_pose = authored.idle_pose.duplicate()
		var err: Error = ResourceSaver.save(w, path)
		print("[BUILD] grip %s -> %s" % [key, error_string(err)])


func _write_weapon(key: String, style: Dictionary, move_ids: Array[StringName]) -> void:
	var w: WeaponDef = WeaponDef.new()
	w.id = StringName("wpn_" + key)
	w.name_key = StringName("WPN_%s_NAME" % _s(style["name"]))
	w.hands = _i(style["hands"])
	w.reach = _f(style["reach"])
	w.damage_light = _f(style["light"])
	w.damage_heavy = _f(style["heavy"])
	w.armour_pierce = _f(style["ap"])
	w.tags = _i(style["tags"])
	w.tier = _i(style["tier"])
	w.parry_bonus_s = _f(style["parry_bonus"])
	w.move_ids = move_ids
	if style.has("rig_idle"):      # P3-K: the carried pose (WeaponDef.idle_pose), right hand, camera space
		var ri: Array = style["rig_idle"]
		w.idle_pose = PackedFloat32Array([_f(ri[0]), _f(ri[1]), _f(ri[2]), _f(ri[3]), _f(ri[4]), _f(ri[5])])
	w.model = load(HELD + _s(style["model"]) + ".glb") as PackedScene
	if style.has("carried_idle"):
		var held: Array = style["carried_idle"]
		w.idle_pose = PackedFloat32Array([_f(held[0]), _f(held[1]), _f(held[2]), _f(held[3]), _f(held[4]), _f(held[5])])
	if style.has("carried_idle") and style.has("rig_idle"):
		var guard: Array = style["rig_idle"]
		w.hit_idle = PackedFloat32Array([_f(guard[0]), _f(guard[1]), _f(guard[2]), _f(guard[3]), _f(guard[4]), _f(guard[5])])
	w.grip = grip_of(key)
	if HIT_WRIST.has(key):
		w.hit_wrist = HIT_WRIST[key]
	w.hit_box = HIT_BOX[key]
	var err: Error = ResourceSaver.save(w, WEAPONS_DIR + "%s.tres" % w.id)
	print("[BUILD] weapon %s -> %s" % [w.id, error_string(err)])


func _write_profile(key: String, style: Dictionary) -> void:
	var raw: Dictionary = style["profile"]
	var p: MeleeProfile = MeleeProfile.new()
	p.weapon_id = StringName("wpn_" + key)
	p.torso_mult = _f(raw["torso"])
	p.arm_mult = _f(raw["arm"])
	p.leg_mult = _f(raw["leg"])
	p.stagger_mult = _f(raw["stagger"])
	p.stagger_time_mult = _f(raw["stagger_time"])
	p.knockback_light_m = _f(raw["kb_light"])
	p.knockback_heavy_m = _f(raw["kb_heavy"])
	p.feel_mult = _f(raw["feel"])
	var chain: Array = raw["chain"]
	var cancel: Array = raw["cancel"]
	p.chain_open = PackedFloat32Array([_f(chain[0]), _f(chain[1]), _f(chain[2]), _f(chain[3])])
	p.cancel_open = PackedFloat32Array([_f(cancel[0]), _f(cancel[1]), _f(cancel[2]), _f(cancel[3])])
	# P3-D: weight, reaction, body of the swing (every key is optional; the defaults are the MeleeProfile's)
	p.hit_stop_mult = _opt(raw, "hit_stop_mult", 1.0)
	p.shake_mult = _opt(raw, "shake", 1.0)
	p.drag_s = _opt(raw, "drag_s", 0.0)
	p.drag_rate = _opt(raw, "drag_rate", 1.0)
	p.blood_mult = _opt(raw, "blood", 1.0)
	p.move_mult = _opt(raw, "move", 1.0)
	p.knockdown_heavy = raw.has("knockdown_heavy")
	p.bleeds = raw.has("bleeds")
	p.hit_cue = StringName(_s(raw["hit_cue"])) if raw.has("hit_cue") else &""
	if raw.has("flinch"):
		var fl: Array = raw["flinch"]
		p.flinch_light_s = _f(fl[0])
		p.flinch_heavy_s = _f(fl[1])
	if raw.has("cleave"):
		var cl: Array = raw["cleave"]
		p.cleave_light = _i(cl[0])
		p.cleave_heavy = _i(cl[1])
	if raw.has("lunge"):
		var lg: Array = raw["lunge"]
		p.lunge_m = PackedFloat32Array([_f(lg[0]), _f(lg[1]), _f(lg[2]), _f(lg[3])])
	if raw.has("charge_pose"):
		var cp: Array = raw["charge_pose"]
		p.charge_pose = PackedFloat32Array(cp)
		p.charge_drive_s = _f(raw["charge_drive"])
	if raw.has("windup_kick"):
		var wk: Array = raw["windup_kick"]
		p.windup_kick_heavy = Vector3(_f(wk[0]), _f(wk[1]), _f(wk[2]))
	var err: Error = ResourceSaver.save(p, WEAPONS_DIR + "mp_%s.tres" % key)
	print("[BUILD] profile %s -> %s" % [key, error_string(err)])


func _write_feel() -> void:
	if ResourceLoader.exists(MOVES_DIR + "combat_feel.tres"):
		print("[BUILD] feel kept (tuned by hand in the file)")
		return
	var f: CombatFeel = CombatFeel.new()
	var err: Error = ResourceSaver.save(f, MOVES_DIR + "combat_feel.tres")
	print("[BUILD] feel -> %s" % error_string(err))
