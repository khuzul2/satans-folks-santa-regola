extends TestCase
## MOOD-3: one main flame per room. Every lamp the table names exists in its place, a faint one stays a lamp to the rules, and a
## lamp that is off stays off.

const PLACES: Dictionary = {"poi_inn": "res://scenes/world/poi/poi_inn.tscn", "poi_church": "res://scenes/world/buildings/poi_church.tscn"}


func _tuning() -> RoomFlameTuning:
	return load(RoomFlameTuning.PATH) as RoomFlameTuning


func _lamps(place: Node) -> Dictionary:
	var out: Dictionary = {}
	for n: Node in place.find_children("*", "OmniLight3D", true, false):
		out[RoomFlames.key_of(n)] = n
	return out


func test_every_named_lamp_is_in_its_place() -> void:
	var t: RoomFlameTuning = _tuning()
	var found: Dictionary = {}
	for id: String in PLACES:
		var path: String = PLACES[id]
		var place: Node = (load(path) as PackedScene).instantiate()
		found.merge(_lamps(place))
		place.free()
	for key: String in t.main.keys() + t.faint.keys():
		assert_true(found.has(key), key)
	for key: String in t.flame_cards:
		assert_true(t.main.has(key), key + " card belongs to a main flame")


func test_the_faint_ones_are_faint_and_still_count_for_the_rules() -> void:
	var t: RoomFlameTuning = _tuning()
	for key: String in t.faint:
		assert_true(t.faint[key] >= t.faint_min_energy and t.faint[key] <= 0.15, key)
	for base: float in [0.06, 0.5, 0.8, 3.0]:
		for night: float in [0.0, 0.3, 1.0]:
			assert_true(RoomFlames.energy_at(base, 0.0, night, t) > t.rule_energy, "still burns %f %f" % [base, night])
	for base: float in [0.0, 0.03, 0.05]:
		assert_true(RoomFlames.energy_at(base, 3.0, 1.0, t) <= t.rule_energy, "off stays off %f" % base)
	assert_almost(RoomFlames.energy_at(0.7, 0.07, 0.0, t), 0.7, 0.0001, "by day as authored")


func test_the_flicker_is_slow() -> void:
	var t: RoomFlameTuning = _tuning()
	for kind: int in FlameMotion.SHAPE:      # MOOD-17: the noise rates of every kind of flame
		assert_true(FlameMotion.SHAPE[kind][2] < 3.0 and FlameMotion.SHAPE[kind][3] < 3.0, "under three flashes a second")
	# MOOD-17: the owner wants it dancing; the room's shadowless fills stay shallow
	assert_true(t.flicker_amount <= 0.4 and t.fill_flicker_amount <= 0.16, "the flame dances, the room does not")


## The hearth has a flicker of its own (InnDressing): a main flame's writer must be the only one, or the two feed each other.
func test_an_adopted_lamp_keeps_its_own_base_through_night_and_day() -> void:
	var flames: RoomFlames = RoomFlames.new()
	var place: Node = (load(PLACES["poi_inn"]) as PackedScene).instantiate()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(flames)
	root.add_child(place)
	var hearth: OmniLight3D = _lamps(place)["poi_inn/Hearth"]
	var authored: float = hearth.light_energy
	flames._adopt(hearth)
	assert_true(hearth.has_meta(RoomFlames.OWNED), "marked, so no other flicker writes it")
	for hour: float in [12.0, 19.5, 23.0, 6.0, 12.0]:
		for frame: int in range(4):
			flames.update(hour)
	assert_almost(hearth.light_energy, authored, authored * 0.001, "by day as authored again")
	root.remove_child(place)
	place.free()
	root.remove_child(flames)
	flames.free()


