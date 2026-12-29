extends TestCase
## GLASS-1: every unshuttered window of a village house is clear glass, there is a furnished room behind it, and the light in that room
## is seen by whoever looks in and by nobody else.

const BAKED: String = "res://scenes/world/buildings/"
const CLEAR: Array[String] = ["clear_window_glow", "dim_window_glow"]
const SHUTTERED: Array[String] = ["poi_house_1", "poi_house_3", "poi_house_6"]      # closed shutters; the room is for whoever opens the door
const GLASS_SHADER: String = "res://scenes/world/buildings/window_glass.gdshader"
const DAY_SKY: float = 0.5


## The houses that one looks into: everything baked with a room.
func _houses() -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(BAKED):
		if file.ends_with("_room.res"):
			out.append(file.trim_suffix("_room.res"))
	return out


func _house(id: String) -> Node3D:
	return (load(BAKED + id + ".tscn") as PackedScene).instantiate() as Node3D


func _rooms(house: Node3D) -> Array[HouseRoom]:
	var out: Array[HouseRoom] = []
	for node: Node in house.find_children("HouseRoom*", "", true, false):
		out.append(node as HouseRoom)
	return out


func test_every_house_has_clear_panes_and_a_room_behind_them() -> void:
	var houses: Array[String] = _houses()
	assert_true(houses.size() >= 17, "%d houses have a room" % houses.size())
	for id: String in houses:
		var house: Node3D = _house(id)
		if SHUTTERED.has(id):
			house.free()
			continue
		var glow: ArrayMesh = (house.find_child("Glow", true, false) as MeshInstance3D).mesh as ArrayMesh
		var clear: int = 0
		for s: int in range(glow.get_surface_count()):
			var mat: ShaderMaterial = glow.surface_get_material(s) as ShaderMaterial
			if mat != null and CLEAR.has(mat.resource_path.get_file().get_basename()):
				clear += 1
				assert_eq(mat.shader.resource_path, GLASS_SHADER, "%s: the shader of its panes" % id)
		assert_true(clear > 0, "%s has clear panes" % id)
		var room: MeshInstance3D = house.find_child("Room", true, false) as MeshInstance3D
		assert_true(room.mesh.get_faces().size() / 3 > 1000, "%s is furnished" % id)
		assert_true(room.layers & HouseRoom.RENDER_LAYER != 0, "%s: the room takes the light of the room" % id)
		assert_true(_rooms(house).size() >= 1, "%s has a light" % id)
		var shade: MeshInstance3D = room.get_node_or_null(^"RoomShadow") as MeshInstance3D
		assert_not_null(shade, "%s: its things cast shadows" % id)
		assert_eq(shade.layers, WorldEnvironmentController.SMALL_THINGS_LAYER, "%s: but none for sun and moon" % id)
		house.free()


func test_the_light_of_a_room_is_seen_but_hides_nobody() -> void:
	for id: String in _houses():
		var house: Node3D = _house(id)
		(Engine.get_main_loop() as SceneTree).root.add_child(house)
		for room: HouseRoom in _rooms(house):
			assert_false(room.is_in_group(&"lamp"), "%s: no lamp for stealth" % id)
			assert_eq(room.light_cull_mask, HouseRoom.RENDER_LAYER, "%s: lights the room alone" % id)
			assert_false(room.shadow_enabled, "%s: casts no shadows" % id)
		house.free()


func test_a_room_is_grey_by_day_and_warm_by_night() -> void:
	var house: Node3D = _house("poi_house_2")
	(Engine.get_main_loop() as SceneTree).root.add_child(house)
	var room: HouseRoom = _rooms(house)[0]
	assert_ne(room.flame, HouseRoom.Flame.NONE)
	room.show_at(0.0, DAY_SKY, 1.0)
	assert_true(room.visible, "seen by day")
	assert_true(room.light_color.r <= room.light_color.b + 0.05, "the day in the room is not warm (%s)" % room.light_color)
	var day: float = room.light_energy
	room.show_at(1.0, 0.0, 1.0)
	assert_true(room.visible, "seen by night")
	assert_true(room.light_color.r > room.light_color.b * 1.5, "the fire is warm (%s)" % room.light_color)
	assert_true(room.light_energy > day, "the fire is brighter than the grey day")
	room.show_at(0.0, 0.0, 1.0)
	assert_false(room.visible, "dark before the lamps are lit and after they are out")
	house.free()


## P3-169: where the shaders hold the room's baked light, the day comes from there and the flame casts shadows; elsewhere as before.
func test_the_baked_light_takes_the_place_of_the_grey_day() -> void:
	var house: Node3D = _house("poi_house_2")
	(Engine.get_main_loop() as SceneTree).root.add_child(house)
	var room: HouseRoom = _rooms(house)[0]
	room.show_at(0.0, DAY_SKY, 1.0, 1.0)
	assert_false(room.visible, "no grey light from the middle of the room")
	assert_almost(room.fire, 0.0)
	room.show_at(1.0, 0.0, 1.0, 1.0)
	assert_true(room.visible and room.shadow_enabled, "the fire casts shadows")
	assert_almost(room.fire, room.light_energy, 0.001, "all of it is the flame")
	room.show_at(1.0, 0.0, 1.0, 0.0)
	assert_false(room.shadow_enabled, "not in a house farther off")
	house.free()
