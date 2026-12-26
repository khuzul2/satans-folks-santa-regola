class_name ExportPlaces
extends Node
## P3-103: writes content/places/*.tres (PlaceDef) from content_src/world/village_places.json and the doors of the
## instanced world, snapped to the baked ground. A place inside a solid, off the navigation mesh or out of reach of the
## well fails the run. Run after bake_nav (tools/world/bake_village.sh).

const OUT_DIR: String = "res://content/places/"
const START_ID: StringName = &"plc_well"

var errors: Array[String] = []


func _ready() -> void:
	var world: Node3D = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	add_child(world)
	var probe: NavProbe = NavProbe.new(world, HeightField.shared())
	await probe.settle(get_tree())
	var places: Array[PlaceDef] = build(world, probe)
	if errors.is_empty():
		_save(places)
	for e: String in errors:
		push_error(e)
	print("[BAKE] places ok=%s places=%d errors=%d" % [errors.is_empty(), places.size(), errors.size()])
	get_tree().quit(0 if errors.is_empty() else 1)


func build(world: Node3D, probe: NavProbe) -> Array[PlaceDef]:
	errors.clear()
	var doors: Dictionary[StringName, VillagePlacesSource.Door3] = VillagePlacesSource.doors(world)
	var out: Array[PlaceDef] = []
	var seen: Dictionary[StringName, bool] = {}
	var start: Vector3 = Vector3.ZERO
	var entries: Array[Dictionary] = VillagePlacesSource.read()
	for entry: Dictionary in entries:
		if JsonUtil.get_string(entry, "id") == String(START_ID):
			var s: Variant = VillagePlacesSource.resolve(entry, JsonUtil.get_array(entry, "at"), world, doors)
			if s != null:
				var sp: Vector3 = s
				start = probe.ground(sp.x, sp.z)
	for entry: Dictionary in entries:
		var place: PlaceDef = _place(entry, world, doors, probe, start)
		if place == null:
			continue
		if seen.has(place.id):
			errors.append("%s: listed twice" % place.id)
		seen[place.id] = true
		out.append(place)
	return out


func _place(entry: Dictionary, world: Node3D, doors: Dictionary[StringName, VillagePlacesSource.Door3], probe: NavProbe,
		start: Vector3) -> PlaceDef:
	var id: String = JsonUtil.get_string(entry, "id")
	var at: Variant = VillagePlacesSource.resolve(entry, JsonUtil.get_array(entry, "at"), world, doors)
	var face: Variant = VillagePlacesSource.resolve(entry, JsonUtil.get_array(entry, "face"), world, doors)
	if at == null or face == null:
		errors.append("%s: cannot be resolved" % id)
		return null
	var flat: Vector3 = at
	var look: Vector3 = face
	var place: PlaceDef = PlaceDef.new()
	place.id = StringName(id)
	place.indoors = JsonUtil.get_bool(entry, "indoors")
	var away: bool = JsonUtil.get_bool(entry, "away")
	var island: bool = JsonUtil.get_bool(entry, "island")
	var door_id: StringName = StringName(JsonUtil.get_string(entry, "door"))
	place.position = probe.floor_at(flat.x, flat.z) if place.indoors or island else probe.footing(flat.x, flat.z)
	place.facing = snappedf(atan2(-(look.x - flat.x), -(look.z - flat.z)), 0.0001)
	place.chunk = Vector2i(floori((flat.x + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE),
			floori((flat.z + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE))
	place.room_for = JsonUtil.get_int(entry, "room_for", 1)
	place.owner_id = StringName(JsonUtil.get_string(entry, "owner"))
	var trespass: Array = JsonUtil.get_array(entry, "trespass")
	if trespass.size() == 2:
		place.trespass_from = JsonUtil.to_float(trespass[0])
		place.trespass_to = JsonUtil.to_float(trespass[1])
	if away:
		# Out of the village (M3-06): whoever is here is gone, with no door and no body. "far": nobody ever walks to or from it.
		place.indoors = true
		place.position = probe.footing(flat.x, flat.z)
		place.outside = place.position
		if not JsonUtil.get_bool(entry, "far") and (not probe.on_mesh(place.position) or probe.path(start, place.position).is_empty()):
			errors.append("%s: no way from %s to %s" % [id, START_ID, place.position])
		return place
	var inside_solid: String = probe.solid_at(place.position)
	if inside_solid != "":
		errors.append("%s: inside a solid (%s) at %s" % [id, inside_solid, place.position])
	place.outside = place.position
	# A door belongs to the place only when one has to pass it: homes and the floors inside. A spot that is merely
	# measured from a door is open ground.
	if place.indoors or island:
		var door: VillagePlacesSource.Door3 = doors[door_id]
		place.door_id = door_id
		var front: Vector3 = door.at(0.0, VillagePlacesSource.DOOR_STEP_M)
		place.outside = probe.footing(front.x, front.z)
		var back: Vector3 = door.at(0.0, -VillagePlacesSource.DOOR_STEP_M)
		var behind: Vector3 = probe.floor_at(back.x, back.z)
		var through: String = probe.solid_between(place.outside, behind)
		if through != "":
			errors.append("%s: the doorway is not free: %s" % [id, through])
		if island and (not probe.on_mesh(place.position) or probe.path(behind, place.position).is_empty()):
			errors.append("%s: not walkable from the door at %s" % [id, place.position])
	if not island and not place.indoors and not probe.on_mesh(place.position):
		errors.append("%s: off the navigation mesh at %s" % [id, place.position])
	if not probe.on_mesh(place.outside):
		errors.append("%s: the point in front of it is off the navigation mesh at %s" % [id, place.outside])
	elif probe.path(start, place.outside).is_empty():
		errors.append("%s: no way from %s to %s" % [id, START_ID, place.outside])
	return place


func _save(places: Array[PlaceDef]) -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var written: Dictionary[String, bool] = {}
	for place: PlaceDef in places:
		var path: String = "%s%s.tres" % [OUT_DIR, place.id]
		written[path.get_file()] = true
		place.take_over_path(path)
		ResourceSaver.save(place, path)
		ChunkNav.normalise_scene_text(path)
	for f: String in DirAccess.get_files_at(OUT_DIR):
		if f.ends_with(".tres") and not written.has(f):
			DirAccess.remove_absolute(OUT_DIR + f)
