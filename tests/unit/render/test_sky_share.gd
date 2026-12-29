extends TestCase
## The village's baked share of the sky's light (SkyShare, tools/forge/sky): the node writes the shaders' globals while it
## stands, and the grid says that a field sees the sky and the ground under a market stall does not.

const SETTINGS: String = "res://tools/forge/sky/village.json"
const SHADER: String = "res://shaders/inc/sky_share.gdshaderinc"
const DIRECTIONS: int = 6
const UP_SLAB: int = 2                       # of +x -x +y -y +z -z
const OUT_M: float = 0.7                     # the shader looks this far out of a surface
## Three of the market stands of tools/world/author_village.gd, from the centre of poi_square: each has a cloth roof overhead.
const STALLS: Array[Vector2] = [Vector2(-9.5, -7.0), Vector2(9.0, -8.0), Vector2(-12.0, 1.8)]
## From poi_gate: thirty metres along the valley floor inside the gate, where no house of pois.json stands within thirty.
const FIELD_FROM_GATE: Vector2 = Vector2(-30.0, -8.0)
const ABOVE_ROOFS_M: float = 15.0
const STORED_BYTES_TAG: int = 31             # a PackedByteArray in a binary resource

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _def() -> SkyShareDef:
	return load(SkyShare.PATH) as SkyShareDef


func _settings() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))


func _poi(id: String) -> Vector2:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlaceLoader.POIS_PATH))
	for poi: Dictionary in JsonUtil.get_array(data, "pois"):
		if JsonUtil.get_string(poi, "id") == id:
			return Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	fail("no %s in pois.json" % id)
	return Vector2.ZERO


## The bytes of a compressed binary resource, unpacked.
func _unpacked(path: String) -> PackedByteArray:
	var packed: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var out: PackedByteArray = PackedByteArray()
	if packed.size() < 16 or packed.slice(0, 4).get_string_from_ascii() != "RSCC":
		return out
	var mode: FileAccess.CompressionMode = packed.decode_u32(4) as FileAccess.CompressionMode
	var block: int = packed.decode_u32(8)
	var total: int = packed.decode_u32(12)
	@warning_ignore("integer_division")
	var blocks: int = total / block + 1
	var at: int = 16 + blocks * 4
	for i: int in blocks:
		var length: int = packed.decode_u32(16 + i * 4)
		var holds: int = mini(block, total - out.size())
		if holds > 0:
			out.append_array(packed.slice(at, at + length).decompress(holds, mode))
		at += length
	return out


## The grid's slices along z, read out of the texture's file: the headless renderer keeps no 3D textures, so that
## ImageTexture3D.get_data() gives nothing here. A texture that was saved empty has no slices.
func _slices(bytes: int) -> Array[PackedByteArray]:
	var file: PackedByteArray = _unpacked(_def().share.resource_path)
	var out: Array[PackedByteArray] = []
	var at: int = file.find(STORED_BYTES_TAG)
	while at >= 0 and at + 8 + bytes <= file.size():
		if file.decode_u32(at) == STORED_BYTES_TAG and file.decode_u32(at + 4) == bytes:
			out.append(file.slice(at + 8, at + 8 + bytes))
			at += 7 + bytes
		at = file.find(STORED_BYTES_TAG, at + 1)
	return out


## The share that a surface facing up gets, `above` metres over the ground at world `at`, between the cells as the
## shader reads it (before the gain).
func _from_above(slices: Array[PackedByteArray], at: Vector2, above: float) -> float:
	var def: SkyShareDef = _def()
	var ground: Image = def.ground.get_image()
	var width: int = def.share.get_width()
	@warning_ignore("integer_division")
	var levels: int = def.share.get_height() / DIRECTIONS
	var uv: Vector2 = (at - def.box.position) / def.box.size
	var x: float = uv.x * (width - 1)
	var z: float = uv.y * (def.share.get_depth() - 1)
	var i: int = clampi(floori(x), 0, width - 2)
	var j: int = clampi(floori(z), 0, def.share.get_depth() - 2)
	var low: float = _settings()["low_m"]
	var h: float = maxf(above, 0.0)          # the shader's height is that over the ground texture, which lies under `at`
	var k: float = minf(log(1.0 + h / low) / log(1.0 + def.top_m / low), 1.0) * (levels - 1)
	var l: int = clampi(floori(k), 0, levels - 2)
	assert_almost(ground.get_pixel(roundi(x), roundi(z)).r, HeightField.shared().height_at(
			def.box.position.x + roundi(x) * def.box.size.x / (width - 1),
			def.box.position.y + roundi(z) * def.box.size.y / (def.share.get_depth() - 1)), 0.25, "the ground under %s" % at)
	var sum: float = 0.0
	for dz: int in 2:
		for dl: int in 2:
			for dx: int in 2:
				var weight: float = absf(1.0 - dx - (x - i)) * absf(1.0 - dl - (k - l)) * absf(1.0 - dz - (z - j))
				sum += weight * slices[j + dz][(UP_SLAB * levels + l + dl) * width + i + dx] / 255.0
	return sum


