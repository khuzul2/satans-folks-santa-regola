extends TestCase
## The sign's two points (studio/talk/plan.md step 2): for every body a villager can have, both lie on the front of its face,
## under the brows and over the nose.

const SLACK_M: float = 0.01
const OLDER: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman"]
const BROW_V: Vector2 = Vector2(0.108, 0.112)       # the brows' one tone in the strip (tools/forge/people/strips.py)

var _tree: SceneTree
var _tuning: VoiceTuning = load(VoiceTuning.PATH) as VoiceTuning


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree


## Scene paths: the wardrobe's and the children's bodies, the watch, Mestema, and the content's own older ones.
func _scenes() -> Array[PackedScene]:
	var looks: VillageLooks = VillageLooks.load_default()
	var out: Array[PackedScene] = []
	var seen: Dictionary[StringName, bool] = {}
	for look: VillageLooks.Look in looks.all_looks():
		if not seen.has(look.body):
			seen[look.body] = true
			out.append(look.scene())
	for bodies: Array in looks.child_bodies.values():
		for body: String in bodies:
			out.append(load(VillageLooks.SCENES % body) as PackedScene)
	for id: String in ["en_villager", "en_watchman"]:
		out.append(load(VillageLooks.SCENES % id) as PackedScene)
	for f: String in DirAccess.get_files_at("res://scenes/actors"):       # and every villager body not worn yet
		if f.trim_suffix(".remap").begins_with("en_folk_"):
			out.append(load("res://scenes/actors".path_join(f.trim_suffix(".remap"))) as PackedScene)
	return out


func _mesh_of(model: Node) -> MeshInstance3D:
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null:
			return node as MeshInstance3D
	return null


## A card of hair, lash or brow in the strip of a film body's texture: all of the strip but the eyeballs.
static func _strand(uv: Vector2) -> bool:
	return uv.y < 0.115 and VoiceEyes.PUPIL_UVS.all(func(m: Vector2) -> bool: return uv.distance_to(m) > 0.048)


## Both points against the body's own mesh: on the front surface, the nose's tip below, the brows (where marked) above.
func _check_face(path: String) -> void:
	var points: PackedVector3Array = VoiceEyes.in_model(path, _tuning)
	var at: String = path.get_file()
	assert_eq(points.size(), 2, at + " has two eyes")
	if points.size() != 2:
		return
	var model: Node = (load(path) as PackedScene).instantiate()
	var body: MeshInstance3D = _mesh_of(model)
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_true(points[0].x > 0.015 and points[1].x < -0.015 and points[0].x < 0.06 and points[1].x > -0.06,
			"%s: left and right %s" % [at, points])
	var nose: Vector3 = Vector3(0.0, 0.0, -INF)
	var eye_y: float = (points[0].y + points[1].y) * 0.5
	for v: Vector3 in verts:
		if absf(v.x) < 0.012 and v.y > eye_y - 0.09 and v.y < eye_y + 0.005 and v.z > nose.z:
			nose = v
	assert_true(nose.y < eye_y - 0.01 and nose.z > points[0].z, "%s: the eyes are above and behind the nose's tip %s, eyes %s" % [at, nose, points])
	var brow_y: float = 0.0
	var brows: int = 0
	for i: int in range(uvs.size()):
		if uvs[i].y > BROW_V.x and uvs[i].y < BROW_V.y and uvs[i].x > 0.05 and uvs[i].x < 0.45:
			brow_y += verts[i].y
			brows += 1
	if not OLDER.has(at.get_basename()):
		assert_true(brows > 0 and brow_y / brows > eye_y + 0.005, "%s: under the brows (%d at %.3f, eyes %.3f)" % [at, brows, brow_y / maxi(brows, 1), eye_y])
	for p: Vector3 in points:
		var front: float = -INF
		for t: int in range(0, index.size() - 2, 3):
			var a: Vector3 = verts[index[t]]
			if absf(a.x - p.x) > 0.04 or absf(a.y - p.y) > 0.04 \
					or (not OLDER.has(at.get_basename()) and _strand(uvs[index[t]])):     # hair in front of an eye is not the face
				continue
			# in millimetres: the engine takes a triangle of an eyeball in metres for one with no area
			var hit: Variant = Geometry3D.ray_intersects_triangle((p + Vector3(0.0003, 0.0002, 0.15)) * 1000.0, Vector3.FORWARD,
					a * 1000.0, verts[index[t + 1]] * 1000.0, verts[index[t + 2]] * 1000.0)
			if hit != null:
				var where: Vector3 = hit
				front = maxf(front, where.z / 1000.0)
		assert_true(absf(front - p.z) <= SLACK_M, "%s: %s against the face's front at z %.4f" % [at, p, front])
	model.free()


func test_every_film_and_child_body() -> void:
	var paths: Dictionary[String, bool] = {}
	for scene: PackedScene in _scenes():
		var actor: Node = scene.instantiate()
		paths[actor.get_node("Model").scene_file_path] = true
		actor.free()
	assert_true(paths.size() >= 32, "%d bodies" % paths.size())
	for path: String in paths:
		_check_face(path)


func test_the_older_bodies() -> void:
	for id: String in OLDER:
		_check_face("res://assets/forged/characters/%s/%s.glb" % [id, id])


## On a body in the world the dots sit where the mesh has the eyes, and show only to who the face is turned to.
func test_the_dots_on_a_body_in_the_world() -> void:
	Game.new_game(1)
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	_tree.root.add_child(port)
	var camera: Camera3D = Camera3D.new()
	port.add_child(camera)
	camera.current = true
	for id: String in ["en_villager_film", "en_child_b1", "en_folk_oldw", "en_villager"]:
		var man: CombatActor = (load(VillageLooks.SCENES % id) as PackedScene).instantiate() as CombatActor
		man.actor_id = &"amb_01"
		port.add_child(man)
		man.process_mode = Node.PROCESS_MODE_DISABLED      # the rest pose stays
		man.skeleton.reset_bone_poses()
		var sign_node: VoiceSign = VoiceSign.new()
		sign_node.setup(man, 2.8, _tuning)
		port.add_child(sign_node)
		sign_node.pin()
		await _tree.process_frame
		await _tree.process_frame
		assert_eq(sign_node.dots.size(), 2, id)
		var model: Node3D = man.get_node("Model") as Node3D
		var points: PackedVector3Array = VoiceEyes.in_model(model.scene_file_path, _tuning)
		for i: int in range(sign_node.dots.size()):
			var want: Vector3 = model.global_transform * points[i]
			var got: Vector3 = sign_node.dots[i].global_position
			assert_true(got.distance_to(want) < 0.012, "%s eye %d: %s for %s" % [id, i, got, want])
		if sign_node.dots.size() == 2:
			var eyes: Vector3 = sign_node.dots[0].global_position
			var ahead: Vector3 = man.forward()
			camera.global_position = eyes + ahead * 1.6
			await _tree.process_frame
			await _tree.process_frame
			assert_true(sign_node.dots[0].visible, id + ": face to face")
			camera.global_position = eyes - ahead * 1.6
			await _tree.process_frame
			await _tree.process_frame
			assert_false(sign_node.dots[0].visible, id + ": from behind")
		sign_node.end()
		man.queue_free()
		await _tree.process_frame
	assert_eq(FlameMotion.drawn_now(), 0.0)
	port.queue_free()
	await _tree.process_frame
