extends TestCase
## A detailed body shows its light sibling when the camera is far, and is left alone once it is wounded or cut.

const DETAILED: String = "res://assets/forged/characters/en_villager_film/en_villager_film.glb"
const PLAIN: String = "res://assets/forged/characters/en_villager/en_villager.glb"

var _hosts: Array[Node3D] = []


func after_each() -> void:
	for host: Node3D in _hosts:
		host.free()
	_hosts.clear()


func _host(path: String) -> Node3D:
	var host: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	host.add_child((load(path) as PackedScene).instantiate())
	_hosts.append(host)
	return host


func _mesh(host: Node3D) -> MeshInstance3D:
	return host.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func test_far_near_and_between() -> void:
	var host: Node3D = _host(DETAILED)
	var body: MeshInstance3D = _mesh(host)
	var detailed: Mesh = body.mesh
	var light: Mesh = ExactBody.light_mesh(body)
	var watch: BodyDistance = BodyDistance.mount(host, host)
	assert_not_null(watch, "a body with a light sibling is watched")
	var tuning: BodyDistanceTuning = watch.tuning
	var between: float = (tuning.light_from_m + tuning.detailed_under_m) * 0.5
	watch.look_from(between)
	assert_eq(body.mesh, detailed, "coming from near, still detailed in between")
	watch.look_from(tuning.light_from_m + 1.0)
	assert_eq(body.mesh, light, "far: the light one")
	assert_true(is_equal_approx(body.lod_bias, 1.0), "lod_bias %.2f" % body.lod_bias)
	watch.look_from(between)
	assert_eq(body.mesh, light, "coming from far, still light in between")
	watch.look_from(tuning.far_from_m + 1.0)
	assert_true(is_equal_approx(body.lod_bias, tuning.far_lod_bias), "lod_bias %.2f" % body.lod_bias)
	watch.look_from(tuning.detailed_under_m - 1.0)
	assert_eq(body.mesh, detailed, "near")
	assert_true(is_equal_approx(body.lod_bias, 1.0), "lod_bias %.2f" % body.lod_bias)


func test_only_the_nearest_are_detailed_when_many_are_near() -> void:
	var limit: int = BodyDistanceTuning.load_default().max_detailed
	var watches: Array[BodyDistance] = []
	var meshes: Array[MeshInstance3D] = []
	var detailed: Mesh = null
	for i: int in range(limit + 3):
		var host: Node3D = _host(DETAILED)
		meshes.append(_mesh(host))
		detailed = meshes[i].mesh
		watches.append(BodyDistance.mount(host, host))
	for i: int in range(watches.size()):
		watches[i].look_from(1.0 + 0.2 * i)
	for i: int in range(watches.size()):
		assert_eq(meshes[i].mesh == detailed, i < limit, "body %d of %d" % [i, watches.size()])
	var at: Array[float] = []
	for i: int in range(watches.size()):
		at.append(1.0 + 0.2 * i)
	at[0] = 30.0                                                # one walks off: the next nearest takes the place
	for i: int in range(2):                                     # a round in the game is each body's next look
		_look_all(watches, at, -1)
	assert_eq(meshes[limit].mesh, detailed, "the place is free")
	assert_false(meshes[limit + 1].mesh == detailed)
	for i: int in range(2):
		_look_all(watches, at, 1)                               # the second is behind the camera: last in the ranking
	assert_eq(meshes[limit + 1].mesh, detailed, "those in front come first")
	assert_false(meshes[1].mesh == detailed, "the one behind gives its place up")


func _look_all(watches: Array[BodyDistance], at: Array[float], behind: int) -> void:
	for i: int in range(watches.size()):
		watches[i].look_from(at[i], i == behind)


func test_a_wounded_body_stays() -> void:
	var host: Node3D = _host(DETAILED)
	var body: MeshInstance3D = _mesh(host)
	var watch: BodyDistance = BodyDistance.mount(host, host)
	watch.look_from(30.0)
	var taken: Node = Node.new()               # stands for the ExactBody a first wound makes
	taken.name = ExactBody.NAME
	host.add_child(taken)
	var shown: Mesh = body.mesh
	watch.look_from(1.0)
	assert_eq(body.mesh, shown, "not swapped any more")
	assert_true(is_equal_approx(body.lod_bias, 1.0), "lod_bias %.2f" % body.lod_bias)
	assert_false(watch.is_processing(), "and not looked at again")


func test_a_blow_on_the_light_body_cuts_the_same_mesh() -> void:
	var body: MeshInstance3D = _mesh(_host(DETAILED))
	var cut: ArrayMesh = ExactBody.cut_mesh(body)
	var skin: Material = body.mesh.surface_get_material(0)
	body.mesh = ExactBody.light_mesh(body)
	assert_eq(ExactBody.cut_mesh(body), cut, "made once, whichever is shown")
	assert_eq(body.mesh.surface_get_material(0), skin, "and it wears the same skin")


func test_a_body_without_a_sibling_is_left_as_it_is() -> void:
	var host: Node3D = _host(PLAIN)
	var mesh: Mesh = _mesh(host).mesh
	assert_eq(BodyDistance.mount(host, host), null, "nothing is mounted")
	assert_eq(_mesh(host).mesh, mesh)
	assert_eq(host.get_child_count(), 1)
