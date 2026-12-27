extends Node
## Pictures of the village's people in their film bodies, in the game's own light (GameMain) by day.
##   Godot --rendering-driver vulkan --path . res://tools/capture/village_dress.tscn -- --out=<dir> [--only=market,inn,smithy,church,lineup,film,
##                                                                                     ages,herders,play,small,flockfilm,infants,men]
##   [--hour=10.25] [--frames=90] [--fps=10, the same as --fixed-fps]
## market, inn, smithy and church look at whoever stands at those places at their hours; lineup puts every body and dye of the wardrobe in
## rows in the square; film takes the square for `frames` pictures while the village goes about. ages puts the six child bodies, the
## youngest and the oldest of each, beside two grown people; herders, play and small look at the children with the flock, at play and at a
## parent's side; flockfilm takes `frames` pictures of the flock and its herders. infants shows each mother with the infant at her door
## from 2 m and 5 m and the cradle in her home, with and without the infant, by the room's own light (--house=N for one alone, --what=door or cradle for half:
## a room after a street can run the software renderer out of memory); men the
## five men with bodies of their own at their places, whole and face (--who=carter,hunter for some). Prints [MEM] and [NEAR] lines.

const MAIN: String = "res://scenes/main.tscn"
const EYE: float = 1.6
const HOLD: StringName = &"village_dress"
const SETTLE: int = 30

var _main: GameMain
var _field: HeightField
var _out: String = ""
var _only: PackedStringArray = ["market", "inn", "smithy", "church", "lineup", "film"]
var _hour: float = 10.25
var _frames_n: int = 90


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	_out = _arg("out", "/tmp/dress/shots")
	if _arg("only", "") != "":
		_only = _arg("only", "").split(",", false)
	_frames_n = _arg("frames", "90").to_int()
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	Settings.graphics_level = _arg("graphics", str(Settings.graphics_level)).to_int()
	_field = HeightField.load_default()
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var size: Vector2i = Vector2i(1280, 720)
	get_window().size = size
	get_window().content_scale_size = size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_main.player.set_physics_process(false)
	for n: Node in _main.player.camera.get_children():          # the player's own hands stay out of the pictures
		if n is Node3D:
			(n as Node3D).visible = false
	if _only.has("infants") or _only.has("men"):               # nor their lantern: these are by the place's own light
		_main.player.set_lantern_lit(false)
		if _main.player.lantern != null:
			_main.player.lantern.visible = false
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(&"film_pass"):
			(n as CanvasLayer).visible = false
	Clock.hold(HOLD, true)
	get_viewport().disable_3d = false
	var director: VillageDirector = VillageDirector.current()
	for shot: String in _only:
		match shot:
			"market":
				await _place(director, "market", 10.25, [&"plc_buy_1", &"plc_buy_3", &"plc_buy_6"], 5.5)
			"smithy":
				await _close(director, "smithy", 10.25, [&"plc_forge_work"], &"npc_blacksmith")
			"church":
				await _close(director, "church", 7.93, [&"plc_mass_01", &"plc_mass_02", &"plc_mass_10", &"plc_mass_11"])
			"inn":
				await _close(director, "inn", 19.0, [&"plc_inn_common"], &"npc_innkeeper")
			"lineup":
				await _lineup(director)
			"film":
				await _film(director)
			"ages":
				await _ages(director)
			"herders":
				await _herders(director)
			"play":
				await _children(director, "play", 14.9)
			"small":
				await _children(director, "small", 10.5)
			"flockfilm":
				await _flockfilm(director)
			"infants":
				await _infants(director)
			"men":
				await _men(director)
	print("[CAPTURE] done")
	get_tree().quit()


## The clock set, the weather clear, everybody settled.
func _weather_at(hour: float, eye: Vector3, target: Vector3) -> void:
	Clock.set_hour(hour)
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	WorldEnvironmentController.current().force_state(Enums.Weather.CLEAR, 0)
	weather.force_weather(Enums.Weather.CLEAR)
	await _aim(eye, eye + Vector3(1.0, 8.0, 1.0))      # looking away, so that bodies may be made where they belong
	for i: int in range(150):                       # doors, ways and bodies
		await get_tree().physics_frame
	WorldEnvironmentController.current().snap()
	weather.snap()
	await _aim(eye, target)


func _aim(eye: Vector3, target: Vector3) -> void:
	var d: Vector3 = target - eye
	_main.player.global_position = eye - Vector3(0.0, EYE, 0.0)
	_main.player.velocity = Vector3.ZERO
	_main.player.rotation.y = atan2(-d.x, -d.z)
	_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i: int in range(120):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame


