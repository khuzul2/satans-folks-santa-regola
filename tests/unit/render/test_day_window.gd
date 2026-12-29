extends TestCase
## MOOD-12 (trial): the rented room's one window by day. It follows the sky, is gone at night without a step, casts no
## shadow, lights only the room, and the room's surfaces get their full ambient light back by night.

const PLACE: String = "res://scenes/world/poi/poi_inn.tscn"
const NOON_SKY: float = 0.766


func _made() -> Node3D:
	var place: Node3D = (load(PLACE) as PackedScene).instantiate() as Node3D
	(Engine.get_main_loop() as SceneTree).root.add_child(place)
	(place.get_node("DayWindow") as DayWindow).adopt()
	return place


## The inn as the game has it: InnDressing has split the shell and given the room and its door their layers, then the
## window adopts them.
func _dressed(dressing: InnDressing) -> Node3D:
	(Engine.get_main_loop() as SceneTree).root.add_child(dressing)
	var place: Node3D = (load(PLACE) as PackedScene).instantiate() as Node3D
	var fire: MeshInstance3D = place.find_child("HearthFire", true, false) as MeshInstance3D
	fire.set_meta(&"inn_dressed", true)     # built here, now, not on the next frame
	(Engine.get_main_loop() as SceneTree).root.add_child(place)
	dressing._build_fire(fire)
	(place.get_node("DayWindow") as DayWindow).adopt()
	return place


func _done(place: Node3D) -> void:
	(Engine.get_main_loop() as SceneTree).root.remove_child(place)
	place.free()


static func _share(place: Node3D) -> float:
	var room: MeshInstance3D = place.get_node("Room") as MeshInstance3D
	var m: ShaderMaterial = room.get_surface_override_material(0) as ShaderMaterial
	var v: Variant = m.get_shader_parameter(&"ambient_share")
	if v == null:
		return 1.0
	var share: float = v
	return share


func test_noon_lights_the_room_and_night_takes_it_all_away() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	var dust: GPUParticles3D = window.get_node("Dust") as GPUParticles3D
	window.update(12.0, NOON_SKY)
	assert_true(patch.visible and dust.visible, "by day")
	assert_true(_share(place) < 0.5, "little of the sky's ambient light")
	assert_false(patch.shadow_enabled, "no shadow map")
	assert_false(patch.is_in_group(GroupNames.LAMP), "no lamp to any rule")
	assert_eq(patch.light_cull_mask, RoomFlames.ROOM_LAYER, "the room's surfaces and people only")
	var clear: float = patch.light_energy
	window.update(12.0, NOON_SKY * 0.6)
	assert_almost(patch.light_energy, clear * 0.6, 0.05, "a dull sky gives less")
	window.update(23.0, 0.06)
	assert_false(patch.visible or dust.visible, "gone at night: the one flame has the room")
	assert_almost(_share(place), 1.0, 0.0001, "the ambient light is the night's again")
	var loft: Light3D = place.get_node("Lamps/Loft") as Light3D
	assert_eq(loft.light_cull_mask & RoomFlames.ROOM_LAYER, RoomFlames.ROOM_LAYER, "and so are the other lamps")
	_done(place)


func test_the_door_has_its_weak_fill_by_day_only() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var fill: SpotLight3D = window.get_node("DoorFill") as SpotLight3D
	window.update(12.0, NOON_SKY, 0.6)
	assert_true(fill.visible, "by day")
	assert_almost(fill.light_energy, window.tuning.door_fill_energy, 0.001, "whatever the weather")
	assert_false(fill.shadow_enabled, "no shadow map")
	assert_false(fill.is_in_group(GroupNames.LAMP), "no lamp to any rule")
	assert_eq(fill.light_cull_mask, RoomFlames.DOOR_LAYER, "the door and nothing else")
	window.update(23.0, 0.06)
	assert_false(fill.visible, "gone at night")
	_done(place)


func test_the_room_has_its_own_surfaces() -> void:
	var place: Node3D = _made()
	var room: MeshInstance3D = place.get_node("Room") as MeshInstance3D
	assert_eq(room.layers, RoomFlames.ROOM_LAYER)
	var box: AABB = room.get_aabb()
	# a ceiling board that runs on over the wall may show the room its edge: 5 cm more towards the loft than the wall is thick
	assert_true(box.position.x > -0.25 and box.end.x < 4.2 and box.position.z > -6.2 and box.end.z < 0.2, "inside its walls: %s" % box)
	var hearth: OmniLight3D = place.get_node("Lamps/Hearth") as OmniLight3D
	assert_eq(hearth.light_cull_mask & RoomFlames.ROOM_LAYER, 0)
	_done(place)


