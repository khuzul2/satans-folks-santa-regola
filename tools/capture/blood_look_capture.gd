extends CaptureRunner
## M2-S proof: how the blood particles look. A villager in the yard takes a light hit, a heavy hit and a severed arm spraying;
## each is caught a few moments after the blow, from the player's eyes with the lantern lit. --hour=23 (default) or --hour=12.
## python tools/gd.py capture blood_look_capture --out <dir> --size=1600x900 [--hour=12]

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4

var _arena: CombatArena
var _p: Player


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.set_lantern_lit(true)
	_p.combat.equip_slot(SWORD_SLOT)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	await _frames(10)
	_step(40)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _press(action: StringName) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held))
	_step(1)


func _side_view(from: Vector3, target: Vector3) -> void:
	camera.make_current()
	point_camera(from, target, 55.0)


func _wait(seconds: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < seconds * 1000.0:
		await RenderingServer.frame_post_draw


func _grab(shot_name: String, delay_s: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < delay_s * 1000.0:
		await RenderingServer.frame_post_draw
	print("   waited ms ", Time.get_ticks_msec() - t0)
	var image: Image = viewport.get_texture().get_image()
	var err: Error = image.save_png(out_dir.path_join(shot_name + ".png"))
	if err != OK:
		fail("could not save " + shot_name)
	outputs.append(shot_name + ".png")
	var rid: RID = viewport.get_viewport_rid()
	var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu: float = RenderingServer.viewport_get_measured_render_time_cpu(rid)
	print("[CAPTURE] shot %s live_particles=%d gpu=%.2fms cpu=%.2fms" % [shot_name, _live_particles(), gpu, cpu])


func _live_particles() -> int:
	var n: int = 0
	var fx: BloodFx = BloodFx.instance()
	if fx == null:
		return 0
	for burst: Node in fx.get_children():
		for c: Node in burst.get_children():
			var gp: GPUParticles3D = c as GPUParticles3D
			if gp != null and gp.emitting:
				n += int(float(gp.amount) * gp.amount_ratio)

	return n


func _run_shots() -> void:
	var here: Vector3 = _p.global_position
	var v: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, here + Vector3(0.0, 0.0, -1.5), here, 3)
	await _frames(3)
	v.set_physics_process(false)
	v.health = 100000.0
	var chest: Vector3 = v.global_position + Vector3(0.0, 1.25, 0.0)
	var out_dir_n: Vector3 = Vector3(0.35, 0.3, 1.0).normalized()
	await _grab("00_before", 0.05)
	var fx: BloodFx = BloodFx.instance()
	for pair: Array in [["10_hit", 0.35, 0.10], ["11_hit_later", 0.35, 0.28], ["20_heavy", 1.0, 0.10], ["21_heavy_later", 1.0, 0.30]]:
		var nm: String = pair[0]
		var sev: float = pair[1]
		var delay: float = pair[2]
		fx.clear_decals()
		BloodFx.spawn_hit(chest, out_dir_n, sev, BloodFx.Kind.SLASH)
		await _grab(nm, delay)
		await _wait(1.2)
	fx.clear_decals()
	var stump: Vector3 = v.global_position + Vector3(0.25, 1.35, 0.0)
	BloodFx.spawn_hit(stump, out_dir_n, 1.0, BloodFx.Kind.SLASH)
	BloodFx.spray(v, v.to_local(stump), v.global_transform.basis.inverse() * Vector3(0.6, 0.7, 0.4), 3.0)
	await _grab("30_sever_a", 0.15)
	await _grab("31_sever_b", 0.2)
	await _grab("32_sever_c", 0.25)
	await _grab("33_sever_d", 0.2)
	BloodFx.pool(v.global_position + Vector3(-0.5, 0.0, 0.6), 0.6)   # beside the feet: right under him is in his own shadow
	await _wait(0.6)
	await _grab("39_pool_growing", 0.1)
	await _wait(3.4)
	await _grab("40_after_decals", 0.1)
	_p.camera.make_current()
	# stress: the whole burst pool firing at once, three stumps spraying
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	for k: int in range(10):
		BloodFx.spawn_hit(chest + Vector3(float(k) * 0.03, 0.0, 0.0), out_dir_n, 1.0, BloodFx.Kind.STUMP)
	BloodFx.spray(v, v.to_local(stump), v.global_transform.basis.inverse() * Vector3(0.6, 0.7, 0.4), 3.0)
	await _grab("45_stress_a", 0.15)
	await _grab("46_stress_b", 0.15)
	var gsum: float = 0.0
	for k: int in range(30):
		await RenderingServer.frame_post_draw
		gsum += RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	print("[CAPTURE] stress gpu avg over 30 frames %.2f ms" % (gsum / 30.0))
	_side_view(here + Vector3(2.2, 1.4, -1.6), v.global_position + Vector3(0.0, 0.9, 0.0))
	await _grab("41_after_side", 0.2)
	_side_view(here + Vector3(1.3, 2.2, -0.1), v.global_position + Vector3(0.0, 0.0, 0.0))
	await _grab("42_pool_from_above", 0.2)
	# wound close-up: blood on the cloth sits at the hit
	fx.clear_decals()
	# on the front of the cloth (the villager faces +Z): a point on the body's axis is inside it and shows spatter only
	BloodFx.stain_at(v, chest + Vector3(0.0, 0.0, 0.13), 0.7)
	BloodFx.stain_at(v, chest + Vector3(0.12, 0.12, 0.10), 0.4)
	_side_view(chest + Vector3(0.1, 0.15, 0.9), chest)
	camera.fov = 40.0
	await _grab("50_wound_closeup", 0.3)
	_side_view(here + Vector3(0.0, 1.5, -0.1), chest + Vector3(0.0, -0.2, 0.0))
	await _grab("51_wound_torso", 0.3)