## By day the hearth flickers as its own fire does (the factor InnDressing hands over), at night by the room's slow flicker.
func test_by_day_the_hearth_keeps_its_own_flicker() -> void:
	var flames: RoomFlames = RoomFlames.new()
	var place: Node = (load(PLACES["poi_inn"]) as PackedScene).instantiate()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(flames)
	root.add_child(place)
	var hearth: OmniLight3D = _lamps(place)["poi_inn/Hearth"]
	var authored: float = hearth.light_energy
	flames._adopt(hearth)
	for factor: float in [1.16, 0.84, 1.05]:
		hearth.set_meta(RoomFlames.FLICKER, factor)
		flames.update(12.0)
		assert_almost(hearth.light_energy, authored * factor, 0.001, "day flicker %f" % factor)
	var t: RoomFlameTuning = _tuning()
	var night: float = t.main["poi_inn/Hearth"]
	hearth.set_meta(RoomFlames.FLICKER, 3.0)
	flames.update(23.0)
	assert_almost(hearth.light_energy, night, night * t.flicker_amount + 0.001, "at night the other flicker has no say")
	root.remove_child(place)
	place.free()
	root.remove_child(flames)
	flames.free()


func test_the_fire_hands_its_flicker_to_an_owned_lamp() -> void:
	var dressing: InnDressing = InnDressing.new()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(dressing)
	var lamp: OmniLight3D = OmniLight3D.new()
	root.add_child(lamp)
	lamp.light_energy = 2.0
	lamp.set_meta(RoomFlames.OWNED, true)
	var fire: InnDressing.Fire = InnDressing.Fire.new()
	fire.light = lamp
	fire.base = 2.0
	dressing._fires.append(fire)
	dressing._process(0.0)
	assert_almost(lamp.light_energy, 2.0, 0.0001, "not written")
	var factor: float = lamp.get_meta(RoomFlames.FLICKER, 0.0)
	assert_true(absf(factor - 1.0) <= dressing.tuning.hearth_flicker_amount + 0.0001, "the fire's factor")
	root.remove_child(lamp)
	lamp.free()
	root.remove_child(dressing)
	dressing.free()


func test_leaving_gives_the_lamps_back_and_takes_the_card() -> void:
	var place: Node = (load(PLACES["poi_inn"]) as PackedScene).instantiate()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(place)
	var lamps: Dictionary = _lamps(place)
	var bed: OmniLight3D = lamps["poi_inn/RoomBed"]
	var hearth: OmniLight3D = lamps["poi_inn/Hearth"]
	var bed_was: float = bed.light_energy
	var energy_was: float = hearth.light_energy
	var color_was: Color = hearth.light_color
	var flames: RoomFlames = RoomFlames.new()
	root.add_child(flames)
	flames._adopt(bed)
	flames._adopt(hearth)
	hearth.set_meta(RoomFlames.FLICKER, 1.1)
	flames.update(23.0)
	assert_not_null(place.get_node_or_null("RoomFlame"), "a candle card")
	root.remove_child(flames)
	assert_almost(bed.light_energy, bed_was, 0.0001)
	assert_almost(hearth.light_energy, energy_was, 0.0001)
	assert_eq(hearth.light_color, color_was)
	assert_false(hearth.has_meta(RoomFlames.OWNED), "free for the next writer")
	assert_null(place.get_node_or_null("RoomFlame"), "no card left to be doubled")
	assert_false(hearth.has_meta(RoomFlames.FLICKER), "no stale flicker factor")
	# back in the tree it looks for the lamps again
	root.add_child(flames)
	assert_true(flames.get_tree().node_added.is_connected(flames._on_node_added), "watching again")
	flames._adopt(hearth)
	flames.update(23.0)
	assert_true(hearth.has_meta(RoomFlames.OWNED), "adopted again")
	root.remove_child(flames)
	assert_almost(hearth.light_energy, energy_was, 0.0001, "and given back again")
	flames.free()
	root.remove_child(place)
	place.free()