func test_no_step_over_the_day() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	var energy: float = -1.0
	var share: float = -1.0
	var hour: float = 0.0
	while hour <= 24.0:
		window.update(hour, NOON_SKY)
		var e: float = patch.light_energy
		var s: float = _share(place)
		if energy >= 0.0:
			assert_true(absf(e - energy) < 0.07 * window.tuning.light_energy, "light at %.2f" % hour)
			assert_true(absf(s - share) < 0.07, "ambient at %.2f" % hour)
		energy = e
		share = s
		hour += 0.01
	_done(place)


func test_adopting_the_room_changes_no_layer() -> void:
	var place: Node3D = (load(PLACE) as PackedScene).instantiate() as Node3D
	(Engine.get_main_loop() as SceneTree).root.add_child(place)
	var before: Dictionary[Node, int] = {}
	for n: Node in place.find_children("*", "MeshInstance3D", true, false):
		before[n] = (n as MeshInstance3D).layers
	(place.get_node("DayWindow") as DayWindow).adopt()
	for n: Node in before:
		assert_eq((n as MeshInstance3D).layers, before[n], "layers of %s (a change under lamps crashes the engine)" % n.name)
	_done(place)


func test_rain_dulls_it_and_the_door_stays_readable_from_the_corridor() -> void:
	var dressing: InnDressing = InnDressing.new()
	var place: Node3D = _dressed(dressing)
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	window.update(12.0, NOON_SKY)
	var clear: float = patch.light_energy
	var kept: float = _share(place)
	window.update(12.0, NOON_SKY, window.tuning.weather_share[Enums.Weather.RAIN])
	assert_true(patch.light_energy < 0.85 * clear and _share(place) < kept, "rain is duller")
	var corridor: Light3D = place.get_node("Lamps/Corridor") as Light3D
	var hearth: Light3D = place.get_node("Lamps/Hearth") as Light3D
	var door_meshes: int = 0
	for n: Node in place.get_node("Doors/RoomDoor").find_children("*", "MeshInstance3D", true, false):
		var leaf: MeshInstance3D = n as MeshInstance3D
		door_meshes += 1
		assert_eq(leaf.layers, RoomFlames.DOOR_LAYER, "dressed")
		assert_true(corridor.light_cull_mask & leaf.layers != 0, "the corridor's lamp still lights the door by day")
		assert_eq(hearth.light_cull_mask & leaf.layers, 0, "the hearth does not")
		assert_null(leaf.get_surface_override_material(0), "and it keeps its full ambient light")
	assert_true(door_meshes > 0)
	_done(place)
	dressing.free()


func test_only_who_came_or_went_changes_layers() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var actor: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	actor.add_child(body)
	actor.add_to_group(GroupNames.ACTOR)
	(Engine.get_main_loop() as SceneTree).root.add_child(actor)
	actor.global_position = place.global_transform * InnDressing.ROOM_BOX.get_center() - Vector3(0.0, 1.0, 0.0)
	window.find_people()
	assert_eq(body.layers, 1 | RoomFlames.ROOM_LAYER, "in the room")
	window.find_people()
	assert_eq(body.layers, 1 | RoomFlames.ROOM_LAYER, "still")
	actor.global_position += Vector3(20.0, 0.0, 0.0)
	window.find_people()
	assert_eq(body.layers, 1, "gone")
	actor.free()
	_done(place)


# --- P3-105: the rooms are data; the loft is the second one --------------------------------------------------------

static func _loft(place: Node3D) -> DayWindow:
	var window: DayWindow = place.get_node("DayWindowLoft") as DayWindow
	window.adopt()
	return window


