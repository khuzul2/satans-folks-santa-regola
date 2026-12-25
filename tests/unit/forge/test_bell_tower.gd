extends TestCase
## The church's bell tower (tools/forge/forge_bell_tower.py): a village campanile and no fort, within the budget of the kit
## tower it replaces, without a gap at slits, walls and door from either side, and with its bell in sight through every pair of arches.

const MODEL: String = "res://assets/forged/props/%s"
const RECIPE: String = "res://content_src/models/bell_tower.json"
const IDS: Array[String] = ["bell_tower"]
const DOOR: String = "res://scenes/world/props/village_door_round.tscn"
const HINGE: float = -0.56
## Triangles of the tower of kit pieces, its lantern and bell included, and of the kit pieces the new one still uses.
const KIT_TOWER: int = 20299
const STILL_USED: Array[String] = ["mk/door-frame-round-wood-dark", "mv/bell", "fp/lantern-wall", "fp/lantern-wall"]
const MATERIALS: Array[String] = ["mat_ruin_stone.tres", "mat_church_stone.tres", "mat_slate_roof.tres", "mat_timber.tres", "mat_iron.tres", "window_glow.tres", "belfry_glow.tres"]
## The lit sheets of the bell storey look inward only and are not there by day: no ray counts them.
const SHEET: String = "belfry_glow.tres"
const NAVE_RIDGE: float = 10.6
const HALF: float = 2.0
const PROUD: float = 0.12                 # nothing on the shaft stands further out than this
const STEP: float = 0.05
const SLOPES: Array[float] = [0.0, 1.0, -1.0]
const BEFORE: float = 0.7
const AFTER: float = 0.6
const BELL_SCALE: float = 1.3
const FRAME_SCALE: float = 0.99           # as tools/world/author_village.gd sets the door frame


func _report(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(MODEL % id + ".json"))


static func _collect(node: Node, xf: Transform3D, into: PackedVector3Array) -> void:
	var shown: Node3D = node as Node3D
	if shown != null:
		if not shown.visible:
			return
		xf = xf * shown.transform
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		for s: int in range(mesh_node.mesh.get_surface_count()):
			var mat: Material = mesh_node.mesh.surface_get_material(s)
			if mat != null and mat.resource_path.ends_with(SHEET):
				continue
			var arrays: Array = mesh_node.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in indices:
				into.append(xf * verts[i])
	for child: Node in node.get_children():
		_collect(child, xf, into)


static func _faces(path: String, at: Vector3 = Vector3.ZERO) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var node: Node = (load(path) as PackedScene).instantiate()
	_collect(node, Transform3D(Basis.IDENTITY, at), out)
	node.free()
	return out


static func _mesh(faces: PackedVector3Array) -> TriangleMesh:
	var mesh: TriangleMesh = TriangleMesh.new()
	mesh.create_from_faces(faces)
	return mesh


## Only the triangles a camera sees that looks along `dir`, or that stands at `eye` (front faces run clockwise).
static func _facing(faces: PackedVector3Array, dir: Vector3, eye: Vector3 = Vector3.INF) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(0, faces.size(), 3):
		var look: Vector3 = dir if eye == Vector3.INF else faces[i] - eye
		if (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(look) < 0.0:
			out.append_array(faces.slice(i, i + 3))
	return out


func test_it_is_a_village_bell_tower_within_the_old_budget() -> void:
	var kit: int = 0
	for key: String in STILL_USED:
		kit += _faces(VillageBuilder.module_path(key)).size() / 3
	for id: String in IDS:
		var faces: PackedVector3Array = _faces(MODEL % id + ".glb")
		var count: int = faces.size() / 3
		assert_true(count > 0 and count + kit <= KIT_TOWER, "%s: %d triangles with its kit pieces, the old tower had %d" % [id, count + kit, KIT_TOWER])
		var params: Dictionary = JsonUtil.get_dict(_report(id), "params")
		var top: float = JsonUtil.get_float(params, "top")
		var tip: float = 0.0
		var widest: float = 0.0
		for p: Vector3 in faces:
			tip = maxf(tip, p.y)
			if p.y < top - 0.5:
				widest = maxf(widest, maxf(absf(p.x), absf(p.z)))
		assert_true(widest <= HALF + PROUD, "%s: a flat shaft, nothing juts out (%.2f m from the axis)" % [id, widest])
		assert_true(top >= NAVE_RIDGE * 1.5, "%s: its walls rise well over the nave's ridge (%.1f m)" % [id, top])
		assert_true(top / (HALF * 2.0) >= 4.0, "%s is slender" % id)
		assert_true(tip > 20.0 and tip < 26.0, "%s is %.1f m high" % [id, tip])
		assert_true(JsonUtil.get_array(params, "slits").size() <= 2, "%s: one or two slit windows" % id)
		var node: Node = (load(MODEL % id + ".glb") as PackedScene).instantiate()
		var parts: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			parts.append(node)
		for part: Node in parts:
			var mesh: Mesh = (part as MeshInstance3D).mesh
			for s: int in range(mesh.get_surface_count()):
				var mat: Material = mesh.surface_get_material(s)
				assert_true(mat != null and MATERIALS.has(mat.resource_path.get_file()), "%s: surface %d wears a shared material" % [id, s])
		node.free()


## Forging again must give the committed files: they are the ones of the committed recipe.
func test_the_model_belongs_to_its_recipe() -> void:
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPE))
	var seen: int = 0
	for entry: Variant in JsonUtil.get_array(recipe, "items"):
		var item: Dictionary = entry
		var id: String = JsonUtil.get_string(item, "id")
		assert_true(IDS.has(id), id)
		assert_eq(JSON.stringify(_report(id).get("params")), JSON.stringify(item.get("params")), "%s was forged from this recipe" % id)
		assert_eq(JsonUtil.get_int(_report(id), "bytes"), FileAccess.get_file_as_bytes(MODEL % id + ".glb").size(), "%s and its report" % id)
		seen += 1
	assert_eq(seen, IDS.size())


