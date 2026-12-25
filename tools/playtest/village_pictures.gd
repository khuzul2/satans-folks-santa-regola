extends Node
## Pictures and film frames of the village day, from eye height in the real world. Rendered (not headless), e.g.
##   VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a godot --rendering-driver vulkan --audio-driver Dummy
##     --resolution 1280x720 --fixed-fps 30 --path . res://tools/playtest/village_pictures.tscn -- --out=<abs dir>
## `--shots=a,b` picks shots. `--film` writes the shots of the film as numbered frames (30 a second, the clock at real
## speed): `--seconds=6` each, `--frames=N` to stop each after N frames (a test). Then:
##   ffmpeg -framerate 30 -i <dir>/film_%05d.png -c:v libx264 -pix_fmt yuv420p village_day.mp4
## The world is simulated with rendering off; while the clock is set the camera looks at the sky, so everybody is set down
## where the hour has them.

const EYE_M: float = 1.65
const AWAY_M: float = 400.0
const SIM_LEAD_S: float = 8.0               # game seconds lived after the clock is set, unless a shot says otherwise
const BUILD_TICKS: int = 200
const FILM_FPS: int = 30
const DOOR_WAIT_TICKS: int = 5400

## name, hour, `at` (place id) + `eye` offset [x, z], `to` (place id) + `look` offset [x, y, z], `lead` game seconds.
const SHOTS: Array[Dictionary] = [
	{"name": "0700_well", "hour": 7.1, "at": &"plc_well", "eye": [4.5, 4.5], "to": &"plc_well", "look": [0.0, 1.0, -1.0]},
	{"name": "0830_square", "hour": 8.5, "at": &"plc_well", "eye": [11.0, 6.0], "to": &"plc_well", "look": [-3.0, 1.1, -2.0]},
	{"name": "0930_market", "hour": 9.5, "at": &"plc_well", "eye": [0.5, 3.0], "to": &"plc_market_1", "look": [4.0, 1.1, 1.0]},
	{"name": "1215_inn", "hour": 12.6, "at": &"plc_inn_common", "eye": [-2.3, 1.9], "to": &"plc_inn_common", "look": [1.0, 0.9, -0.3]},
	{"name": "1400_fields", "hour": 15.2, "at": &"plc_field_1", "eye": [5.0, 3.0], "to": &"plc_field_1", "look": [0.0, 1.0, 0.0],
			"any": [&"plc_field_1", &"plc_field_2", &"plc_field_3", &"plc_field_4", &"plc_herb_garden_1", &"plc_herb_garden_2"]},
	{"name": "1400_forge", "hour": 14.0, "at": &"plc_forge_work", "eye": [-3.5, 2.5], "to": &"plc_forge_work", "look": [0.0, 0.9, -0.5]},
	{"name": "1805_square", "hour": 18.08, "at": &"plc_well", "eye": [9.0, 8.0], "to": &"plc_well", "look": [-3.0, 1.0, -3.0]},
	{"name": "1805_door", "hour": 18.0, "door": true},
	{"name": "2130_inn", "hour": 21.5, "at": &"plc_inn_common", "eye": [-2.3, 1.9], "to": &"plc_inn_common", "look": [1.0, 0.9, -0.3]},
	{"name": "2330_square", "hour": 23.6, "at": &"plc_watch_square", "eye": [3.5, 5.5], "to": &"plc_watch_square", "look": [-0.5, 1.1, -0.5]},
]
## The film: the hour, the camera's way from `eye` to `eye2` while it looks at `to`; `best` moves it like a picture's eye.
const FILM: Array[Dictionary] = [
	{"name": "well", "hour": 8.5, "at": &"plc_well", "eye": [9.5, 5.0], "eye2": [7.5, 4.5], "to": &"plc_well", "look": [0.0, 1.0, -1.0]},
	{"name": "market", "hour": 9.5, "at": &"plc_well", "eye": [0.5, 3.0], "eye2": [0.0, 3.4], "to": &"plc_market_1", "look": [4.0, 1.1, 1.0], "best": true},
	{"name": "inn", "hour": 21.5, "at": &"plc_inn_common", "eye": [-2.3, 1.9], "eye2": [-2.0, 1.7], "to": &"plc_inn_common", "look": [1.0, 0.9, -0.3], "best": true},
	{"name": "vespers", "hour": 18.1, "at": &"plc_well", "eye": [10.0, 8.0], "eye2": [8.0, 9.0], "to": &"plc_well", "look": [-3.0, 1.0, -3.0]},
	{"name": "watch", "hour": 23.6, "at": &"plc_watch_square", "eye": [4.5, 5.5], "eye2": [2.5, 5.5], "to": &"plc_watch_square", "look": [-0.5, 1.1, -0.5]},
]

