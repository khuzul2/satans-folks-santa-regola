extends CaptureRunner
## VIS-4 proof: blood on skin, cloth, ground and a held blade, and what skin and cloth look like without it.
## Same staging every run (no particles, stains are set directly), so before and after pairs compare pixel for pixel.
## python tools/gd.py capture blood_stain_capture --out <dir> --size=1600x900 [--hour=23|12]

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4
## Swatch albedos (sRGB): black cloth, dark wool, pale linen, skin.
const SWATCHES: Array[Color] = [
	Color(0.10, 0.09, 0.09), Color(0.27, 0.21, 0.16), Color(0.76, 0.71, 0.60), Color(0.66, 0.48, 0.38),
]
const DRY_STEPS: Array[float] = [0.0, 0.5, 1.0]
const SWATCH_SPECULAR: float = 0.2
const SWATCH_ROUGHNESS: float = 0.9
const FRONT_PROBE_M: float = 0.07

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
	for i: int in range(40):
		Clock.advance(DT)
		_p.feed(PlayerCommand.new())
		_p._physics_process(DT)
	BloodFx.instance().set_process(false)   # nothing dries, washes or grows unless a shot asks for it


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _actor(id: StringName, at: Vector3, face: Vector3) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, at, face, 0)
	await _frames(20)
	a.process_mode = Node.PROCESS_MODE_DISABLED
	return a


func _meshes(target: Node) -> Array[MeshInstance3D]:
	return BloodFx.instance()._bloody_meshes(target)


func _set_dry(target: Node, dry: float) -> void:
	for mi: MeshInstance3D in _meshes(target):
		mi.set_instance_shader_parameter(BloodFx.STAIN_UNIFORM_DRY, dry)


## Front-most cloth vertex (towards +Z, where the actors face) near the height and side offset of `at`: a wound placed
## inside the body shows spatter only, and each body is a different depth.
func _on_front(target: Node, at: Vector3) -> Vector3:
	var best: float = -INF
	for mi: MeshInstance3D in _meshes(target):
		var xf: Transform3D = mi.global_transform
		var posed: Mesh = mi.bake_mesh_from_current_skeleton_pose() if mi.skin != null else mi.mesh
		for s: int in range(posed.get_surface_count()):
			var verts: PackedVector3Array = posed.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var w: Vector3 = xf * v
				if absf(w.x - at.x) < FRONT_PROBE_M and absf(w.y - at.y) < FRONT_PROBE_M:
					best = maxf(best, w.z)
	return Vector3(at.x, at.y, best if best > -INF else at.z)


func _look(from: Vector3, target: Vector3, fov: float) -> void:
	camera.make_current()
	point_camera(from, target, fov)


func _run_shots() -> void:
	var here: Vector3 = _p.global_position
	var front: Vector3 = here + Vector3(0.0, 0.0, -1.5)
	await _swatches(front)
	await _wounds(here, front)
	await _enemies(here)
	await _pools(here)
	await _weapon()


## Four cloths and skins by three dryness steps, each with a wound splat: the stain must show on every one.
func _swatches(front: Vector3) -> void:
	var board: Node3D = Node3D.new()
	world_root.add_child(board)
	for col: int in range(SWATCHES.size()):
		for row: int in range(DRY_STEPS.size()):
			var mi: MeshInstance3D = MeshInstance3D.new()
			var box: BoxMesh = BoxMesh.new()
			box.size = Vector3(0.34, 0.34, 0.05)
			mi.mesh = box
			mi.material_override = SkinMaterial.make({"tint": SWATCHES[col], "saturation": 1.0,
					"roughness": SWATCH_ROUGHNESS, "specular": SWATCH_SPECULAR, "wear_amount": 0.0})
			board.add_child(mi)
			mi.global_position = front + Vector3(-0.57 + 0.38 * float(col), 1.75 - 0.38 * float(row), 0.0)
			mi.set_instance_shader_parameter(&"blood_amount", 0.7)
			mi.set_instance_shader_parameter(&"blood_dry", DRY_STEPS[row])
			mi.set_instance_shader_parameter(&"wound_a", Vector4(0.0, 0.02, 0.025, 0.11))
			mi.set_instance_shader_parameter(&"wound_age", Vector4(30.0, 0.0, 0.0, 0.0))
	var centre: Vector3 = front + Vector3(0.0, 1.37, 0.0)
	_look(centre + Vector3(0.0, 0.05, 1.1), centre, 66.0)   # ahead of the player, so his hands are behind the camera
	await save_shot("10_swatches")
	board.free()


