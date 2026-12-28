extends Node
## Pictures of the graves dug by day (studio/village/plan-graves.md) in the game's own village and light. One part a run: rendered in
## software it takes most of the memory (--game=1 for GameMain itself, more still).
##   Godot --rendering-driver vulkan --fixed-fps 10 --path . res://tools/capture/graves.tscn -- --out=<dir>
##        --only=dig66|dig75|dig87|burial|fill|common|yard|digfilm|swingfilm|burialfilm|commonfilm [--frames=60] [--draw=10]
##        [--width=1280]
## Films: --every=1 draws every frame (10 pictures a second at --fixed-fps 10), 2 every other one. --from=x,y,z is where the
## camera stands from the thing (metres; y: the eye over the ground), --look=x,y,z what it looks at, from the thing.
## --pick=0,30,90 draws only those frames of the film (to try a camera before the whole film is rendered).
## The deaths are booked as the player's would be: graves 1 to 3 on the three days before, and then the morning's (--dead=N).

const MAIN: String = "res://scenes/main.tscn"
const EYE: float = 1.6
const HOLD: StringName = &"graves_capture"
const CHURCH: Vector2 = Vector2(0.0, -38.0)

var _player: Player
var _streamer: WorldStreamer
var _field: HeightField
var _out: String = ""
var _burial: BurialDirector


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	_out = _arg("out", "/tmp/graves")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	Settings.graphics_level = _arg("graphics", str(Settings.graphics_level)).to_int()
	_field = HeightField.load_default()
	if _arg("game", "0") == "1":                     # the whole game (more memory); else the village as tools/playtest builds it
		var main: GameMain = (load(MAIN) as PackedScene).instantiate() as GameMain
		add_child(main)
		while not main.is_ready_to_play:
			await get_tree().process_frame
		_player = main.player
		for n: Node in main.find_children("*", "CanvasLayer", true, false):
			if not n.is_in_group(&"film_pass"):
				(n as CanvasLayer).visible = false
	else:
		var slice: VillageSlice = VillageSlice.build(self, 12.0, Vector2(0.0, 0.0))
		await slice.settle()
		_player = slice.player
	_streamer = WorldStreamer.current()
	@warning_ignore("integer_division")
	var size: Vector2i = Vector2i(_arg("width", "1280").to_int(), _arg("width", "1280").to_int() * 9 / 16)
	get_window().size = size
	get_window().content_scale_size = size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_player.set_physics_process(false)
	_player.camera.make_current()
	for n: Node in _player.camera.get_children():
		if n is Node3D:
			(n as Node3D).visible = false
	_player.set_lantern_lit(false)
	if _player.lantern != null:
		_player.lantern.visible = false
	Clock.hold(HOLD, true)
	_burial = get_tree().get_first_node_in_group(BurialDirector.GROUP) as BurialDirector
	var part: String = _arg("only", "dig75")
	match part:
		"dig66":
			await _morning(3, 6.6, 4)
			await _grave_shots(part)
		"dig75":
			await _morning(3, 7.5, 4)
			await _grave_shots(part)
		"dig87":
			await _morning(3, 8.7, 4)
			await _grave_shots(part)
		"burial":
			await _morning(3, 9.9, 1)
			await _grave_shots(part)
		"fill":
			await _morning(3, 10.45, 1)
			await _grave_shots(part)
		"common":
			await _morning(3, 10.92, _arg("dead", "5").to_int())
			await _common_shots(part)
		"yard":
			await _morning(6, 12.5, 0)
			await _yard_shots(part)
		"digfilm":                                       # one steps down into the pit and digs
			await _morning(3, 8.2, 1)
			await _film(part, _grave_at(), Vector3(-2.0, 2.2, 0.2), Vector3(0.0, -0.3, -0.6))
		"burialfilm":                                    # lifted, carried, lowered, the mourners round it
			await _morning(3, 9.55, 1)
			_burial.crew.call(&"_end_carries", true)     # still far off and looking away: the dead is back beside the grave
			for m: CombatActor in _burial.mourners:       # where they stand from the grave: for --from
				var off: Vector3 = m.global_position - _grave_at()
				print("[SHOT] mourner %.1f %.1f" % [off.x, off.z])
			await _film(part, _grave_at(), Vector3(2.3, 1.65, 2.0), Vector3(0.0, -0.1, -0.1))
		"commonfilm":                                    # from the bier into the common grave
			await _morning(3, 10.75, 5)
			await _until_one_lands()
			await _film(part, _common_at(), Vector3(1.6, 2.3, 3.5), Vector3(0.0, 0.0, 1.0))
		"swingfilm":
			await _morning(3, 10.85, 5)
			await _until_carrying(1)
			await _film(part, _common_at(), Vector3(2.0, 2.3, 4.6), Vector3.UP * 0.5)
	print("[CAPTURE] done")
	get_tree().quit()


