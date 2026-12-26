extends TestCase
## LORE-1: the five named stones of the valley (tools/forge/forge_named_stones.py): they are there, they wear their own pale
## granite, their moss keeps to the north, their foot goes into the earth, and the convex pieces in their reports hold the whole stone.

const DIR: String = "res://assets/forged/props/named_stones/"
const IDS: Array[String] = ["stone_zampa_da_gal", "stone_schena_da_mul", "stone_calcarot", "stone_manarot", "stone_pontirol"]
const ROCK: String = "res://assets/forged/materials/mat_tonalite.tres"
const SLOPES: String = "res://assets/forged/materials/mat_rock.tres"
const MOSS: String = "res://assets/forged/materials/mat_stone_moss.tres"
const PLACES: String = "res://content_src/world/named_stones.json"
const FOOT_M: float = 0.6
## Under this occlusion the ground shader draws ink into a crevice (ink_crevice in master_world.gdshader): on this pale rock a net of
## black cracks.
const INK_AO: float = 0.75
## The collision may stand this far inside the surface at the worst place (metres).
const SOLID_GAP_M: float = 0.08


func _mesh(id: String) -> Mesh:
	var root: Node = (load(DIR + id + ".glb") as PackedScene).instantiate()
	var found: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		found.append(root)
	assert_eq(found.size(), 1, id + " is one mesh")
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh
	root.free()
	return mesh


func _report(id: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + id + ".json"))
	return data


func _surface(mesh: Mesh, material: String) -> int:
	for s: int in range(mesh.get_surface_count()):
		if mesh.surface_get_material(s) != null and mesh.surface_get_material(s).resource_path == material:
			return s
	return -1


## The points of the convex pieces, as the game code reads them for its ConvexPolygonShape3D.
func _solids(id: String) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var pieces: Array = _report(id)["solids"]
	for piece: Array in pieces:
		var points: PackedVector3Array = PackedVector3Array()
		for p: Array in piece:
			var x: float = p[0]
			var y: float = p[1]
			var z: float = p[2]
			points.append(Vector3(x, y, z))
		out.append(points)
	return out


func test_each_stone_has_its_size_and_its_foot() -> void:
	for id: String in IDS:
		var mesh: Mesh = _mesh(id)
		var box: AABB = mesh.get_aabb()
		assert_true(box.position.y <= -FOOT_M, "%s goes %.2f m into the earth" % [id, -box.position.y])
		var tall: float = box.end.y
		assert_true(tall > 1.7 and tall < 3.7, "%s stands %.2f m high" % [id, tall])
		var triangles: int = 0
		for s: int in range(mesh.get_surface_count()):
			var index: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			@warning_ignore("integer_division")
			triangles += index.size() / 3
		assert_true(triangles >= 6000 and triangles <= 9000, "%s has %d triangles" % [id, triangles])
	assert_almost(_mesh("stone_pontirol").get_aabb().end.y, 2.7, 0.15, "Pontirol is a little taller than a man")


func test_each_stone_wears_its_own_pale_rock_and_its_moss() -> void:
	for id: String in IDS:
		var mesh: Mesh = _mesh(id)
		assert_eq(mesh.get_surface_count(), 2, id + " has a side of rock and a side of moss")
		assert_true(_surface(mesh, ROCK) >= 0, id + " wears mat_tonalite")
		assert_true(_surface(mesh, MOSS) >= 0, id + " wears mat_stone_moss")


## A walker must find them: their rock is much paler than that of the slopes, and no crevice of it is inked black.
func test_the_pale_rock_is_pale_and_has_no_ink() -> void:
	var pale: ShaderMaterial = load(ROCK) as ShaderMaterial
	var slopes: ShaderMaterial = load(SLOPES) as ShaderMaterial
	var mine: float = _value(pale)
	var theirs: float = _value(slopes)
	assert_true(mine > theirs * 2.0, "value %.3f against %.3f on the slopes" % [mine, theirs])
	assert_true(mine < 0.45, "dull stone, not white, got %.3f" % mine)
	for path: String in [ROCK, MOSS] as Array[String]:
		var by_night: float = (load(path) as ShaderMaterial).get_shader_parameter(&"night_value")
		assert_true(mine * by_night < 0.1, "%s: under the moon it is no lamp, value %.3f" % [path.get_file(), mine * by_night])
	var lowest: float = 1.0
	var ao: Image = _image(pale, &"ao_tex")
	for y: int in range(0, ao.get_height(), 4):
		for x: int in range(0, ao.get_width(), 4):
			lowest = minf(lowest, ao.get_pixel(x, y).r)
	assert_true(lowest > INK_AO, "the deepest hollow has occlusion %.2f" % lowest)


static func _image(material: ShaderMaterial, map: StringName) -> Image:
	var texture: Texture2D = material.get_shader_parameter(map)
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


