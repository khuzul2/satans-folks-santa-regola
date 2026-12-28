extends TestCase
## P3-157: the shrubs that stand in place of the kit's bushes (tools/forge/build_bushes.py).

const CELLS: String = "res://content_src/world/out/vegetation.json"
const MOST_TRIANGLES: int = 2600


func _models() -> Array[String]:
	var out: Array[String] = GrassField.BUSHES.duplicate()
	for path: String in GrassField.BARE_BUSHES:
		if not out.has(path):
			out.append(path)
	return out


func test_every_shrub_is_light_and_stands_in_the_ground() -> void:
	for path: String in _models():
		var mesh: Mesh = GrassField.model_mesh(path)
		assert_not_null(mesh, path)
		if mesh == null:
			continue
		assert_eq(mesh.get_surface_count(), 1, "one draw call: " + path)
		var index: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		assert_true(index.size() / 3 <= MOST_TRIANGLES, "%s has %d triangles" % [path, index.size() / 3])
		var box: AABB = mesh.get_aabb()
		assert_true(box.position.y < -0.05, "its stems reach into the ground: " + path)
		assert_true(box.end.y > 0.6 and box.end.y < 1.7, "%s is %.2f m tall" % [path, box.end.y])
		assert_true(maxf(box.size.x, box.size.z) < 3.4, "%s is %.2f m wide" % [path, maxf(box.size.x, box.size.z)])


## Faces that run the other way are still drawn, but the engine turns their light over (see the ivy).
func test_the_leaves_look_out_of_the_shrub() -> void:
	for path: String in _models():
		var a: Array = GrassField.model_mesh(path).surface_get_arrays(0)
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var out: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var turned: int = 0
		for i: int in range(0, index.size(), 3):
			var face: Vector3 = (at[index[i + 2]] - at[index[i]]).cross(at[index[i + 1]] - at[index[i]])
			turned += int(face.dot(out[index[i]] + out[index[i + 1]] + out[index[i + 2]]) < 0.0)
		assert_true(turned * 3 < index.size() / 10, "%s: %d of %d faces look inwards" % [path, turned, index.size() / 3])


func test_neighbouring_cells_have_different_shrubs() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CELLS))
	var count: Dictionary[String, int] = {}
	for v: Variant in JsonUtil.get_array(data, "cells"):
		var cell: Dictionary = v
		var path: String = GrassField.bush_model("c_%d_%dbush-common" % [JsonUtil.get_int(cell, "cx"), JsonUtil.get_int(cell, "cz")], false)
		count[path] = count.get(path, 0) + 1
	assert_eq(count.size(), GrassField.BUSHES.size(), "every kind stands somewhere")
	for path: String in count:
		assert_true(count[path] * 3 > JsonUtil.get_array(data, "cells").size() / GrassField.BUSHES.size(), "%s in %d cells" % [path, count[path]])


func test_the_picture_does_not_shimmer_from_afar() -> void:
	var picture: Texture2D = load(GrassField.BUSH_TEXTURE_PATH) as Texture2D
	assert_true(picture.get_image().has_mipmaps(), "it has smaller levels")
