class_name FitSwings
extends Node
## P3-V: a fitter for the swing waypoints of a weapon with a carried arm. The hand is grip x socket^-1 and the elbow has only its swing, so what
## keeps a wrist in its range is the way the weapon is held in cock, mid and end. This searches small changes of those three waypoints (mostly the
## turn of the weapon about its own haft), keeps the calibrated reach, and prints the new waypoints for BuildCombatContent.STYLES.
## It was run once from the P3-N waypoints; BuildCombatContent holds what it printed.
## Run: python tools/gd.py tool res://tools/player/fit_swings.tscn -- --weapon=sword [--report] [--iters=1500]

const SAMPLES: int = 48
const MARGIN_DEG: float = 2.0        # the fit keeps this clear of the edge of each range
const PUSH_COST: float = 150.0       # per metre the active part has to be pushed further or less to keep the reach (the arm clamps what it can not hold)

var _arms: FpArms
var _feel: CombatFeel
var _to_skel: Transform3D
var _axes: PackedVector3Array
var _side: FpArms.ArmSide
var _pole: Vector3 = Vector3.ZERO
var _up: Vector3 = Vector3.UP
var _builder: BuildCombatContent
var _top: float = 0.0
var _pushes: Dictionary[String, float] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	var key: String = "sword"
	var iters: int = 1500
	var report: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--weapon="):
			key = a.substr(9)
		elif a.begins_with("--iters="):
			iters = a.substr(8).to_int()
		elif a == "--report":
			report = true
	_feel = load(FpRig.FEEL_PATH) as CombatFeel
	_arms = FpArms.new()
	add_child(_arms)
	_arms.setup(_feel)
	_arms.set_pose(FpRig.DEFAULT_HAND, FpPoseTable.carried_name(StringName("wpn_" + key)))
	_arms.advance(1.0)          # past the blend: the socket of the carried pose, not one on the way to it
	_side = _arms.sides[FpRig.DEFAULT_HAND]
	_to_skel = _arms.skeleton.global_transform.affine_inverse()
	_axes = FpWrist.hand_axes(_side)
	_up = (_to_skel.basis * Vector3.UP).normalized()
	_pole = _to_skel.basis * FpPoseTable.carried(StringName("wpn_" + key)).pole_camera
	_builder = BuildCombatContent.new()
	var style: Dictionary = BuildCombatContent.carried_style(key)
	_top = _builder.blade_top(key, style)
	_rng.seed = 7
	var authored: Array = style["moves"]
	var moves: Array = authored.duplicate()
	for i: int in range(4):
		style["moves"] = moves
		moves[i] = _fit(key, style, i, iters, report)
	get_tree().quit(0)


## [excess of every sample, summed; the worst one; the push; the tip reach]
func _score(key: String, style: Dictionary, i: int) -> Array[float]:
	var two: bool = false
	var target: float = BuildCombatContent._f(style["reach"])
	var lo: float = -0.6
	var hi: float = 1.2
	var farthest: float = BuildCombatContent.tip_reach(_builder.author(key, style, i, hi), _top, two)
	if farthest < target:
		target = farthest - 0.004
	for step: int in range(14):
		var half: float = (lo + hi) * 0.5
		if BuildCombatContent.tip_reach(_builder.author(key, style, i, half), _top, two) < target:
			lo = half
		else:
			hi = half
	var push: float = (lo + hi) * 0.5
	var mv: MoveDef = _builder.author(key, style, i, push)
	var mp: MovePose = MovePose.new(mv)
	var sum: float = 0.0
	var worst: float = 0.0
	var path: Array[Transform3D] = []
	for k: int in range(SAMPLES + 1):
		path.append(mp.sample(float(k) / float(SAMPLES)))
	# the blends into this move: from the first light's cocked pose (the hold that turns into the heavy), or from the recover of the move before (a chain)
	var from: Array[int] = [2, 0, 1, 0]
	var other: MoveDef = _builder.author(key, style, from[i], push if from[i] == i else _push_of(key, style, from[i]))
	var op: MovePose = MovePose.new(other)
	var at: float = op.active_start() if i == 3 else lerpf(op.active_end(), 1.0, 0.5)
	var held: Transform3D = op.sample(at)
	for tick: int in range(1, 6):
		var t: float = float(tick) / 60.0
		path.append(held.interpolate_with(mp.sample(t / mp.duration()), smoothstep(0.0, 1.0, t / _feel.blend_s)))
	var shoulder_cam: Vector3 = _arms.transform * _side.rest_upper.origin
	var limit: float = (_side.upper_len + _side.lower_len) * _feel.arms_scale * _feel.reach_margin * 0.985
	var wrist_local: Vector3 = _side.socket.affine_inverse().origin * _feel.arms_scale
	for pose: Transform3D in path:
		var tf: Transform3D = FpRig.fit_grip(pose, shoulder_cam, limit, shoulder_cam, limit, Vector3.ZERO, two, wrist_local)
		var hand: Transform3D = Transform3D(_to_skel.basis.orthonormalized() * tf.basis, _to_skel * tf.origin) * _side.socket.affine_inverse()
		var angle: float = FpWrist.best_swivel(_side.rest_upper.origin, hand.origin, _side.upper_len, _side.lower_len, _pole, _feel.reach_margin, hand.basis, _axes, _up)
		var e: float = FpWrist.excess(FpWrist.swivel_measure(angle, _side.rest_upper.origin, hand.origin, _side.upper_len, _side.lower_len, _pole, _feel.reach_margin, hand.basis, _axes, _up), MARGIN_DEG)
		sum += e
		worst = maxf(worst, e)
	return [sum, worst, push, BuildCombatContent.tip_reach(mv, _top, two)]


