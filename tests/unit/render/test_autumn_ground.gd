extends TestCase
## LORE-5: the frost's hours, the fields under the villagers' field places, and the mask's leaves and frost weight.


func _t() -> AutumnTuning:
	return load(AutumnTuning.PATH) as AutumnTuning


func test_frost_lies_before_a_dry_dawn_only() -> void:
	var t: AutumnTuning = _t()
	for hour: float in [7.0, 9.0, 12.0, 18.0, 22.0, 0.0, 1.0]:
		assert_eq(AutumnFrost.amount(hour, 0.0, 0.0, t), 0.0, str(hour))
	assert_almost(AutumnFrost.amount(5.0, 0.0, 0.0, t), 1.0)
	var rising: float = AutumnFrost.amount(2.75, 0.0, 0.0, t)
	assert_true(rising > 0.0 and rising < 1.0)
	var melting: float = AutumnFrost.amount(6.0, 0.0, 0.0, t)
	assert_true(melting > 0.0 and melting < 1.0)
	assert_eq(AutumnFrost.amount(5.0, 0.5, 0.0, t), 0.0, "wet ground")
	assert_eq(AutumnFrost.amount(5.0, 0.0, 1.0, t), 0.0, "rain or drizzle")


## The include's const arrays: [box, rot] per field.
func _fields() -> Array[Array]:
	var text: String = FileAccess.get_file_as_string("res://shaders/inc/autumn.gdshaderinc")
	var boxes: Array[Vector4] = []
	var rots: Array[Vector2] = []
	var find: RegEx = RegEx.create_from_string("vec4\\(([-0-9.]+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+)\\),?\\n")
	for m: RegExMatch in find.search_all(text.get_slice("AU_FIELD_BOX[AU_FIELDS] = {", 1).get_slice("};", 0) + "\n"):
		boxes.append(Vector4(m.get_string(1).to_float(), m.get_string(2).to_float(), m.get_string(3).to_float(), m.get_string(4).to_float()))
	find = RegEx.create_from_string("vec2\\(([-0-9.]+), ([-0-9.]+)\\),?\\n")
	for m: RegExMatch in find.search_all(text.get_slice("AU_FIELD_ROT[AU_FIELDS] = {", 1).get_slice("};", 0) + "\n"):
		rots.append(Vector2(m.get_string(1).to_float(), m.get_string(2).to_float()))
	var out: Array[Array] = []
	for i: int in range(mini(boxes.size(), rots.size())):
		out.append([boxes[i], rots[i]])
	return out


func _in_field(p: Vector2, f: Array) -> bool:
	var box: Vector4 = f[0]
	var r: Vector2 = f[1]
	var d: Vector2 = p - Vector2(box.x, box.y)
	var local: Vector2 = Vector2(d.x * r.x - d.y * r.y, d.x * r.y + d.y * r.x)
	return absf(local.x) <= box.z and absf(local.y) <= box.w


func test_there_are_fields_and_none_on_the_square_or_the_churchyard() -> void:
	var fields: Array[Array] = _fields()
	assert_true(fields.size() >= 10, str(fields.size()))
	for f: Array in fields:
		for p: Vector2 in [Vector2.ZERO, Vector2(12.0, 0.0), Vector2(-12.0, 0.0), Vector2(0.0, -38.0), Vector2(0.0, 24.0), Vector2(0.0, 150.0)]:
			assert_false(_in_field(p, f), "%s lies on %s" % [f[0], p])


func test_every_field_place_lies_in_a_stubble_field() -> void:
	var fields: Array[Array] = _fields()
	var places: int = 0
	for file: String in DirAccess.get_files_at("res://content/places"):
		var name: String = file.trim_suffix(".remap")
		if not name.begins_with("plc_field_"):
			continue
		places += 1
		var place: PlaceDef = load("res://content/places/" + name) as PlaceDef
		var at: Vector2 = Vector2(place.position.x, place.position.z)
		var lies: bool = false
		for f: Array in fields:
			lies = lies or _in_field(at, f)
		assert_true(lies, "%s at %s lies on no stubble field" % [name, at])
	assert_true(places >= 4, str(places))


func test_the_mask_holds_leaves_under_broad_leaved_trees_and_less_frost_in_shade() -> void:
	var mask: Image = Image.create(GrassField.MASK_SIZE, GrassField.MASK_SIZE, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0.0, 0.0, 0.0, AutumnGround.OPEN_FROST))
	AutumnGround.paint(mask, HeightField.shared())
	var broad: int = 0
	for tree: Array in AutumnGround.trees():
		var name: String = tree[0]
		if not AutumnGround.is_broadleaf(name):
			continue
		broad += 1
		var c: Color = mask.get_pixel(floori(JsonUtil.to_float(tree[1])) + 512, floori(JsonUtil.to_float(tree[2])) + 512)
		assert_true(c.b > 0.8 and c.a < 0.45, "%s: leaves %.2f, frost %.2f" % [name, c.b, c.a])
	assert_true(broad > 4, str(broad))
	assert_eq(mask.get_pixel(20, 20).b, 0.0)