func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z) + up, z)


func _shoot(label: String) -> void:
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		var c: Camera3D = get_viewport().get_camera_3d()
		(gn as GrassField).update_cells(Vector2(c.global_position.x, c.global_position.z), true)
	RenderingServer.render_loop_enabled = true                  # drawn only around a picture: drawing is what costs
	for i: int in range(_arg("draw", "12").to_int()):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	_stats(label)
	RenderingServer.render_loop_enabled = false


func _stats(label: String) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var near: int = 0
	var inview: int = 0
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a.visible and a.global_position.distance_to(cam.global_position) < 7.0:
			near += 1
			inview += 1 if cam.is_position_in_frustum(a.global_position + Vector3.UP) else 0
	print("[MEM] %s video_mb=%.0f texture_mb=%.0f buffer_mb=%.0f draws=%d primitives=%d close_bodies=%d in_view=%d" % [label,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), near, inview])


## Looks at the middle of those who stand at these places, from `back_m` to the side of their middle.
func _place(director: VillageDirector, label: String, hour: float, places: Array[StringName], back_m: float) -> void:
	var mid: Vector3 = Vector3.ZERO
	var n: int = 0
	for id: StringName in places:
		var p: PlaceDef = director._places.get(id)
		if p != null:
			mid += p.position
			n += 1
	mid /= maxi(n, 1)
	await _weather_at(hour, mid + Vector3(back_m, EYE, back_m), mid + Vector3.UP)
	var bodies: Array[Vector3] = []
	for id: StringName in director.people():
		var b: CombatActor = director.body_of(id)
		if b != null and b.global_position.distance_to(mid) < 9.0:
			bodies.append(b.global_position)
	print("[SHOT] %s at %s: %d people within 9 m" % [label, mid, bodies.size()])
	var centre: Vector3 = Vector3.ZERO
	for at: Vector3 in bodies:
		centre += at
	centre = centre / bodies.size() if not bodies.is_empty() else mid
	var k: int = 0
	for offset: Vector3 in _offsets(back_m):
		var eye: Vector3 = centre + offset
		eye.y = maxf(_field.height_at(eye.x, eye.z), centre.y) + 1.6
		await _aim(eye, centre + Vector3.UP * 0.9)
		for i: int in range(10):
			await get_tree().physics_frame
		await _shoot("%s_%d" % [label, k])
		k += 1


## Looks at up to three of those at these places (`who` first), each from the nearest clear side, their front first.
func _close(director: VillageDirector, label: String, hour: float, places: Array[StringName], who: StringName = &"") -> void:
	var mid: Vector3 = Vector3.ZERO
	for id: StringName in places:
		mid += director._places[id].position
	mid /= places.size()
	await _weather_at(hour, mid + Vector3(3.0, EYE, 3.0), mid + Vector3.UP)
	var ids: Array[StringName] = []
	for id: StringName in director.people():
		if director.body_of(id) != null and director.body_of(id).global_position.distance_to(mid) < 9.0:
			ids.append(id)
	if who != &"" and director.body_of(who) != null:
		ids.erase(who)
		ids.push_front(who)
	print("[SHOT] %s at %s: %d people within 9 m %s" % [label, mid, ids.size(), ids.slice(0, 3)])
	for k: int in range(mini(3, ids.size())):
		var a: CombatActor = director.body_of(ids[k])
		if a == null:
			continue
		var chest: Vector3 = a.global_position + Vector3.UP * 1.0
		var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
		var eye: Vector3 = chest + a.global_basis.z * -2.6 + Vector3.UP * 0.5
		var turns: Array[float] = [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0, PI]
		if ids[k] == &"npc_blacksmith":
			turns = [1.3, -1.3, 0.8, -0.8]                 # beside the anvil, not behind it
		for turn: float in turns:
			var from: Vector3 = chest + (-a.global_basis.z).rotated(Vector3.UP, turn) * 2.6 + Vector3.UP * 0.5
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(chest + Vector3.UP * 0.4, from, 1)
			if space.intersect_ray(query).is_empty():
				eye = from
				break
		await _aim(eye, chest)
		for i: int in range(5):
			await get_tree().physics_frame
		await _shoot("%s_%d" % [label, k])


## Where to look from: two sides.
func _offsets(back_m: float) -> Array[Vector3]:
	return [Vector3(0.0, 0.0, back_m), Vector3(-back_m, 0.0, 0.0)]