## The approved rented room (MOOD-12) as data: any change here changes an approved picture.
func test_the_rented_room_is_as_approved() -> void:
	var r: DayWindowRoom = load(DayWindowRoom.PATHS[0]) as DayWindowRoom
	assert_eq(r.layer, RoomFlames.ROOM_LAYER)
	assert_eq(r.box, InnDressing.ROOM_BOX)
	assert_eq(r.light_from, Vector3(4.7, 5.1, -3.0))
	assert_eq(r.light_to, Vector3(0.1, 3.9, -3.3))
	assert_almost(r.light_scale, 1.0, 0.0)
	assert_almost(r.light_angle_deg, 0.0, 0.0, "the tuning's cone")
	assert_almost(r.dim, 1.0, 0.0)
	assert_eq(r.shaft_from, Vector3(3.75, 4.75, -3.0))
	assert_eq(r.shaft_to, Vector3(1.5, 3.5, -3.15))
	assert_eq(r.dust_at, Vector3(2.75, 4.15, -3.05))
	assert_almost(r.shaft_edge_fade, 0.0, 0.0, "the approved beam has no edge fade")
	assert_eq(r.boards, PackedVector4Array([Vector4(1.0, 4.72, -0.24, 180.0), Vector4(3.0, 4.72, -0.24, 180.0)]))
	assert_eq(r.other_lamps, PackedStringArray(["Loft", "Corridor", "StairTop", "StairFoot", "TableA", "TableB"]))
	assert_almost(r.doorway_reach_m, 0.0, 0.0, "its ambient light is as it was")
	assert_true(r.door_fill and r.always_lit, "lit wherever the eye is, as on main")
	assert_eq(r.door_fill_from, Vector3(1.56, 4.6, -4.6))
	assert_eq(r.door_fill_at, Vector3(1.56, 3.9, -6.0))
	var t: DayWindowTuning = load(DayWindowTuning.PATH) as DayWindowTuning
	for pair: Array in [[t.ambient_share, 0.22], [t.ambient_share_dim, 0.4], [t.sky_at_full, 0.77], [t.sky_floor, 0.6],
			[t.light_energy, 4.0], [t.light_range_m, 8.0], [t.light_angle_deg, 38.0], [t.light_softness, 1.4],
			[t.light_falloff, 0.5], [t.door_fill_energy, 0.25], [t.shaft_alpha, 0.025], [t.dust_alpha, 0.13]]:
		var have: float = pair[0]
		var want: float = pair[1]
		assert_almost(have, want, 0.0001)


func test_the_loft_is_lit_by_day_and_not_by_night() -> void:
	var place: Node3D = _made()
	var loft: DayWindow = _loft(place)
	var patch: SpotLight3D = loft.get_node("Patch") as SpotLight3D
	var mesh: MeshInstance3D = place.get_node("LoftRoom") as MeshInstance3D
	assert_eq(mesh.layers, RoomFlames.LOFT_LAYER)
	loft.stand(Vector3(-2.0, 4.6, -2.0), 0.0)
	loft.update(12.0, NOON_SKY)
	assert_true(patch.visible, "by day")
	assert_eq(patch.light_cull_mask, RoomFlames.LOFT_LAYER, "the loft only: no light on another room's layer")
	assert_eq(patch.light_cull_mask & (RoomFlames.ROOM_LAYER | RoomFlames.DOOR_LAYER | 1), 0)
	assert_false(patch.shadow_enabled)
	assert_false(patch.is_in_group(GroupNames.LAMP))
	assert_null(loft.get_node_or_null("DoorFill"), "no door, no fill")
	var m: ShaderMaterial = mesh.get_surface_override_material(0) as ShaderMaterial
	var share: float = m.get_shader_parameter(&"ambient_share")
	assert_true(share < 0.5, "little of the sky's ambient light")
	var door: Vector4 = m.get_shader_parameter(&"ambient_door")
	assert_almost(door.w, loft.room.doorway_reach_m, 0.0001, "whole at the threshold: no edge from the corridor")
	loft.update(23.0, 0.06)
	assert_false(patch.visible, "gone at night")
	share = m.get_shader_parameter(&"ambient_share")
	assert_almost(share, 1.0, 0.0001, "the night's ambient light")
	var hearth: Light3D = place.get_node("Lamps/Hearth") as Light3D
	assert_eq(hearth.light_cull_mask & RoomFlames.LOFT_LAYER, RoomFlames.LOFT_LAYER, "by night every lamp as before")
	_done(place)


