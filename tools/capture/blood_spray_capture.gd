class_name BloodSprayCapture
extends CaptureRunner
## M2-I proof: a hit spray at noon and at night (lantern), two moments each. Sheet <tag>_spray.png: columns t0.12 s and 0.3 s,
## rows noon, night. python tools/gd.py capture blood_spray_capture --out C:\dev\sfsr-review\m2i --tag=after --tile=640
## Args: --tag=<file prefix>, --tile=640

var _fx: BloodFx
var _lantern: OmniLight3D


func _build_scene() -> void:
	apply_hour(hour)
	CaptureDemo.ground(world_root, 40.0)
	_fx = BloodFx.ensure(world_root)
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.66, 0.36)
	_lantern.light_energy = 2.2
	_lantern.omni_range = 8.0
	_lantern.visible = false
	world_root.add_child(_lantern)


func _run_shots() -> void:
	var t: int = arg("tile", "640").to_int()
	var tile: Vector2i = Vector2i(t, t * 9 / 16)
	var full: Vector2i = viewport.size
	viewport.size = tile
	var sheet: Image = Image.create(tile.x * 2, tile.y * 2, false, Image.FORMAT_RGB8)
	var hours: Array[float] = [12.0, 23.0]
	for row: int in range(2):
		apply_hour(hours[row])
		_lantern.visible = row == 1
		for col: int in range(2):
			_fx.clear_decals()
			var target: Vector3 = Vector3(0.0, 1.2, 0.0)
			point_camera(Vector3(1.4, 1.4, 2.6), Vector3(0.0, 1.0, 0.0), 45.0)
			_lantern.global_position = Vector3(0.6, 2.0, 2.2)
			BloodFx.spawn_hit(target, Vector3(0.35, 0.5, -0.2).normalized(), 1.0, BloodFx.Kind.SLASH)
			await get_tree().create_timer(0.12 if col == 0 else 0.3).timeout
			var img: Image = await capture_image("tmp", 1, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, tile), Vector2i(col * tile.x, row * tile.y))
	viewport.size = full
	var file_name: String = "%s_spray.png" % arg("tag", "after")
	if sheet.save_png(out_dir.path_join(file_name)) == OK:
		outputs.append(file_name)