## Every body in every dye, standing in rows facing the eye, at the square.
func _lineup(director: VillageDirector) -> void:
	var looks: Array[VillageLooks.Look] = director.looks.all_looks()
	var base: Vector3 = Vector3(0.0, 0.0, -6.0)           # open ground north of the well
	var made: Array[CombatActor] = []
	var per: int = 9
	var row_n: int = 0
	var page: int = 0
	await _weather_at(11.0, _ground(base.x, base.z + 4.0, EYE), _ground(base.x, base.z, 1.0))
	director.process_mode = Node.PROCESS_MODE_DISABLED
	for id: StringName in director.people():                  # nobody in the way of the row
		if director.body_of(id) != null:
			director.body_of(id).visible = false
	while row_n * per < looks.size():
		var x: float = base.x - float(per - 1) * 0.5 * 0.72
		for i: int in range(mini(per, looks.size() - row_n * per)):
			var look: VillageLooks.Look = looks[row_n * per + i]
			var a: CombatActor = look.scene().instantiate() as CombatActor
			var watch: bool = look.body == VillageLooks.WATCH_BODY
			var arch: ArchetypeDef = (Content.get_def(&"arch_watchman" if watch else &"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
			VillageDirector.fit_archetype(arch, look.body)
			a.archetype = arch
			var def: ActorDef = (Content.actor(&"en_watchman" if watch else &"en_villager") as ActorDef).duplicate() as ActorDef
			if not watch:
				def.weapon_id = &""
			a.actor_def = def
			a.fixed_id = StringName("amb_line%d" % (row_n * per + i))
			a.civil = true
			a.variant = 0
			VillageDirector.dress_body(a, look)
			add_child(a)
			a.global_position = _ground(x + i * 0.72, base.z, 0.02)
			a.rotation.y = PI                               # facing +Z, the eye
			a.staged = true
			a.play(&"idle")
			made.append(a)
		await _aim(_ground(base.x, base.z + 4.3, 1.4), _ground(base.x, base.z, 0.9))
		_main.player.camera.fov = 70.0
		for i: int in range(20):
			await get_tree().physics_frame
		await _shoot("lineup_%d" % page)
		await _aim(_ground(base.x - 1.5, base.z + 2.0, 1.55), _ground(base.x - 1.5, base.z, 1.35))
		for i: int in range(10):
			await get_tree().physics_frame
		await _shoot("lineup_%d_close_l" % page)
		await _aim(_ground(base.x + 1.5, base.z + 2.0, 1.55), _ground(base.x + 1.5, base.z, 1.35))
		for i: int in range(10):
			await get_tree().physics_frame
		await _shoot("lineup_%d_close_r" % page)
		for a: CombatActor in made:
			a.free()
		made.clear()
		row_n += 1
		page += 1
	director.process_mode = Node.PROCESS_MODE_INHERIT
	for id: StringName in director.people():
		if director.body_of(id) != null:
			director.body_of(id).visible = true


## The square by day while everybody goes about.
func _film(director: VillageDirector) -> void:
	var eye: Vector3 = _ground(-2.5, 3.6, 1.65)
	var target: Vector3 = _ground(-4.0, -3.0, 1.0)
	await _weather_at(_arg("hour", "9.9").to_float(), eye, target)
	Clock.hold(HOLD, false)
	RenderingServer.render_loop_enabled = true
	for i: int in range(18):
		await get_tree().process_frame
	for i: int in range(_frames_n):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/film_%03d.png" % [_out, i])
	_stats("film")
	Clock.hold(HOLD, true)


## The child bodies at their youngest and oldest, in a row with a grown man and woman, on open ground by day.
func _ages(director: VillageDirector) -> void:
	var base: Vector3 = Vector3(0.0, 0.0, -6.0)
	await _weather_at(11.0, _ground(base.x, base.z + 4.0, EYE), _ground(base.x, base.z, 1.0))
	director.process_mode = Node.PROCESS_MODE_DISABLED
	for id: StringName in director.people():
		if director.body_of(id) != null:
			director.body_of(id).visible = false
	var row: Array = [["amb_01", 0]]
	for pair: Array in [["amb_64", 3], ["amb_59", 6], ["amb_57", 7], ["amb_68", 12], ["amb_66", 13], ["amb_72", 15]]:
		row.append(pair)
	row.append(["amb_02", 0])
	for pair: Array in [["amb_61", 3], ["amb_65", 6], ["amb_63", 7], ["amb_58", 12], ["amb_56", 14], ["amb_73", 16]]:
		row.append(pair)
	var made: Array[CombatActor] = []
	for page: int in range(2):
		var x: float = base.x - 2.4
		for i: int in range(7):
			var entry: Array = row[page * 7 + i]
			var id: StringName = entry[0]
			var age: int = entry[1]
			var look: VillageLooks.Look = director.wear_of(id)
			if age > 0:
				look = director.looks.child_look(id, VillageChildren.band_of(age))
				if id == &"amb_65":
					look.body = &"en_child_b1"
			var a: CombatActor = look.scene().instantiate() as CombatActor
			var arch: ArchetypeDef = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
			if age > 0:
				director.children.size_archetype(arch, look.body, age)
			else:
				VillageDirector.fit_archetype(arch, look.body)
			a.archetype = arch
			a.actor_def = (Content.actor(id) as ActorDef).duplicate() as ActorDef
			a.fixed_id = StringName("amb_row%d_%d" % [page, i])
			a.civil = true
			a.variant = 0
			VillageDirector.dress_body(a, look)
			if age > 0:
				director.children.fit(a, age)
			add_child(a)
			a.global_position = _ground(x + i * 0.8, base.z, 0.02)
			a.rotation.y = PI
			a.staged = true
			a.play(&"idle")
			made.append(a)
		await _aim(_ground(base.x, base.z + 3.6, 1.2), _ground(base.x, base.z, 0.8))
		for i: int in range(30):
			await get_tree().physics_frame
		await _shoot("ages_%d" % page)
		var near: Vector3 = made[3].global_position
		await _aim(near + Vector3(0.6, 1.3, 1.8), near + Vector3.UP * 0.8)
		for i: int in range(20):
			await get_tree().physics_frame
		await _shoot("ages_%d_close" % page)
		for a: CombatActor in made:
			a.free()
		made.clear()
	director.process_mode = Node.PROCESS_MODE_INHERIT


## Where the flock is at this hour, with everybody settled.
func _flock_at(director: VillageDirector, hour: float) -> Vector3:
	Clock.set_hour(hour)
	for i: int in range(20):
		await get_tree().physics_frame
	var mid: Vector3 = director.flock.anchor
	await _weather_at(hour, mid + Vector3(7.0, EYE, 7.0), mid + Vector3.UP)
	return director.flock.anchor


## The middle of the animals that have a body (the ground's middle may lie well off them).
func _beasts(director: VillageDirector) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var at: PackedStringArray = []
	var n: int = 0
	for animal: VillageFlock.Animal in director.flock.animals:
		if is_instance_valid(animal.body):
			sum += animal.body.global_position
			at.append("(%.0f, %.0f)" % [animal.body.global_position.x, animal.body.global_position.z])
			n += 1
	print("[SHOT] %d beasts %s" % [n, " ".join(at)])
	return sum / n if n > 0 else director.flock.anchor


func _herders(director: VillageDirector) -> void:
	await _flock_at(director, _arg("hour", "11.5").to_float())
	var mid: Vector3 = _beasts(director)
	for id: StringName in director.herders():
		print("[SHOT] herder %s %s flock %s" % [id, director.position_of(id), mid])
	for id: StringName in director.herders():
		if director.body_of(id) == null:
			continue
		var at: Vector3 = director.body_of(id).global_position
		var back: Vector3 = Vector3(at.x - mid.x, 0.0, at.z - mid.z).normalized()
		var eye: Vector3 = at + back.rotated(Vector3.UP, 0.5) * 3.0
		eye.y = maxf(_field.height_at(eye.x, eye.z), at.y) + 1.6
		await _aim(eye, at.lerp(mid, 0.3) + Vector3.UP * 0.7)
		for i: int in range(20):
			await get_tree().physics_frame
		await _still(director, "herder_%s" % id)


## A picture with everybody held still: the drawn frames would else move them out of it.
func _still(director: VillageDirector, label: String) -> void:
	director.process_mode = Node.PROCESS_MODE_DISABLED
	await _shoot(label)
	director.process_mode = Node.PROCESS_MODE_INHERIT


## `play`: two of those running about; `small`: two little ones at a parent's side.
func _children(director: VillageDirector, label: String, hour: float) -> void:
	await _weather_at(hour, _ground(5.0, 9.0, EYE), _ground(0.0, 0.0, 1.0))
	Clock.hold(HOLD, false)
	for i: int in range(240):
		await get_tree().physics_frame
	Clock.hold(HOLD, true)
	var picked: Array[StringName] = []
	for p: VillageDirector.Person in director.children.kids:
		var wanted: bool = p.with_parent if label == "small" else String(p.slot.to_place).begins_with("plc_play_")
		if wanted:
			picked.append(p.id)
	print("[SHOT] %s %s" % [label, picked])
	var k: int = 0
	for id: StringName in picked:
		if k >= 3:
			break
		var at: Vector3 = director.position_of(id)
		await _aim(at + Vector3(2.5, 1.5, 2.5), at + Vector3.UP * 0.7)
		for i: int in range(60):
			await get_tree().physics_frame
		var body: CombatActor = director.body_of(id)
		if body == null:
			continue
		var chest: Vector3 = body.global_position + Vector3.UP * 0.7
		var eye: Vector3 = chest + Vector3(2.4, 0.8, 2.4)
		var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.3, -2.3, PI]:
			var from: Vector3 = chest + (-body.global_basis.z).rotated(Vector3.UP, turn) * 3.0 + Vector3.UP * 0.7
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(chest + Vector3.UP * 0.5, from, 1)).is_empty():
				eye = from
				break
		if label == "small":                          # from the side of the two, or the grown one hides the little one
			var grown: CombatActor = director.body_of(director.parent_of(id))
			if grown != null:
				var between: Vector3 = grown.global_position - body.global_position
				between.y = 0.0
				chest = body.global_position + between * 0.5 + Vector3.UP * 0.8
				var side: Vector3 = between.normalized().rotated(Vector3.UP, PI * 0.5)
				eye = chest + side * 3.4 + Vector3.UP * 0.6
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, eye, 1)).is_empty():
					eye = chest - side * 3.4 + Vector3.UP * 0.6
				print("[SHOT] %s is %.1f m from %s" % [id, between.length(), director.parent_of(id)])
		await _aim(eye, chest)
		for i: int in range(5):
			await get_tree().physics_frame
		await _still(director, "%s_%d" % [label, k])
		k += 1


