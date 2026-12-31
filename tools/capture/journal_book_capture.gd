extends CaptureRunner
## The journal in both hands before the eye (M3-17, HeldBook), with sample writing: read by day, read at night by the hung lantern and by a candle on the table,
## a leaf in the air, and the whole motion as a sheet. The game is not loaded: a camera with the arms, the ground of the square and four of its places.
## `python tools/gd.py capture journal_book_capture --out <dir> --size=1920x1080 --shots=day,night,candle,closed,turn` or `--size=640x360 --shots=sheet`

const DT: float = 1.0 / 60.0
const GROUND: String = "res://scenes/world/terrain_master.tres"
## The square and its row, the church behind: place, x, z, yaw (content_src/world/pois.json).
const HOUSES: Array[Array] = [["poi_square", 0.0, 0.0, 0.0], ["poi_church", 0.0, -38.0, 0.0], ["poi_square_row_4", -11.1, -14.2, 38.0], ["poi_square_row_5", 11.1, -14.2, -38.0]]
const FONT_ITALIC: String = "res://assets/ui/fonts/ebgaramond/EBGaramond-Italic[wght].ttf"
const INK: Color = Color(0.16, 0.085, 0.045)
const FIELD_OF_VIEW: float = 75.0
const SAMPLE: Array[String] = [
	"The second day of November\n\nThe road was under water to the axle and we left the cart at the ford. Eleven houses, one of them burnt. The bell rang twice before dusk though no one stood at the rope.\n\nBread, 2 loaves. Tallow, half a pound. The smith wants four days for the axle and will not say why he keeps his fire in all night.",
	"The miller's wife says the dogs went first. She counts them on her fingers and always stops at six.\n\nSaw the tracks myself behind the lime pit: a man's bare foot, then a man's bare foot, then not. The frost had kept them as clean as if they were cut with a knife.\n\nTo ask the priest: who keeps the key of the ossuary.",
	"The third day of November\n\nNo wind. Smoke stands on the roofs like a second row of houses. The priest did not come down, he spoke through the door and his voice was hoarse as after a long feast.\n\nFound in the ditch by the chapel: a child's shoe, a comb of horn, a tooth too long for any dog of these parts.",
	"The inn bars its door at the first star. I sat with my back to the hearth and wrote down who looked at the window and who took care not to.\n\nThey salt the sill here. They do it without a word, as one wipes a table.\n\nThe axle: two days more.",
]

var _rig: FpRig
var _book: HeldBook
var _pages: Array[ViewportTexture] = []
var _candle: OmniLight3D


func _build_place() -> HeightField:
	var field: HeightField = HeightField.load_default()
	for ix: int in [-1, 0] as Array[int]:
		for iz: int in [-1, 0] as Array[int]:
			var half: int = roundi(TerrainConsts.WORLD_HALF / TerrainConsts.CHUNK_SIZE)
			var ground: MeshInstance3D = MeshInstance3D.new()
			ground.mesh = load("res://scenes/world/chunks/%s_lod0.res" % TerrainConsts.chunk_name(ix + half, iz + half)) as Mesh
			ground.material_override = load(GROUND) as Material
			ground.position = TerrainConsts.chunk_origin(ix + half, iz + half)
			world_root.add_child(ground)
	for h: Array in HOUSES:
		var house: Node3D = instance_subject("res://scenes/world/poi/%s.tscn" % h[0])
		var x: float = h[1]
		var z: float = h[2]
		var yaw_deg: float = h[3]
		if house != null:
			house.position = Vector3(x, field.height_at(x, z), z)
			house.rotation.y = deg_to_rad(yaw_deg)
	return field


func _build_scene() -> void:
	var field: HeightField = _build_place()
	camera.fov = FIELD_OF_VIEW
	camera.global_position = Vector3(4.0, field.height_at(4.0, 13.0) + 1.62, 13.0)
	camera.rotation = Vector3(deg_to_rad(-7.0), deg_to_rad(12.0), 0.0)
	_rig = FpRig.new()
	camera.add_child(_rig)
	_rig.setup()
	_book = (load(HeldBook.SCENE) as PackedScene).instantiate() as HeldBook
	_book.attach(_rig)
	_book.set_process(false)
	for text: String in SAMPLE:
		_pages.append(_write(text))
	_candle = OmniLight3D.new()
	_candle.light_color = Color(1.0, 0.62, 0.30)
	_candle.omni_range = 5.0
	_candle.omni_attenuation = 1.5
	_candle.light_energy = 0.4
	_candle.position = Vector3(-0.34, 0.13, -0.20)
	_candle.visible = false
	camera.add_child(_candle)


