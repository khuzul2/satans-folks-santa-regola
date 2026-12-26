extends Node
## Films the village flock at grazing time, both switches (the flock, the children) turned on in memory only:
##   sh tools/playtest/village_flock.sh <out dir> [--shots=wide,near,fright,drive] [--every=6] [--seed=1] [--frames=N]
## One PNG each `every` ticks (6: 10 pictures a second of real time), <shot>_NNN.png.

const SPOT: Vector2 = Vector2(-45.0, -45.0)
const EYE_M: float = 1.6
const LOOK_UP_M: float = 0.35
const SETTLE_TICKS: int = 900            # the flock and the herders find their places
const AFTER_CUT_FRAMES: int = 14         # grass and shadows after a camera cut
const RUN_MPS: float = 5.0
const BRANCHY: Array[String] = ["pine", "dead-tree", "gnarled", "pollard", "sapling", "bush"]
const BRANCH_M: float = 4.5              # no camera this near one: its branches have no collider to be seen by the rays
const SHOTS: Array[Dictionary] = [
	{"name": "wide", "hour": 11.7, "dist": 12.0, "seconds": 7.0},
	{"name": "near", "hour": 11.9, "dist": 5.0, "seconds": 10.0},
	{"name": "fright", "hour": 12.1, "dist": 9.0, "seconds": 8.0},
	{"name": "drive", "hour": 10.8, "dist": 7.0, "seconds": 7.0},
]

var _slice: VillageSlice
var _cam: Camera3D
var _flock: VillageFlock
var _out: String = ""


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	_out = _arg("out", "user://village_flock")
	DirAccess.make_dir_recursive_absolute(_out)
	var tuning: VillageFlockTuning = load(VillageFlockTuning.PATH) as VillageFlockTuning      # held, or it would be loaded anew
	var village: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	tuning.flock_present = true
	village.children_present = true
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	Game.new_game(_arg("seed", "1").to_int())
	Clock.hold(&"loading", true)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	_slice = VillageSlice.build(self, 11.6, SPOT)
	await _slice.settle()
	_cam = Camera3D.new()
	_cam.fov = 60.0
	add_child(_cam)
	_cam.make_current()
	_slice.player.visible = false
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	for child: Node in _slice.player.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false
	Clock.hold(&"loading", false)
	_flock = _slice.director.flock
	var wanted: PackedStringArray = _arg("shots", "").split(",", false)
	for shot: Dictionary in SHOTS:
		var shot_name: String = shot["name"]
		if wanted.is_empty() or wanted.has(shot_name):
			await _film(shot)
	get_tree().quit()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, HeightField.shared().height_at(p.x, p.z), p.z)


func _middle() -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for a: VillageFlock.Animal in _flock.living():
		sum += a.at
	return sum / float(_flock.living().size())


func _near_branches(eye: Vector3) -> bool:
	for n: Node in _slice.world.find_children("*", "VegetationField", true, false):
		for prefix: String in BRANCHY:
			for at: Vector3 in (n as VegetationField).positions_of(prefix):
				if Vector2(at.x - eye.x, at.z - eye.z).length() < BRANCH_M:
					return true
	return false


func _ticks(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


## A place `dist` from the flock with nothing solid between, the lower the better (looking down the slope is hidden by it).
func _camera_spot(middle: Vector3, dist: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _slice.world.get_world_3d().direct_space_state
	var best: Vector3 = middle + Vector3(dist, EYE_M, 0.0)
	var best_score: float = -INF
	for i: int in range(24):
		var bearing: float = TAU * float(i) / 24.0
		var eye: Vector3 = _ground(middle + Vector3(cos(bearing), 0.0, sin(bearing)) * dist) + Vector3.UP * EYE_M
		var score: float = 0.0
		for off: Vector3 in [Vector3.ZERO, Vector3(2.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0), Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -2.0)]:
			for up: float in [0.12, 0.6]:           # down to the hooves: no crest between
				var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, _ground(middle + off) + Vector3.UP * up,
						Layers.WORLD)
				score += 0.5 if space.intersect_ray(ray).is_empty() else 0.0
		score -= absf(eye.y - EYE_M - middle.y - 0.5) * 0.8
		if _near_branches(eye):
			score -= 10.0
		if score > best_score:
			best_score = score
			best = eye
	return best