## How many rays through the plane of one side go through. `area` is x and height on that side as seen from outside.
func _free_rays(faces: PackedVector3Array, side: int, area: Rect2, step: float, from_inside: bool) -> String:
	var turn: Basis = Basis(Vector3.UP, PI * 0.5 * side)
	var out: String = ""
	for slope: float in SLOPES:
		var dir: Vector3 = turn * Vector3(slope, 0.0, 1.0 if from_inside else -1.0)
		var seen: TriangleMesh = _mesh(_facing(faces, dir))
		var free: int = 0
		var spot: Vector2 = Vector2.ZERO
		for ix: int in range(int(area.size.x / step) + 1):
			for iy: int in range(int(area.size.y / step) + 1):
				var at: Vector2 = area.position + Vector2(ix, iy) * step
				var p: Vector3 = turn * Vector3(at.x, at.y, HALF)
				if seen.intersect_segment(p - dir * (AFTER if from_inside else BEFORE), p + dir * (BEFORE if from_inside else AFTER)).is_empty():
					free += 1
					spot = at
		if free > 0:
			out += " %d rays go through at slope %.0f, one at %s;" % [free, slope, spot]
	return out


func test_no_gap_in_walls_slits_and_door() -> void:
	for id: String in IDS:
		var params: Dictionary = JsonUtil.get_dict(_report(id), "params")
		var door: float = JsonUtil.get_float(params, "door")
		var faces: PackedVector3Array = _faces(MODEL % id + ".glb")
		for p: Vector3 in _faces(VillageBuilder.module_path("mk/door-frame-round-wood-dark")):
			faces.append(p * FRAME_SCALE + Vector3(door, 0.0, HALF))
		faces.append_array(_faces(DOOR, Vector3(door + HINGE, 0.0, HALF)))
		for inside: bool in [false, true]:
			var where: String = "from inside" if inside else "from outside"
			var fault: String = _free_rays(faces, 0, Rect2(door - 0.75, 0.13, 1.5, 2.6), STEP, inside)
			assert_eq(fault, "", "%s, the door %s: %s" % [id, where, fault])
			for side: int in range(4):
				fault = _free_rays(faces, side, Rect2(-1.2, 2.8, 2.4, 10.7), STEP * 2.0, inside)
				assert_eq(fault, "", "%s, wall %d %s: %s" % [id, side, where, fault])
			for entry: Variant in JsonUtil.get_array(params, "slits"):
				var slit: Array = entry
				var area: Rect2 = Rect2(JsonUtil.to_float(slit[1]) - 0.25, JsonUtil.to_float(slit[2]) - 0.2, 0.5, 1.6)
				fault = _free_rays(faces, JsonUtil.to_int(slit[0]), area, STEP * 0.5, inside)
				assert_eq(fault, "", "%s, slit window %s: %s" % [id, where, fault])


