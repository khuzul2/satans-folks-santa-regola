extends CaptureRunner
## VIS-4 proof: blood on skin, cloth, ground and a held blade, and what skin and cloth look like without it.
## Same staging every run (no particles, stains are set directly), so before and after pairs compare pixel for pixel.
## python tools/gd.py capture blood_stain_capture --out <dir> --size=1600x900 [--hour=23|12] [--groups=swatches,enemies,...]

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
const SEVER_ARM: int = 3   # upper arm: the whole arm comes off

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
	var groups: PackedStringArray = arg("groups", "hands,swatches,wounds,enemies,pools,weapon,far,wetwound,sun,creatures,indoor,face,sever").split(",")
	if groups.has("gloves"):
		await _gloves(here)
	if groups.has("bloodyhands"):
		await _bloody_hands()
	if groups.has("move"):
		await _move(here)
	if groups.has("hands"):
		await _hands()
	if groups.has("swatches"):
		await _swatches(front)
	if groups.has("wounds"):
		await _wounds(here, front)
	if groups.has("enemies"):
		await _enemies(here)
	if groups.has("pools"):
		await _pools(here)
	if groups.has("weapon"):
		await _weapon()
	BloodFx.wash(_p)
	if groups.has("far"):
		await _enemy_line(here, 20.0)
	if groups.has("wetwound"):
		await _wet_wound(here, front)
	if groups.has("sun") and hour < 18.0:
		await _sun_wound(here, front)
	if groups.has("creatures") and hour > 18.0:
		await _creatures(here)
	if groups.has("indoor"):
		await _indoor(here)
	if groups.has("face"):
		await _face(here)
	if groups.has("sever"):
		await _sever(here, front)   # last: the limbs stay on the ground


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
	for dist: float in [5.0, 10.0]:
		await _enemy_line(here, dist)


## Blood on the player's own hands by lantern: freckles all over and a splat on each hand.
func _bloody_hands() -> void:
	_p.camera.make_current()
	BloodFx.stain(_p, 0.5)
	for rig: Skeleton3D in _p.find_children("*", "Skeleton3D", true, false):
		for bone: int in range(rig.get_bone_count()):
			if rig.get_bone_name(bone).begins_with("hand"):
				BloodFx.stain_at(_p, rig.global_transform * rig.get_bone_global_pose(bone).origin, 1.0)
	await _frames(2)
	await save_shot("59_hands_bloody")
	BloodFx.wash(_p)


## The player's own arms at night without and with the lantern, by day, and in a room by one candle. Each comes with a
## `_mask` shot (arm meshes flat magenta) and a `_behind` shot (arm meshes hidden), to measure the glove against what it covers.
func _gloves(here: Vector3) -> void:
	_p.camera.make_current()
	if hour > 18.0:
		_p.set_lantern_lit(false)
		await _arm_shots("gloves_night")
		_p.set_lantern_lit(true)
		await _arm_shots("gloves_lantern")
		_p.set_lantern_lit(false)
		var room: Node3D = _hut(here)
		var candle: OmniLight3D = OmniLight3D.new()
		candle.light_color = Color(1.0, 0.62, 0.3)
		candle.light_energy = 0.6
		candle.omni_range = 4.0
		candle.shadow_enabled = true
		room.add_child(candle)
		candle.position = Vector3(0.7, 1.2, -1.1)
		await _arm_shots("gloves_indoor")
		room.free()
		_p.set_lantern_lit(true)
	else:
		_p.set_lantern_lit(false)
		await _arm_shots("gloves_day")
		_p.set_lantern_lit(true)