## The calibrated push of a move as it stands (made once).
func _push_of(key: String, style: Dictionary, i: int) -> float:
	var moves: Array = style["moves"]
	var id: String = "%d|%s" % [i, str(moves[i])]
	if not _pushes.has(id):
		var mv: MoveDef = _builder.calibrated(key, style, i)
		var m: Dictionary = moves[i]
		var first: Vector3 = BuildCombatContent.pos_of(m["mid"])
		_pushes[id] = first.z - mv.grip_path.get_point_position(3).z
	return _pushes[id]


func _with(style: Dictionary, i: int, m: Dictionary) -> Dictionary:
	var out: Dictionary = style.duplicate()
	var had: Array = out["moves"]
	var moves: Array = had.duplicate()
	moves[i] = m
	out["moves"] = moves
	return out


## A waypoint changed: the weapon turned about its own haft by `spin`, tipped by `tilt` (radians, its own x and z), moved by `shift`.
func _changed(raw: Array, spin: float, tilt: Vector2, shift: Vector3) -> Array:
	var b: Basis = Basis(BuildCombatContent.quat_of(raw))
	b = b * Basis(Vector3.RIGHT, tilt.x) * Basis(Vector3.BACK, tilt.y) * Basis(Vector3.UP, spin)
	var e: Vector3 = b.get_euler()
	var p: Vector3 = BuildCombatContent.pos_of(raw) + shift
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(rad_to_deg(e.x), 1.0), snappedf(rad_to_deg(e.y), 1.0), snappedf(rad_to_deg(e.z), 1.0)]


## How far the waypoints are from the authored ones: the blade's direction counts, its turn about itself hardly (the edge), the path's points do.
func _drift(a: Dictionary, b: Dictionary) -> float:
	var out: float = 0.0
	for k: String in ["cock", "mid", "end"]:
		var pa: Array = a[k]
		var pb: Array = b[k]
		var qa: Quaternion = BuildCombatContent.quat_of(pa)
		var qb: Quaternion = BuildCombatContent.quat_of(pb)
		var dir: float = rad_to_deg((qa * Vector3.UP).angle_to(qb * Vector3.UP))
		out += dir * dir * 0.02 + dir * 0.3 + rad_to_deg(qa.angle_to(qb)) * 0.02 + BuildCombatContent.pos_of(pa).distance_to(BuildCombatContent.pos_of(pb)) * 120.0
	return out


func _fit(key: String, style: Dictionary, i: int, iters: int, report: bool) -> Dictionary:
	var moves: Array = style["moves"]
	var start: Dictionary = moves[i]
	var score: Array[float] = _score(key, style, i)
	var reach0: float = score[3]
	var push0: float = score[2]
	print("[FIT] %s move %d before: sum %.0f worst %.0f push %.3f reach %.3f" % [key, i, score[0], score[1], score[2], reach0])
	if report:
		return start
	var best: Dictionary = start.duplicate()
	var cost: float = score[0] + score[1] * 20.0
	var keys: Array[String] = ["cock", "mid", "end"]
	for n: int in range(iters):
		var trial: Dictionary = best.duplicate()
		var big: float = 1.0 if n % 5 == 0 else 0.3
		var count: int = 1 + (_rng.randi() % 3 if n % 3 == 0 else 0)
		for c: int in range(count):
			var k: String = keys[_rng.randi() % 3]
			var kind: int = _rng.randi() % 3
			var spin: float = _rng.randfn(0.0, 1.2 * big) if kind == 0 else 0.0
			var tilt: Vector2 = Vector2(_rng.randfn(0.0, 0.5 * big), _rng.randfn(0.0, 0.5 * big)) if kind == 1 else Vector2.ZERO
			var shift: Vector3 = Vector3(_rng.randfn(0.0, 0.1 * big), _rng.randfn(0.0, 0.1 * big), _rng.randfn(0.0, 0.1 * big)) if kind == 2 else Vector3.ZERO
			var raw: Array = trial[k]
			trial[k] = _changed(raw, spin, tilt, shift)
		var s: Array[float] = _score(key, _with(style, i, trial), i)
		var c2: float = s[0] + s[1] * 20.0 + _drift(start, trial) + maxf(absf(s[3] - reach0) - 0.01, 0.0) * 20000.0 + absf(s[2] - push0) * PUSH_COST
		if c2 < cost:
			cost = c2
			best = trial
			score = s
		if n % 500 == 499:
			print("[FIT] %s move %d it %d: sum %.0f worst %.0f reach %.3f drift %.1f" % [key, i, n, score[0], score[1], score[3], _drift(start, best)])
	print("[FIT] %s move %d after: sum %.0f worst %.0f push %.3f reach %.3f" % [key, i, score[0], score[1], score[2], score[3]])
	print("[FIT] RESULT %s %d {\"cock\": %s, \"mid\": %s, \"end\": %s}" % [key, i, str(best["cock"]), str(best["mid"]), str(best["end"])])
	return best
