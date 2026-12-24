extends CaptureRunner
## The crossbow nose to a wall in the yard: aimed, shot, cranked and let go, six moments on one sheet. `--sink=0` shows it as it was before P3-Z3.
## `python tools/gd.py capture crossbow_wall_capture --out <dir> --size=1280x720 [--sink=0] [--tag=before]`

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const TILE: Vector2i = Vector2i(640, 360)
const AT_TICKS: Array[int] = [10, 24, 50, 100, 150, 250]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const BOTH: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
const NONE: Array[StringName] = []

var _arena: CombatArena
var _p: Player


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
	Clock.set_hour(12.0)
	apply_hour(12.0)


func _tick(cmd: PlayerCommand) -> void:
	_p.feed(cmd)
	_p._physics_process(DT)
	await get_tree().physics_frame


func _run_shots() -> void:
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.camera.make_current()
	_p.combat.equip_slot(6)
	_p.combat.rig.interpolate_bones = false
	_p.combat.rig.feel = _p.combat.rig.feel.duplicate() as CombatFeel
	_p.combat.rig.feel.crossbow_wall_sink_m = arg("sink", str(_p.combat.rig.feel.crossbow_wall_sink_m)).to_float()
	for i: int in range(60):
		await _tick(PlayerCommand.new())
	if not _p.ranged.loaded:
		await _tick(PlayerCommand.make(Vector2.ZERO, BOTH, [InputActions.ATTACK]))
		for i: int in range(roundi(Projectile.tuning().crank_s / DT) + 40):
			await _tick(PlayerCommand.new())
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var face: BoxMesh = BoxMesh.new()
	face.size = box.size
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_color = Color(0.3, 0.29, 0.28)
	face.material = stone
	mesh.mesh = face
	wall.add_child(mesh)
	world_root.add_child(wall)
	wall.global_position = _p.camera.global_position - _p.camera.global_basis.z * 0.46
	var sheet: Image = Image.create(TILE.x * 3, TILE.y * 2, false, Image.FORMAT_RGBA8)
	var done: int = 0
	for k: int in range(AT_TICKS.size()):
		while done < AT_TICKS[k]:
			var held: Array[StringName] = BOTH if done >= 20 and done < 110 else (BLOCK if done < 160 else NONE)
			await _tick(PlayerCommand.make(Vector2.ZERO, held, held if done == 0 or done == 20 else NONE))
			done += 1
		var img: Image = await capture_image("crossbow_%d" % k, 2, false)
		img.convert(Image.FORMAT_RGBA8)
		img.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i((k % 3) * TILE.x, (k / 3) * TILE.y))
	var file: String = "crossbow_wall_%s.png" % arg("tag", "after")
	if sheet.save_png(out_dir.path_join(file)) != OK:
		fail("could not save " + file)
	else:
		outputs.append(file)