func _arm_shots(shot: String) -> void:
	await save_shot(shot)
	var arms: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in _meshes(_p):
		var mat: ShaderMaterial = mesh.get_active_material(0) as ShaderMaterial
		if mesh.is_visible_in_tree() and mat != null and mat.shader.resource_path.ends_with("master_skin.gdshader"):
			arms.append(mesh)
	print("[CAPTURE] arm meshes %s" % [arms.map(func(m: MeshInstance3D) -> StringName: return m.name)])
	var flat: Shader = Shader.new()
	flat.code = """shader_type spatial;
render_mode unshaded;
#include "res://shaders/inc/viewmodel.gdshaderinc"
void vertex() {
	if (vm_params.x > 0.0) {
		POSITION = viewmodel_clip(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}
void fragment() {
	ALBEDO = vec3(1.0, 0.0, 1.0);
}
"""
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = flat
	var kept: Array[Material] = []
	for mesh: MeshInstance3D in arms:
		kept.append(mesh.material_override)
		mesh.material_override = paint
	await save_shot(shot + "_mask")
	for k: int in range(arms.size()):
		arms[k].material_override = kept[k]
		arms[k].visible = false
	await save_shot(shot + "_behind")
	for mesh: MeshInstance3D in arms:
		mesh.visible = true


## Back wall, two sides and a roof round a spot, open towards the player.
func _hut(at: Vector3) -> Node3D:
	var hut: Node3D = Node3D.new()
	world_root.add_child(hut)
	hut.global_position = at
	var plaster: StandardMaterial3D = StandardMaterial3D.new()
	plaster.albedo_color = Color(0.3, 0.27, 0.23)
	plaster.roughness = 0.95
	for part: Array in [[Vector3(0.0, 1.3, -3.6), Vector3(3.6, 2.6, 0.2)], [Vector3(-1.8, 1.3, -1.6), Vector3(0.2, 2.6, 4.2)],
			[Vector3(1.8, 1.3, -1.6), Vector3(0.2, 2.6, 4.2)], [Vector3(0.0, 2.7, -1.6), Vector3(3.8, 0.2, 4.4)]]:
		var wall: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = part[1]
		wall.mesh = box
		wall.material_override = plaster
		wall.position = part[0]
		hut.add_child(wall)
	return hut


## The player's own hands with nobody in view, dry and in the rain.
func _hands() -> void:
	_p.camera.make_current()
	await save_shot("58_hands_dry")
	light.set_wetness(1.0)
	await save_shot("58_hands_wet")
	light.set_wetness(0.0)


## A watchman at 1.5 m in the rain through a swing: whatever is bound to the cloth must move with it.
func _move(here: Vector3) -> void:
	var v: CombatActor = await _actor(YardFights.WATCHMAN, here + Vector3(0.0, 0.0, -1.8), here)
	v.process_mode = Node.PROCESS_MODE_INHERIT
	v.set_physics_process(false)
	# the actor drives an AnimationTree: switch it off and play its clips through a plain player beside it
	var trees: Array[Node] = v.find_children("*", "AnimationTree", true, false)
	var tree: AnimationTree = trees[0] as AnimationTree
	tree.active = false
	var player: AnimationPlayer = AnimationPlayer.new()
	tree.get_parent().add_child(player)
	player.root_node = tree.root_node
	player.add_animation_library(&"", tree.get_animation_library(&""))
	var clips: PackedStringArray = player.get_animation_list()
	var clip: String = ""
	for c: String in clips:
		if clip == "" and (c.contains("attack") or c.contains("swing") or c.contains("slash")):
			clip = c
	print("[CAPTURE] move clip '%s' of %s" % [clip, clips])
	var chest: Vector3 = v.global_position + Vector3(0.0, 1.3, 0.0)
	_look(chest + Vector3(0.25, 0.1, 1.2), chest, 40.0)
	light.set_wetness(1.0)
	player.play(clip)
	for k: int in range(4):
		player.seek(player.get_animation(clip).length * 0.2 * float(k), true)
		player.pause()
		await _frames(2)
		await save_shot("85_move_%d" % k)
	light.set_wetness(0.0)
	v.free()


## A villager's face at 1 m by lantern, dry and in the rain.
func _face(here: Vector3) -> void:
	var v: CombatActor = await _actor(YardFights.VILLAGER, here + Vector3(0.0, 0.0, -1.5), here)
	var head: Vector3 = v.global_position + Vector3(0.0, 1.62, 0.0)
	_look(head + Vector3(-0.55, 0.05, 0.85), head, 40.0)
	await save_shot("81_face_dry")
	light.set_wetness(1.0)
	await save_shot("81_face_wet")
	light.set_wetness(0.0)
	v.free()


