extends Node
## PM1-W1: samples the interpolated camera every render frame while the player walks, sprints, crouches,
## stops and lands, and writes a CSV (t, segment, speed, cam_y, cam_x, roll_deg). Run at 144 Hz render with
## 60 Hz physics, deterministic:
##   Godot --headless --fixed-fps 144 res://tools/capture/walk_cam.tscn -- --out=<abs csv path>

const YARD: String = "res://scenes/arenas/movement_yard.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
## name, forward (1 or 0), held action ("" none), seconds
const SEGMENTS: PackedStringArray = [
	"walk,1,,3", "stop,0,,1", "sprint,1,sprint,3", "stop2,0,,1", "crouch,1,crouch,3", "stop3,0,,1", "jump,1,,2",
]

var _out: String = ""
var _p: Player
var _lines: PackedStringArray = ["t,segment,speed,cam_y,cam_x,roll_deg"]
var _seg: String = ""
var _t: float = 0.0
var _rec: bool = false


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	_run.call_deferred()


func _run() -> void:
	Game.new_game(1)
	var yard: Node3D = (load(YARD) as PackedScene).instantiate() as Node3D
	add_child(yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	add_child(_p)
	var start: Vector3 = (yard.get_node("Lanes/Run") as Marker3D).global_position + Vector3(0.0, 0.02, 0.0)
	_p.global_position = start
	_p.feed(PlayerCommand.new())
	for i: int in range(60):
		await get_tree().physics_frame
	_rec = true
	for line: String in SEGMENTS:
		var seg: PackedStringArray = line.split(",")
		_seg = seg[0]
		var held: Array[StringName] = []
		if seg[2] != "":
			held.append(StringName(seg[2]))
		var move: Vector2 = Vector2(0.0, float(seg[1]))
		if move.y > 0.0:
			_p.global_position = start
		var secs: float = float(seg[3])
		var pressed: Array[StringName] = []
		if _seg == "jump":
			await _hold(PlayerCommand.make(move, held), 0.5)
			pressed = [&"jump"]
		_p.feed(PlayerCommand.make(move, held, pressed))
		await get_tree().physics_frame
		await _hold(PlayerCommand.make(move, held), secs)
	var f: FileAccess = FileAccess.open(_out, FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	print("[CAPTURE] done rows=%d" % _lines.size())
	get_tree().quit()


func _hold(cmd: PlayerCommand, secs: float) -> void:
	_p.feed(cmd)
	var left: float = secs
	while left > 0.0:
		left -= get_process_delta_time()
		await get_tree().process_frame


func _process(delta: float) -> void:
	if not _rec or _p == null:
		return
	_t += delta
	var ct: Transform3D = _p.camera.get_global_transform_interpolated()
	var right: Vector3 = _p.global_transform.basis.x
	var rel: Vector3 = ct.origin - _p.global_position
	var roll: float = rad_to_deg(ct.basis.get_euler().z)
	var hs: float = Vector3(_p.velocity.x, 0.0, _p.velocity.z).length()
	_lines.append("%.5f,%s,%.3f,%.5f,%.5f,%.4f" % [_t, _seg, hs, ct.origin.y, rel.dot(right), roll])