## By day the hearth lights fireplace and ceiling itself; at night two shadowless fills with its authored values take
## over, the ceiling's fading out. The fills count for no rule. No triangle of the shell is lost.
func test_fireplace_and_ceiling_fills() -> void:
	var dressing: InnDressing = InnDressing.new()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(dressing)
	var place: Node3D = (load(PLACES["poi_inn"]) as PackedScene).instantiate() as Node3D
	var fire: MeshInstance3D = place.find_child("HearthFire", true, false) as MeshInstance3D
	fire.set_meta(&"inn_dressed", true)     # built here, now, not on the next frame
	root.add_child(place)
	var shell: MeshInstance3D = fire.get_parent().get_node("Shell") as MeshInstance3D
	dressing._build_fire(fire)
	var stone: MeshInstance3D = shell.get_parent().get_node_or_null("Fireplace") as MeshInstance3D
	var top: MeshInstance3D = shell.get_parent().get_node_or_null("Ceiling") as MeshInstance3D
	assert_not_null(stone, "fireplace mesh")
	assert_not_null(top, "ceiling mesh")
	var hearth: OmniLight3D = _lamps(place)["poi_inn/Hearth"]
	var authored: float = hearth.light_energy
	var fire_fill: OmniLight3D = hearth.get_meta(RoomFlames.FIREPLACE_FILL, null)
	var top_fill: OmniLight3D = hearth.get_meta(RoomFlames.CEILING_FILL, null)
	assert_not_null(fire_fill, "fireplace fill")
	assert_not_null(top_fill, "ceiling fill")
	if stone != null and top != null and fire_fill != null and top_fill != null:
		for part: MeshInstance3D in [shell, stone, top]:
			assert_eq(_loose_vertices(part.mesh), 0, "%s keeps only the vertices it draws" % part.name)
		assert_true(stone.get_aabb().size.x < 1.6 and stone.get_aabb().size.z < 3.4, "a tight box round the fireplace: %s" % stone.get_aabb())
		assert_eq(stone.layers, RoomFlames.FIREPLACE_LAYER)
		assert_eq(top.layers, RoomFlames.CEILING_LAYER)
		var rented: MeshInstance3D = shell.get_parent().get_node("Room") as MeshInstance3D
		var split: int = InnDressing.triangles_of(shell.mesh) + InnDressing.triangles_of(stone.mesh) + InnDressing.triangles_of(top.mesh) + InnDressing.triangles_of(rented.mesh)
		split += InnDressing.triangles_of((shell.get_parent().get_node("LoftRoom") as MeshInstance3D).mesh)     # P3-105
		split += InnDressing.triangles_of((shell.get_parent().get_node("CorridorRoom") as MeshInstance3D).mesh)
		assert_eq(_loose_vertices(rented.mesh), 0, "the room keeps only the vertices it draws")
		assert_eq(rented.layers, RoomFlames.ROOM_LAYER)
		assert_eq(hearth.light_cull_mask & RoomFlames.ROOM_LAYER, 0, "the hearth leaves the rented room out")
		for leaf: Node in place.find_child("RoomDoor", true, false).find_children("*", "GeometryInstance3D", true, false):
			assert_eq((leaf as GeometryInstance3D).layers, RoomFlames.DOOR_LAYER, "the room's door has a layer of its own")
		assert_eq(hearth.light_cull_mask & RoomFlames.DOOR_LAYER, 0, "the hearth leaves it out")
		for stays: String in ["Chest", "Washbasin"]:
			var thing: Node = place.find_child(stays, true, false)
			assert_not_null(thing, stays)
			for g: Node in thing.find_children("*", "GeometryInstance3D", true, false):
				assert_eq((g as GeometryInstance3D).layers, RoomFlames.ROOM_LAYER, "%s %s" % [stays, g.name])
		assert_true(shell.has_meta(InnDressing.TRIANGLES), "the build notes what it split")
		var whole: int = shell.get_meta(InnDressing.TRIANGLES, 0)
		assert_eq(split, whole, "every triangle once")
		assert_eq((place.find_child("FrontDoor", true, false).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).layers, 1, "downstairs as ever")
		var coals: MeshInstance3D = place.find_child("Coals", true, false) as MeshInstance3D
		assert_not_null(coals, "the bed of coals")
		if coals != null:     # VIS-24: the hearth lamp must not light the tray the coals sit in
			assert_eq(coals.layers, RoomFlames.FIREPLACE_LAYER)
			assert_true(coals.mesh.get_surface_count() >= 5, "stone, ash, logs, iron and the beam (tools/forge/hearth)")
		var heart: OmniLight3D = place.find_child("HearthHeart", true, false) as OmniLight3D
		assert_not_null(heart, "the small light inside the flames")
		if heart != null:
			assert_eq(heart.light_cull_mask, RoomFlames.FIREPLACE_LAYER, "it lights the fireplace alone")
			assert_false(heart.shadow_enabled, "and costs no shadow")
		_lintel_meets_mantel(shell, stone)
		var parts: int = stone.layers | top.layers
		var flames: RoomFlames = RoomFlames.new()
		root.add_child(flames)
		flames._adopt(hearth)
		flames.update(12.0)
		assert_eq(hearth.light_cull_mask & parts, parts, "by day the hearth lights both")
		assert_false(fire_fill.visible or top_fill.visible, "and no fill burns")
		flames.update(23.0)
		assert_eq(hearth.light_cull_mask & parts, 0, "at night it lights neither")
		assert_true(hearth.light_cull_mask & shell.layers != 0, "and lights the room")
		assert_true(fire_fill.visible, "the fireplace's fill burns")
		assert_almost(fire_fill.light_energy, authored * _tuning().fireplace_night, 0.001, "its share of the authored energy")
		assert_almost(fire_fill.omni_attenuation, hearth.omni_attenuation, 0.001)
		assert_false(top_fill.visible, "the ceiling is black")
		var reach: float = hearth.omni_range
		for range_m: float in [reach * 0.6, reach]:      # rain shortens the lamp, and lets it out again
			hearth.omni_range = range_m
			flames.update(23.0)
			assert_almost(fire_fill.omni_range, range_m, 0.001, "the fill follows the lamp's range")
		for fill: OmniLight3D in [fire_fill, top_fill]:
			assert_false(fill.is_in_group(GroupNames.LAMP), "no lamp to AmbushLight or the registry")
			assert_false(fill.shadow_enabled, "no shadow map")
			assert_false(fill.has_meta(RoomFlames.OWNED), "not adopted")
			assert_eq(RoomFlames.key_of(fill), "")
		root.remove_child(flames)
		flames.free()
		assert_eq(hearth.light_cull_mask & parts, parts, "given back")
		assert_false(fire_fill.visible or top_fill.visible)
	root.remove_child(place)
	place.free()
	root.remove_child(dressing)
	dressing.free()