## A watchman under a roof by lantern, in the rain (being wet indoors is how the weather global works).
func _indoor(here: Vector3) -> void:
	var at: Vector3 = here + Vector3(0.0, 0.0, -2.4)
	var hut: Node3D = _hut(here)
	var v: CombatActor = await _actor(YardFights.WATCHMAN, at, here)
	_p.camera.make_current()
	await save_shot("80_indoor_dry")
	light.set_wetness(1.0)
	await save_shot("80_indoor_wet")
	light.set_wetness(0.0)
	v.free()
	hut.free()


## Villager, watchman and brigand in a row, dry and then in the rain.
func _enemy_line(here: Vector3, dist: float) -> void:
	var ids: Array[StringName] = [YardFights.VILLAGER, YardFights.WATCHMAN, &"en_brigand"]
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


func _wound_front(v: CombatActor) -> Vector3:
	var chest: Vector3 = v.global_position + Vector3(0.0, 1.25, 0.0)
	BloodFx.stain_at(v, _on_front(v, chest), 0.7)
	BloodFx.stain_at(v, _on_front(v, chest + Vector3(0.12, 0.12, 0.0)), 0.4)
	return chest


## A fresh wound in the rain, close: the water film must not make the stain glint.
func _wet_wound(here: Vector3, front: Vector3) -> void:
	var v: CombatActor = await _actor(YardFights.WATCHMAN, front, here)
	var chest: Vector3 = _wound_front(v)
	light.set_wetness(1.0)
	_look(chest + Vector3(0.1, 0.15, 0.9), chest, 40.0)
	await save_shot("32_wound_wet")
	light.set_wetness(0.0)
	v.free()


## Daylight alone: the lantern is out.
func _sun_wound(here: Vector3, front: Vector3) -> void:
	_p.set_lantern_lit(false)
	var v: CombatActor = await _actor(YardFights.VILLAGER, front, here)
	var chest: Vector3 = _wound_front(v)
	_look(chest + Vector3(0.1, 0.15, 1.1), chest, 40.0)
	await save_shot("33_wound_no_lantern")
	v.free()
	_p.set_lantern_lit(true)


## Creatures wear master_skin too.
func _creatures(here: Vector3) -> void:
	var wolf: CombatActor = await _actor(YardFights.WOLF, here + Vector3(-0.9, 0.0, -3.0), here + Vector3(3.0, 0.0, -1.0))
	var demon: CombatActor = await _actor(&"en_demon", here + Vector3(0.9, 0.0, -3.2), here)
	_p.camera.make_current()
	await save_shot("45_creatures")
	light.set_wetness(1.0)
	await save_shot("45_creatures_wet")
	light.set_wetness(0.0)
	wolf.free()
	demon.free()


## An arm and the head off by lantern: stump caps and the pieces on the ground.
func _sever(here: Vector3, front: Vector3) -> void:
	var v: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, front, here, 0)
	await _frames(20)
	var cutter: Dismemberment = v.get_node("Dismemberment") as Dismemberment
	v.set_physics_process(false)
	var info: HitInfo = HitInfo.new()
	info.is_ire = true
	info.tags = Enums.TAG_SLASH
	info.direction = Vector3(-0.35, 0.1, 1.0).normalized()
	cutter.sever(SEVER_ARM, info, 50.0)
	await _frames(150)
	v.process_mode = Node.PROCESS_MODE_DISABLED
	var limb: Node = _arena.find_children("*", "SeveredLimb", true, false).front()
	var lying: Vector3 = CaptureRunner.subject_aabb(limb).get_center()
	_look(lying + Vector3(0.5, 1.2, 0.9), lying, 55.0)
	await save_shot("70_severed")
	var shoulder: Vector3 = v.global_position + Vector3(0.18, 1.4, 0.0)
	_look(shoulder + Vector3(0.75, 0.1, 0.3), shoulder, 40.0)
	await save_shot("71_stump")
	light.set_wetness(1.0)
	await save_shot("71_stump_wet")
	light.set_wetness(0.0)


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
