extends CaptureRunner
## The lantern going down and up in the village square as the game runs it (the engine ticks the player; the capture only takes pictures), with no weapon and
## beside the sword. One sheet per hour: row 1 lowering beside the sword, row 2 lowering with no weapon, row 3 raising with no weapon.
## `python tools/gd.py capture bare_lowering_capture --out <dir> --size=1280x720 --fixed-fps=60`

const WORLD_SCENE: String = "res://scenes/world/slice_world_static.tscn"
const TILE: Vector2i = Vector2i(480, 270)
const FRAMES: int = 6
const EVERY_TICKS: int = 3                  # the lantern takes 18 ticks (PlayerLantern.RAISE_S)

var _p: Player


func _build_scene() -> void:
	Game.new_game(7)
	var field: HeightField = HeightField.load_default()
	instance_subject(WORLD_SCENE)
	_p = (load(CombatArena.PLAYER_SCENE) as PackedScene).instantiate() as Player
	world_root.add_child(_p)
	_p.global_position = Vector3(3.0, field.height_at(3.0, 14.0) + 0.05, 14.0)
	_p.set_look(0.0, -0.08)
	_p.camera.make_current()


func _wait(ticks: int) -> void:
	for i: int in range(ticks):
		await get_tree().physics_frame


func _run_row(sheet: Image, row: int, lit: bool, tag: String) -> void:
	_p.set_lantern_lit(lit)
	var began: int = Engine.get_physics_frames()
	for k: int in range(FRAMES):
		while Engine.get_physics_frames() - began < (k + 1) * EVERY_TICKS:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var img: Image = viewport.get_texture().get_image()      # the frame as it is: capture_image() waits out the whole lowering to measure it
		print("[BARE] %s frame %d: %d ticks after the key, lantern %.2f raised" % [tag, k, Engine.get_physics_frames() - began, _p.lantern.animation_progress()])
		img.convert(Image.FORMAT_RGBA8)
		img.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i(k * TILE.x, row * TILE.y))


func _run_shots() -> void:
	for cond: Array in [["day", 12.0], ["night", 23.0]]:
		var label: String = cond[0]
		var at_hour: float = cond[1]
		Clock.set_hour(at_hour)
		apply_hour(at_hour)
		var sheet: Image = Image.create(TILE.x * FRAMES, TILE.y * 3, false, Image.FORMAT_RGBA8)
		_p.set_lantern_lit(true)
		_p.combat.set_loadout(CombatArena.loadout(), 4)
		await _wait(90)
		await _run_row(sheet, 0, false, label + "_sword_down")
		_p.set_lantern_lit(true)
		await _wait(60)
		_p.combat.set_loadout([])
		await _wait(60)
		await _run_row(sheet, 1, false, label + "_bare_down")
		await _wait(60)
		await _run_row(sheet, 2, true, label + "_bare_up")
		var file: String = "%s_lowering_strip.png" % label
		if sheet.save_png(out_dir.path_join(file)) != OK:
			fail("could not save " + file)
		else:
			outputs.append(file)