func test_the_bake_and_the_numbers_agree() -> void:
	var def: SkyShareDef = _def()
	assert_not_null(def, SkyShare.PATH)
	var settings: Dictionary = _settings()
	var cells: Array = settings["cells"]
	var across: int = cells[0]
	var levels: int = cells[1]
	var along: int = cells[2]
	assert_eq(def.share.get_format(), Image.FORMAT_R8)
	assert_eq(def.share.get_width(), across)
	assert_eq(def.share.get_height(), levels * DIRECTIONS)
	assert_eq(def.share.get_depth(), along)
	var ground: Image = def.ground.get_image()
	assert_not_null(ground, "the ground was saved empty")
	assert_eq(ground.get_format(), Image.FORMAT_RF)
	assert_eq(ground.get_size(), Vector2i(across, along))
	var edges: Array = settings["box"]
	var left: float = edges[0]
	var back: float = edges[1]
	var width: float = edges[2]
	var depth: float = edges[3]
	assert_eq(def.box, Rect2(left, back, width, depth))
	var top: float = settings["top_m"]
	var strength: float = settings["strength"]
	var gain: float = settings["gain"]
	var low: float = settings["low_m"]
	assert_almost(def.top_m, top)
	assert_almost(def.strength, strength)
	assert_almost(def.gain, gain)
	assert_true(FileAccess.get_file_as_string(SHADER).contains("SKY_LOW = %.1f;" % low), "the shader's heights are the bake's")


func test_the_globals_are_written_while_it_stands() -> void:
	var sky: SkyShare = SkyShare.new()
	_nodes.append(sky)
	(Engine.get_main_loop() as SceneTree).root.add_child(sky)
	var def: SkyShareDef = _def()
	assert_eq(SkyShare.written[&"g_sky_box"], Vector4(def.box.position.x, def.box.position.y, def.box.size.x, def.box.size.y))
	assert_eq(SkyShare.written[&"g_sky_share"], def.share.get_rid())
	assert_eq(SkyShare.written[&"g_sky_ground"], def.ground.get_rid())
	assert_eq(SkyShare.written[&"g_sky_mix"], Vector3(def.strength, def.gain, def.top_m))
	sky.free()
	assert_eq(SkyShare.written[&"g_sky_box"], Vector4.ZERO, "gone with the village")


func test_stalls_shade_and_the_field_does_not() -> void:
	var def: SkyShareDef = _def()
	var bytes: int = def.share.get_width() * def.share.get_height()
	var slices: Array[PackedByteArray] = _slices(bytes)
	assert_eq(slices.size(), def.share.get_depth(), "the grid was saved empty, or not as this test reads it")
	if slices.size() != def.share.get_depth():
		return
	var open: float = _from_above(slices, _poi("poi_gate") + FIELD_FROM_GATE, OUT_M)
	assert_true(open > 0.85, "open ground: %f" % open)
	for stall: Vector2 in STALLS:
		var under: float = _from_above(slices, _poi("poi_square") + stall, OUT_M)
		assert_true(under < 0.5 and open - under > 0.4, "under the stall at %s: %f, in the field %f" % [stall, under, open])
	var high: float = _from_above(slices, _poi("poi_square"), ABOVE_ROOFS_M)
	assert_true(high > 0.95, "far above the roofs: %f" % high)