## `before` graves of the days before, then `dead` this morning, the clock at `hour`, clear weather, everybody at their place.
func _morning(before: int, hour: float, dead: int) -> void:
	var v: ValleyState = Game.state.valley
	v.burial_days.clear()
	v.burial_counts.clear()
	var today: int = before + 2
	for day: int in range(1, before + 1):
		BurialRules.count_death(v.burial_days, v.burial_counts, day, BurialRules.Kind.VILLAGER)
		BurialRules.record(v.burial_days, day, BurialRules.Kind.VILLAGER)
	for k: int in range(dead):
		BurialRules.count_death(v.burial_days, v.burial_counts, today - 1, BurialRules.Kind.VILLAGER)
		BurialRules.record(v.burial_days, today - 1, BurialRules.Kind.VILLAGER)
	Game.state.time.day = today
	Clock.set_hour(hour)
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	WorldEnvironmentController.current().force_state(Enums.Weather.CLEAR, 0)
	weather.force_weather(Enums.Weather.CLEAR)
	await _aim(_ground(0.0, 30.0, EYE), _ground(1.0, 31.0, 9.0))      # far off, looking away: all is set where it belongs
	await _wait(40)
	_burial.refresh(false)
	await _wait(400)
	WorldEnvironmentController.current().snap()
	weather.snap()
	print("[SHOT] active %s depth %.2f fill %.2f down %s common %.2f/%d held %d mourners %d grave %d" % [_burial.active, _burial.depth,
			_burial.fill, _burial.own_down, _burial.common_depth_now(), _burial.common_in, _burial.crew.held_count(), _burial.mourners.size(), _burial.plot])


func _wait(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _aim(eye: Vector3, target: Vector3) -> void:
	var d: Vector3 = target - eye
	_player.global_position = eye - Vector3(0.0, EYE, 0.0)
	_player.velocity = Vector3.ZERO
	_player.rotation.y = atan2(-d.x, -d.z)
	_player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i: int in range(120):
		if _streamer.is_settled():
			break
		await get_tree().physics_frame


func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z) + up, z)


func _grave_at() -> Vector3:
	var at: Vector2 = CHURCH + _burial.grave()
	return _ground(at.x, at.y, 0.0)


func _common_at() -> Vector3:
	var at: Vector2 = CHURCH + BurialRules.common_site().at
	return _ground(at.x, at.y, 0.0)


