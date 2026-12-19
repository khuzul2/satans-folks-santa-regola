class_name BuildCombatContent
extends Node
## Writes the M2-04 content: content/weapons/wpn_*.tres, content/moves/mv_*.tres and content/moves/combat_feel.tres.
## Run: python tools/gd.py tool res://tools/player/build_combat_content.tscn   (then python tools/gd.py import)
## Every move is a handful of waypoints (time, grip position and orientation in camera space); `author()` turns them into
## a MoveDef: a smoothed Curve3D, one rotation per point and the timing curve from time to distance along the path.

const MOVES_DIR: String = "res://content/moves/"
const WEAPONS_DIR: String = "res://content/weapons/"
const HELD: String = "res://assets/forged/held/"

# Poses are [x, y, z, pitch_deg, yaw_deg, roll_deg]: metres from the camera (right, up, forward is -z), then the weapon
# turned about X (negative tips the blade forward), Y and Z (positive tips it to the left).
# Keys: idle, cock (end of windup), mid (middle of the active part), end (end of the active part), then idle again.
const STYLES: Dictionary = {
	"knife": {
		"model": "knife", "name": "KNIFE", "hands": 1, "reach": 0.9, "light": 14.0, "heavy": 24.0, "ap": 0.0,
		"tags": 37, "tier": 1, "parry_bonus": 0.0,
		"stamina": [8.0, 8.0, 9.0, 20.0],
		"time": [[0.09, 0.12, 0.20], [0.09, 0.12, 0.20], [0.10, 0.12, 0.26], [0.21, 0.15, 0.36]],
		"hit_stop": [0.045, 0.045, 0.05, 0.085],
		"idle": [-0.22, -0.30, -0.42, -42.0, 0.0, 12.0],
		"moves": [
			{"cock": [-0.32, -0.12, -0.34, 10.0, 0.0, 50.0], "mid": [-0.08, -0.24, -0.50, -40.0, 0.0, 4.0], "end": [0.10, -0.36, -0.46, -68.0, 0.0, -40.0]},
			{"cock": [0.05, -0.38, -0.40, -55.0, 0.0, -45.0], "mid": [-0.12, -0.26, -0.50, -48.0, 0.0, 0.0], "end": [-0.34, -0.12, -0.44, -32.0, 0.0, 55.0]},
			{"cock": [-0.20, -0.30, -0.24, -30.0, 0.0, 10.0], "mid": [-0.14, -0.30, -0.46, -72.0, 0.0, 5.0], "end": [-0.10, -0.28, -0.62, -84.0, 0.0, 0.0]},
			{"cock": [-0.20, 0.06, -0.26, 25.0, 0.0, 12.0], "mid": [-0.14, -0.10, -0.46, -40.0, 0.0, 4.0], "end": [-0.08, -0.40, -0.54, -88.0, 0.0, 0.0]},
		],
		"kick": [[0.5, -0.4, -0.3], [-0.5, 0.4, 0.3], [0.9, 0.0, 0.0], [1.6, 0.0, 0.0]],
	},
	"pitchfork": {
		"model": "pitchfork", "name": "PITCHFORK", "hands": 2, "reach": 2.2, "light": 20.0, "heavy": 34.0, "ap": 0.1,
		"tags": 4, "tier": 1, "parry_bonus": 0.0,
		"stamina": [14.0, 14.0, 14.0, 30.0],
		"time": [[0.15, 0.16, 0.34], [0.15, 0.16, 0.34], [0.16, 0.15, 0.38], [0.30, 0.20, 0.55]],
		"hit_stop": [0.06, 0.06, 0.06, 0.1],
		"idle": [-0.12, -0.38, -0.36, -48.0, 0.0, -4.0],
		"moves": [
			{"cock": [-0.26, -0.28, -0.30, -34.0, 0.0, 38.0], "mid": [-0.10, -0.32, -0.40, -62.0, 0.0, 6.0], "end": [0.02, -0.36, -0.40, -78.0, 0.0, -28.0]},
			{"cock": [0.00, -0.34, -0.32, -66.0, 0.0, -30.0], "mid": [-0.10, -0.32, -0.40, -62.0, 0.0, 4.0], "end": [-0.24, -0.28, -0.34, -40.0, 0.0, 34.0]},
			{"cock": [-0.14, -0.36, -0.20, -50.0, 0.0, 0.0], "mid": [-0.12, -0.34, -0.38, -76.0, 0.0, 0.0], "end": [-0.10, -0.32, -0.50, -84.0, 0.0, 0.0]},
			{"cock": [-0.14, -0.30, -0.14, -40.0, 0.0, 6.0], "mid": [-0.12, -0.34, -0.36, -76.0, 0.0, 0.0], "end": [-0.10, -0.32, -0.52, -86.0, 0.0, 0.0]},
		],
		"kick": [[0.3, -0.6, -0.4], [0.3, 0.6, 0.4], [1.0, 0.0, 0.0], [2.0, 0.0, 0.0]],
	},
	"club": {
		"model": "club", "name": "CLUB", "hands": 1, "reach": 1.1, "light": 18.0, "heavy": 36.0, "ap": 0.2,
		"tags": 2, "tier": 1, "parry_bonus": 0.0,
		"stamina": [12.0, 12.0, 13.0, 26.0],
		"time": [[0.13, 0.15, 0.30], [0.13, 0.15, 0.30], [0.15, 0.15, 0.34], [0.30, 0.18, 0.50]],
		"hit_stop": [0.07, 0.07, 0.08, 0.12],
		"idle": [-0.24, -0.28, -0.40, -30.0, 0.0, 14.0],
		"moves": [
			{"cock": [-0.34, -0.06, -0.30, 14.0, 0.0, 52.0], "mid": [-0.08, -0.22, -0.48, -40.0, 0.0, 6.0], "end": [0.10, -0.36, -0.44, -70.0, 0.0, -42.0]},
			{"cock": [0.06, -0.34, -0.34, -58.0, 0.0, -50.0], "mid": [-0.12, -0.24, -0.48, -46.0, 0.0, 0.0], "end": [-0.34, -0.10, -0.40, -30.0, 0.0, 58.0]},
			{"cock": [-0.20, 0.06, -0.24, 22.0, 0.0, 12.0], "mid": [-0.14, -0.14, -0.46, -40.0, 0.0, 4.0], "end": [-0.10, -0.38, -0.50, -84.0, 0.0, 0.0]},
			{"cock": [-0.18, 0.12, -0.20, 38.0, 0.0, 16.0], "mid": [-0.12, -0.14, -0.46, -30.0, 0.0, 2.0], "end": [-0.08, -0.42, -0.52, -88.0, 0.0, 0.0]},
		],
		"kick": [[0.8, -0.6, -0.5], [0.8, 0.6, 0.5], [1.4, 0.0, 0.0], [2.8, 0.0, 0.0]],
	},
	"handaxe": {
		"model": "handaxe", "name": "HANDAXE", "hands": 1, "reach": 1.0, "light": 22.0, "heavy": 38.0, "ap": 0.1,
		"tags": 1, "tier": 1, "parry_bonus": 0.0,
		"stamina": [11.0, 11.0, 12.0, 24.0],
		"time": [[0.12, 0.14, 0.28], [0.12, 0.14, 0.28], [0.14, 0.14, 0.32], [0.28, 0.17, 0.46]],
		"hit_stop": [0.06, 0.06, 0.07, 0.11],
		"idle": [-0.24, -0.28, -0.40, -34.0, 0.0, 12.0],
		"moves": [
			{"cock": [-0.34, -0.08, -0.32, 12.0, 0.0, 50.0], "mid": [-0.08, -0.22, -0.48, -40.0, 0.0, 6.0], "end": [0.10, -0.36, -0.44, -70.0, 0.0, -40.0]},
			{"cock": [0.06, -0.34, -0.34, -56.0, 0.0, -46.0], "mid": [-0.12, -0.24, -0.48, -46.0, 0.0, 0.0], "end": [-0.34, -0.10, -0.40, -30.0, 0.0, 56.0]},
			{"cock": [-0.20, 0.06, -0.24, 24.0, 0.0, 10.0], "mid": [-0.14, -0.14, -0.46, -40.0, 0.0, 4.0], "end": [-0.10, -0.38, -0.50, -84.0, 0.0, 0.0]},
			{"cock": [-0.18, 0.12, -0.20, 36.0, 0.0, 14.0], "mid": [-0.12, -0.14, -0.46, -30.0, 0.0, 2.0], "end": [-0.08, -0.42, -0.52, -88.0, 0.0, 0.0]},
		],
		"kick": [[0.7, -0.5, -0.4], [0.7, 0.5, 0.4], [1.2, 0.0, 0.0], [2.4, 0.0, 0.0]],
	},
	"sword": {
		"model": "arming_sword", "name": "SWORD", "hands": 1, "reach": 1.3, "light": 26.0, "heavy": 44.0, "ap": 0.2,
		"tags": 1, "tier": 3, "parry_bonus": 0.04,
		"stamina": [10.0, 10.0, 11.0, 22.0],
		"time": [[0.11, 0.14, 0.26], [0.11, 0.14, 0.26], [0.12, 0.13, 0.32], [0.26, 0.16, 0.44]],
		"hit_stop": [0.055, 0.055, 0.06, 0.1],
		"idle": [-0.24, -0.30, -0.42, -36.0, 0.0, 10.0],
		"moves": [
			{"cock": [-0.34, -0.10, -0.32, 14.0, 0.0, 50.0], "mid": [-0.08, -0.24, -0.48, -42.0, 0.0, 6.0], "end": [0.10, -0.38, -0.44, -72.0, 0.0, -42.0]},
			{"cock": [0.06, -0.36, -0.34, -58.0, 0.0, -46.0], "mid": [-0.12, -0.26, -0.48, -48.0, 0.0, 0.0], "end": [-0.34, -0.12, -0.40, -32.0, 0.0, 56.0]},
			{"cock": [-0.22, -0.30, -0.22, -34.0, 0.0, 10.0], "mid": [-0.14, -0.30, -0.44, -72.0, 0.0, 5.0], "end": [-0.10, -0.28, -0.60, -84.0, 0.0, 0.0]},
			{"cock": [-0.20, 0.08, -0.22, 30.0, 0.0, 14.0], "mid": [-0.12, -0.14, -0.46, -34.0, 0.0, 2.0], "end": [-0.08, -0.42, -0.52, -88.0, 0.0, 0.0]},
		],
		"kick": [[0.6, -0.5, -0.4], [0.6, 0.5, 0.4], [1.0, 0.0, 0.0], [2.2, 0.0, 0.0]],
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
		var style: Dictionary = STYLES[key]
		var ids: Array[StringName] = []
		for i: int in range(4):
			var mv: MoveDef = calibrated(key, style, i)
			var path: String = MOVES_DIR + "%s.tres" % mv.id
			var err: Error = ResourceSaver.save(mv, path)
			print("[BUILD] move %s -> %s" % [mv.id, error_string(err)])
			ids.append(mv.id)
			count += 1
		_write_weapon(key, style, ids)
	_write_feel()
	print("[BUILD] done moves=%d" % count)
	get_tree().quit(0)




## A waypoint pushed `push` metres forward (-z).
static func _pushed(raw: Variant, push: float) -> Array:
	var src: Array = raw
	var p: Array = src.duplicate()
	p[2] = _f(p[2]) - push
	return p


static func _f(v: Variant) -> float:
	var x: float = v
	return x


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
	var move_set: Array = style["moves"]
	var m: Dictionary = move_set[i]
	var wp: Array = [
		[0.0, idle],
		[w / total, _pushed(m["cock"], push * 0.5)],
		[(w + a * 0.5) / total, _pushed(m["mid"], push)],
		[(w + a) / total, _pushed(m["end"], push)],
		[1.0, idle],
	]
	var curve: Curve3D = Curve3D.new()
	curve.bake_interval = 0.01
	var n: int = wp.size()
	for k: int in range(n):
		var here: Vector3 = pos_of(wp[k][1])
		var before: Vector3 = pos_of(wp[maxi(k - 1, 0)][1])
		var after: Vector3 = pos_of(wp[mini(k + 1, n - 1)][1])
		var tangent: Vector3 = (after - before) / 6.0
		curve.add_point(here, -tangent, tangent)
	var length: float = curve.get_baked_length()
	var timing: Curve = Curve.new()
	timing.bake_resolution = 200
	var rots: Array[Quaternion] = []
	for k: int in range(n):
		var u: float = _f(wp[k][0])
		var s: float = 0.0
		if k == n - 1:
			s = 1.0
		elif k > 0:
			s = curve.get_closest_offset(pos_of(wp[k][1])) / length
		timing.add_point(Vector2(u, s), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
		rots.append(quat_of(wp[k][1]))
	var mv: MoveDef = MoveDef.new()
	mv.id = StringName("mv_%s_%s" % [key, CHAIN[i]])
	mv.kind = Enums.MoveKind.HEAVY if heavy else Enums.MoveKind.LIGHT
	mv.windup_s = w
	mv.active_s = a
	mv.recover_s = r
	mv.stamina = _f(style["stamina"][i])
	mv.damage_scale = 1.0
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
	return mv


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
	w.model = load(HELD + _s(style["model"]) + ".glb") as PackedScene
	var err: Error = ResourceSaver.save(w, WEAPONS_DIR + "%s.tres" % w.id)
	print("[BUILD] weapon %s -> %s" % [w.id, error_string(err)])


func _write_feel() -> void:
	var f: CombatFeel = CombatFeel.new()
	var err: Error = ResourceSaver.save(f, MOVES_DIR + "combat_feel.tres")
	print("[BUILD] feel -> %s" % error_string(err))
