extends Node
## PM1-R2-I: first-person captures inside the inn with the hand lantern lit: the bed, the room doorway, the taproom, the stair.
## Positions are in the inn's local frame (the place is yawed by pois.json). `python tools/gd.py capture inn_capture --out DIR`

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 90
const FY: float = 0.06
const UY: float = 3.0
## name, hour, eye position (local x, local z, floor level), look-at (local x, y above ground, local z)
const SHOTS: Array[Dictionary] = [
	{"name": "bed_2155", "hour": 21.92, "at": Vector3(1.0, UY, -2.7), "look": Vector3(2.75, UY + 0.35, -4.45)},
	{"name": "bed_close_2155", "hour": 21.92, "at": Vector3(0.9, UY, -3.7), "look": Vector3(2.75, UY + 0.3, -4.45)},
	{"name": "doorway_2155", "hour": 21.92, "at": Vector3(1.56, UY, -6.3), "look": Vector3(2.75, UY + 0.6, -4.0)},
	{"name": "taproom_a_2100", "hour": 21.0, "at": Vector3(-3.0, FY, -0.9), "look": Vector3(2.0, 1.0, -5.5)},
	{"name": "taproom_b_2100", "hour": 21.0, "at": Vector3(3.2, FY, -6.5), "look": Vector3(-2.5, 1.0, -2.0)},
	{"name": "stair_2100", "hour": 21.0, "at": Vector3(-3.2, FY, -1.2), "look": Vector3(-5.0, 2.8, -5.0)},
]

var _out: String = ""
var _main: GameMain
var _shots: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	env.force_state(Enums.Weather.CLEAR, 0)
	_main.player.set_lantern_lit(true)
	var inn: Node3D = PlaceLoader.current(get_tree()).place(&"poi_inn")
	for shot: Dictionary in SHOTS:
		var hour: float = shot["hour"]
		Clock.set_hour(hour)
		var at: Vector3 = shot["at"]
		var look: Vector3 = shot["look"]
		var feet: Vector3 = inn.to_global(Vector3(at.x, at.y, at.z))
		var target: Vector3 = inn.to_global(Vector3(look.x, 0.0, look.z))
		target.y = inn.global_position.y + look.y
		await _teleport(feet)
		var eye: Vector3 = feet + Vector3(0.0, 1.6, 0.0)
		var d: Vector3 = target - eye
		_main.player.rotation.y = atan2(-d.x, -d.z)
		_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		await _frames(SETTLE_FRAMES)
		env.snap()
		await _frames(10)
		_main.player.rotation.y = atan2(-d.x, -d.z)
		_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		await _shot(str(shot["name"]))
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


func _teleport(feet: Vector3) -> void:
	_main.player.global_position = feet + Vector3(0.0, 0.1, 0.0)
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
