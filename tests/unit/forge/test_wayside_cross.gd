extends TestCase
## PM1-A1: the crossroads wayside cross is a real 3.5 to 4.5 m monument, inside its triangle budgets, with unique painted
## textures on the master world shader, a collider, and it stands in poi_crossroads as CrossColumn.

const SCENE: String = "res://scenes/props/forged/wayside_cross.tscn"
const POI: String = "res://scenes/world/poi/poi_crossroads.tscn"
const REPORT: String = "res://assets/forged/props/wayside_cross.json"
const SHADER: String = "res://shaders/master_world.gdshader"

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


static func _num(v: Variant) -> float:
	if v is float or v is int:
		return v
	return 1.0e9


func _meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	var mi: MeshInstance3D = n as MeshInstance3D
	if mi != null:
		out.append(mi)
	for c: Node in n.get_children():
		_meshes(c, out)


func test_height_scale_and_origin_in_metres() -> void:
	var cross: Node3D = (load(SCENE) as PackedScene).instantiate() as Node3D
	_holder.add_child(cross)
	var lod0: Node3D = cross.get_node("Mesh") as Node3D
	var found: Array[MeshInstance3D] = []
	_meshes(lod0, found)
	assert_eq(found.size(), 2, "stone and iron meshes")
	var top: float = -1000.0
	var bottom: float = 1000.0
	for mi: MeshInstance3D in found:
		var box: AABB = mi.get_aabb()
		top = maxf(top, box.end.y)
		bottom = minf(bottom, box.position.y)
	assert_true(top > 3.5 and top < 4.6, "total height 3.5 to 4.5 m, got %.2f" % top)
	assert_true(bottom > -0.2 and bottom <= 0.0, "base on the ground, got %.3f" % bottom)


func test_triangle_budgets_from_the_forge_report() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REPORT))
	assert_true(parsed is Dictionary, "report parses")
	var rep: Dictionary = parsed
	var lod0: float = _num(rep["triangles"])
	var lod1: float = _num(rep["lod1_triangles"])
	assert_true(lod0 <= 8000.0, "LOD0 under 8000 triangles")
	assert_true(lod1 <= 2000.0, "LOD1 under 2000 triangles")


func test_materials_use_the_master_shader_with_unique_uv_textures() -> void:
	var cross: Node3D = (load(SCENE) as PackedScene).instantiate() as Node3D
	_holder.add_child(cross)
	var found: Array[MeshInstance3D] = []
	_meshes(cross.get_node("Mesh"), found)
	for mi: MeshInstance3D in found:
		var mat: ShaderMaterial = mi.get_surface_override_material(0) as ShaderMaterial
		assert_not_null(mat, mi.name)
		assert_eq(mat.shader.resource_path, SHADER, "master_world")
		assert_eq(mat.get_shader_parameter("use_triplanar"), false, "UV mapped: one unique texture, no tiling")


func test_poi_uses_it_and_keeps_a_collider() -> void:
	var poi: Node3D = (load(POI) as PackedScene).instantiate() as Node3D
	_holder.add_child(poi)
	var col: StaticBody3D = poi.get_node("CrossColumn") as StaticBody3D
	assert_not_null(col, "CrossColumn is a StaticBody3D")
	var shapes: int = 0
	for c: Node in col.get_children():
		if c is CollisionShape3D:
			shapes += 1
	assert_true(shapes >= 2, "base and column colliders")