var _slice: VillageSlice
var _cam: Camera3D
var _out: String = ""
var _frame: int = 0


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	_out = _arg("out", "user://village_pictures")
	DirAccess.make_dir_recursive_absolute(_out)
	var film: bool = "--film" in OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	Game.new_game(_arg("seed", "1").to_int())
	Clock.hold(&"loading", true)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	_slice = VillageSlice.build(self, 6.0, Vector2(5.0, 9.0))
	await _slice.settle()
	_cam = Camera3D.new()
	_cam.fov = 65.0
	add_child(_cam)
	_cam.make_current()
	_slice.player.visible = false
	for child: Node in _slice.player.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false
	Clock.hold(&"loading", false)
	var wanted: PackedStringArray = _arg("shots", "").split(",", false)
	for shot: Dictionary in FILM if film else SHOTS:
		var name: String = shot["name"]
		if not wanted.is_empty() and not wanted.has(name):
			continue
		if film:
			await _film(shot)
		else:
			await _picture(shot)
	print("[PICTURES] done %s" % _out)
	get_tree().quit()


func _point(place_id: StringName, offset: Array, height: float) -> Vector3:
	var p: Vector3 = _slice.director._places[place_id].position
	var x: float = offset[0]
	var z: float = offset[offset.size() - 1]
	var at: Vector3 = p + Vector3(x, 0.0, z)
	var space: PhysicsDirectSpaceState3D = _slice.get_world_3d().direct_space_state
	var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, at + Vector3.DOWN * 4.0, Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(down)
	if not hit.is_empty():
		var floor_at: Vector3 = hit["position"]
		at.y = floor_at.y
	return at + Vector3.UP * height


func _shot_point(shot: Dictionary, place_key: String, offset_key: String) -> Vector3:
	var place_id: StringName = shot[place_key]
	var offset: Array = shot[offset_key]
	return _point(place_id, offset, EYE_M)


func _target(shot: Dictionary) -> Vector3:
	var place_id: StringName = shot["to"]
	var look: Array = shot["look"]
	var height: float = look[1]
	return _point(place_id, look, height)


## The shot moved to the first of its `any` places that somebody stands at.
func _where_somebody_works(shot: Dictionary) -> Dictionary:
	var out: Dictionary = shot.duplicate()
	for place_id: StringName in shot["any"]:
		for id: StringName in _slice.director.people():
			var slot: PlaceSlot = _slice.director.slot_of(id)
			if slot.from_place == slot.to_place and slot.to_place == place_id:
				out["at"] = place_id
				out["to"] = place_id
				return out
	return out


