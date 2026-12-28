extends TestCase
## PM1-02: the player carries a hand lantern in the left hand from the start of a new game.

const DT: float = 1.0 / 60.0
const PLAYER: String = "res://scenes/player/player.tscn"

var _root: Node3D
var _p: Player
var _tree: SceneTree


func _setup(with_weather: bool = false) -> WeatherSystem:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var weather: WeatherSystem = null
	if with_weather:
		weather = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
		weather.follow_clock = false
		weather.follow_tree = false
		_root.add_child(weather)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	_p.feed(PlayerCommand.new())
	await _frames(4)
	return weather


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


func test_new_game_starts_lit_with_nine_metre_light() -> void:
	await _setup()
	assert_true(Game.state.player.lantern_lit, "state says lit")
	assert_true(_p.carries_lit_light(), "player carries a lit light")
	assert_true(_p.lantern.flame.visible, "flame visible")
	assert_true(_p.lantern.flame.light_energy > 0.0, "flame burns")
	assert_true(_p.lantern.current_range() >= 9.0 - 0.001, "range %.2f" % _p.lantern.current_range())
	assert_eq(_p.lantern.flame.base_color.to_html(false), "d98a3a", "amber #D98A3A")
	assert_true(_p.lantern.flame.shadow_enabled, "the player lantern always casts a shadow")
	assert_false(_p.lantern.flame.is_in_group(GroupNames.LAMP), "not owned by LampRegistry")


func test_lantern_has_no_collision_and_no_own_shadow() -> void:
	await _setup()
	var bodies: int = 0
	var shadows: int = 0
	var stack: Array[Node] = [_p.lantern]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CollisionObject3D or n is CollisionShape3D:
			bodies += 1
		var gi: GeometryInstance3D = n as GeometryInstance3D
		if gi != null and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadows += 1
		stack.append_array(n.get_children())
	assert_eq(bodies, 0, "no collision objects under the lantern")
	assert_eq(shadows, 0, "no mesh of the lantern casts a shadow")


func test_toggle_by_command_douses_and_raises() -> void:
	await _setup()
	_p.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.TOGGLE_LIGHT]))
	await _frames(3)
	assert_false(_p.carries_lit_light(), "doused")
	assert_false(Game.state.player.lantern_lit, "state follows")
	await _frames(30)
	assert_false(_p.lantern.flame.visible, "light off after the 0.3 s lowering")
	assert_almost(_p.lantern.flame.light_energy, 0.0, 0.001)
	_p.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.TOGGLE_LIGHT]))
	await _frames(3)
	assert_true(_p.carries_lit_light(), "raised again")
	await _frames(30)
	assert_true(_p.lantern.flame.light_energy > 0.99, "full energy again")
	assert_true(Game.state.player.lantern_lit)


func test_toggle_through_the_input_action() -> void:
	await _setup()
	assert_true(InputMap.has_action(InputActions.TOGGLE_LIGHT), "action exists in the input map")
	assert_true(PlayerInput.ACTIONS.has(InputActions.TOGGLE_LIGHT), "PlayerInput polls it")
	var ev: InputEventAction = InputEventAction.new()
	ev.action = InputActions.TOGGLE_LIGHT
	ev.pressed = true
	Input.parse_input_event(ev)
	_p.scripted = false           # real devices
	await _frames(4)
	assert_false(_p.carries_lit_light(), "doused by the action")
	Input.action_release(InputActions.TOGGLE_LIGHT)


func test_rain_cuts_range_to_seventy_percent() -> void:
	var weather: WeatherSystem = await _setup(true)
	await _frames(3)
	var dry: float = _p.lantern.current_range()
	weather.force_weather(Enums.Weather.RAIN)
	for i: int in range(40):
		weather.update(0.5)
	await _frames(3)
	assert_almost(_p.lantern.current_range(), dry * 0.7, 0.01, "rain range %.2f of %.2f" % [_p.lantern.current_range(), dry])
	weather.force_weather(Enums.Weather.CLEAR)
	for i: int in range(40):
		weather.update(0.5)
	await _frames(3)
	assert_almost(_p.lantern.current_range(), dry, 0.01, "clear restores")


func test_state_round_trip_keeps_lantern() -> void:
	await _setup()
	Game.state.player.lantern_lit = false
	var back: PlayerState = PlayerState.from_dict(Game.state.player.to_dict())
	assert_false(back.lantern_lit)
	assert_true(PlayerState.from_dict({}).lantern_lit, "old saves start lit")


func test_indoors_lantern_stays_usable() -> void:
	var weather: WeatherSystem = await _setup(true)
	weather.force_weather(Enums.Weather.RAIN)
	for i: int in range(40):
		weather.update(0.5)
	await _frames(3)
	assert_true(_p.carries_lit_light())
	assert_true(_p.lantern.current_range() > 0.0)


## The emission of every glowing part (panes and flame) of a lantern, strongest first.
func _glows(node: Node) -> Array[float]:
	var out: Array[float] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var src: Material = mi.mesh.surface_get_material(s)
			if src != null and (src.resource_name == "held_pane" or src.resource_name == "held_flame"):
				var m: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
				var e: float = m.get_shader_parameter(&"emission_energy")
				out.append(e)
	out.sort()
	out.reverse()
	return out


func test_the_panes_follow_the_flame_lit_put_out_and_lit_again() -> void:
	await _setup()
	_p.lantern.flame.set_process(false)          # the horn flickers with the flame: a still one, to compare two moments
	await _frames(30)
	var full: Array[float] = _glows(_p.lantern)
	assert_true(full.size() > 0 and full[full.size() - 1] > 0.0, "lit: the panes glow %s" % str(full))
	_p.lantern.set_lit(false)
	await _frames(40)
	for e: float in _glows(_p.lantern):
		assert_almost(e, 0.0, 0.001)
	_p.lantern.set_lit(true)
	await _frames(40)
	var again: Array[float] = _glows(_p.lantern)
	for i: int in range(full.size()):
		assert_almost(again[i], full[i], 0.001)
