extends TestCase
## Baked bounced light in rooms (RoomBounce): the room nearest the eye writes the shaders' globals, and only that one.

const ROOMS: Dictionary[String, String] = {
	"res://scenes/world/poi/poi_inn.tscn": "res://content/light/bounce_inn.tres",
	"res://scenes/world/buildings/poi_church.tscn": "res://content/light/bounce_church.tres",
	"res://scenes/world/buildings/poi_smith.tscn": "res://content/light/bounce_smithy.tres",
}
const HOMES: String = "res://content/light/bounce_home_%s.tres"
const BUILDINGS: String = "res://scenes/world/buildings/"
const DEF: String = "res://content/light/bounce_inn.tres"
const NIGHT: float = 0.0
const NOON: float = 12.0

var _houses: Array[Node3D] = []


func after_each() -> void:
	for house: Node3D in _houses:
		if is_instance_valid(house):
			house.free()
	_houses.clear()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A bare building at `at` with the lamps that the taproom's definition names, and its bounce node.
func _house(at: Vector3, energy: float = 1.0) -> RoomBounce:
	var house: Node3D = Node3D.new()
	var lamps: Node3D = Node3D.new()
	lamps.name = "Lamps"
	house.add_child(lamps)
	var def: RoomBounceDef = load(DEF) as RoomBounceDef
	for path: NodePath in def.lamps + ([def.hearth] as Array[NodePath]):
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.name = path.get_name(path.get_name_count() - 1)
		lamp.light_color = Color.WHITE
		lamp.light_energy = energy
		lamps.add_child(lamp)
	var room: RoomBounce = RoomBounce.new()
	room.def = def
	house.add_child(room)
	house.position = at
	_tree().root.add_child(house)
	_houses.append(house)
	return room


func _middle(room: RoomBounce) -> Vector3:
	return (room.get_parent() as Node3D).to_global(room.def.box.get_center())


func _size() -> Vector3:
	return RoomBounce.written[&"g_room_size"]


func _hearth() -> Vector3:
	return RoomBounce.written[&"g_room_hearth"]


func _from_world() -> Projection:
	return RoomBounce.written[&"g_room_from_world"]


## Where the written matrix puts a world point in the grid's box (0..1).
func _in_box(at: Vector3) -> Vector3:
	var p: Vector4 = _from_world() * Vector4(at.x, at.y, at.z, 1.0)
	return Vector3(p.x, p.y, p.z)


func test_the_nearest_room_wins() -> void:
	var a: RoomBounce = _house(Vector3.ZERO, 1.0)
	var b: RoomBounce = _house(Vector3(14.0, 0.0, 0.0), 2.0)
	RoomBounce.step(_tree(), _middle(a), NIGHT)
	var one: float = _hearth().x
	assert_true(_in_box(_middle(a)).is_equal_approx(Vector3(0.5, 0.5, 0.5)), "the first room's box")
	RoomBounce.step(_tree(), _middle(b), NIGHT)
	assert_true(_in_box(_middle(b)).is_equal_approx(Vector3(0.5, 0.5, 0.5)), "the second room's box")
	assert_almost(_hearth().x, one * 2.0, 0.001, "the second room's lamps")
	assert_true(_size().is_equal_approx(a.def.box.size), "size in metres")


## The shaders leave out the walls on the eye's side: how far it is outside, by axis and side.
func test_an_eye_outside_is_told_by_side() -> void:
	var room: RoomBounce = _house(Vector3(3.0, 0.0, 0.0))
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_eq(RoomBounce.written[&"g_room_eye"], Vector3.ZERO, "within")
	var half: Vector3 = room.def.box.size * 0.5
	RoomBounce.step(_tree(), _middle(room) + Vector3(-half.x - 2.0, 0.0, 0.0), NIGHT)
	var beyond: Vector3 = RoomBounce.written[&"g_room_eye"]
	assert_true(beyond.is_equal_approx(Vector3(-2.0, 0.0, 0.0)), "two metres to the left: %s" % beyond)
	RoomBounce.step(_tree(), _middle(room) + Vector3(0.0, 0.0, half.z + 1.0), NIGHT)
	beyond = RoomBounce.written[&"g_room_eye"]
	assert_true(beyond.is_equal_approx(Vector3(0.0, 0.0, 1.0)), "one metre before the front: %s" % beyond)


## Two rooms close together: within one all of its light shows, between them none of either, so that nothing jumps where they change.
func test_the_light_changes_hands_between_two_rooms() -> void:
	var a: RoomBounce = _house(Vector3.ZERO)
	var b: RoomBounce = _house(Vector3(a.def.box.size.x + 6.0, 0.0, 0.0))
	var between: Vector3 = (_middle(a) + _middle(b)) * 0.5
	RoomBounce.step(_tree(), _middle(a), NIGHT)
	assert_almost(RoomBounce.share_of(a.get_parent()), 1.0, 0.001, "in the first")
	assert_almost(RoomBounce.share_of(b.get_parent()), 0.0, 0.001, "the other shows nothing")
	RoomBounce.step(_tree(), between - Vector3(0.05, 0.0, 0.0), NIGHT)
	assert_true(RoomBounce.share_of(a.get_parent()) < 0.05, "half way: %f" % RoomBounce.share_of(a.get_parent()))
	var ambient: Vector2 = RoomBounce.written[&"g_room_ambient"]
	assert_almost(ambient.x, 1.0, 0.05, "the flat light is back")
	RoomBounce.step(_tree(), between - Vector3(2.0, 0.0, 0.0), NIGHT)
	assert_almost(RoomBounce.share_of(a.get_parent()), 1.0, 0.001, "a metre before the first")