## The flock and its herders going about, seen from the side.
func _flockfilm(director: VillageDirector) -> void:
	await _flock_at(director, _arg("hour", "10.85").to_float())
	var mid: Vector3 = _beasts(director)
	var near: Vector3 = mid + Vector3(7.0, 0.0, 5.0)
	for id: StringName in director.herders():
		if director.body_of(id) != null:
			near = director.body_of(id).global_position
			break
	var back: Vector3 = Vector3(near.x - mid.x, 0.0, near.z - mid.z).normalized()
	var eye: Vector3 = near + back.rotated(Vector3.UP, _arg("turn", "0.6").to_float()) * _arg("back", "4.0").to_float()
	eye.y = maxf(_field.height_at(eye.x, eye.z), near.y) + 1.9
	await _aim(eye, near.lerp(mid, 0.4) + Vector3.UP * 0.6)
	Clock.hold(HOLD, false)
	RenderingServer.render_loop_enabled = true
	for i: int in range(18):
		await get_tree().process_frame
	for i: int in range(_frames_n):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/flock_%03d.png" % [_out, i])
	_stats("flockfilm")
	Clock.hold(HOLD, true)


## A place to look at `at` from, `back_m` off on the side `facing` (turned aside until the line is clear), `up` over `at`.
func _clear_eye(at: Vector3, facing: Vector3, back_m: float, up: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	var flat: Vector3 = Vector3(facing.x, 0.0, facing.z).normalized()
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.3, -2.3, PI]:
		var from: Vector3 = at + flat.rotated(Vector3.UP, turn) * back_m + Vector3.UP * up
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at, from, 1)).is_empty():
			return from
	return at + flat * back_m + Vector3.UP * up