## VIS-24, the bright hairline under the mantel: the lintel's stone ends where the mantel's wood begins, and both sides of
## that joint are the fireplace's, so the hearth lamp cannot pick either out at night.
func _lintel_meets_mantel(shell: MeshInstance3D, stone: MeshInstance3D) -> void:
	var lintel_top: float = -INF
	var mantel_foot: float = INF
	for s: int in stone.mesh.get_surface_count():
		var arrays: Array = stone.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var wood: bool = stone.mesh.surface_get_material(s).resource_name == "mat_inn_wood_aged"
		for v: Vector3 in points:
			if wood and v.x < 2.95 and v.y > 1.0:
				mantel_foot = minf(mantel_foot, v.y)
			elif not wood and absf(v.x - 2.9) < 0.01 and v.y > 1.0 and v.y < 1.9:
				lintel_top = maxf(lintel_top, v.y)
	assert_almost(lintel_top, mantel_foot, 0.005, "no gap and no overlap between lintel and mantel")
	var joint: AABB = AABB(Vector3(2.85, mantel_foot - 0.03, -4.5), Vector3(0.1, 0.06, 3.0))
	var strays: int = 0
	for s: int in shell.mesh.get_surface_count():
		var arrays: Array = shell.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v: Vector3 in points:
			if joint.has_point(v):
				strays += 1
	assert_eq(strays, 0, "nothing at the joint is left on the room's layer")


