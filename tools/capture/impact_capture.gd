extends CaptureRunner
## What a blow on stone and on wood throws, at night by the lantern, nose to a wall (0.45 m) and two steps back (1.4 m): a sheet per case, six moments.
## `python tools/gd.py capture impact_capture --out <dir> --size=1280x720 --fixed-fps=60`

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TILE: Vector2i = Vector2i(640, 360)
const AT_TICKS: Array[int] = [2, 4, 7, 11, 16, 24]

var _p: Player


func _build_scene() -> void:
	Game.new_game(7)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	var baked: Node = arena.get_node_or_null("Environment")
	if baked != null and use_env:
		arena.remove_child(baked)
		baked.free()
	world_root.add_child(arena)
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(23.0)
	apply_hour(23.0)
	_p = arena.spawn()
	_p.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 4.0)
	_p.set_look(0.0, 0.0)
	_p.camera.make_current()
	_p.set_lantern_lit(true)


func _run_shots() -> void:
	for i: int in range(60):
		await get_tree().physics_frame
	var eye: Vector3 = _p.camera.global_position
	var fwd: Vector3 = -_p.camera.global_basis.z
	for dist: float in [0.45, 1.4]:
		var wall: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(3.0, 3.0, 0.1)
		var stone: StandardMaterial3D = StandardMaterial3D.new()
		stone.albedo_color = Color(0.3, 0.29, 0.28)
		box.material = stone
		wall.mesh = box
		world_root.add_child(wall)
		wall.global_position = eye + fwd * (dist + 0.05)
		for surface: StringName in [&"stone", &"wood"]:
			var sheet: Image = Image.create(TILE.x * 3, TILE.y * 2, false, Image.FORMAT_RGBA8)
			seed(11)
			SolidImpact.spawn(world_root, eye + fwd * dist + Vector3(0.05, -0.05, 0.0), -fwd, surface, 1.4)
			var began: int = Engine.get_physics_frames()
			for k: int in range(AT_TICKS.size()):
				while Engine.get_physics_frames() - began < AT_TICKS[k]:
					await get_tree().physics_frame
				await RenderingServer.frame_post_draw
				var img: Image = viewport.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				img.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i((k % 3) * TILE.x, (k / 3) * TILE.y))
			var file: String = "%s_%.2fm.png" % [surface, dist]
			if sheet.save_png(out_dir.path_join(file)) != OK:
				fail("could not save " + file)
			else:
				outputs.append(file)
			for i: int in range(70):
				await get_tree().physics_frame
		wall.queue_free()
