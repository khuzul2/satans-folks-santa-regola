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
	assert_true(t.flicker_hz * 2.14 < 3.0, "under three flashes a second")
	assert_true(t.flicker_amount <= 0.15, "a shallow flicker")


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
		var split: int = InnDressing.triangles_of(shell.mesh) + InnDressing.triangles_of(stone.mesh) + InnDressing.triangles_of(top.mesh)
		assert_true(shell.has_meta(InnDressing.TRIANGLES), "the build notes what it split")
		var whole: int = shell.get_meta(InnDressing.TRIANGLES, 0)
		assert_eq(split, whole, "every triangle once")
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


## The slab inside the upper floor that stops the hearth's light (VIS-24): seen by no camera, over every room of the
## upper floor up to the outer walls, and not over the stairwell. Fails when the slab is gone or the stairwell closed.
func test_the_upper_floor_casts_its_own_shadow() -> void:
	var place: Node3D = (load(PLACES["poi_inn"]) as PackedScene).instantiate() as Node3D
	var slab: MeshInstance3D = place.get_node_or_null("FloorShadow") as MeshInstance3D
	assert_not_null(slab, "the slab")
	if slab != null:
		assert_eq(slab.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		assert_true(InnDressing.triangles_of(slab.mesh) < 50, "a few boxes")
		var box: AABB = slab.get_aabb()
		assert_true(box.position.y >= 2.97 and box.end.y <= 3.01, "inside the floor, under its top: %s" % box)
		var faces: PackedVector3Array = slab.mesh.get_faces()
		# the rented room and its wall foot all round, under its window, the loft and its crates, the corridor
		for at: Vector2 in [Vector2(2.0, -3.0), Vector2(3.9, -3.0), Vector2(0.1, -0.1), Vector2(3.9, -5.9), Vector2(3.0, -0.1),
				Vector2(-5.9, -0.9), Vector2(-5.1, -3.3), Vector2(-3.9, -7.9), Vector2(1.0, -7.0)]:
			assert_true(_covers(faces, at), "covered at %s" % at)
		for at: Vector2 in [Vector2(-5.0, -6.0), Vector2(-5.9, -7.9), Vector2(-4.1, -4.1), Vector2(-5.9, -4.1)]:
			assert_false(_covers(faces, at), "the stairwell is open at %s" % at)
	place.free()


static func _covers(faces: PackedVector3Array, at: Vector2) -> bool:
	var low: Vector3 = Vector3(at.x, 2.5, at.y)
	var high: Vector3 = Vector3(at.x, 3.5, at.y)
	for i: int in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(low, high, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false


static func _loose_vertices(mesh: Mesh) -> int:
	var loose: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var used: Dictionary[int, bool] = {}
		for i: int in indices:
			used[i] = true
		loose += points.size() - used.size()
	return loose