## One page of sample writing: the ink alone, on nothing.
func _write(text: String) -> ViewportTexture:
	var v: SubViewport = SubViewport.new()
	v.size = HeldBook.INK_SIZE
	v.transparent_bg = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	var size_f: Vector2 = Vector2(HeldBook.INK_SIZE)
	var label: Label = Label.new()
	var left_page: bool = _pages.size() % 2 == 0
	var inner: float = HeldBook.MARGIN_INNER * size_f.x
	var outer: float = HeldBook.MARGIN_OUTER * size_f.x
	label.position = Vector2(outer if left_page else inner, HeldBook.MARGIN_TOP * size_f.y)
	label.size = Vector2(size_f.x - inner - outer, size_f.y * (1.0 - HeldBook.MARGIN_TOP - HeldBook.MARGIN_BOTTOM))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	var settings: LabelSettings = LabelSettings.new()
	settings.font = load(FONT_ITALIC) as Font
	settings.font_size = 58
	settings.line_spacing = -2.0
	settings.font_color = INK
	label.label_settings = settings
	v.add_child(label)
	return v.get_texture()


func _step(seconds: float) -> void:
	for i: int in range(roundi(seconds / DT)):
		_book._process(DT)


func _light(at_hour: float, lamp: bool, candle: bool) -> void:
	apply_hour(at_hour)
	_book.set_lamp(lamp)
	_candle.visible = candle


func _open_at(seconds: float) -> void:
	if _book.state != HeldBook.State.AWAY:
		_book.close(true)
		_step(0.4)
	_book.set_page_textures(_pages[0], _pages[1])
	_book.open()
	_book.set_process(false)                              # this tool moves it on, one sixtieth at a time
	_step(seconds)


func _run_shots() -> void:
	var wanted: PackedStringArray = arg("shots", "day").split(",")
	if "day" in wanted:
		_light(10.0, false, false)
		_open_at(2.6)
		await save_shot("journal_day")
	if "night" in wanted:
		_light(23.0, true, false)
		_open_at(2.6)
		await save_shot("journal_night_lantern")
	if "candle" in wanted:
		_light(23.0, false, true)
		_open_at(2.6)
		await save_shot("journal_night_candle")
	if "closed" in wanted:
		_light(10.0, false, false)
		_open_at(0.36)
		await save_shot("journal_closed")
	if "turn" in wanted:
		_light(10.0, false, false)
		_open_at(2.0)
		_book.set_turn_textures(_pages[2], _pages[3])
		_book.turn(1)
		_step(float(arg("at", "0.21")))
		await save_shot("journal_turn")
	if "sheet" in wanted:
		_light(10.0, false, false)
		await _sheet("open", 0.9, 15, func() -> void: _open_at(0.0))
		_step(1.0)
		_book.set_turn_textures(_pages[2], _pages[3])
		await _sheet("turn", 0.55, 15, func() -> void: _book.turn(1))
		_book.set_turn_textures(_pages[0], _pages[1])
		await _sheet("turn_back", 0.55, 10, func() -> void: _book.turn(-1))
		_step(0.5)
		await _sheet("close", 0.6, 10, func() -> void: _book.close())
		_open_at(2.0)
		await _sheet("close_quick", 0.25, 5, func() -> void: _book.close(true))


## Frames of one move, side by side.
func _sheet(move_name: String, length: float, count: int, start: Callable) -> void:
	var columns: int = 5
	var sheet: Image = Image.create_empty(size.x * columns, size.y * ceili(float(count) / float(columns)), false, Image.FORMAT_RGB8)
	start.call()
	var done: int = 0
	for i: int in range(count):
		var to: int = roundi(length / DT * float(i + 1) / float(count + 1))
		_step(float(to - done) * DT)
		done = to
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = viewport.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(i % columns, floori(float(i) / float(columns))) * size)
	_step(float(roundi(length / DT) - done + 1) * DT)
	if sheet.save_png(out_dir.path_join("journal_sheet_%s.png" % move_name)) != OK:
		fail("could not save " + move_name)
	outputs.append("journal_sheet_%s.png" % move_name)
	print("[CAPTURE] sheet %s" % move_name)
