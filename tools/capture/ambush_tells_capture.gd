class_name AmbushTellsCapture
extends AmbushStagingCapture
## The visual twins of the ambush tells in the yard by night, at their middle and late moments and from close by.
##   <godot> --rendering-driver vulkan --fixed-fps 60 --path . res://tools/capture/ambush_tells_capture.tscn -- --out=<dir> --size=1280x720 --msaa=0
##     [--mode=brigands,straw,revived,penitents,sisters] [--shots=mid,late,near]
## The player looks toward the first mark. The view is drawn only for a picture, so that the tell runs at once.

const TELL_DONE_FALLBACK_S: float = 60.0


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "brigands,straw,revived,penitents,sisters").split(",")
	var wanted: PackedStringArray = arg("shots", "mid,late,near").split(",")
	warmup_frames = 3
	measure_frames = 1
	_draw(false)
	for m: String in modes:
		await _tell_of(StringName(m), wanted)


func _look_at(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## Says how far it is, so that a slow run can be told from a stuck one.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if Engine.get_physics_frames() % 20 == 0 and _dir != null and is_instance_valid(_dir):
		print("[CAPTURE] at ", Time.get_ticks_msec(), " ms, tell ", snappedf(_dir.pre_runner.progress(), 0.01),
				" process ", Performance.get_monitor(Performance.TIME_PROCESS), " physics ", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),
				" drawn ", Engine.get_frames_drawn(), " loop ", RenderingServer.render_loop_enabled)


func _progress() -> float:
	return _dir.pre_runner.progress() if _dir.phase == WaveDirector.Phase.TELL else 1.0


## Undrawn frames are very short (needs --fixed-fps 60, so that each is 1/60 s of game time); the flames are CPU particles and go on.
func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _shot(tag: String) -> void:
	_draw(true)
	await _frames(5)
	print("[CAPTURE] drawing ", tag, " at ", Time.get_ticks_msec() / 1000, " s")
	await save_shot(tag)
	_draw(false)


## The things the tell shows, to look at.
func _focus() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _dir.tell is TellTorches:
		for t: TellTorches.Torch in (_dir.tell as TellTorches).torches:
			out.append(t.node.global_position + Vector3.UP * 1.0)
	else:
		for m: Vector3 in _dir.tell.marks:
			out.append(m + Vector3.UP * 0.6)
	return out


## The middle of what is shown that lies nearest one way: the look that takes in the most.
func _best_view() -> Vector3:
	var pts: Array[Vector3] = _focus()
	var best: Vector3 = _p.global_position + Vector3(0.0, 1.2, -10.0)
	var most: int = -1
	for c: Vector3 in pts:
		var a: Vector3 = c - _p.global_position
		var n: int = 0
		for o: Vector3 in pts:
			var b: Vector3 = o - _p.global_position
			if Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) < 0.7 and Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) > -0.7:
				n += 1
		if n > most:
			most = n
			best = c
	return best


func _tell_of(type_id: StringName, wanted: PackedStringArray) -> void:
	if _dir != null and is_instance_valid(_dir):
		_dir.free()
	Rng.configure(5, 1)
	print("[CAPTURE] tell ", type_id, " at ", Time.get_ticks_msec() / 1000, " s")
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.velocity = Vector3.ZERO
	_p.set_look(0.0, 0.0)
	AmbushReveal.mark_all_seen()
	_dir = WaveDirector.start(_arena, _p, 1.0, type_id)
	light.force_state(Enums.Weather.CLEAR, shadow_grade)
	_draw(false)
	await _frames(30)
	var tag: String = String(type_id)
	var view: Vector3 = _best_view()
	_look_at(view)
	await _until(func() -> bool: return _progress() >= (0.34 if type_id == WaveDirector.TYPE_STRAW else 0.45))
	var straw: bool = type_id == WaveDirector.TYPE_STRAW
	var field: Vector3 = _bring_field() if straw else Vector3.ZERO
	_look_at(field if straw else _best_view())
	await _frames(2)
	if "mid" in wanted:
		await _shot("%s_1_mid" % tag)
	if straw:
		await _until(func() -> bool: return _progress() >= 0.47)
		_look_at(field + Vector3.UP * 3.0)
		await _frames(2)
		if "mid" in wanted:
			await _shot("%s_1b_burst" % tag)
		_look_at(_best_view())
		_p.set_look(_p.rotation.y + PI, 0.0)            # he looks away: the straw men may be set
	await _until(func() -> bool: return _progress() >= 0.72)
	await _frames(20)
	_look_at(_set_post() if straw else _best_view())
	await _frames(5)
	for m: Vector3 in _dir.tell.marks:
		print("[CAPTURE] mark ", m, " dist ", snappedf(m.distance_to(_p.global_position), 0.1))
	if "late" in wanted:
		await _shot("%s_2_late" % tag)
	if "near" in wanted:
		var pts: Array[Vector3] = _focus()
		if not pts.is_empty():
			await _close_look(_set_post() if straw else pts[0], "%s_3_near" % tag)


## Capture only: the ravens' field lies 30 m out, beyond the yard's wall; it is brought 11 m from the player, to be judged.
func _bring_field() -> Vector3:
	var tell: AmbushTell = _dir.tell
	var field: Vector3 = tell.get(&"_field")
	var way: Vector3 = field - _p.global_position
	way.y = 0.0
	var shift: Vector3 = way.normalized() * 11.0 - way
	for c: TellCrows.Crow in (tell as TellCrows).crows:
		c.node.global_position += shift
		c.set(&"at", c.node.global_position)
	tell.set(&"_field", field + shift)
	return field + shift + Vector3.UP * 0.3


## The first straw man that stands (before the change: that has risen).
func _set_post() -> Vector3:
	for post: Node3D in (_dir.tell as TellCrows).posts:
		if post.visible and post.scale.x > 0.5:
			return post.global_position + Vector3.UP * 1.1
	return _best_view()


## From the capture's own camera 3 m off, the player and his lantern behind it, the wave standing still.
func _close_look(at: Vector3, tag: String) -> void:
	var back: Vector3 = _p.global_position - at
	back.y = 0.0
	back = back.normalized()
	if _dir.mist != null:
		_dir.mist.set_strength(0.0)
	_dir.process_mode = Node.PROCESS_MODE_DISABLED
	var space: PhysicsDirectSpaceState3D = _arena.get_world_3d().direct_space_state
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:          # a side from which no wall hides it
		var from: Vector3 = at + back.rotated(Vector3.UP, turn) * 3.0 + Vector3.UP * 0.9
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at, Layers.WORLD)).is_empty():
			back = back.rotated(Vector3.UP, turn)
			break
	var was: Vector3 = _p.global_position
	_p.global_position = Vector3(at.x, was.y, at.z) + back * 4.6
	_p.velocity = Vector3.ZERO
	_look_at(at)
	await _frames(3)
	_p.camera.current = false
	camera.make_current()
	point_camera(at + back * 3.0 + Vector3.UP * 0.9, at, 55.0)
	await _shot(tag)
	camera.current = false
	_p.camera.make_current()
	_p.global_position = was
