extends TestCase
## P3-V: a mesh can carry surfaces of two viewmodel shaders, and both read the same per-instance values: vm_params has one explicit slot, declared once, in the
## include every viewmodel shader takes it from.

const INCLUDE: String = "res://shaders/inc/viewmodel.gdshaderinc"


func _sources(dir: String, out: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gdshader") or file.ends_with(".gdshaderinc"):
			out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		_sources(dir.path_join(sub), out)


func test_every_viewmodel_shader_reads_vm_params_from_one_slot() -> void:
	var files: Array[String] = []
	_sources("res://shaders", files)
	var declared: Array[String] = []
	var users: int = 0
	for path: String in files:
		var source: String = FileAccess.get_file_as_string(path)
		for line: String in source.split("\n"):
			if line.strip_edges().begins_with("instance uniform") and line.contains(" vm_params"):
				declared.append(path)
				assert_true(line.contains("instance_index("), "%s declares vm_params with an explicit slot" % path)
		if path.ends_with(".gdshader") and source.contains("vm_params"):
			users += 1
			assert_true(source.contains("#include \"%s\"" % INCLUDE), "%s takes vm_params from the include" % path)
	assert_eq(declared, [INCLUDE] as Array[String], "vm_params is declared once, in the include")
	assert_true(users >= 3, "master_world, master_skin and viewmodel_cord draw the viewmodel (%d)" % users)