func _shoot(label: String) -> void:
	for gn: Node in find_children("*", "GrassField", true, false):
		var c: Camera3D = get_viewport().get_camera_3d()
		(gn as GrassField).update_cells(Vector2(c.global_position.x, c.global_position.z), true)
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(_arg("draw", "10").to_int()):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	print("[SHOT] %s draws=%d" % [label, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	RenderingServer.render_loop_enabled = false


## Looked at from each offset (from the thing, over the ground), the work going on a moment first so that bodies are in their pose.
func _views(label: String, at: Vector3, offsets: Array[Vector3]) -> void:
	for k: int in range(offsets.size()):
		var eye: Vector3 = at + offsets[k]
		eye.y = maxf(_field.height_at(eye.x, eye.z), at.y) + offsets[k].y
		await _aim(eye, at + Vector3.UP * 0.4)
		Clock.hold(HOLD, false)
		await _wait(45)
		Clock.hold(HOLD, true)
		await _shoot("%s_%d" % [label, k])


func _grave_shots(label: String) -> void:
	await _views(label, _grave_at(), [Vector3(3.2, 1.9, 3.4), Vector3(0.6, 2.2, 4.2), Vector3(7.0, 2.4, -1.0)] as Array[Vector3])


func _common_shots(label: String) -> void:
	await _until_carrying(4)                             # the two at the swing
	await _views(label, _common_at(), [Vector3(1.0, 2.6, 4.6), Vector3(4.6, 2.2, 2.0), Vector3(-0.4, 3.6, 3.0)] as Array[Vector3])


func _yard_shots(label: String) -> void:
	var yard: Vector3 = _ground(CHURCH.x, CHURCH.y - 4.0, 0.0)
	var k: int = 0
	for row: Array in [[Vector3(16.0, 7.0, -2.0), Vector3(7.0, 0.0, -4.0)], [Vector3(-16.0, 7.0, 6.0), Vector3(-8.0, 0.0, 4.0)],
			[Vector3(14.0, 6.0, -22.0), Vector3(-2.0, 0.0, -10.0)]]:
		var off: Vector3 = row[0]
		var look: Vector3 = row[1]
		var eye: Vector3 = _ground(CHURCH.x + off.x, CHURCH.y + off.z, off.y)
		var to: Vector3 = _ground(CHURCH.x + look.x, CHURCH.y + look.z, 0.3)
		await _aim(eye, to)
		await _wait(30)
		await _shoot("%s_%d" % [label, k])
		k += 1
	print("[SHOT] yard at %s crosses %d" % [yard, _burial.crosses_shown])


## The clock runs until the two have got to that step of a carry (BurialCrew), or long enough.
func _until_carrying(step: int) -> void:
	Clock.hold(HOLD, false)
	for i: int in range(1200):
		if _burial.crew._carry_step >= step:
			break
		await get_tree().physics_frame
	Clock.hold(HOLD, true)
	print("[SHOT] carry step %d common %d hour %.2f" % [_burial.crew._carry_step, _burial.common_in, Clock.now_hours()])


## The pit at knee depth and the first digger up at its end again, so that he steps down into it in view.
func _put_on_the_rim() -> void:
	var d: BurialCrew.Digger = null
	for one: BurialCrew.Digger in _burial.crew.diggers:
		if one.held and d == null:
			d = one
	if d == null:
		return
	var s: BurialRules.Site = _burial.site_now()
	_burial.depth = 0.45
	_burial.call(&"_set_pit")
	var v: Vector3 = GravePit.STANDS[&"Pit_Step_Down"]
	d.y = 0.0
	d.downs_s = -1.0
	d.climbs_s = -1.0
	_burial.crew.set(&"_lean_clock_s", 0.0)              # he does not lean on his spade first
	d.body.global_position = _burial.world(s.to_yard(Vector2(v.x, v.y)))
	d.body.rotation.y = _burial.facing(s.to_yard(Vector2(v.x, v.y)), s.at)
	print("[SHOT] on the rim, pit %.2f m" % -_burial.floor_of(false))


## The clock runs until one has been thrown in and no hands are full: they turn back to the bier for the next.
func _until_one_lands() -> void:
	Clock.hold(HOLD, false)
	var had: int = _burial.common_in
	for i: int in range(2400):
		if _burial.common_in > had and not _burial.crew.busy():
			break
		await get_tree().physics_frame
	Clock.hold(HOLD, true)
	print("[SHOT] one in: %d, hour %.2f" % [_burial.common_in, Clock.now_hours()])


func _offset(key: String, fallback: Vector3) -> Vector3:
	var parts: PackedFloat64Array = _arg(key, "").split_floats(",", false)
	return Vector3(parts[0], parts[1], parts[2]) if parts.size() == 3 else fallback


## Some seconds of the work, the clock running.
func _film(label: String, at: Vector3, from: Vector3, look: Vector3) -> void:
	var off: Vector3 = _offset("from", from)
	var eye: Vector3 = at + off
	eye.y = maxf(_field.height_at(eye.x, eye.z), at.y) + off.y
	await _aim(eye, at + _offset("look", look))
	Clock.hold(HOLD, false)
	await _wait(2)
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	var every: int = clampi(_arg("every", "1").to_int(), 1, 2)
	for i: int in range(8):
		await get_tree().process_frame
	if label == "digfilm":                               # only now, so that the step down is in the film from its start
		_put_on_the_rim()
	var pick: PackedFloat64Array = _arg("pick", "").split_floats(",", false)
	for i: int in range(_arg("frames", "60").to_int()):
		if not pick.is_empty() and not pick.has(float(i)):     # stepped, not drawn
			RenderingServer.render_loop_enabled = false
			for k: int in range(every):
				await get_tree().process_frame
			continue
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [_out, label, i])
		print("[SHOT] frame %d hour %.2f carry %d in %d pit %.2f" % [i, Clock.now_hours(), _burial.crew._carry_step, _burial.common_in, _burial.depth])
		if every == 2:                                  # the frame between is stepped and not drawn
			RenderingServer.render_loop_enabled = false
			await get_tree().process_frame
	Clock.hold(HOLD, true)
