extends TestCase
## P3-V: a mesh can carry surfaces of two shaders (the bow's arrow: the cord shader and master_world), and they read one set of per-instance values by slot.
## A slot goes by the order in which the instance uniforms are declared, includes expanded where they stand, so every name two viewmodel shaders share has to
## be declared at the same place in both.

const SHADERS: Array[String] = ["res://shaders/master_world.gdshader", "res://shaders/master_skin.gdshader", "res://shaders/viewmodel_cord.gdshader"]


## The names of the instance uniforms of `path` in declaration order (their slots).
func _slots(path: String, out: Array[String]) -> void:
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var text: String = line.strip_edges()
		if text.begins_with("#include"):
			_slots(text.get_slice("\"", 1), out)
		elif text.begins_with("instance uniform"):
			assert_false(text.contains("instance_index"), "%s: no explicit slot, it moves the others: %s" % [path, text])
			var words: PackedStringArray = text.get_slice("=", 0).get_slice(":", 0).strip_edges().trim_suffix(";").split(" ", false)
			out.append(words[words.size() - 1])


func test_every_shared_instance_uniform_sits_in_one_slot() -> void:
	var seen: Dictionary[String, int] = {}
	var where: Dictionary[String, String] = {}
	for path: String in SHADERS:
		var names: Array[String] = []
		_slots(path, names)
		assert_true(names.has("vm_params"), "%s draws the viewmodel" % path)
		for slot: int in range(names.size()):
			if seen.has(names[slot]):
				assert_eq(slot, seen[names[slot]], "%s: %s sits where it does in %s" % [path, names[slot], where[names[slot]]])
			else:
				seen[names[slot]] = slot
				where[names[slot]] = path


func test_the_cord_shader_puts_nothing_of_its_own_in_a_slot() -> void:
	var world: Array[String] = []
	var cord: Array[String] = []
	_slots(SHADERS[0], world)
	_slots(SHADERS[2], cord)
	assert_eq(cord, world.slice(0, cord.size()) as Array[String], "the cord's slots are the first of master_world's")
