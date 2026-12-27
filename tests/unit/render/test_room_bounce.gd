extends TestCase
## Baked bounced light in rooms (RoomBounce): the room nearest the eye writes the shaders' globals, and only that one.

const INN: String = "res://scenes/world/poi/poi_inn.tscn"
const DEF: String = "res://content/light/bounce_inn_taproom.tres"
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


## A bare building at `at` with the taproom's two kinds of lamp and its bounce node.
func _house(at: Vector3, energy: float = 1.0) -> RoomBounce:
	var house: Node3D = Node3D.new()
	var lamps: Node3D = Node3D.new()
	lamps.name = "Lamps"
	house.add_child(lamps)
	for lamp_name: String in ["Hearth", "TableA"]:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.name = lamp_name
		lamp.light_color = Color.WHITE
		lamp.light_energy = energy
		lamps.add_child(lamp)
	var room: RoomBounce = RoomBounce.new()
	room.def = load(DEF) as RoomBounceDef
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
	assert_true(day_sky.is_equal_approx(Vector3(0.84, 0.90, 1.0) * 5.0), str(day_sky))
	assert_almost(night_ambient.x, 0.35)
	assert_almost(day_ambient.x, 0.40)


func test_leaving_the_tree_clears_it() -> void:
	var room: RoomBounce = _house(Vector3.ZERO)
	RoomBounce.step(_tree(), _middle(room), NIGHT)
	assert_true(_size() != Vector3.ZERO)
	_houses[0].free()
	assert_eq(_size(), Vector3.ZERO)


func test_the_inn_carries_its_room() -> void:
	var inn: Node3D = (load(INN) as PackedScene).instantiate() as Node3D
	_houses.append(inn)
	var room: RoomBounce = inn.get_node("RoomBounce") as RoomBounce
	assert_not_null(room.def)
	assert_not_null(inn.get_node_or_null(room.def.hearth) as OmniLight3D, "hearth lamp")
	assert_false(room.def.lamps.is_empty())
	for path: NodePath in room.def.lamps:
		assert_not_null(inn.get_node_or_null(path) as OmniLight3D, String(path))


## The grid: six direction slabs stacked in y, cells about half a metre apart.
func test_the_textures_size_matches_the_def() -> void:
	var def: RoomBounceDef = load(DEF) as RoomBounceDef
	var cells: Vector3i = Vector3i(def.texture.get_width(), def.texture.get_height(), def.texture.get_depth())
	assert_eq(cells, Vector3i(20, 36, 16))
	assert_eq(def.texture.get_format(), Image.FORMAT_RGBAH)
	var step: Vector3 = def.box.size / Vector3(cells.x - 1, cells.y / 6.0 - 1.0, cells.z - 1)
	for axis: int in range(3):
		assert_true(step[axis] > 0.4 and step[axis] < 0.6, "cell spacing %d: %f" % [axis, step[axis]])
