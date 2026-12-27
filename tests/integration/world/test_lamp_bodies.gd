extends TestCase
## VIS-10: a lamp with a real shadow must not sit inside something that casts one and should let its light through: a lantern's cage, glass,
## cap and floor. Read from the geometry: from each lamp of the village's places (and the watchman's hip lantern), rays in all directions
## against the shadow-casting faces that look back at the lamp, up to REACH. A wall beside a lamp closes about half of them at most;
## a lantern round it closes most of them.

const POI_DIR: String = "res://scenes/world/poi/"
const WATCHMAN: String = "res://scenes/actors/en_watchman.tscn"
const NOT_VILLAGE: Array[String] = ["dream.tscn"]
const REACH: float = 0.45
const RAYS: int = 200
const ENCLOSED: float = 0.55                # any lamp: more than this is a body round it
const OPEN_LANTERN: float = 0.15            # the lamps that hang in their own lantern
## Name prefixes of the lamps that hang in a lantern of their own.
const IN_A_LANTERN: Array[String] = ["street_lamp", "tower_lantern", "forge_fill", "LanternPole"]


func test_no_village_lamp_is_shut_inside_its_own_body() -> void:
	var seen: Dictionary[String, int] = {}
	for file: String in DirAccess.get_files_at(POI_DIR):
		if not file.ends_with(".tscn") or NOT_VILLAGE.has(file):
			continue
		var root: Node = (load(POI_DIR + file) as PackedScene).instantiate()
		var lamps: Array[Node] = root.find_children("*", "OmniLight3D", true, false)
		if lamps.is_empty():
			root.free()
			continue
		await _enter(root)
		for node: Node in lamps:
			var lamp: OmniLight3D = node as OmniLight3D
			if not lamp.is_in_group(GroupNames.LAMP):
				continue
			var shut: float = _closed_share(lamp.global_position, root)
			assert_true(shut <= ENCLOSED, "%s %s: %.0f%% of its light is shut in" % [file, lamp.name, shut * 100.0])
			for prefix: String in IN_A_LANTERN:
				if String(lamp.name).begins_with(prefix):
					seen[prefix] = seen.get(prefix, 0) + 1
					assert_true(shut <= OPEN_LANTERN, "%s %s: its lantern shuts %.0f%% of its light" % [file, lamp.name, shut * 100.0])
		root.free()
	for prefix: String in IN_A_LANTERN:
		assert_true(seen.has(prefix), "a %s was checked" % prefix)


func test_the_watchman_lantern_lets_its_flame_out() -> void:
	var root: Node = (load(WATCHMAN) as PackedScene).instantiate()
	root.process_mode = Node.PROCESS_MODE_DISABLED
	await _enter(root)
	var flame: OmniLight3D = root.find_child("Flame", true, false) as OmniLight3D
	assert_true(flame != null and flame.is_in_group(GroupNames.LAMP), "the hip lantern is a lamp")
	assert_true(root.get_node_or_null("Model/Armature/Skeleton3D/BeltBell") != null, "the bell hangs on the body he wears")
	if flame != null:
		# His own hip stays a shadow: that is the improvement.
		var shut: float = _closed_share(flame.global_position, root)
		assert_true(shut <= ENCLOSED, "%.0f%% of the flame's light is shut in" % (shut * 100.0))
	root.free()


func _enter(root: Node) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(root)
	await tree.process_frame
	await tree.process_frame


## The share of the directions from `at` that meet a shadow-casting face within REACH.
func _closed_share(at: Vector3, root: Node) -> float:
	var tris: PackedVector3Array = _casting_faces(at, root)
	var hit: int = 0
	for i: int in range(RAYS):
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / float(RAYS)
		var flat: float = sqrt(1.0 - y * y)
		var turn: float = float(i) * 2.39996323       # the golden angle: the rays spread evenly
		var dir: Vector3 = Vector3(flat * cos(turn), y, flat * sin(turn))
		for t: int in range(0, tris.size(), 3):
			var met: Variant = Geometry3D.ray_intersects_triangle(at, dir, tris[t], tris[t + 1], tris[t + 2])
			if met == null:
				continue
			var point: Vector3 = met
			if at.distance_to(point) <= REACH:
				hit += 1
				break
	return float(hit) / float(RAYS)


## The triangles near `at` that a lamp there would draw into its shadow: casting meshes, faces turned to the lamp (or two-sided).
func _casting_faces(at: Vector3, root: Node) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not mi.is_visible_in_tree():
			continue
		var xf: Transform3D = mi.global_transform
		if not (xf * mi.mesh.get_aabb()).grow(REACH).has_point(at):
			continue
		var side: float = -1.0 if xf.basis.determinant() < 0.0 else 1.0
		for s: int in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var local: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var verts: PackedVector3Array = xf * local
			var index: PackedInt32Array = PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				index = arrays[Mesh.ARRAY_INDEX]
			else:
				index = PackedInt32Array(range(verts.size()))
			var mat: BaseMaterial3D = mi.get_active_material(s) as BaseMaterial3D
			var two_sided: bool = mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED \
					or (mat != null and mat.cull_mode == BaseMaterial3D.CULL_DISABLED)
			for t: int in range(0, index.size(), 3):
				var a: Vector3 = verts[index[t]]
				var b: Vector3 = verts[index[t + 1]]
				var c: Vector3 = verts[index[t + 2]]
				var low: Vector3 = a.min(b).min(c)
				var high: Vector3 = a.max(b).max(c)
				if low.x > at.x + REACH or low.y > at.y + REACH or low.z > at.z + REACH \
						or high.x < at.x - REACH or high.y < at.y - REACH or high.z < at.z - REACH:
					continue
				if two_sided or (c - a).cross(b - a).dot(at - a) * side > 0.0:
					out.append(a)
					out.append(b)
					out.append(c)
	return out