## The eye near the wanted one that sees the most people past walls and posts, with nothing in its face.
func _best_eye(wanted: Vector3, target: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _slice.get_world_3d().direct_space_state
	var room: SphereShape3D = SphereShape3D.new()
	room.radius = 0.55
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.collision_mask = Layers.WORLD | Layers.DOOR
	var from_target: Vector2 = Vector2(wanted.x - target.x, wanted.z - target.z)
	var best: Vector3 = wanted
	var best_score: float = -INF
	for radius: float in [from_target.length(), from_target.length() * 0.75, from_target.length() * 1.3]:
		for k: int in range(32):
			var turn: float = TAU * float(k) / 32.0
			var at: Vector2 = Vector2(target.x, target.z) + from_target.normalized().rotated(turn) * radius
			var eye: Vector3 = Vector3(at.x, wanted.y, at.y)
			query.transform = Transform3D(Basis.IDENTITY, eye)
			if not space.intersect_shape(query, 1).is_empty() or not _clear(eye, target) or _roofed(eye) != _roofed(target + Vector3.UP * 0.5):
				continue                              # not from inside somebody's house into the open
			var score: float = -absf(angle_difference(0.0, turn)) - absf(radius - from_target.length()) * 0.3
			var look: Vector3 = (target - eye).normalized()
			for id: StringName in _slice.director.people():
				var body: CombatActor = _slice.director.body_of(id)
				if body == null:
					continue
				var chest: Vector3 = body.global_position + Vector3.UP * 1.2
				var d: float = eye.distance_to(chest)
				if d < 2.0:
					score -= 6.0
				elif d < 16.0 and look.angle_to((chest - eye).normalized()) < deg_to_rad(38.0) and _clear(eye, chest):
					score += 4.0 * clampf(8.0 / d, 0.4, 1.0)
			if score > best_score:
				best_score = score
				best = eye
	return best


func _roofed(at: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * 6.0, Layers.WORLD)
	return not _slice.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _clear(a: Vector3, b: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a, a.lerp(b, 0.9), Layers.WORLD | Layers.DOOR)
	return _slice.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _aim(eye: Vector3, target: Vector3) -> void:
	_cam.global_position = eye
	_cam.look_at(target)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


## Sets the clock `lead` game seconds before the shot's hour with nobody looking, and lives up to it.
func _go_to(shot: Dictionary, eye: Vector3, lead: float) -> void:
	_slice.put_player(Vector2(eye.x, eye.z), 0.0)
	var cycle: float = Clock.tuning.cycle_real_s
	var hour: float = shot["hour"]
	var at_s: float = fposmod(ClockRules.seconds_of_hour(hour, Clock.tuning) - lead, cycle)
	_cam.global_position = eye + Vector3(AWAY_M, 0.0, 0.0)          # far off: even those next to the spot are set down unseen
	Clock.set_hour(ClockRules.hour_of(at_s, Clock.tuning))
	Clock.hold(&"pictures", true)
	await _ticks(BUILD_TICKS)
	Clock.hold(&"pictures", false)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	await _ticks(int(lead * 60.0))
	_cam.global_position = eye


func _picture(shot: Dictionary) -> void:
	var eye: Vector3
	var target: Vector3
	var lead: float = shot.get("lead", SIM_LEAD_S)
	if shot.get("door", false):
		var found: Array[Vector3] = await _door_shot(shot)
		if found.is_empty():
			print("[PICTURES] nobody went in")
			return
		eye = found[0]
		target = found[1]
	else:
		eye = _shot_point(shot, "at", "eye")
		target = _target(shot)
		await _go_to(shot, eye, lead)
		if shot.has("any"):
			shot = _where_somebody_works(shot)
			eye = _shot_point(shot, "at", "eye")
			target = _target(shot)
			await _go_to(shot, eye, lead)
		eye = _best_eye(eye, target)
		_aim(eye, target)
	RenderingServer.render_loop_enabled = true
	for i: int in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot["name"]])
	RenderingServer.render_loop_enabled = false
	print("[PICTURES] %s at %s, %d bodies" % [shot["name"], VillageProbe.clock_text(), _bodies()])
	for id: StringName in _slice.director.people():
		var body: CombatActor = _slice.director.body_of(id)
		if body == null or body.global_position.distance_to(target) > 14.0:
			continue
		var slot: PlaceSlot = _slice.director.slot_of(id)
		var on: bool = _cam.is_position_in_frustum(body.global_position + Vector3.UP)
		print("[PICTURES]   %s %s>%s %s %s %.1f m%s" % [id, slot.from_place, slot.to_place, slot.activity,
				body.animator.current if body.animator != null else &"",
				body.global_position.distance_to(eye), " in frame" if on else ""])


func _bodies() -> int:
	var n: int = 0
	for id: StringName in _slice.director.people():
		n += 1 if _slice.director.body_of(id) != null else 0
	return n


## Waits for somebody to step into a house of the square row and looks from the street.
func _door_shot(shot: Dictionary) -> Array[Vector3]:
	await _go_to(shot, _point(&"plc_well", [0.0, 0.0], EYE_M), 2.0)
	for t: int in range(DOOR_WAIT_TICKS):
		await get_tree().physics_frame
		for id: StringName in _slice.director.people():
			var who: VillageDirector.Person = _slice.director._by_id[id]
			if who.body == null or who.phase != VillageDirector.Phase.ENTER_STEP:
				continue
			var place: PlaceDef = _slice.director._places[who.slot.to_place]
			var door: Door = _slice.director.door_of(who.door)
			if door == null or not String(place.id).contains("square_row"):
				continue
			var out: Vector3 = place.outside - place.position
			out.y = 0.0
			out = out.normalized()
			var side: Vector3 = Vector3(-out.z, 0.0, out.x)
			var eye: Vector3 = place.outside + out * 3.2 + side * 1.6 + Vector3.UP * EYE_M
			_aim(eye, place.outside - out * 0.8 + Vector3.UP * 1.1)
			return [eye, place.outside - out * 0.8 + Vector3.UP * 1.1]
	return []


func _film(shot: Dictionary) -> void:
	var from: Vector3 = _shot_point(shot, "at", "eye")
	var to: Vector3 = _shot_point(shot, "at", "eye2")
	var target: Vector3 = _target(shot)
	await _go_to(shot, from, SIM_LEAD_S)
	if shot.get("best", false):
		var best: Vector3 = _best_eye(from, target)
		to += best - from
		from = best
	var count: int = int(_arg("seconds", "6").to_float() * FILM_FPS)
	count = mini(count, _arg("frames", str(count)).to_int())
	_aim(from, target)
	RenderingServer.render_loop_enabled = true
	for i: int in range(count):
		_aim(from.lerp(to, float(i) / maxf(count - 1, 1.0)), target)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/film_%05d.png" % [_out, _frame])
		_frame += 1
	RenderingServer.render_loop_enabled = false
	print("[PICTURES] film %s %d frames, %d bodies" % [shot["name"], count, _bodies()])
