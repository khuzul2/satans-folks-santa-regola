extends CaptureRunner
## P3-A: the flicker of the first-person hands while walking. The real Player runs in the real loop (physics interpolation on) and one
## frame per render frame is saved with the numbers behind it. Run with a render rate that is not the physics rate:
##   python tools/gd.py capture fp_flicker --out <dir> --fixed-fps=144 --weapon=wpn_sword --run=1 --frames=40
## Writes f_000.png ... (--shots=0 for the numbers only) and flicker.json: per frame the wrist of both hands in camera space (what is
## drawn: interpolated skeleton and camera), the grip of the weapon in camera space, and the metrics of the whole walk.

var _arena: CombatArena
var _player: Player
var _rows: Array[Dictionary] = []
var _frame: int = 0
var _tracks: Dictionary[String, Array] = {"wrist_r": [], "wrist_l": [], "grip": []}


func _ready() -> void:
	size = Vector2i(960, 540)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.camera.make_current()
	_player.camera.near = 0.03
	_player.set_look(0.0, deg_to_rad(-6.0))
	var id: StringName = StringName(arg("weapon", "wpn_sword"))
	_player.combat.equip_slot(maxi(_arena.WEAPON_IDS.find(id), 0))
	if arg("offhand", "lantern") == "none":
		_player.lantern.set_lit(false)
	for i: int in range(40):
		await get_tree().process_frame


func _run_shots() -> void:
	var run: bool = arg("run", "0") == "1"
	var held: Array[StringName] = []
	if run:
		held.append(InputActions.SPRINT)
	var total: int = arg("frames", "40").to_int()
	var shots_on: bool = arg("shots", "1") != "0"
	var turn: float = arg("turn", "0").to_float()
	for i: int in range(total):
		var cmd: PlayerCommand = PlayerCommand.make(Vector2(0.0, 1.0), held)
		cmd.look = Vector2(deg_to_rad(turn), 0.0)
		_player.feed(cmd)
		await RenderingServer.frame_post_draw
		var img: Image = viewport.get_texture().get_image()
		_record()
		if shots_on:
			img.save_png(out_dir.path_join("f_%03d.png" % i))
			outputs.append("f_%03d.png" % i)
	_write_metrics()


func _record() -> void:
	var rig: FpRig = _player.combat.rig
	var sk: Skeleton3D = rig.arms.skeleton
	var cam_inv: Transform3D = _player.camera.get_global_transform_interpolated().affine_inverse()
	var sk_i: Transform3D = sk.get_global_transform_interpolated()
	var row: Dictionary = {"frame": _frame, "f": Engine.get_physics_interpolation_fraction()}
	for s: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = rig.arms.sides[s]
		var w: Vector3 = cam_inv * (sk_i * sk.get_bone_global_pose(a.hand).origin)
		row["wrist_" + String(s)] = [w.x, w.y, w.z]
		_tracks["wrist_" + String(s)].append(w)
	var g: Vector3 = cam_inv * rig.anchor.get_global_transform_interpolated().origin
	row["grip"] = [g.x, g.y, g.z]
	_tracks["grip"].append(g)
	var cam_world: Vector3 = _player.camera.get_global_transform_interpolated().origin
	row["cam"] = [cam_world.x, cam_world.y, cam_world.z]
	_rows.append(row)
	_frame += 1


## Per-frame jitter: the second difference of a camera-space track (a smooth walk bob has a small, smooth one), and the number of
## direction reversals of a track along an axis that a smooth track does not have more of than the weapon grip does.
func _write_metrics() -> void:
	var m: Dictionary = {}
	for key: String in ["wrist_r", "wrist_l", "grip"]:
		m[key] = _track_metrics(key)
	# the hand against the weapon: the right wrist minus the grip, in camera space, should hardly change from frame to frame
	var rel: Array[Vector3] = []
	for i: int in range(_tracks["grip"].size()):
		var w: Vector3 = _tracks["wrist_r"][i]
		var g: Vector3 = _tracks["grip"][i]
		rel.append(w - g)
	var worst: float = 0.0
	for i: int in range(1, rel.size()):
		worst = maxf(worst, rel[i].distance_to(rel[i - 1]))
	m["wrist_minus_grip_step_max_mm"] = worst * 1000.0
	extra_report["flicker"] = m
	extra_report["rows"] = _rows
	print("[FLICKER] ", JSON.stringify(m))


func _track_metrics(key: String) -> Dictionary:
	var pts: Array[Vector3] = []
	for p: Vector3 in _tracks[key]:
		pts.append(p)
	var jerk_max: float = 0.0
	var jerk_sum: float = 0.0
	var reversals: int = 0
	var last_dir: Vector3 = Vector3.ZERO
	for i: int in range(2, pts.size()):
		var d2: float = (pts[i] - pts[i - 1] * 2.0 + pts[i - 2]).length()
		jerk_max = maxf(jerk_max, d2)
		jerk_sum += d2
		var dir: Vector3 = pts[i] - pts[i - 1]
		if absf(dir.y) > 0.00005 and absf(last_dir.y) > 0.00005 and signf(dir.y) != signf(last_dir.y):
			reversals += 1
		if absf(dir.y) > 0.00005:
			last_dir = dir
	var step: float = 0.0
	for i: int in range(1, pts.size()):
		step = maxf(step, pts[i].distance_to(pts[i - 1]))
	return {"accel_max_mm": jerk_max * 1000.0, "accel_mean_mm": jerk_sum / maxf(pts.size() - 2, 1) * 1000.0, "y_reversals": reversals,
			"step_max_mm": step * 1000.0}