## The rented room's part of the shell (VIS-24): everything in it is the room's, down to the sill beams under its floor,
## and it takes nothing of the loft, the stairwell or the taproom ceiling.
func test_the_rented_rooms_part_of_the_shell() -> void:
	var place: Node3D = (load(PLACES["poi_inn"]) as PackedScene).instantiate() as Node3D
	var room: MeshInstance3D = place.get_node("Room") as MeshInstance3D
	var box: AABB = room.get_aabb()
	assert_true(InnDressing.ROOM_BOX.grow(InnDressing.ROOM_REACH_M).encloses(box), "no further than the room: %s" % box)
	assert_true(box.position.y >= InnDressing.ROOM_FOOT and box.position.y < 2.975, "down to the wall foot: %s" % box)
	assert_true(InnDressing.triangles_of(room.mesh) > 100, "walls, floor and furniture")
	var rest: PackedVector3Array = (place.get_node("Shell") as MeshInstance3D).mesh.get_faces()
	var missed: int = 0
	var reach: AABB = InnDressing.ROOM_BOX.grow(InnDressing.ROOM_REACH_M)
	for i: int in range(0, rest.size(), 3):
		# a face that runs on out of the room (the long beam under the upper ceiling, into the corridor) is no one room's
		if not (reach.has_point(rest[i]) and reach.has_point(rest[i + 1]) and reach.has_point(rest[i + 2])):
			continue
		var mid: Vector3 = (rest[i] + rest[i + 1] + rest[i + 2]) / 3.0
		var out: Vector3 = (rest[i + 2] - rest[i]).cross(rest[i + 1] - rest[i]).normalized()
		if mid.y > 3.02 and InnDressing.ROOM_BOX.grow(-0.1).has_point(mid + out * 0.02) and InnDressing.ROOM_BOX.has_point(mid + out * InnDressing.ROOM_FACING_M):
			missed += 1
	assert_eq(missed, 0, "no face inside the room is left on the hearth's layer")
	place.free()


## The straw, the mattress and the rest of the room's dressing are drawn apart from the taproom's.
func test_the_rented_rooms_dressing_is_out_of_the_hearths_reach() -> void:
	var field: DressingField = DressingField.new()
	field.build()
	var apart: int = 0
	var drawn: Dictionary[int, int] = {}      # P3-105: instances by render layer
	for n: Node in field.find_children("*", "MultiMeshInstance3D", true, false):
		var inst: MultiMeshInstance3D = n as MultiMeshInstance3D
		var before: int = drawn.get(inst.layers, 0)
		drawn[inst.layers] = before + inst.multimesh.instance_count
		if inst.layers == RoomFlames.ROOM_LAYER:
			apart += inst.multimesh.instance_count
		elif inst.layers != RoomFlames.LOFT_LAYER and inst.layers != RoomFlames.CORRIDOR_LAYER:     # P3-105: rooms with a window
			assert_eq(inst.layers, 1, "everything else as before")
	assert_true(apart >= 20, "the mattress, the straw and the small things: %d" % apart)
	# the loft's and the corridor's things, as the dressing data places them, are on their rooms' layers
	for room: DayWindowRoom in DayWindowRoom.all():
		var placed: int = _dressing_in(room)
		var found: int = drawn.get(room.layer, 0)
		assert_true(found >= placed and (placed > 0 or found == 0), "%s: %d placed, %d drawn on its layer" % [room.part, placed, found])
		if room.part == &"LoftRoom":
			assert_true(placed > 0, "the loft has things")
	field.free()


static func _dressing_in(room: DayWindowRoom) -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DressingField.DATA_PATH))
	var count: int = 0
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = g
		if JsonUtil.get_string(group, "poi") != "poi_inn":
			continue
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var at: Vector3 = Vector3(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[3]), JsonUtil.to_float(a[2]))
			if roundi(JsonUtil.to_float(a[6])) & DressingField.FLAG_INDOOR != 0 and room.holds(at):
				count += 1
	return count


static func _loose_vertices(mesh: Mesh) -> int:
	var loose: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var used: Dictionary[int, bool] = {}
		for i: int in indices:
			used[i] = true
		var coarser: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("lods", [])
		for entry: Variant in coarser:                # further away it draws these corners
			var level: Dictionary = entry
			var bytes: PackedByteArray = level["index_data"]
			var wide: bool = points.size() > 65535
			for at: int in range(0, bytes.size(), 4 if wide else 2):
				used[bytes.decode_u32(at) if wide else bytes.decode_u16(at)] = true
		loose += points.size() - used.size()
	return loose
