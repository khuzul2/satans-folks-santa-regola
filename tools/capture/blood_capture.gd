extends CaptureRunner
## M2-11 proof: hit particles, decals on cobbles and a wall, drying, rain wash outdoors vs indoors, perf with 200 decals.
## python tools/gd.py capture blood_capture --out C:\dev\sfsr-review\m2b\blood --hour=11 --size=1280x720

var _fx: BloodFx
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _build_scene() -> void:
	apply_hour(hour)
	_rng.seed = 1234
	var cobble: ShaderMaterial = MakeWorldMaterial.make("tex_cobble", {"use_triplanar": true, "tile_metres": 2.0})
	var plaster: ShaderMaterial = MakeWorldMaterial.make("tex_inn_plaster", {"use_triplanar": true, "tile_metres": 2.0})
	var timber: ShaderMaterial = MakeWorldMaterial.make("tex_timber", {"use_triplanar": true, "tile_metres": 1.5})
	_solid(Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), cobble, "Yard")
	_solid(Vector3(0.0, 1.5, -7.0), Vector3(10.0, 3.0, 0.4), plaster, "Wall")
	# the hut: floor is the yard, three walls and a roof; open on the +Z side
	_solid(Vector3(9.0, 3.0, 0.0), Vector3(7.0, 0.3, 7.0), timber, "Roof")
	_solid(Vector3(9.0, 1.5, -3.4), Vector3(7.0, 3.0, 0.3), plaster, "HutBack")
	_solid(Vector3(5.6, 1.5, 0.0), Vector3(0.3, 3.0, 7.0), plaster, "HutLeft")
	_solid(Vector3(12.4, 1.5, 0.0), Vector3(0.3, 3.0, 7.0), plaster, "HutRight")
	_fx = BloodFx.ensure(world_root)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _solid(centre: Vector3, box_size: Vector3, mat: Material, node_name: String) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.position = centre
	body.collision_layer = Layers.WORLD
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	body.add_child(cs)
	world_root.add_child(body)


func _wound(at: Vector3, severity: float, kind: BloodFx.Kind = BloodFx.Kind.SLASH) -> void:
	var a: float = _rng.randf() * TAU
	var n: Vector3 = Vector3(cos(a) * 0.8, 0.45, sin(a) * 0.8).normalized()
	BloodFx.spawn_hit(at, n, severity, kind)


func _fill(centre: Vector3, count: int, radius: float, sev: float) -> void:
	for i: int in range(count):
		var off: Vector3 = Vector3(_rng.randf_range(-radius, radius), 0.0, _rng.randf_range(-radius, radius))
		_wound(centre + off + Vector3(0.0, 1.0, 0.0), sev)


func _run_shots() -> void:
	await _particles()
	await _decals()
	await _rain()
	await _perf()


func _particles() -> void:
	point_camera(Vector3(1.5, 1.3, 2.3), Vector3(0.0, 0.8, 0.0), 45.0)
	BloodFx.spawn_hit(Vector3(0.0, 1.2, 0.0), Vector3(0.35, 0.5, -0.2).normalized(), 1.0, BloodFx.Kind.SLASH)
	await get_tree().create_timer(0.16).timeout
	await save_shot("particles_t016")
	await get_tree().create_timer(0.25).timeout
	await save_shot("particles_t045_drips")
	_fx.simulate(5.0)
	_fx.clear_decals()


func _decals() -> void:
	for p: Vector3 in [Vector3(-3.0, 1.0, 1.0), Vector3(0.0, 1.0, 1.5), Vector3(3.0, 1.0, 0.0)]:
		_wound(p, 0.9)
		_wound(p + Vector3(0.4, 0.0, 0.2), 0.6, BloodFx.Kind.STUMP)
	_fx.simulate(0.5)
	point_camera(Vector3(0.0, 3.2, 5.8), Vector3(0.0, 0.0, 0.5), 50.0)
	await save_shot("decals_cobbles_fresh")
	_fx.simulate(100.0)   # 100 s: still wet
	_fx.simulate(100.0)   # 200 s: dried
	await save_shot("decals_cobbles_dried")
	point_camera(Vector3(0.5, 0.5, 1.5), Vector3(0.0, 0.0, 0.5), 50.0)
	await save_shot("decals_cobbles_dried_close")
	_fx.clear_decals()
	# a wall: blood sprayed against it from 1.5 m away
	for x: float in [-2.5, 0.0, 2.2]:
		BloodFx.spawn_hit(Vector3(x, 1.4, -6.2), Vector3(0.0, 0.2, -1.0).normalized(), 0.9, BloodFx.Kind.SLASH)
	_fx.simulate(0.5)
	point_camera(Vector3(0.0, 1.6, -2.5), Vector3(0.0, 1.3, -6.8), 60.0)
	await save_shot("decals_wall_fresh")
	_fx.simulate(220.0)
	await save_shot("decals_wall_dried")
	_fx.clear_decals()


func _rain() -> void:
	# the same blood outside in the yard and inside the hut, then 60 s of rain
	_fill(Vector3(-1.0, 0.0, 2.0), 7, 2.2, 0.9)
	_fill(Vector3(9.0, 0.0, 0.0), 7, 1.6, 0.9)
	_fx.simulate(0.5)
	_fx.simulate(190.0)   # dry brown
	point_camera(Vector3(4.5, 4.4, 8.5), Vector3(4.5, 0.0, 0.0), 55.0)
	await save_shot("rain_before")
	var before_out: int = 0
	var before_in: int = 0
	for i: int in range(_fx.pool_filled()):
		var info: Dictionary = _fx.decal_info(i)
		var pos: Vector3 = info["pos"]
		if pos.x > 5.6:
			before_in += 1
		else:
			before_out += 1
	_fx.rain_override = 1.0
	_fx.simulate(18.0)
	await save_shot("rain_after_18s")
	_fx.simulate(40.0)
	await save_shot("rain_after_58s")
	var left_out: int = 0
	var left_in: int = 0
	for i: int in range(_fx.pool_filled()):
		var info: Dictionary = _fx.decal_info(i)
		var pos: Vector3 = info["pos"]
		var wash: float = info["wash"]
		if wash < 0.5:
			if pos.x > 5.6:
				left_in += 1
			else:
				left_out += 1
	extra_report["rain_wash"] = {"outdoor_before": before_out, "outdoor_left": left_out, "indoor_before": before_in, "indoor_left": left_in}
	print("[CAPTURE] rain outdoors %d -> %d, indoors %d -> %d" % [before_out, left_out, before_in, left_in])
	_fx.rain_override = -1.0
	_fx.clear_decals()


func _perf() -> void:
	point_camera(Vector3(0.0, 5.0, 9.0), Vector3(0.0, 0.0, -1.0), 60.0)
	await save_shot("perf_baseline_0_decals")
	var i: int = 0
	while _fx.pool_filled() < 200:
		var a: Vector3 = Vector3(_rng.randf_range(-7.0, 7.0), 0.0, _rng.randf_range(-5.0, 7.0))
		_fx.place_decal(a, Vector3.UP, _rng.randf_range(0.12, 0.5), _rng.randf_range(0.0, 200.0))
		i += 1
	extra_report["perf_decals"] = _fx.decal_count()
	await save_shot("perf_200_decals")
	for k: int in range(8):
		BloodFx.spawn_hit(Vector3(float(k) - 4.0, 1.0, 2.0), Vector3.UP, 1.0, BloodFx.Kind.SLASH)
	await save_shot("perf_200_decals_plus_8_bursts")