## A lit pane lies inside its slit: behind the face of the wall, no larger than the opening.
func test_the_panes_lie_in_their_slits() -> void:
	for id: String in IDS:
		var node: Node = (load(MODEL % id + ".glb") as PackedScene).instantiate()
		var parts: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			parts.append(node)
		var panes: int = 0
		for part: Node in parts:
			var mesh: Mesh = (part as MeshInstance3D).mesh
			for s: int in range(mesh.get_surface_count()):
				if not mesh.surface_get_material(s).resource_path.ends_with("window_glow.tres"):
					continue
				var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for entry: Variant in JsonUtil.get_array(JsonUtil.get_dict(_report(id), "params"), "slits"):
					var slit: Array = entry
					var back: Basis = Basis(Vector3.UP, -PI * 0.5 * JsonUtil.to_int(slit[0]))
					for p: Vector3 in points:
						var at: Vector3 = back * p
						if at.y < JsonUtil.to_float(slit[2]) - 0.01 or at.y > JsonUtil.to_float(slit[2]) + 1.16:
							continue
						panes += 1
						assert_true(at.z < HALF - 0.08, "%s: a pane lies deep in the wall (%.2f)" % [id, at.z])
						assert_true(absf(at.x - JsonUtil.to_float(slit[1])) < 0.12 + 0.1, "%s: a pane is as wide as its slit" % id)
		assert_eq(panes, 4 * JsonUtil.get_array(JsonUtil.get_dict(_report(id), "params"), "slits").size(), "%s: one pane in each slit" % id)
		node.free()


## From the ground no face is seen from behind, which would show the sky through a stone or a slab of the roof.
func test_no_open_back_is_seen_from_the_ground() -> void:
	for id: String in IDS:
		var faces: PackedVector3Array = _faces(MODEL % id + ".glb")
		var full: TriangleMesh = _mesh(faces)
		for k: int in range(8):
			var eye: Vector3 = Basis(Vector3.UP, TAU * (k + 0.3) / 8.0) * Vector3(0.0, 1.7, 9.0 if k % 2 == 0 else 24.0)
			var seen: TriangleMesh = _mesh(_facing(faces, Vector3.ZERO, eye))
			var across: Vector3 = Vector3(eye.z, 0.0, -eye.x).normalized()
			var wrong: int = 0
			var spot: Vector3 = Vector3.ZERO
			for ix: int in range(-24, 25):
				for iy: int in range(60):
					var to: Vector3 = across * (ix * 0.1) + Vector3.UP * (12.0 + iy * 0.16)
					var end: Vector3 = eye + (to - eye) * 1.4
					var first: Dictionary = full.intersect_segment(eye, end)
					if first.is_empty():
						continue
					var front: Dictionary = seen.intersect_segment(eye, end)
					var at: Vector3 = first["position"]
					var front_at: Vector3 = front.get("position", Vector3.INF)
					if front.is_empty() or at.distance_to(front_at) > 0.03:
						wrong += 1
						spot = at
			assert_eq(wrong, 0, "%s from %s: %d rays meet a back first, one at %s" % [id, eye.snappedf(0.1), wrong, spot])


func test_the_bell_is_seen_through_every_pair_of_arches() -> void:
	for id: String in IDS:
		var markers: Dictionary = JsonUtil.get_dict(_report(id), "markers")
		var stone: TriangleMesh = _mesh(_faces(MODEL % id + ".glb"))
		var bell_at: Vector3 = JsonUtil.get_vec3(markers, "bell")
		var bell: PackedVector3Array = PackedVector3Array()
		for p: Vector3 in _faces(VillageBuilder.module_path("mv/bell")):
			bell.append(p * BELL_SCALE + bell_at)
		var metal: TriangleMesh = _mesh(bell)
		for p: Vector3 in bell:
			assert_true(maxf(absf(p.x), absf(p.z)) < HALF - 0.6, "%s: the bell hangs free of the walls" % id)
			break
		for side: int in range(4):
			var turn: Basis = Basis(Vector3.UP, PI * 0.5 * side)
			for hand: float in [-1.0, 1.0]:               # left and right of the middle column
				var eye: Vector3 = turn * Vector3(0.0, 1.7, 40.0)
				var to: Vector3 = bell_at + turn * Vector3(hand * 0.3, 0.2, 0.0)
				assert_false(metal.intersect_segment(eye, to + (to - eye) * 0.02).is_empty(), "%s: side %d looks at the bell" % [id, side])
				assert_true(stone.intersect_segment(eye, to - (to - eye).normalized() * 0.35).is_empty(), "%s: nothing hides the bell on side %d" % [id, side])
