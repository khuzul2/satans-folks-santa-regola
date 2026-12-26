extends TestCase
## LORE-5: the candles for the dead are glow only (no light, nothing in the lamp group, no state), stand on graves, burn from
## 31 October to 2 November by night and go out in rain.

var _world: Node3D
var _candles: AllSoulsCandles
var _day: int
var _hour: float
var _weather: int


func before_each() -> void:
	_day = Game.state.time.day
	_hour = Game.state.time.hour
	_weather = Game.state.time.weather
	Game.state.time.weather = Enums.Weather.CLEAR
	_world = Node3D.new()
	_tree().root.add_child(_world)


func after_each() -> void:
	_world.free()
	Game.state.time.day = _day
	Game.state.time.hour = _hour
	Game.state.time.weather = _weather as Enums.Weather


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _at(day: int, hour: float) -> void:
	Game.state.time.day = day
	Game.state.time.hour = hour
	_candles.refresh()


func _visible() -> int:
	var n: int = 0
	for node: Node in _tree().get_nodes_in_group(AllSoulsCandles.CANDLE_GROUP):
		n += 1 if (node as Node3D).visible else 0
	return n


func test_they_burn_on_the_three_nights_only_and_not_in_rain() -> void:
	_candles = AllSoulsCandles.make(_world)
	assert_true(_candles.candle_count > 12, "%d candles" % _candles.candle_count)
	_at(27, 21.0)
	assert_eq(_visible(), 0)
	_at(28, 17.0)
	assert_eq(_visible(), 0, "before dusk")
	_at(28, 18.5)
	assert_eq(_visible(), _candles.candle_count)
	_at(30, 2.0)
	assert_eq(_visible(), _candles.candle_count)
	Game.state.time.weather = Enums.Weather.STORM
	_candles.refresh()
	assert_eq(_visible(), 0, "a storm puts them out")
	Game.state.time.weather = Enums.Weather.FOG
	_candles.refresh()
	assert_eq(_visible(), _candles.candle_count)
	_at(31, 21.0)
	assert_eq(_visible(), 0)


func test_glow_only_nothing_for_stealth_waves_or_shades() -> void:
	var lamps: int = _tree().get_nodes_in_group(GroupNames.LAMP).size()
	var lights: int = _tree().root.find_children("*", "Light3D", true, false).size()
	Game.state.time.day = 29
	Game.state.time.hour = 22.0
	var before: String = Game.state.to_json()
	_candles = AllSoulsCandles.make(_world)
	var window: Node3D = AllSoulsCandles.window_candle(_world, Vector3(1.0, 1.4, 0.0))
	_candles.refresh()
	assert_true(_candles.burning and window.visible)
	assert_eq(_tree().get_nodes_in_group(GroupNames.LAMP).size(), lamps, "nothing joins the lamp group")
	assert_eq(_tree().root.find_children("*", "Light3D", true, false).size(), lights, "no light node at all")
	assert_eq(_world.find_children("*", "CollisionObject3D", true, false).size(), 0, "nothing in the way of a ray")
	assert_eq(Game.state.to_json(), before, "no state, no random stream: waves find the same night")


func test_the_places_are_on_graves_and_fixed_for_the_valley() -> void:
	var t: AutumnTuning = load(AutumnTuning.PATH) as AutumnTuning
	var field: HeightField = HeightField.shared()
	var a: Array[Vector4] = AllSoulsCandles.places(1234, t, field)
	assert_eq(AllSoulsCandles.places(1234, t, field), a)
	assert_ne(AllSoulsCandles.places(99, t, field), a)
	var yard: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AllSoulsCandles.GRAVES_PATH))
	var church: Transform3D = AllSoulsCandles._church_frame(field)
	for spot: Vector4 in a:
		var local: Vector3 = church.affine_inverse() * Vector3(spot.x, spot.y, spot.z)
		for entry: Variant in JsonUtil.get_array(yard, "kept_free"):
			var r: Array = entry
			var free: Rect2 = Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), 0.0, 0.0)
			free = free.expand(Vector2(JsonUtil.to_float(r[2]), JsonUtil.to_float(r[3])))
			assert_false(free.has_point(Vector2(local.x, local.z)), "in kept_free %s" % local)
		var near: float = 99.0
		for entry: Variant in JsonUtil.get_array(yard, "graves"):
			var g: Dictionary = entry
			near = minf(near, Vector2(local.x - JsonUtil.get_float(g, "x"), local.z - JsonUtil.get_float(g, "z")).length())
		assert_true(near < 0.8, "%s is %.2f m from a grave" % [local, near])