## A person seen from the front at each distance.
func _person_shots(director: VillageDirector, id: StringName, label: String, shots: Array) -> void:
	var a: CombatActor = director.body_of(id)
	if a == null:
		print("[SHOT] %s: %s has no body at %s" % [label, id, director.position_of(id)])
		return
	print("[SHOT] %s: %s at %s protected %s" % [label, id, a.global_position, a.is_protected()])
	for other: StringName in director.people():                  # the small at her skirts would stand before her
		var near: CombatActor = director.body_of(other)
		if near != null and near != a and near.global_position.distance_to(a.global_position) < 1.5:
			near.visible = false
	for shot: Array in shots:
		var name: String = shot[0]
		var back: float = shot[1]
		var height: float = shot[2]
		var chest: Vector3 = a.global_position + Vector3.UP * height
		await _aim(_clear_eye(chest, -a.global_basis.z, back, 0.25), chest)
		for i: int in range(20):
			await get_tree().physics_frame
		await _still(director, "%s_%s" % [label, name])
	for other: StringName in director.people():
		if director.body_of(other) != null:
			director.body_of(other).visible = true


func _infants(director: VillageDirector) -> void:
	_main.player.combat.set_loadout([] as Array[WeaponDef])
	var nursing: VillageInfants = director.nursing
	var ids: Array = nursing.mothers.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var only_house: int = _arg("house", "-1").to_int()
	var what: String = _arg("what", "")
	for k: int in range(ids.size()):
		if only_house >= 0 and k != only_house:
			continue
		var mother: VillageInfants.Mother = nursing.mothers[ids[k]]
		var door: PlaceDef = director._places[mother.door]
		var hour: float = 24.0
		for leg: ScheduleRules.Leg in mother.day:
			if leg.to_place == mother.door:
				var h: float = ClockRules.hour_of_seconds(leg.depart_s + leg.travel_s + 4.0, Clock.tuning)
				if h > 8.0 and h < 19.5:
					hour = minf(hour, h)
		if what == "cradle":
			await _cradle(director, mother, "cradle%d" % k)
			continue
		await _weather_at(hour, door.position + Vector3(12.0, EYE, 12.0), door.position + Vector3(12.0, 9.0, 13.0))
		print("[SHOT] mother %s house %d hour %.2f held %s slot %s" % [mother.id, k, hour, mother.held,
				director.slot_of(mother.id).to_place])
		await _person_shots(director, mother.id, "mother%d" % k, [["2m", 2.0, 1.1], ["5m", 5.0, 0.9]])
		if what != "door":
			await _cradle(director, mother, "cradle%d" % k)


