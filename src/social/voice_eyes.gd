class_name VoiceEyes
extends RefCounted
## Where the pupils of a body are (studio/talk/plan.md step 2). A film body has its eyeballs in the strip of its texture, so the
## one point at the middle of the pupil is found in the mesh by its UV (tools/forge/people/head.py, strips.EYE and BLIND); the
## older bodies have theirs in VoiceTuning.eyes. Read once per body.

const HEAD: String = "Head"
const PUPIL_UVS: Array[Vector2] = [Vector2(0.935, 0.055), Vector2(0.8715, 0.055)]     # as imported: v from the top
const UV_SLACK: float = 0.0006

static var _found: Dictionary[String, PackedVector3Array] = {}      # body model path -> [left, right] in the mesh's space


## [left pupil, right pupil, the way the face looks] in the frame of the head bone; empty when this body's are not known.
static func of(actor: CombatActor, tuning: VoiceTuning) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var model: Node = actor.get_node_or_null("Model")
	if model == null or actor.skeleton == null:
		return out
	var points: PackedVector3Array = in_model(model.scene_file_path, tuning)
	if points.size() < 2:
		return out
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null:
			continue
		var bind: Transform3D = _head_bind(body.skin, actor.skeleton)
		out.append(bind * points[0])
		out.append(bind * points[1])
		out.append((bind.basis * Vector3(0.0, 0.0, 1.0)).normalized())      # a body model looks along its +z
		break
	return out


## [left, right] in the space of the body's mesh, or empty.
static func in_model(path: String, tuning: VoiceTuning) -> PackedVector3Array:
	if not _found.has(path):
		var marked: PackedVector3Array = _marked(path)
		var id: StringName = StringName(path.get_file().get_basename())
		_found[path] = marked if marked.size() == 2 else tuning.eyes.get(id, PackedVector3Array())
	return _found[path]


## The pupils by their mark: the model as it is on disk, not as it is worn (the light and the cut mesh have other points).
static func _marked(path: String) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		return out
	var model: Node = scene.instantiate()
	var sides: Array[Vector3] = [Vector3.INF, Vector3.INF]      # left is +x
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null:
			continue
		for surface: int in range(body.mesh.get_surface_count()):
			var arrays: Array = body.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_TEX_UV] == null:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			for i: int in range(uvs.size()):
				if uvs[i].y > PUPIL_UVS[0].y + UV_SLACK:
					continue
				for mark: Vector2 in PUPIL_UVS:
					if uvs[i].distance_squared_to(mark) < UV_SLACK * UV_SLACK:
						sides[0 if verts[i].x > 0.0 else 1] = verts[i]
	model.free()
	if sides[0] != Vector3.INF and sides[1] != Vector3.INF:
		out.append(sides[0])
		out.append(sides[1])
	return out


static func _head_bind(skin: Skin, skeleton: Skeleton3D) -> Transform3D:
	var head: int = skeleton.find_bone(HEAD)
	for i: int in range(skin.get_bind_count()):
		if String(skin.get_bind_name(i)) == HEAD or skin.get_bind_bone(i) == head:
			return skin.get_bind_pose(i)
	return Transform3D.IDENTITY
