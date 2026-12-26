extends TestCase
## Exact cuts on a detailed body: the lighter sibling of its glb is what is wounded and cut.

const DETAILED: String = "res://assets/forged/characters/en_villager_film/en_villager_film.glb"
const LIGHT: String = "res://assets/forged/characters/en_villager_film/en_villager_film_light.glb"
const PLAIN: String = "res://assets/forged/characters/en_villager/en_villager.glb"

var _roots: Array[Node] = []


func after_each() -> void:
	for root: Node in _roots:
		root.free()
	_roots.clear()


func _body(path: String) -> MeshInstance3D:
	var root: Node = (load(path) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	_roots.append(root)
	return root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _corners(mesh: Mesh) -> int:
	return (mesh as ArrayMesh).surface_get_array_index_len(0)


func test_light_sibling_is_used_and_made_once() -> void:
	var body: MeshInstance3D = _body(DETAILED)
	var mesh: ArrayMesh = ExactBody.cut_mesh(body)
	assert_eq(_corners(mesh), _corners(_body(LIGHT).mesh), "the light body's triangles")
	assert_eq(mesh.surface_get_material(0), body.mesh.surface_get_material(0), "the detailed body's material")
	assert_eq(ExactBody.cut_mesh(body), mesh, "made once")


func test_body_without_a_light_sibling_keeps_its_own() -> void:
	var body: MeshInstance3D = _body(PLAIN)
	assert_eq(ExactBody.cut_mesh(body), MeshSlicer.with_rest(body.mesh))


func test_cut_on_the_light_body_is_clean() -> void:
	var body: MeshInstance3D = _body(DETAILED)
	var skeleton: Skeleton3D = body.get_parent() as Skeleton3D
	var mesh: ArrayMesh = ExactBody.cut_mesh(body)
	var map: SegmentMap = SegmentMap.for_mesh(mesh, body.skin)
	var ends: PackedVector3Array = ExactBody.bone_line(skeleton, DismemberRules.ARM_UP_L)
	var contact: Vector3 = ends[0].lerp(ends[1], 0.5)
	var cut: MeshSlicer.Cut = ExactBody.plan_cut(skeleton, ExactBody.pose_of(skeleton, map),
			Plane((ends[1] - ends[0]).normalized(), contact), DismemberRules.ARM_UP_L, contact, 0)
	var result: MeshSlicer.Result = MeshSlicer.slice_squaring(MeshSlicer.read(mesh), cut)
	assert_true(result.ok, "cut")
	assert_true(result.clean, "clean, gap %.3f" % result.max_gap)
