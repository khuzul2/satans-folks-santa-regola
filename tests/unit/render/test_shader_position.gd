extends TestCase
## VIS-10: a write to POSITION anywhere in a spatial shader, even in an untaken branch, makes Godot 4.7 define OVERRIDE_POSITION, which
## throws away the dual-paraboloid warp of the omni shadow passes: every lamp shadow of that surface lands in the wrong place or nowhere.
## World and character shaders move clip space through PROJECTION_MATRIX instead (shaders/inc/viewmodel_projection.gdshaderinc).

## Shaders that may write POSITION, each with the reason (nothing that casts a lamp shadow).
const ALLOWED: Dictionary[String, String] = {
	"res://content/actors/ambush_darkness.gdshader": "full-screen veil: unshaded quad in clip space, casts no shadow",
}
const ROOTS: Array[String] = ["res://shaders", "res://src", "res://scenes", "res://assets", "res://content", "res://tools"]
## An assignment to POSITION or a component of it (not VERTEX_POSITION, not `==`).
const WRITE: String = "(?<![A-Za-z0-9_.])POSITION(\\s*\\.\\s*[xyzwrgba]+)?\\s*[-+*/]?=(?!=)"


func test_no_shader_writes_position() -> void:
	var re: RegEx = RegEx.create_from_string(WRITE)
	var files: Array[String] = []
	for root: String in ROOTS:
		_collect(root, files)
	assert_true(files.size() >= 5, "shader files found")
	for path: String in files:
		if ALLOWED.has(path):
			continue
		assert_true(re.search(_code(FileAccess.get_file_as_string(path))) == null, path + " does not write POSITION")


func test_the_pattern_sees_writes() -> void:
	var re: RegEx = RegEx.create_from_string(WRITE)
	for bad: String in ["POSITION = a * b;", "\tPOSITION.z=0.0;", "POSITION *= 2.0;"]:
		assert_true(re.search(_code(bad)) != null, "caught: " + bad)
	for ok: String in ["if (POSITION.x == 0.0) {", "VERTEX_POSITION = v;", "// POSITION = old;", "/* POSITION = old; */", "v = POSITION;"]:
		assert_true(re.search(_code(ok)) == null, "not a write: " + ok)


static func _code(text: String) -> String:
	var comments: RegEx = RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
	return comments.sub(text, " ", true)


static func _collect(dir_path: String, into: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), into)
	for file: String in dir.get_files():
		# the capture tools write shaders inside their scripts
		var inline: bool = file.ends_with(".gd") and dir_path.begins_with("res://tools") and FileAccess.get_file_as_string(dir_path.path_join(file)).contains("shader_type ")
		if file.ends_with(".gdshader") or file.ends_with(".gdshaderinc") or inline:
			into.append(dir_path.path_join(file))