func test_the_rented_room_is_always_lit_and_the_loft_from_the_stair_up() -> void:
	var place: Node3D = _made()
	var rented: DayWindow = place.get_node("DayWindow") as DayWindow
	var loft: DayWindow = _loft(place)
	var both: Array[DayWindow] = [rented, loft]
	assert_almost(rented.lit, 1.0, 0.0)
	assert_almost(loft.lit, 0.0, 0.0, "off until the eye comes near")
	for window: DayWindow in both:
		window.stand(Vector3(0.0, 1.66, -3.0), 0.0)
	assert_almost(loft.lit, 0.0, 0.0, "off in the taproom")
	assert_almost(rented.lit, 1.0, 0.0)
	for window: DayWindow in both:
		window.stand(Vector3(-1.9, 1.66, -2.6), 0.0)
		window.stand(Vector3(-3.0, 1.66, -2.6), 0.2)     # a step to the foot of the stair
	assert_true(loft.lit > 0.0 and loft.lit < 1.0, "coming softly, before the stair shows it")
	for window: DayWindow in both:
		window.stand(Vector3(1.5, 4.6, -6.6), 0.0)     # in the corridor before the rented room's door
		window.update(12.0, NOON_SKY)
		assert_almost(window.lit, 1.0, 0.0, "upstairs")
		assert_true((window.get_node("Patch") as SpotLight3D).visible, "%s: opened from the corridor, the room behind is lit" % window.name)
	_done(place)


## The new shader values change nothing anywhere else: their defaults are off, and only the rooms' own copies of the
## materials carry them.
func test_the_doorway_ramp_is_off_by_default_and_stays_in_its_rooms() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	assert_true(code.contains("uniform float ambient_share : hint_range(0.0, 1.0) = 1.0;"))
	assert_true(code.contains("uniform vec4 ambient_door = vec4(0.0);"))
	assert_true(code.contains("uniform float ambient_door_share : hint_range(0.0, 1.0) = 1.0;"))
	assert_true(code.contains("if (ambient_share < 1.0) {") and code.contains("if (ambient_door.w > 0.0) {"), "both guards")
	var place: Node3D = _made()
	var loft: DayWindow = _loft(place)
	loft.update(12.0, NOON_SKY)
	for part: String in ["Shell", "Fireplace", "Ceiling", "Room"]:
		var mesh: MeshInstance3D = place.get_node(part) as MeshInstance3D
		for surface: int in range(mesh.mesh.get_surface_count()):
			var shared: ShaderMaterial = mesh.mesh.surface_get_material(surface) as ShaderMaterial
			if shared == null:
				continue
			assert_null(shared.get_shader_parameter(&"ambient_door"), "%s: the shared material is untouched" % part)
			assert_null(shared.get_shader_parameter(&"ambient_share"), part)
			var own: ShaderMaterial = mesh.get_surface_override_material(surface) as ShaderMaterial
			if part != "Room":
				assert_null(own, "%s has no copy of its own" % part)
			elif own != null:
				assert_null(own.get_shader_parameter(&"ambient_door"), "the rented room has no ramp")
	_done(place)


func test_the_boards_show_from_inside_only_and_add_nothing_solid() -> void:
	var place: Node3D = _made()
	for path: String in ["DayWindow", "DayWindowLoft", "DayWindowCorridor"]:
		var window: DayWindow = place.get_node(path) as DayWindow
		var boards: int = 0
		for n: Node in window.get_children():
			if not String(n.name).begins_with("Shutter"):
				continue
			var board: MeshInstance3D = n as MeshInstance3D
			boards += 1
			assert_true(board.transform.basis.z.z < -0.99, "%s %s faces into the room: unseen from the street" % [path, n.name])
			assert_eq(board.layers, window.room.layer)
		assert_eq(boards, 0 if path == "DayWindowCorridor" else 2, path)
		assert_eq(window.find_children("*", "CollisionObject3D", true, false).size(), 0, "walking and navigation as before")
		assert_eq(window.find_children("*", "CollisionShape3D", true, false).size(), 0)
	_done(place)


func test_the_shell_split_keeps_every_triangle_and_every_room_apart() -> void:
	var rooms: Array[DayWindowRoom] = DayWindowRoom.all()
	for a: int in range(rooms.size()):
		for b: int in range(a + 1, rooms.size()):
			assert_eq(rooms[a].layer & rooms[b].layer, 0, "own layers")
			assert_false(rooms[a].box.intersects(rooms[b].box), "boxes apart")
	var loft: DayWindowRoom = rooms[1]
	assert_false(loft.holds(Vector3(-5.0, 4.0, -5.0)), "the stairwell is not the loft's")
	assert_true(loft.holds(Vector3(-5.0, 4.0, -2.0)) and loft.holds(Vector3(-2.0, 4.0, -5.0)))