## How bright a material is as drawn, before light: the mean of its texture times tint and gain (linear).
static func _value(material: ShaderMaterial) -> float:
	var image: Image = _image(material, &"albedo_tex")
	var tint_value: Variant = material.get_shader_parameter(&"tint")
	var gain_value: Variant = material.get_shader_parameter(&"value_gain")
	var tint: Color = tint_value if tint_value is Color else Color.WHITE
	var gain: float = gain_value if gain_value is float else 1.0
	var sum: float = 0.0
	var count: int = 0
	for y: int in range(0, image.get_height(), 16):
		for x: int in range(0, image.get_width(), 16):
			var c: Color = image.get_pixel(x, y).srgb_to_linear() * tint.srgb_to_linear()
			sum += c.get_luminance()
			count += 1
	return gain * sum / float(count)


## North in the valley: the four that never move are forged for the way they stand; Pontirol, who has four places, for a north of his
## own, and at none of them his moss looks elsewhere.
func test_moss_grows_on_the_north_side_only() -> void:
	for id: String in IDS:
		var mesh: Mesh = _mesh(id)
		var arrays: Array = mesh.surface_get_arrays(_surface(mesh, MOSS))
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var yaws: PackedFloat32Array = _yaws(id)
		var to_valley: Basis = Basis(Vector3.UP, deg_to_rad(yaws[0])) if yaws.size() == 1 else Basis.IDENTITY
		var whole: float = 0.0
		var south: float = 0.0
		var sum: Vector3 = Vector3.ZERO
		for i: int in range(0, index.size(), 3):
			# Godot winds its triangles with the clock
			var n: Vector3 = to_valley * (v[index[i + 2]] - v[index[i]]).cross(v[index[i + 1]] - v[index[i]]) * 0.5
			sum += n
			whole += n.length()
			if n.normalized().z > 0.35:
				south += n.length()
		assert_true(sum.normalized().z < -0.6, "%s: the moss looks north, %s" % [id, sum.normalized()])
		assert_true(south < whole * 0.04, "%s: %.0f%% of the moss looks south" % [id, 100.0 * south / whole])
		if yaws.size() > 1:
			for yaw: float in yaws:
				var way: Vector3 = Basis(Vector3.UP, deg_to_rad(yaw)) * sum.normalized()
				assert_true(way.z < -0.5, "%s turned by %.0f degrees: the moss looks north, %s" % [id, yaw, way])


static func _yaws(id: String) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
	for entry: Variant in JsonUtil.get_array(root, "stones"):
		var stone: Dictionary = entry
		if JsonUtil.get_string(stone, "id") == id:
			for p: Variant in JsonUtil.get_array(stone, "places"):
				var place: Dictionary = p
				out.append(JsonUtil.get_float(place, "yaw"))
	return out


func test_the_solids_hold_the_whole_stone() -> void:
	var ways: PackedVector3Array = PackedVector3Array()
	for k: int in range(160):
		var y: float = 1.0 - 2.0 * (float(k) + 0.5) / 160.0
		ways.append(Vector3(cos(2.4 * float(k)) * sqrt(1.0 - y * y), y, sin(2.4 * float(k)) * sqrt(1.0 - y * y)))
	for id: String in IDS:
		var pieces: Array[PackedVector3Array] = _solids(id)
		assert_true(pieces.size() >= 2 and pieces.size() <= 5, "%s has %d pieces" % [id, pieces.size()])
		var points: int = 0
		var lowest: float = 0.0
		var reach: Array[PackedFloat32Array] = []
		for piece: PackedVector3Array in pieces:
			points += piece.size()
			var far: PackedFloat32Array = PackedFloat32Array()
			for p: Vector3 in piece:
				lowest = minf(lowest, p.y)
			for way: Vector3 in ways:
				var most: float = -INF
				for p: Vector3 in piece:
					most = maxf(most, p.dot(way))
				far.append(most)
			reach.append(far)
		assert_true(points < 200, "%s has %d points" % [id, points])
		assert_true(lowest <= -FOOT_M, "%s: the solids go %.2f m into the earth" % [id, -lowest])
		var worst: float = 0.0
		for p: Vector3 in _body_points(id):
			var out: float = INF
			for far: PackedFloat32Array in reach:
				var beyond: float = -INF
				for k: int in range(ways.size()):
					beyond = maxf(beyond, p.dot(ways[k]) - far[k])
				out = minf(out, beyond)
			worst = maxf(worst, out)
		assert_true(worst < SOLID_GAP_M, "%s sticks out of its solids by %.3f m" % [id, worst])


## Every twelfth point of the stone itself: what is higher than the loose pieces of rock round its foot.
func _body_points(id: String) -> PackedVector3Array:
	var mesh: Mesh = _mesh(id)
	var out: PackedVector3Array = PackedVector3Array()
	for s: int in range(mesh.get_surface_count()):
		var v: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i: int in range(0, v.size(), 12):
			if v[i].y > 0.45:
				out.append(v[i])
	return out