func test_every_home_has_its_light() -> void:
	var homes: int = 0
	for file: String in DirAccess.get_files_at(BUILDINGS):
		if not file.ends_with("_room.res"):
			continue
		homes += 1
		var id: String = file.trim_suffix("_room.res")
		var house: Node3D = (load(BUILDINGS + id + ".tscn") as PackedScene).instantiate() as Node3D
		_houses.append(house)
		var room: RoomBounce = house.get_node_or_null(^"RoomBounce") as RoomBounce
		assert_not_null(room, id)
		assert_eq(room.def, load(HOMES % id.trim_prefix("poi_")) as RoomBounceDef, id)
		for path: NodePath in room.def.lamps + ([room.def.hearth] as Array[NodePath]):
			assert_true(path.is_empty() or house.get_node_or_null(path) is HouseRoom, "%s: %s" % [id, path])
		var volume: InsideVolume = house.get_node(^"InsideVolume") as InsideVolume
		assert_true(AABB(volume.position - volume.size * 0.5, volume.size).encloses(room.def.box), "%s: within its walls" % id)
	assert_true(homes >= 17, "%d homes" % homes)


func test_no_room_within_reach_writes_no_room() -> void:
	var room: RoomBounce = _house(Vector3.ZERO)
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	var reach: float = (load(RoomBounceTuning.PATH) as RoomBounceTuning).reach_m
	var edge: Vector3 = Vector3(room.def.box.end.x, 1.0, -4.0)
	RoomBounce.step(_tree(), edge + Vector3(reach - 0.1, 0.0, 0.0), NIGHT)
	assert_true(_size() != Vector3.ZERO, "in reach")
	RoomBounce.step(_tree(), edge + Vector3(reach + 0.1, 0.0, 0.0), NIGHT)
	assert_eq(_size(), Vector3.ZERO, "out of reach")


func test_the_lamps_energy_reaches_the_globals_now() -> void:
	var room: RoomBounce = _house(Vector3.ZERO, 1.0)
	var hearth: OmniLight3D = room.get_parent().get_node("Lamps/Hearth") as OmniLight3D
	var gain: float = (load(RoomBounceTuning.PATH) as RoomBounceTuning).gain
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_true(_hearth().is_equal_approx(Vector3.ONE * gain), "a white lamp: energy times gain")
	var lamps: Vector3 = RoomBounce.written[&"g_room_lamps"]
	assert_true(lamps.is_equal_approx(Vector3.ONE * gain), "the table candle")
	hearth.light_energy = 3.0
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_true(_hearth().is_equal_approx(Vector3.ONE * gain * 3.0), "it flickers")
	hearth.visible = false
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_eq(_hearth(), Vector3.ZERO, "a hidden lamp counts nothing")


func test_day_lets_the_sky_in() -> void:
	var room: RoomBounce = _house(Vector3.ZERO)
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	var night_sky: Vector3 = RoomBounce.written[&"g_room_window"]
	var night_ambient: Vector2 = RoomBounce.written[&"g_room_ambient"]
	RoomBounce.step(_tree(), _middle(room), NOON)
	var day_sky: Vector3 = RoomBounce.written[&"g_room_window"]
	var day_ambient: Vector2 = RoomBounce.written[&"g_room_ambient"]
	assert_eq(night_sky, Vector3.ZERO)
	assert_true(day_sky.is_equal_approx(Vector3(0.84, 0.90, 1.0) * 3.5), str(day_sky))
	assert_almost(night_ambient.x, 0.35)
	assert_almost(day_ambient.x, 0.40)


func test_leaving_the_tree_clears_it() -> void:
	var room: RoomBounce = _house(Vector3.ZERO)
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_true(_size() != Vector3.ZERO)
	_houses[0].free()
	assert_eq(_size(), Vector3.ZERO)


func test_the_buildings_carry_their_rooms() -> void:
	for scene: String in ROOMS:
		var house: Node3D = (load(scene) as PackedScene).instantiate() as Node3D
		_houses.append(house)
		var room: RoomBounce = house.get_node("RoomBounce") as RoomBounce
		assert_eq(room.def, load(ROOMS[scene]) as RoomBounceDef, scene)
		assert_not_null(house.get_node_or_null(room.def.hearth) as OmniLight3D, scene + ": main lamp")
		for path: NodePath in room.def.lamps:
			assert_not_null(house.get_node_or_null(path) as OmniLight3D, "%s: %s" % [scene, path])


## The grid: six direction slabs stacked in y, cells about half a metre apart.
func test_the_grids_are_fine_enough() -> void:
	for path: String in ROOMS.values():
		var def: RoomBounceDef = load(path) as RoomBounceDef
		var texture: ImageTexture3D = def.texture
		assert_eq(texture.get_format(), Image.FORMAT_RGBAH, path)
		assert_eq(texture.get_height() % 6, 0, path)
		var step: Vector3 = def.box.size / Vector3(texture.get_width() - 1, texture.get_height() / 6.0 - 1.0, texture.get_depth() - 1)
		for axis: int in range(3):
			assert_true(step[axis] > 0.4 and step[axis] < 0.62, "%s, cell spacing %d: %f" % [path, axis, step[axis]])