func test_the_corridor_is_softer_and_meets_its_neighbours() -> void:
	var place: Node3D = _made()
	var loft: DayWindow = _loft(place)
	var corridor: DayWindow = place.get_node("DayWindowCorridor") as DayWindow
	corridor.adopt()
	var rented: DayWindow = place.get_node("DayWindow") as DayWindow
	var all: Array[DayWindow] = [rented, loft, corridor]
	for window: DayWindow in all:
		window.stand(Vector3(-1.0, 4.6, -6.5), 0.0)
		window.update(12.0, NOON_SKY)
		assert_true((window.get_node("Patch") as SpotLight3D).visible, "upstairs all three windows: %s" % window.name)
	var patch: SpotLight3D = corridor.get_node("Patch") as SpotLight3D
	assert_eq(patch.light_cull_mask, RoomFlames.CORRIDOR_LAYER)
	assert_true(patch.light_energy < (loft.get_node("Patch") as SpotLight3D).light_energy, "softer")
	var walls: ShaderMaterial = (place.get_node("CorridorRoom") as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var floor_of_loft: ShaderMaterial = (place.get_node("LoftRoom") as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var here: float = walls.get_shader_parameter(&"ambient_share")
	var beyond: float = floor_of_loft.get_shader_parameter(&"ambient_door_share")
	var loft_share: float = floor_of_loft.get_shader_parameter(&"ambient_share")
	assert_almost(beyond, here, 0.001, "the loft's doorway has the corridor's ambient light: no edge")
	assert_true(here > loft_share, "the corridor keeps more of it")
	var at_stair: float = walls.get_shader_parameter(&"ambient_door_share")
	assert_almost(at_stair, 1.0, 0.0001, "whole where the stairwell, which has no window, begins")
	for window: DayWindow in all:
		window.stand(Vector3(0.0, 1.66, -3.0), 0.0)
		window.update(12.0, NOON_SKY)
	assert_false((corridor.get_node("Patch") as SpotLight3D).visible, "off in the taproom")
	assert_true((rented.get_node("Patch") as SpotLight3D).visible, "the rented room as ever")
	for window: DayWindow in all:
		window.update(23.0, 0.06)
		assert_false((window.get_node("Patch") as SpotLight3D).visible, "gone at night")
	_done(place)


func test_a_person_walking_between_the_rooms_takes_each_window_with_them() -> void:
	var place: Node3D = _made()
	var all: Array[DayWindow] = [place.get_node("DayWindow") as DayWindow, _loft(place), place.get_node("DayWindowCorridor") as DayWindow]
	var actor: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	actor.add_child(body)
	actor.add_to_group(GroupNames.ACTOR)
	(Engine.get_main_loop() as SceneTree).root.add_child(actor)
	var walk: Array = [
		[Vector3(-2.0, 4.0, -2.0), RoomFlames.LOFT_LAYER], [Vector3(-1.0, 4.0, -7.0), RoomFlames.CORRIDOR_LAYER],
		[Vector3(2.0, 4.0, -3.0), RoomFlames.ROOM_LAYER], [Vector3(0.0, 1.0, -3.0), 0],
	]
	for step: Array in walk:
		var at: Vector3 = step[0]
		var layer: int = step[1]
		actor.global_position = place.global_transform * at - Vector3(0.0, 1.0, 0.0)
		for window: DayWindow in all:
			window.find_people()
		assert_eq(body.layers, 1 | layer, "at %s: that room's light and no other" % at)
	actor.free()
	_done(place)


func test_a_shaft_plane_seen_edge_on_fades_except_in_the_rented_room() -> void:
	var place: Node3D = _made()
	for pair: Array in [["DayWindow", 0.0], ["DayWindowLoft", 0.35], ["DayWindowCorridor", 0.35]]:
		var path: String = pair[0]
		var want: float = pair[1]
		var shaft: MeshInstance3D = place.get_node(path + "/Shaft") as MeshInstance3D
		var have: float = (shaft.material_override as ShaderMaterial).get_shader_parameter(&"edge_fade")
		assert_almost(have, want, 0.0001, path)
	_done(place)