## The cradle from inside its house, from two sides of the room, with the infant and without.
func _cradle(director: VillageDirector, mother: VillageInfants.Mother, label: String) -> void:
	var cradle: Node3D = director.nursing.cradle_of(mother.infant)
	if cradle == null:
		print("[SHOT] %s: no cradle" % label)
		return
	var home: PlaceDef = director.infant_home(mother.infant)
	var house: Node3D = director.door_of(home.door_id).get_parent() as Node3D
	var at: Vector3 = cradle.global_position + Vector3.UP * 0.25
	var middle: Vector3 = house.global_position - cradle.global_position
	await _weather_at(_arg("hour", "17.5").to_float(), house.global_position + Vector3(14.0, EYE, 14.0), house.global_position + Vector3(14.0, 9.0, 15.0))
	director.process_mode = Node.PROCESS_MODE_DISABLED
	var near: Vector3 = _clear_eye(at, middle, 1.0, 0.75)
	var wide: Vector3 = _clear_eye(at, middle, 2.2, 1.25)
	for lying: bool in [true, false]:
		director.nursing._show_lying(cradle, lying)
		for view: Array in [["near", near], ["room", wide]]:
			var from: Vector3 = view[1]
			await _aim(from, at)
			for i: int in range(10):
				await get_tree().physics_frame
			await _shoot("%s_%s_%s" % [label, view[0], "infant" if lying else "empty"])
	director.nursing._show_lying(cradle, not mother.held)
	director.process_mode = Node.PROCESS_MODE_INHERIT


## The five men with bodies of their own, each where their day has them.
func _men(director: VillageDirector) -> void:
	for row: Array in [["captain", &"npc_captain", 12.7, &"plc_captain_square"], ["sacristan", &"npc_sacristan", 8.0, &"plc_church_door"],
			["baker", &"npc_baker", 10.0, &"plc_bakery_front"], ["carter", &"npc_carter", 10.0, &"plc_carter_yard"],
			["hunter", &"npc_hunter", 12.4, &"plc_hunter_square"], ["captain_night", &"npc_captain", 20.0, &"plc_captain_square"]]:
		var label: String = row[0]
		if _arg("who", "") != "" and not _arg("who", "").split(",").has(label):
			continue
		var id: StringName = row[1]
		var hour: float = row[2]
		var place: PlaceDef = director._places[row[3]]
		await _weather_at(hour, place.position + Vector3(10.0, EYE, 10.0), place.position + Vector3(10.0, 9.0, 11.0))
		await _person_shots(director, id, label, [["whole", 2.0 if label == "carter" else 2.8, 0.95], ["face", 0.9, 1.6]])
