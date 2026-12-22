extends TestCase
## VIS-10: the instance uniforms of every shader on one GeometryInstance3D share numbered slots (instance_index, else the
## order of declaration). Two names in one slot feed each other: night_level on a building's Glow mesh read as blood_amount
## on its lantern iron. On every scene's meshes, one slot holds one name and one name sits in one slot.

const ROOT: String = "res://scenes"


func test_no_mesh_has_two_shaders_fighting_over_an_instance_slot() -> void:
	var files: Array[String] = []
	_collect(ROOT, files)
	assert_true(files.size() >= 20, "scenes found")
	var cache: Dictionary[Shader, Dictionary] = {}
	var mixed: int = 0
	var clashes: Dictionary[String, bool] = {}
	for path: String in files:
		var root: Node = (load(path) as PackedScene).instantiate()
		var nodes: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
		nodes.append(root)
		for node: Node in nodes:
			var shaders: Array[Shader] = _shaders(node)
			if shaders.size() < 2:
				continue
			mixed += 1
			for clash: String in _clashes(shaders, cache):
				clashes["%s %s: %s" % [path.get_file(), node.name, clash]] = true
		root.free()
	assert_true(mixed > 0, "meshes with more than one shader were looked at")
	assert_true(clashes.is_empty(), "no instance slot clashes: " + "; ".join(PackedStringArray(clashes.keys())))


func test_the_slots_are_read_from_the_shaders() -> void:
	var slots: Dictionary[String, int] = _slots_of("instance uniform float a;\n// instance uniform float no;\n"
			+ "instance uniform vec2 b : hint_range(0.0, 1.0), instance_index(7) = vec2(0.0);\ninstance uniform int c = 0;")
	assert_eq(slots, {"a": 0, "b": 7, "c": 1} as Dictionary[String, int], "declaration order, or instance_index (which the order does not count)")
	var world: Dictionary[String, int] = _slots_of(_source((load("res://shaders/master_world.gdshader") as Shader).code))
	var glow: Dictionary[String, int] = _slots_of(_source((load("res://scenes/world/buildings/glow.gdshader") as Shader).code))
	assert_true(world.has("blood_amount") and world.has("ground_y"), "includes are followed")
	assert_true(glow.has("night_level"), "the pane uniform is seen")


static func _clashes(shaders: Array[Shader], cache: Dictionary[Shader, Dictionary]) -> Array[String]:
	var out: Array[String] = []
	var by_slot: Dictionary[int, String] = {}
	var by_name: Dictionary[String, int] = {}
	for shader: Shader in shaders:
		if not cache.has(shader):
			cache[shader] = _slots_of(_source(shader.code))
		var slots: Dictionary = cache[shader]
		for name_in: String in slots:
			var slot: int = slots[name_in]
			if by_slot.get(slot, name_in) != name_in:
				out.append("slot %d is %s and %s" % [slot, by_slot[slot], name_in])
			if by_name.get(name_in, slot) != slot:
				out.append("%s is in slots %d and %d" % [name_in, by_name[name_in], slot])
			by_slot[slot] = name_in
			by_name[name_in] = slot
	return out


## Every shader drawn by the node: its surface, override and overlay materials and their next passes.
static func _shaders(node: Node) -> Array[Shader]:
	var materials: Array[Material] = []
	var geometry: GeometryInstance3D = node as GeometryInstance3D
	if geometry == null:
		return [] as Array[Shader]
	materials.append(geometry.material_override)
	materials.append(geometry.material_overlay)
	var mi: MeshInstance3D = geometry as MeshInstance3D
	if mi != null and mi.mesh != null:
		for i: int in range(mi.mesh.get_surface_count()):
			materials.append(mi.get_active_material(i))
	var out: Array[Shader] = []
	for material: Material in materials:
		var pass_in: Material = material
		while pass_in != null:
			var shaded: ShaderMaterial = pass_in as ShaderMaterial
			if shaded != null and shaded.shader != null and not out.has(shaded.shader):
				out.append(shaded.shader)
			pass_in = pass_in.next_pass
	return out


## The code with its includes written out, in order. Comments stay: the paths hold "//", and _slots_of strips them.
static func _source(code: String) -> String:
	var include: RegEx = RegEx.create_from_string("(?m)^[ \\t]*#include[ \\t]+\"([^\"]+)\"")
	var text: String = code
	var found: RegExMatch = include.search(text)
	while found != null:
		var part: String = FileAccess.get_file_as_string(found.get_string(1))
		text = text.substr(0, found.get_start()) + part + text.substr(found.get_end())
		found = include.search(text)
	return text


## As the engine numbers them: a uniform with instance_index sits there, the others count up from 0 among themselves.
static func _slots_of(code: String) -> Dictionary[String, int]:
	var comments: RegEx = RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
	var uniform: RegEx = RegEx.create_from_string("\\binstance\\s+uniform\\s+\\w+\\s+(\\w+)([^;]*);")
	var explicit: RegEx = RegEx.create_from_string("instance_index\\s*\\(\\s*(\\d+)\\s*\\)")
	var out: Dictionary[String, int] = {}
	var next: int = 0
	for found: RegExMatch in uniform.search_all(comments.sub(code, " ", true)):
		var index: RegExMatch = explicit.search(found.get_string(2))
		var slot: int = next if index == null else index.get_string(1).to_int()
		if index == null:
			next += 1
		out[found.get_string(1)] = slot
	return out


static func _collect(dir_path: String, into: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), into)
	for file: String in dir.get_files():
		if file.ends_with(".tscn"):
			into.append(dir_path.path_join(file))
