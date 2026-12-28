extends TestCase
## M1-10: the village places load through PlaceLoader in the static slice world, every building is solid,
## stays within its draw-call budget, the church tower is the landmark. Test methods await physics frames.

const HOUSES: Array[String] = ["poi_baker", "poi_priest_house", "poi_housekeeper", "poi_rectory", "poi_herbalist",
		"poi_house_1", "poi_house_2", "poi_house_3", "poi_house_4", "poi_house_5", "poi_house_6", "poi_house_7", "poi_house_8"]
const OTHERS: Array[String] = ["poi_square", "poi_church", "poi_smith"]
const HOUSE_SURFACE_LIMIT: int = 14      # GLASS-1: 12 before, clear panes of unlit windows have a material of their own
const ROOM_SURFACE_LIMIT: int = 16      # GLASS-1: what stands behind the windows, drawn near the house only
const ROOM_SEEN_M: float = 28.0        # 18 m from the walls, measured from the middle of the house
const PLACE_SURFACE_LIMIT: int = 16
const CHURCH_SURFACE_LIMIT: int = 18     # two doors that open, wood and iron each
const PART_SURFACE_LIMIT: int = 20
const POIS_PATH: String = "res://content_src/world/pois.json"
## The church tower in the frame of its place (x, z) and half its side.
const TOWER_AXIS: Vector2 = Vector2(-6.0, -3.0)
const TOWER_HALF: float = 2.0

var _world: Node3D
var _tree: SceneTree
var _loader: PlaceLoader
var _poi: Dictionary[String, Dictionary] = {}


func _all_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(HOUSES)
	ids.append_array(OTHERS)
	return ids


## before_each is not awaited by the runner: each test awaits this itself.
func _setup_world() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	var packed: PackedScene = load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene
	_world = packed.instantiate() as Node3D
	_tree.root.add_child(_world)
	_loader = PlaceLoader.current(_tree)
	var root_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
		var poi: Dictionary = entry
		_poi[JsonUtil.get_string(poi, "id")] = poi
	for i: int in range(4):
		await _tree.physics_frame


func after_each() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
	_poi.clear()


func _surfaces(node: Node) -> int:
	var total: int = 0
	if node.name == &"Room":
		return 0
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null and mesh_node.visible \
			and mesh_node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:     # VIS-17: not a camera draw
		total += mesh_node.mesh.get_surface_count()
	for child: Node in node.get_children():
		total += _surfaces(child)
	return total


func _building(place: Node3D) -> Node3D:
	return place.get_node("Building") as Node3D


## Local-space bounds of the merged mesh of a building (its Mesh node).
func _bounds(place: Node3D) -> AABB:
	var mesh_node: MeshInstance3D = _building(place).get_node("Mesh") as MeshInstance3D
	return mesh_node.get_aabb()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DOOR)
	return _tree.root.world_3d.direct_space_state.intersect_ray(query)


func test_every_place_loads_through_place_loader() -> void:
	await _setup_world()
	assert_not_null(_loader, "the slice world has a PlaceLoader")
	for id: String in _all_ids():
		var place: Node3D = _loader.place(StringName(id))
		assert_not_null(place, "%s is placed" % id)
		if place == null:
			continue
		var poi: Dictionary = _poi[id]
		assert_almost(place.position.x, JsonUtil.get_float(poi, "x"), 0.001, id + " x")
		assert_almost(place.position.z, JsonUtil.get_float(poi, "z"), 0.001, id + " z")
		assert_almost(rad_to_deg(place.rotation.y), JsonUtil.get_float(poi, "yaw"), 0.01, id + " yaw")
		assert_not_null(place.get_node_or_null("Building/Mesh"), id + " has a merged mesh")
		assert_not_null(place.get_node_or_null("Building/Solid"), id + " has a merged collider")


