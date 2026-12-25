class_name VillagePlacesSource
extends RefCounted
## content_src/world/village_places.json resolved against the instanced world: every position is given relative to a
## POI or to a door, never in world coordinates.
##
## Passage: {"poi" | "door", "from": [x, z], "to": [x, z]}: a line through a gap (NavStitch.passage).
## Entry: {"id", "poi" | "door", "at": [x, z], "face": [x, z], "indoors", "island", "room_for", "owner", "trespass": [from, to]}
## With "poi", x and z are in the POI's own frame (turned by its yaw). With "door", x is along the shut leaf from the
## middle of the doorway and z is outwards from the house (negative: inside). "face" is the point looked at, in the
## same frame. "island": an indoor floor people walk about on (the inn); it is kept in the navigation mesh.

const PATH: String = "res://content_src/world/village_places.json"
const DOOR_STEP_M: float = 1.45     # how far in front of and behind the leaf one stands


class Door3:
	var id: StringName
	var middle: Vector3
	var along: Vector3
	var out: Vector3

	func at(x: float, z: float) -> Vector3:
		return middle + along * x + out * z


## The list `key` of the file: "places" or "passages".
static func read(key: String = "places") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		push_error("VillagePlacesSource: cannot read %s" % PATH)
		return out
	var root: Dictionary = parsed
	for e: Variant in JsonUtil.get_array(root, key):
		var entry: Dictionary = e
		out.append(entry)
	return out


## The doors of the instanced world by id. The outer side of a door is the side away from the middle of its house
## (the walls, the concave collider of the nearest ancestor that has one).
static func doors(world: Node) -> Dictionary[StringName, Door3]:
	var out: Dictionary[StringName, Door3] = {}
	for n: Node in world.find_children("*", "AnimatableBody3D", true, false):
		var door: Door = n as Door
		if door == null:
			continue
		var width: float = 1.0
		for c: Node in door.get_children():
			var cs: CollisionShape3D = c as CollisionShape3D
			if cs != null and cs.shape is BoxShape3D:
				width = (cs.shape as BoxShape3D).size.x
		var d: Door3 = Door3.new()
		d.id = door.door_id
		var basis: Basis = door.global_transform.basis.orthonormalized()
		d.along = Vector3(basis.x.x, 0.0, basis.x.z).normalized()
		d.middle = door.global_position + d.along * width * 0.5
		var normal: Vector3 = Vector3(basis.z.x, 0.0, basis.z.z).normalized()
		var house: Vector3 = _house_middle(door)
		d.out = normal if normal.dot(d.middle - house) >= 0.0 else -normal
		out[d.id] = d
	return out


static func _house_middle(door: Node3D) -> Vector3:
	var node: Node = door.get_parent()
	while node != null:
		var sum: AABB = AABB()
		var any: bool = false
		for n: Node in node.find_children("*", "CollisionShape3D", true, false):
			var cs: CollisionShape3D = n as CollisionShape3D
			var concave: ConcavePolygonShape3D = cs.shape as ConcavePolygonShape3D
			if concave == null:
				continue
			for v: Vector3 in concave.get_faces():
				var p: Vector3 = cs.global_transform * v
				sum = sum.expand(p) if any else AABB(p, Vector3.ZERO)
				any = true
		if any:
			return sum.get_center()
		node = node.get_parent()
	push_error("VillagePlacesSource: no walls found for door %s" % door.name)
	return door.global_position


## World x, z of `local` ([x, z]) in the frame of `entry`; y is 0 (the caller snaps to the ground). Null if the
## POI or door is missing.
static func resolve(entry: Dictionary, local: Array, world: Node, found: Dictionary[StringName, Door3]) -> Variant:
	var x: float = JsonUtil.to_float(local[0])
	var z: float = JsonUtil.to_float(local[1])
	var door_id: StringName = StringName(JsonUtil.get_string(entry, "door"))
	if door_id != &"":
		if not found.has(door_id):
			push_error("VillagePlacesSource: %s: no door %s" % [entry.get("id", "passage"), door_id])
			return null
		var p: Vector3 = found[door_id].at(x, z)
		return Vector3(p.x, 0.0, p.z)
	var loader: PlaceLoader = PlaceLoader.current(world.get_tree())
	var poi: Node3D = loader.place(StringName(JsonUtil.get_string(entry, "poi")))
	if poi == null:
		push_error("VillagePlacesSource: %s: no POI %s" % [entry.get("id", "passage"), JsonUtil.get_string(entry, "poi")])
		return null
	var at: Vector3 = poi.global_transform * Vector3(x, 0.0, z)
	return Vector3(at.x, 0.0, at.z)