func _film(shot: Dictionary) -> void:
	var shot_name: String = shot["name"]
	var hour: float = shot["hour"]
	var dist: float = shot["dist"]
	var seconds: float = shot["seconds"]
	get_viewport().disable_3d = true
	Clock.set_hour(hour)
	_slice.put_player(SPOT, 0.0)
	_cam.global_position = Vector3(SPOT.x, 20.0, SPOT.y)
	await _ticks(SETTLE_TICKS if shot_name != "drive" else 120)      # the drive is soon over
	var middle: Vector3 = _middle()
	var eye: Vector3 = _camera_spot(middle, dist)
	_cam.global_position = eye
	_cam.look_at(middle + Vector3.UP * LOOK_UP_M)
	_slice.put_player(Vector2(eye.x, eye.z), 0.0)        # who is near is drawn and moved finely
	var lying: Array[VillageFlock.Animal] = []
	if shot_name == "near":
		var by_near: Array[VillageFlock.Animal] = _flock.living()
		by_near.sort_custom(func(a: VillageFlock.Animal, b: VillageFlock.Animal) -> bool:
			return a.at.distance_squared_to(eye) < b.at.distance_squared_to(eye))
		lying = [by_near[0], by_near[2]]
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(AFTER_CUT_FRAMES):
		await get_tree().process_frame
	for a: VillageFlock.Animal in lying:
		a.act = VillageFlock.Act.LIE
		a.act_s = 5.5
		a.speed = 0.0
	if shot_name == "near":
		_flock.living()[1].bleat_s = 1.6
	var side: Vector3 = (middle - eye).cross(Vector3.UP).normalized()
	var runner: Vector3 = _ground(middle - side * 11.0)
	var every: int = _arg("every", "6").to_int()
	var total: int = int(seconds * 60.0)
	total = mini(total, _arg("frames", "100000").to_int() * every)
	var frame: int = 0
	var follow: Vector3 = middle
	for tick: int in range(total):
		var keep: bool = tick % every == 0
		RenderingServer.render_loop_enabled = keep
		if shot_name == "fright" and tick > 60 and tick < 180:
			var to: Vector3 = (_middle() - runner).normalized()
			runner = _ground(runner + Vector3(to.x, 0.0, to.z) * RUN_MPS / 60.0)
			_slice.player.global_position = runner
			_slice.player.velocity = to * RUN_MPS
		else:
			_slice.player.velocity = Vector3.ZERO
		await get_tree().process_frame
		follow = follow.lerp(_middle(), 0.03)
		_cam.look_at(follow + Vector3.UP * LOOK_UP_M)
		if keep:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [_out, shot_name, frame])
			frame += 1
		if tick % 120 == 0:
			_say(shot_name, tick)
	RenderingServer.render_loop_enabled = false
	print("[FILM] %s: %d pictures, eye %s, flock %s" % [shot_name, frame, eye, _middle()])


func _say(shot_name: String, tick: int) -> void:
	var line: Array[String] = []
	for a: VillageFlock.Animal in _flock.living():
		line.append("%s %s/%s %s %.2f" % [a.id.trim_prefix("flock_"), VillageFlock.Act.keys()[a.act], VillageFlock.Posture.keys()[a.posture],
				a.gait if a.gait != &"" else &"-", a.moved_mps])
	print("[FILM] %s %d %s fright=%d %s" % [shot_name, tick, FlockRules.Mode.keys()[_flock.rule.mode], _flock.fright, ", ".join(line)])
	for id: StringName in _flock.rule.herders:
		var body: CombatActor = _slice.director.body_of(id)
		if body == null:
			continue
		var to: Vector3 = _middle() - body.global_position
		var off: float = rad_to_deg(angle_difference(body.global_rotation.y, atan2(-to.x, -to.z)))
		print("[FILM]   %s %.1f m from the flock, facing %.0f deg off it" % [id, Vector2(to.x, to.z).length(), off])