func test_every_building_is_solid() -> void:
	await _setup_world()
	for id: String in _all_ids():
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			fail("%s missing" % id)
			continue
		if id == "poi_square":
			continue   # open ground: no roof, no walls; its solids (well, stands, pillory) are checked below
		var box: AABB = _bounds(place)
		var centre: Vector3 = box.get_center()
		# Down onto the roof: from above the highest point, scanning the footprint for the first hit on the building.
		var roof_ok: bool = false
		var roof_h: float = 0.0
		for fx: float in [0.5, 0.3, 0.7]:
			for fz: float in [0.5, 0.3, 0.7]:
				var px: float = box.position.x + box.size.x * fx
				var pz: float = box.position.z + box.size.z * fz
				var top: Vector3 = place.to_global(Vector3(px, box.end.y + 4.0, pz))
				var bottom: Vector3 = place.to_global(Vector3(px, box.position.y - 1.0, pz))
				var hit: Dictionary = _ray(top, bottom)
				if hit.is_empty():
					continue
				var collider: Node = hit["collider"]
				var hit_pos: Vector3 = hit["position"]
				if place.is_ancestor_of(collider) and hit_pos.y > place.global_position.y + 2.5 and not roof_ok:
					roof_ok = true
					roof_h = hit_pos.y - place.global_position.y
		assert_true(roof_ok, "%s: a down ray lands on the roof above head height" % id)
		if roof_ok:
			assert_true(roof_h < 30.0, "%s: roof height %.1f" % [id, roof_h])
		# Horizontal at a wall: from each side, 3 m outside the footprint, at chest height, scanning along the wall.
		var sides: int = 0
		for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var along: Vector3 = Vector3(dir.z, 0.0, dir.x)
			var half: float = (box.size.x if dir.x != 0.0 else box.size.z) * 0.5
			var side_hit: bool = false
			for off: float in [0.0, -2.0, 2.0, -4.0, 4.0]:
				var mid: Vector3 = Vector3(centre.x, 1.2, centre.z) + along * off
				var origin: Vector3 = place.to_global(mid - dir * (half + 3.0))
				var target: Vector3 = place.to_global(mid)
				var wall: Dictionary = _ray(origin, target)
				if wall.is_empty():
					continue
				var wall_body: Node = wall["collider"]
				if place.is_ancestor_of(wall_body):
					side_hit = true
					break
			if side_hit:
				sides += 1
		assert_true(sides >= 3, "%s: walls stop rays from at least 3 sides (%d)" % [id, sides])
	# The square: the well is solid.
	var square: Node3D = _loader.place(&"poi_square")
	var well: Dictionary = _ray(square.to_global(Vector3(0.0, 1.0, 6.0)), square.to_global(Vector3(0.0, 1.0, 0.0)))
	assert_false(well.is_empty(), "the well in the square stops a ray")


func test_draw_call_budget_per_building() -> void:
	await _setup_world()
	for id: String in _all_ids():
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			fail("%s missing" % id)
			continue
		var surfaces: int = _surfaces(_building(place))
		var limit: int = HOUSE_SURFACE_LIMIT if HOUSES.has(id) else CHURCH_SURFACE_LIMIT if id == "poi_church" else PLACE_SURFACE_LIMIT
		assert_true(surfaces <= limit, "%s: %d surfaces (limit %d)" % [id, surfaces, limit])
		var room: MeshInstance3D = _building(place).get_node_or_null("Room") as MeshInstance3D
		if room != null:
			var inside: int = room.mesh.get_surface_count()
			assert_true(inside <= ROOM_SURFACE_LIMIT, "%s: %d surfaces in the room (limit %d)" % [id, inside, ROOM_SURFACE_LIMIT])
			assert_true(room.visibility_range_end > 0.0 and room.visibility_range_end <= ROOM_SEEN_M, "%s: the room is drawn up to %.0f m" % [id, room.visibility_range_end])
		assert_true(room != null or not HOUSES.has(id), "%s has a room behind its windows" % id)
		for child: Node in place.get_children():
			if child.name != &"Building":
				var part: int = _surfaces(child)
				assert_true(part <= PART_SURFACE_LIMIT, "%s/%s: %d surfaces (limit %d)" % [id, child.name, part, PART_SURFACE_LIMIT])
		assert_true(_building(place).get_node("Mesh") is MeshInstance3D, id + " one merged mesh node")


