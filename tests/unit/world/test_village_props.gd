extends TestCase
## The forged things of the village (VillageProps, tools/forge/props): each stands in for a kit's piece of about its size, all wear
## the one material that lets a place draw them at once.

const MATERIAL: String = "/mat_village_props.tres"
const DRESSING: String = "res://scenes/world/props/dressing/%s.tscn"
const FENCE: String = "res://assets/forged/props/%s.glb"             # the woven fences, the pillory, the herbs
const MAX_TRIANGLES: int = 12000
## What a thing of several stuffs may wear besides (props.py): each stuff is one more draw call per patch of the village.
const ALSO: PackedStringArray = ["mat_garden_leaves", "mat_garden_linen", "mat_grave_earth", "mat_grave_stone", "mat_herbs_hung", "mat_house_stone", "mat_inn_iron", "mat_nave_wax", "mat_tavern_ware", "mat_yard_leather", "mat_yard_wool"]
const MAX_SURFACES: int = 3
## Those that stand only once and full of small things.
const HEAVY: Dictionary[String, int] = {"tavern_cabinet": 13000, "tavern_shelves": 16000}
const ONE_SIDED: float = 0.12           # its surface lies so much to one side of its middle, as a share of half its size
const TELLS_M: float = 0.04             # less than that to one side is chance: a fork's bow, a heap of shards


func test_every_thing_wears_the_common_material_and_few_others() -> void:
	for name: String in VillageProps.STANDS_IN.values():
		assert_true(ResourceLoader.exists(VillageProps.DIR % name), name + " was forged")
		var mesh: Mesh = _mesh_of(VillageProps.DIR % name)
		assert_true(mesh.get_surface_count() <= MAX_SURFACES, name + " is drawn in few goes")
		for i: int in mesh.get_surface_count():
			var wears: Material = mesh.surface_get_material(i)
			assert_true(wears != null and (wears.resource_path.ends_with(MATERIAL) or ALSO.has(wears.resource_path.get_file().get_basename())),
					"%s wears known stuffs only, not %s" % [name, wears])
		var most: int = HEAVY.get(name, MAX_TRIANGLES)
		assert_true(mesh.get_faces().size() / 3 <= most, name + " is light enough")


func test_a_thing_keeps_the_place_of_the_one_it_stands_in_for() -> void:
	for end: String in VillageProps.STANDS_IN:
		if not end.begins_with("/"):
			continue
		var old: AABB = _bounds(_old(end))
		var new: AABB = _bounds(VillageProps.DIR % VillageProps.STANDS_IN[end])
		assert_true(old.grow(0.35).encloses(new), "%s stands where it stood: %s, was %s" % [end, new, old])


## A cart whose shafts point the other way, or a shed open at the back, has the same bounds but its weight on the other side.
func test_a_thing_faces_the_way_of_the_old_one() -> void:
	var pairs: Dictionary[String, String] = {}
	for end: String in VillageProps.STANDS_IN:
		if end.begins_with("/"):
			pairs[_old(end)] = VillageProps.DIR % VillageProps.STANDS_IN[end]
	for key: String in ["mk/prop-wagon", "fp/stall-cart-empty"]:
		pairs[VillageBuilder.module_path(key)] = VillageProps.scene_for(VillageBuilder.module_path(key))
	for old_path: String in pairs:
		assert_true(old_path != pairs[old_path], old_path + " has a forged one in its place")
		var old: Vector3 = _leaning(old_path)
		var new: Vector3 = _leaning(pairs[old_path])
		var half: Vector3 = _bounds(pairs[old_path]).size * 0.5
		for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
			if absf(old[axis]) > ONE_SIDED:
				assert_true(new[axis] * signf(old[axis]) > -0.5 * ONE_SIDED or absf(new[axis]) * half[axis] < TELLS_M, "%s lies to the side of the old one: %s, was %s" % [pairs[old_path], new, old])


func test_other_pieces_stay_as_they_are() -> void:
	var path: String = "res://assets/library/somewhere/some_table_unrigged.glb"
	assert_eq(VillageProps.scene_for(path), path)
	assert_true(VillageProps.mesh_for(path) == null)


func _old(end: String) -> String:
	var name: String = end.trim_prefix("/")
	return (FENCE if name.begins_with("wattle_fence") or name in ["pillory", "hanging_bundles"] else DRESSING) % name


func _mesh_of(path: String) -> Mesh:
	var root: Node = (load(path) as PackedScene).instantiate()
	var found: Mesh = null
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		found = (node as MeshInstance3D).mesh
	root.free()
	return found


## Where the middle of its surface lies within its bounds, -1 to 1 on each axis.
func _leaning(path: String) -> Vector3:
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var sum: Vector3 = Vector3.ZERO
	var area: float = 0.0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var one: MeshInstance3D = node as MeshInstance3D
		var at: Transform3D = _place(one)
		var faces: PackedVector3Array = one.mesh.get_faces()
		for i: int in range(0, faces.size(), 3):
			var a: Vector3 = at * faces[i]
			var b: Vector3 = at * faces[i + 1]
			var c: Vector3 = at * faces[i + 2]
			var size: float = (b - a).cross(c - a).length()
			sum += (a + b + c) / 3.0 * size
			area += size
	root.free()
	var bounds: AABB = _bounds(path)
	return (sum / area - bounds.get_center()) / (bounds.size * 0.5)


func _place(one: MeshInstance3D) -> Transform3D:
	var at: Transform3D = one.transform
	var up: Node = one.get_parent()
	while up != null and up is Node3D:
		at = (up as Node3D).transform * at
		up = up.get_parent()
	return at


func _bounds(path: String) -> AABB:
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var out: AABB = AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var one: MeshInstance3D = node as MeshInstance3D
		var box: AABB = _place(one) * one.get_aabb()
		out = box if out.size == Vector3.ZERO else out.merge(box)
	root.free()
	return out