func _wounds(here: Vector3, front: Vector3) -> void:
	for pair: Array in [["villager", YardFights.VILLAGER], ["watchman", YardFights.WATCHMAN]]:
		var tag: String = pair[0]
		var id: StringName = pair[1]
		var v: CombatActor = await _actor(id, front, here)
		var base: Vector3 = v.global_position
		var head: Vector3 = base + Vector3(0.0, 1.62, 0.0)
		var chest: Vector3 = base + Vector3(0.0, 1.25, 0.0)
		_look(head + Vector3(0.12, 0.02, 0.75), head, 32.0)
		await save_shot("20_face_%s" % tag)
		var low: Vector3 = _on_front(v, chest)
		var high: Vector3 = _on_front(v, chest + Vector3(0.12, 0.12, 0.0))
		print("[CAPTURE] wound depth %s %.3f %.3f" % [tag, low.z - base.z, high.z - base.z])
		BloodFx.stain_at(v, low, 0.7)
		BloodFx.stain_at(v, high, 0.4)
		for mi: MeshInstance3D in _meshes(v):
			print("[CAPTURE] splats %s %s a=%s b=%s" % [tag, mi.name, mi.get_instance_shader_parameter(&"wound_a"),
					mi.get_instance_shader_parameter(&"wound_b")])
		for dry: float in DRY_STEPS:
			_set_dry(v, dry)
			var step: String = "dry%03d" % roundi(dry * 100.0)
			_look(chest + Vector3(0.1, 0.15, 0.9), chest, 40.0)
			await save_shot("30_wound_%s_%s" % [tag, step])
		_set_dry(v, 0.0)
		_look(here + Vector3(0.0, 1.5, -0.1), chest + Vector3(0.0, -0.2, 0.0), 55.0)
		await save_shot("31_torso_%s" % tag)
		v.free()


func _enemies(here: Vector3) -> void:
	var ids: Array[StringName] = [YardFights.VILLAGER, YardFights.WATCHMAN, &"en_brigand"]
	for dist: float in [5.0, 10.0]:
		var line: Array[CombatActor] = []
		for k: int in range(ids.size()):
			var at: Vector3 = here + Vector3(-1.2 + 1.2 * float(k), 0.0, -dist)
			line.append(await _actor(ids[k], at, here))
		_p.camera.make_current()
		await save_shot("40_enemies_%dm" % roundi(dist))
		light.set_wetness(1.0)
		await save_shot("41_enemies_%dm_wet" % roundi(dist))
		light.set_wetness(0.0)
		for a: CombatActor in line:
			a.free()


func _pools(here: Vector3) -> void:
	var fx: BloodFx = BloodFx.instance()
	var base: Vector3 = here + Vector3(-0.2, 0.1, -1.6)
	for dry: float in DRY_STEPS:
		fx.clear_decals()
		BloodFx.pool(base, 0.55)
		BloodFx.pool(base + Vector3(1.0, 0.0, 0.2), 0.3)
		fx._advance_pools(10.0)
		for i: int in range(fx.decal_count()):
			fx._age[i] = fx.tuning.wet_s + fx.tuning.dry_s * dry
			fx._push_custom(i)
		_look(base + Vector3(1.2, 2.2, 1.4), base + Vector3(0.3, 0.0, 0.0), 55.0)
		await save_shot("50_pool_above_dry%03d" % roundi(dry * 100.0))
	fx.clear_decals()


func _weapon() -> void:
	_p.camera.make_current()
	await save_shot("59_hands_clean")
	BloodFx.stain(_p, 0.6)
	for dry: float in [0.0, 1.0]:
		_set_dry(_p, dry)
		await save_shot("60_sword_dry%03d" % roundi(dry * 100.0))