func test_places_cast_their_shadows_from_pieces() -> void:
	await _setup_world()
	var market: MeshInstance3D = _loader.place(&"poi_square").get_node("Market/Mesh") as MeshInstance3D
	assert_eq(market.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the merged mesh no longer casts whole")
	assert_true(market.find_children("ShadowPiece_*", "MeshInstance3D", false, false).size() > 4, "the loader gave it its pieces")


func test_church_tower_is_the_landmark() -> void:
	await _setup_world()
	var church: Node3D = _loader.place(&"poi_church")
	var box: AABB = _bounds(church)
	assert_true(box.end.y >= 20.0, "the church mesh reaches %.1f m" % box.end.y)
	assert_true(box.end.y <= 26.0, "the tower is not absurd (%.1f m)" % box.end.y)
	# A ray down the tower axis hits its roof at 20 m or more, and the bell hangs below it.
	var from: Vector3 = church.to_global(Vector3(-6.0, 40.0, -3.0))
	var to: Vector3 = church.to_global(Vector3(-6.0, -1.0, -3.0))
	var hit: Dictionary = _ray(from, to)
	assert_false(hit.is_empty(), "the tower roof is solid")
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		assert_true(hit_pos.y - church.global_position.y >= 20.0, "tower top is %.1f m above the ground" % (hit_pos.y - church.global_position.y))
	var nave_height: float = 0.0
	var side: Dictionary = _ray(church.to_global(Vector3(3.0, 40.0, -8.0)), church.to_global(Vector3(3.0, -1.0, -8.0)))
	if not side.is_empty():
		var nave_pos: Vector3 = side["position"]
		nave_height = nave_pos.y - church.global_position.y
	assert_true(nave_height > 5.0 and nave_height < 14.0, "the nave roof is %.1f m, well below the tower" % nave_height)


func test_doors_are_closed_and_solid() -> void:
	await _setup_world()
	var count: int = 0
	for id: String in _all_ids():
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			continue
		var doors: Array[Node] = place.find_children("*", "Door", true, false)
		if HOUSES.has(id) or id == "poi_church":
			assert_true(doors.size() >= 1, "%s has a door" % id)
		for node: Node in doors:
			var door: Door = node as Door
			assert_false(door.is_open(), "%s: %s starts closed" % [id, door.door_id])
			assert_true(String(door.door_id).begins_with("door_"), "door id %s" % door.door_id)
			count += 1
	assert_true(count >= 14, "all doors found (%d)" % count)


func test_night_lights_and_landmarks() -> void:
	await _setup_world()
	var square: Node3D = _loader.place(&"poi_square")
	var lamps: int = 0
	for node: Node in square.get_tree().get_nodes_in_group(&"lamp"):
		if square.is_ancestor_of(node):
			lamps += 1
	assert_true(lamps >= 3, "the square has street lanterns (%d)" % lamps)
	var smith: Node3D = _loader.place(&"poi_smith")
	var forge_lamp: Node = null
	for node: Node in smith.get_tree().get_nodes_in_group(&"lamp"):
		if smith.is_ancestor_of(node) and String(node.name).begins_with("forge_fire"):
			forge_lamp = node
	assert_not_null(forge_lamp, "the forge glow is a lamp")
	for id: String in _all_ids():
		var place: Node3D = _loader.place(StringName(id))
		if place != null and HOUSES.has(id):
			var glow: Node = place.get_node_or_null("Building/Glow")
			assert_true(glow != null or id in ["poi_house_1", "poi_house_3", "poi_house_6"], "%s has lit windows (or is shuttered for the night)" % id)
	var herb: Node3D = _loader.place(&"poi_herbalist")
	assert_not_null(herb.get_node_or_null("Garden"), "the herbalist's garden with its hanging bundles")


func test_houses_vary() -> void:
	await _setup_world()
	var footprints: Dictionary[String, bool] = {}
	var heights: Dictionary[int, bool] = {}
	for id: String in HOUSES:
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			continue
		var box: AABB = _bounds(place)
		var w: float = minf(box.size.x, box.size.z)
		var d: float = maxf(box.size.x, box.size.z)
		footprints["%d x %d" % [roundi(w / 2.0), roundi(d / 2.0)]] = true
		heights[roundi(box.end.y / 2.0)] = true
	assert_true(footprints.size() >= 6, "distinct footprints: %d" % footprints.size())
	assert_true(heights.size() >= 3, "distinct heights: %d" % heights.size())


# ------------------------------------------------------------------------------------------ PM1-F2: night

const SQUARE_ROWS: Array[String] = ["poi_square_row_1", "poi_square_row_2", "poi_square_row_3", "poi_square_row_4", "poi_square_row_5"]
const ROADS_PATH: String = "res://content_src/world/roads.json"
const SMITHY_FRONT_Z: float = -1.0          # the gable wall of the smithy, in the frame of its place


func test_the_tower_carries_its_own_light_high_up() -> void:
	await _setup_world()
	var church: Node3D = _loader.place(&"poi_church")
	var highest: float = 0.0
	var belfry: bool = false
	for node: Node in church.get_tree().get_nodes_in_group(GroupNames.LAMP):
		var light: Light3D = node as Light3D
		if light == null or not church.is_ancestor_of(light):
			continue
		var up: float = light.global_position.y - church.global_position.y
		highest = maxf(highest, up)
		if String(light.name).begins_with("belfry_lamp"):
			belfry = true
			var omni: OmniLight3D = light as OmniLight3D
			assert_true(omni != null and omni.omni_range >= 30.0, "the belfry lamp carries")
	# Above the belfry (13.4 m): only a lamp at roof height keeps the roof, and so the tower, readable from 60 m.
	assert_true(highest >= 16.0, "a lamp in group lamp at least 16 m up the tower (%.1f)" % highest)
	assert_true(belfry, "a belfry lamp")


## The tower is a landmark (art-direction.md 7): from 60 m at night its roof and upper walls must read, which the
## lamp inside the belfry cannot do. These are the lamps outside the walls that do it.
func test_the_tower_reads_from_afar_by_its_outside_lamps() -> void:
	await _setup_world()
	var church: Node3D = _loader.place(&"poi_church")
	var night: NightLights = church.find_children("*", "NightLights", true, false)[0] as NightLights
	night.apply(1.0)
	# name, minimum energy, minimum range (m), minimum height (m)
	var wanted: Array[Array] = [["dormer_lamp", 6.0, 24.0, 16.0], ["tower_lantern", 4.0, 20.0, 12.0]]
	for row: Array in wanted:
		var label: String = row[0]
		var min_energy: float = row[1]
		var min_range: float = row[2]
		var min_up: float = row[3]
		var lamps: Array[Node] = church.find_children(label + "*", "OmniLight3D", true, false)
		assert_eq(lamps.size(), 1, "one " + label)
		if lamps.size() != 1:
			continue
		var lamp: OmniLight3D = lamps[0] as OmniLight3D
		var at: Vector3 = church.to_local(lamp.global_position)
		assert_true(lamp.is_in_group(GroupNames.LAMP), label + " is a lamp")
		assert_true(maxf(absf(at.x - TOWER_AXIS.x), absf(at.z - TOWER_AXIS.y)) > TOWER_HALF, label + " is outside the walls")
		assert_true(lamp.visible and lamp.light_energy >= min_energy, "%s energy %.1f at night" % [label, lamp.light_energy])
		assert_true(lamp.omni_range >= min_range, "%s range %.1f" % [label, lamp.omni_range])
		assert_true(at.y >= min_up, "%s height %.1f" % [label, at.y])


func test_the_tower_lantern_hangs_on_the_stone_under_the_eaves() -> void:
	await _setup_world()
	var church: Node3D = _loader.place(&"poi_church")
	var lamps: Array[Node] = church.find_children("tower_lantern*", "OmniLight3D", true, false)
	assert_eq(lamps.size(), 1, "one tower lantern")
	if lamps.size() != 1:
		return
	var lamp: OmniLight3D = lamps[0] as OmniLight3D
	var at: Vector3 = church.to_local(lamp.global_position)
	assert_true(at.y > 12.0 and at.y < 15.0, "in the belfry storey, under the eaves (%.1f m)" % at.y)
	# The bracket is about 1 m deep: the tower front must be right behind it.
	var hit: Dictionary = _ray(lamp.global_position, church.to_global(at + Vector3(0.0, 0.0, -1.3)))
	assert_false(hit.is_empty(), "a wall within the bracket's reach behind the lantern")


## The open front of the smithy is lit from outside by a lantern hung from an arm of its front left post (VIS-10): with real lamp
## shadows the gable's edge and the trees round it get no light from a lamp under the roof. It hangs from the arm, it does not float.
func test_the_smithy_lantern_hangs_outside_on_its_front_post() -> void:
	await _setup_world()
	var smith: Node3D = _loader.place(&"poi_smith")
	var night: NightLights = smith.find_children("*", "NightLights", true, false)[0] as NightLights
	night.apply(1.0)
	var lamps: Array[Node] = smith.find_children("forge_fill*", "OmniLight3D", true, false)
	assert_eq(lamps.size(), 1, "one forge_fill")
	if lamps.size() != 1:
		return
	var lamp: OmniLight3D = lamps[0] as OmniLight3D
	var at: Vector3 = smith.to_local(lamp.global_position)
	assert_true(lamp.is_in_group(GroupNames.LAMP), "forge_fill is a lamp")
	assert_true(lamp.visible and lamp.light_energy >= 2.5, "energy %.1f at night" % lamp.light_energy)
	assert_true(lamp.omni_range >= 12.0, "range %.1f" % lamp.omni_range)
	assert_true(at.z > SMITHY_FRONT_Z + 1.2 and at.x < -2.0, "outside the gable, on the left (%.1f, %.1f)" % [at.x, at.z])
	assert_true(at.y > 2.0 and at.y < 3.0, "under the beam (%.1f m)" % at.y)
	var hit: Dictionary = _ray(lamp.global_position, lamp.global_position + Vector3(0.0, 0.6, 0.0))
	assert_false(hit.is_empty(), "the arm right above the lantern")


func test_one_script_puts_every_building_light_on_the_clock() -> void:
	await _setup_world()
	var covered: int = 0
	var ids: Array[String] = _all_ids()
	ids.append_array(SQUARE_ROWS)
	for id: String in ids:
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			continue
		var nights: Array[Node] = place.find_children("*", "NightLights", true, false)
		for node: Node in place.find_children("*", "Light3D", true, false):
			if not node.is_in_group(GroupNames.LAMP) or node.get_parent() is Confessional:      # its candle burns day and night
				continue
			var found: bool = false
			for n: Node in nights:
				var night: NightLights = n as NightLights
				if night.lights.has(node as Light3D):
					found = true
			assert_true(found, "%s: %s is driven by NightLights" % [id, node.name])
			covered += 1
		for n2: Node in nights:
			assert_true(n2 is NightLights, "%s: the one NightLights script" % id)
	assert_true(covered >= 30, "lamps covered: %d" % covered)
	# No second script carries a dusk curve: the hour constants live in content/world/night_lights.tres only.
	for path: String in ["res://src/world/night_lights.gd", "res://scenes/world/buildings/glow.gdshader"]:
		var text: String = FileAccess.get_file_as_string(path)
		for literal: String in ["16.8", "18.8", "16.5", "19.0", "7.5", "6.8"]:
			assert_false(text.contains(literal), "%s has no curve literal %s" % [path, literal])
		assert_false(text.contains("g_time_of_day"), "%s does not read the hour itself" % path)
	assert_false(FileAccess.file_exists("res://src/world/night_lamp.gd"), "NightLamp is gone")


func test_windows_come_on_one_by_one_in_the_evening() -> void:
	await _setup_world()
	var levels: Array[float] = []
	for id: String in HOUSES + SQUARE_ROWS:
		var place: Node3D = _loader.place(StringName(id))
		if place == null:
			continue
		var found: Array[Node] = place.find_children("*", "NightLights", true, false)
		if found.is_empty():
			continue   # a shuttered house with no lamp has nothing to light
		var night: NightLights = found[0] as NightLights
		var first: float = night.level_at(19.75)
		assert_almost(first, night.level_at(19.75), 0.0, "%s deterministic" % id)
		levels.append(first)
		night.hour_override = 23.0
		night.apply(night.level_at(23.0))
		assert_almost(night.level, 1.0, 0.0001, "%s on at 23:00" % id)
		night.hour_override = 12.0
		night.apply(night.level_at(12.0))
		assert_almost(night.level, 0.0, 0.0001, "%s off at noon" % id)
	var distinct: Dictionary[int, bool] = {}
	for v: float in levels:
		distinct[roundi(v * 20.0)] = true
	assert_true(distinct.size() >= 4, "buildings are at different stages at 19:45 (%d)" % distinct.size())


func test_the_glow_panes_are_fed_by_night_lights() -> void:
	await _setup_world()
	var baker: Node3D = _loader.place(&"poi_baker")
	var night: NightLights = baker.find_children("*", "NightLights", true, false)[0] as NightLights
	assert_true(night.glow_meshes.size() >= 1, "the Glow mesh is found")
	assert_not_null(baker.get_node_or_null("Building/Glow"), "baker has glow panes")


## MOOD-5: the few dawn windows. NightLights feeds `dawn_level` to every glow pane; a house's glass takes the dawn boost,
## the forge mouth takes none (its material), so it does not flare up in the fog.
func test_the_dawn_reaches_house_windows_and_not_the_forge() -> void:
	await _setup_world()
	var curve: NightLightsCurve = load(NightLights.CURVE_PATH) as NightLightsCurve
	var hour: float = (curve.dawn_glow_in.y + curve.dawn_glow_out.x) * 0.5
	for id: String in ["poi_baker", "poi_smith"]:
		var place: Node3D = _loader.place(StringName(id))
		var night: NightLights = place.find_children("*", "NightLights", true, false)[0] as NightLights
		night.hour_override = hour
		night._process(NightLights.REFRESH_S)
		assert_true(night.glow_meshes.size() >= 1, "%s: a glow pane" % id)
		var pane: GeometryInstance3D = night.glow_meshes[0]
		var fed: Variant = pane.get_instance_shader_parameter(NightLights.DAWN_PARAM)
		var fed_level: float = -1.0
		if fed is float:
			fed_level = fed
		assert_almost(fed_level, curve.dawn(hour), 0.001, "%s: fed at %.1f h" % [id, hour])
		var mesh: MeshInstance3D = pane as MeshInstance3D
		var wanted: String = "forge_glow" if id == "poi_smith" else "clear_window_glow"
		var mat: ShaderMaterial = null
		for s: int in range(mesh.mesh.get_surface_count()):
			var found: ShaderMaterial = mesh.get_active_material(s) as ShaderMaterial
			if found != null and found.resource_name == wanted:
				mat = found
		assert_not_null(mat, "%s: a %s surface" % [id, wanted])
		if mat == null:
			continue
		var boost: Variant = mat.get_shader_parameter(&"dawn_boost")
		var takes: float = 3.0     # unset: the shader's own default
		if boost is float:
			takes = boost
		if id == "poi_smith":
			assert_almost(takes, 0.0, 0.0001, "no dawn on the forge")
		else:
			assert_true(takes > 0.0, "a house window brightens at dawn")


func test_square_row_houses_load_and_keep_off_roads_and_places() -> void:
	await _setup_world()
	var roads: Array[PackedVector2Array] = []
	var widths: Array[float] = []
	var root_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	for entry: Variant in JsonUtil.get_array(root_dict, "roads"):
		var road: Dictionary = entry
		var line: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pair: Array = p
			line.append(Vector2(JsonUtil.get_float({"v": pair[0]}, "v"), JsonUtil.get_float({"v": pair[1]}, "v")))
		roads.append(line)
		widths.append(JsonUtil.get_float(road, "width"))
	for id: String in SQUARE_ROWS:
		var place: Node3D = _loader.place(StringName(id))
		assert_not_null(place, "%s loads" % id)
		if place == null:
			continue
		assert_not_null(place.get_node_or_null("Building/Mesh"), "%s has a mesh" % id)
		# Footprint corners of the baked mesh, in world, against every road polyline.
		var box: AABB = _bounds(place)
		var worst: float = 1000.0
		for cx: float in [box.position.x, box.end.x]:
			for cz: float in [box.position.z, box.end.z]:
				var w: Vector3 = place.to_global(Vector3(cx, 0.0, cz))
				var p2: Vector2 = Vector2(w.x, w.z)
				for r: int in range(roads.size()):
					var line2: PackedVector2Array = roads[r]
					for i: int in range(line2.size() - 1):
						var q: Vector2 = Geometry2D.get_closest_point_to_segment(p2, line2[i], line2[i + 1])
						worst = minf(worst, p2.distance_to(q) - widths[r] * 0.5)
		assert_true(worst >= 1.0, "%s: footprint clear of every road by %.1f m" % [id, worst])
		# Not inside another place's radius (the square's own radius is where the row stands).
		var here: Vector2 = Vector2(place.global_position.x, place.global_position.z)
		for other: String in _poi:
			if other == "poi_square" or other == id or other == "poi_vegetation" or other.begins_with("poi_square_row"):
				continue
			var op: Dictionary = _poi[other]
			var d: float = here.distance_to(Vector2(JsonUtil.get_float(op, "x"), JsonUtil.get_float(op, "z")))
			assert_true(d >= JsonUtil.get_float(op, "radius") + 2.0, "%s is outside the radius of %s" % [id, other])
		# The door faces the well.
		var front: Vector3 = -place.global_transform.basis.z * -1.0
		var to_well: Vector3 = (Vector3.ZERO - place.global_position).normalized()
		to_well.y = 0.0
		assert_true(front.normalized().dot(to_well.normalized()) > 0.9, "%s faces the square" % id)
