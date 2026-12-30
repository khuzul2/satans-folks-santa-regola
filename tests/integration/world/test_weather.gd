extends TestCase
## M1-15: wetness rises in 60 s of rain and dries in 5 minutes, lamp ranges x0.7 in rain and restored,
## indoors under a roof, rain_tick, lightning flashes in a storm.

const DT: float = 1.0 / 60.0

var _tree: SceneTree
var _root: Node3D
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _camera: Camera3D
var _lamps: Array[Light3D] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node3D.new()
	_tree.root.add_child(_root)
	_env = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_root.add_child(_env)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	_camera.global_position = Vector3(0.0, 1.7, 0.0)
	_weather = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	_weather.follow_clock = false
	_weather.follow_tree = false
	_weather.camera_override = _camera
	_root.add_child(_weather)
	_lamps.clear()
	for i: int in range(3):
		var omni: OmniLight3D = OmniLight3D.new()
		omni.omni_range = 10.0
		omni.position = Vector3(float(i) * 5.0, 2.5, 8.0)
		omni.add_to_group(GroupNames.LAMP)
		_root.add_child(omni)
		_lamps.append(omni)
	var spot: SpotLight3D = SpotLight3D.new()
	spot.spot_range = 8.0
	spot.position = Vector3(0.0, 2.5, -8.0)
	spot.add_to_group(GroupNames.LAMP)
	_root.add_child(spot)
	_lamps.append(spot)


func after_each() -> void:
	_root.get_parent().remove_child(_root)
	_root.free()


func _run(seconds: float) -> void:
	for i: int in range(roundi(seconds / DT)):
		_weather.update(DT)


func _range_of(lamp: Light3D) -> float:
	var omni: OmniLight3D = lamp as OmniLight3D
	if omni != null:
		return omni.omni_range
	return (lamp as SpotLight3D).spot_range


func test_wetness_rises_in_sixty_seconds_of_rain() -> void:
	_weather.force_weather(Enums.Weather.RAIN)
	_run(30.0)
	assert_true(_weather.wetness() > 0.4 and _weather.wetness() < 0.6, "half wet at 30 s: %f" % _weather.wetness())
	_run(30.0)
	assert_true(_weather.wetness() >= 0.95, "wet after 60 s: %f" % _weather.wetness())
	assert_almost(_env.wetness(), _weather.wetness(), 0.0001, "written through the controller")


func test_wetness_dries_over_five_minutes() -> void:
	_weather.force_weather(Enums.Weather.STORM)
	_run(65.0)
	assert_true(_weather.wetness() >= 0.95)
	_weather.force_weather(Enums.Weather.CLEAR)
	_run(150.0)
	assert_true(_weather.wetness() > 0.4 and _weather.wetness() < 0.6, "half dry at 150 s: %f" % _weather.wetness())
	_run(155.0)
	assert_true(_weather.wetness() < 0.05, "dry after 5 min: %f" % _weather.wetness())
	assert_true(_env.wetness() < 0.05)


func test_lamp_ranges_shrink_in_rain_and_come_back() -> void:
	var mult: float = Clock.tuning.rain_light_range_multiplier
	_weather.force_weather(Enums.Weather.RAIN)
	_run(10.0)
	for lamp: Light3D in _lamps:
		var base: float = 8.0 if lamp is SpotLight3D else 10.0
		assert_almost(_range_of(lamp), base * mult, 0.001, "rain range of %s" % lamp.name)
	assert_almost(_weather.lamp_range_multiplier(), 0.7, 0.001)
	_weather.force_weather(Enums.Weather.CLEAR)
	_run(10.0)
	for lamp: Light3D in _lamps:
		var base: float = 8.0 if lamp is SpotLight3D else 10.0
		assert_almost(_range_of(lamp), base, 0.001, "restored range of %s" % lamp.name)


func test_a_lamp_added_during_rain_is_shortened() -> void:
	_weather.force_weather(Enums.Weather.STORM)
	_run(10.0)
	var late: OmniLight3D = OmniLight3D.new()
	late.omni_range = 20.0
	late.add_to_group(GroupNames.LAMP)
	_root.add_child(late)
	_run(1.0)
	assert_almost(late.omni_range, 14.0, 0.001)
	_weather.force_weather(Enums.Weather.CLEAR)
	_run(10.0)
	assert_almost(late.omni_range, 20.0, 0.001)


func test_indoors_under_a_box_roof() -> void:
	var roof: StaticBody3D = StaticBody3D.new()
	roof.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 0.3, 6.0)
	shape.shape = box
	roof.add_child(shape)
	roof.position = Vector3(0.0, 3.0, 0.0)
	_root.add_child(roof)
	var changes: Array[bool] = []
	_weather.indoors_changed.connect(func(v: bool) -> void: changes.append(v))
	await _tree.physics_frame
	await _tree.physics_frame
	_weather.force_weather(Enums.Weather.RAIN)
	_weather.update_indoors()
	assert_true(_weather.is_indoors(), "under the roof")
	_run(10.0)
	var rain: GPUParticles3D = _weather.get_node("Rain") as GPUParticles3D
	assert_false(rain.emitting, "no rain under a roof")
	_camera.global_position = Vector3(10.0, 1.7, 0.0)
	_weather.update_indoors()
	assert_false(_weather.is_indoors(), "outside")
	_run(0.1)
	assert_true(rain.emitting, "rain outside")
	assert_eq(changes, [true, false])


func test_rain_tick_and_is_raining() -> void:
	var ticks: Array[float] = []
	_weather.rain_tick.connect(func(d: float) -> void: ticks.append(d))
	_run(1.0)
	assert_false(_weather.is_raining())
	assert_eq(ticks.size(), 0, "no ticks in clear weather")
	_weather.force_weather(Enums.Weather.RAIN)
	_run(1.0)
	assert_true(_weather.is_raining())
	assert_eq(ticks.size(), 60)
	_weather.force_weather(Enums.Weather.FOG)
	assert_false(_weather.is_raining())
	_weather.force_weather(Enums.Weather.STORM)
	assert_true(_weather.is_raining())


func test_storm_flashes_and_the_controller_lights_up() -> void:
	_weather.force_weather(Enums.Weather.STORM)
	var flashes: int = 0
	var was: float = 0.0
	for i: int in range(60 * 60):
		_weather.update(DT)
		_env.apply_hour(0.0, DT)
		var level: float = _env.flash_level()
		if level > 0.5 and was <= 0.5:
			flashes += 1
		was = level
	assert_true(flashes >= 2, "lightning in a minute of storm: %d" % flashes)
	# A flash adds energy to the sun, even at midnight.
	_env.apply_hour(12.0, 0.0)
	var calm: float = _env.sun.light_energy
	_env.flash(3.0, 0.5)
	_env.apply_hour(12.0, 0.0)
	assert_true(_env.sun.light_energy > calm + 2.0, "flash energy %f > %f" % [_env.sun.light_energy, calm])
	_env.apply_hour(12.0, 1.0)
	_env.apply_hour(12.0, 0.0)
	assert_almost(_env.sun.light_energy, calm, 0.001, "back to normal after the flash")


## MOOD-6: a drizzle wets the ground part way and changes nothing else.
func test_drizzle_wets_but_never_washes() -> void:
	var ticks: Array[float] = []
	_weather.rain_tick.connect(func(d: float) -> void: ticks.append(d))
	_weather.force_weather(Enums.Weather.DRIZZLE)
	_run(90.0)
	assert_almost(_weather.wetness(), _weather.tuning.drizzle_wetness, 0.001, "wet, up to the drizzle's level")
	assert_almost(_env.wetness(), _weather.wetness(), 0.0001)
	assert_eq(_weather.washing_water(), 0.0, "nothing to wash with")
	assert_false(_weather.is_raining())
	assert_true(ticks.is_empty(), "no rain tick")
	assert_almost(_weather.lamp_range_multiplier(), 1.0, 0.001, "lamps as on an overcast day")
	assert_almost(_weather.drizzle_intensity(), 1.0, 0.001)
	var blood: BloodFx = BloodFx.ensure(_root)
	assert_eq(blood.rain_level(), 0.0, "blood reads no rain")


func test_after_rain_a_drizzle_dries_as_clear_does() -> void:
	_weather.force_weather(Enums.Weather.RAIN)
	_run(65.0)
	assert_almost(_weather.washing_water(), 1.0, 0.001)
	_weather.force_weather(Enums.Weather.DRIZZLE)
	_run(150.0)
	assert_true(_weather.washing_water() > 0.4 and _weather.washing_water() < 0.6, "%f" % _weather.washing_water())
	_run(200.0)
	assert_eq(_weather.washing_water(), 0.0)
	assert_almost(_weather.wetness(), _weather.tuning.drizzle_wetness, 0.001, "the ground stays as wet as drizzle keeps it")


## The rings and the ground read their water from the same code and the same mud textures.
func test_rain_rings_read_the_ground_water() -> void:
	var ground_code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	var splash: GPUParticles3D = _weather.get("_splash")
	var quad: QuadMesh = splash.draw_pass_1
	var ring: ShaderMaterial = quad.material
	for code: String in [ground_code, ring.shader.code]:
		assert_true(code.contains("res://shaders/inc/puddle.gdshaderinc"), "shares the water code")
	assert_true(ground_code.contains("mud_water(") and ground_code.contains("mud_hollow("), "the ground draws the shared pools")
	assert_true(ring.shader.code.contains("water_at("), "a ring asks where the water is")
	var terrain: ShaderMaterial = load("res://scenes/world/terrain_master.tres") as ShaderMaterial
	for name: StringName in [&"splat_map", &"ground_ctl", &"road_mud", &"tex_cobble_ao", &"cobble_stones", &"inn_bake"]:
		assert_true(ring.get_shader_parameter(name) != null, "%s set" % name)
		assert_eq(ring.get_shader_parameter(name), terrain.get_shader_parameter(name), "%s is the ground's" % name)


## Night rain stays the approved one (7000 short upright drops of the 21000), the day draws them all.
func test_night_rain_is_the_approved_one() -> void:
	_weather.force_weather(Enums.Weather.RAIN)
	var rain: GPUParticles3D = _weather.get("_rain")
	var process: ParticleProcessMaterial = _weather.get("_rain_material")
	_env.apply_hour(23.0)
	_weather.snap()
	assert_almost(rain.amount_ratio * float(rain.amount), 7000.0, 50.0, "drops at night")
	assert_true((rain.draw_pass_1 as QuadMesh).size.is_equal_approx(Vector2(0.01, 0.3)), "the approved streak")
	assert_almost(_weather.day_share(23.0), 0.0, 0.0001)
	assert_true(absf(process.direction.x) < 0.2, "no lean, wind alone")
	var splash: GPUParticles3D = _weather.get("_splash")
	var streak: ShaderMaterial = _weather.get("_streak_material")
	var ring: ShaderMaterial = _weather.get("_ring_material")
	assert_almost(splash.amount_ratio * float(splash.amount), 3500.0, 50.0, "rings at night")
	var tint: Color = streak.get_shader_parameter(&"tint")
	var sky: Color = WorldEnvironmentController.current().last.sky_horizon_color * 1.15
	var bright: float = smoothstep(0.06, 0.32, sky.r * 0.299 + sky.g * 0.587 + sky.b * 0.114)
	assert_almost(tint.a, lerpf(0.85, 0.45, bright), 0.001, "the approved opacity, as on main: by the night sky between .85 and .45")
	assert_eq(streak.get_shader_parameter(&"near_fade"), Vector2(0.7, 6.0), "the approved near fade")
	assert_eq(streak.get_shader_parameter(&"min_px"), 0.0)
	assert_eq(streak.get_shader_parameter(&"far_alpha"), 1.0)
	assert_eq(ring.get_shader_parameter(&"day_share"), 0.0, "whole, full size rings everywhere")
	_env.quality_high = false
	_weather.snap()
	assert_almost(rain.amount_ratio * float(rain.amount), 7000.0, 50.0, "low quality keeps the night")
	_env.quality_high = true
	_weather.force_weather(Enums.Weather.STORM)
	_weather.snap()
	assert_almost(rain.amount_ratio * float(rain.amount), 14000.0, 50.0, "storm drops at night")
	assert_almost(splash.amount_ratio * float(splash.amount), 7000.0, 50.0, "storm rings at night")
	_weather.force_weather(Enums.Weather.DRIZZLE)
	_weather.snap()
	assert_true(rain.amount_ratio * float(rain.amount) <= 7001.0, "a night drizzle is no denser than the night rain")
	assert_true(splash.amount_ratio * float(splash.amount) <= 3501.0)
	_weather.force_weather(Enums.Weather.RAIN)
	_env.apply_hour(12.0)
	_weather.snap()
	assert_almost(rain.amount_ratio, 1.0, 0.001, "drops by day")
	assert_almost(_weather.day_share(12.0), 1.0, 0.0001)


func test_low_quality_draws_about_a_third_of_the_rain() -> void:
	_weather.force_weather(Enums.Weather.RAIN)
	_weather.snap()
	var rain: GPUParticles3D = _weather.get("_rain")
	var full: float = rain.amount_ratio
	_env.quality_high = false
	_weather.snap()
	assert_almost(rain.amount_ratio, full * _weather.tuning.rain_low_quality_share, 0.01)


## Godot draws the height field that stops the drops without bringing skinned bodies up to date: one nobody has looked at yet could
## stop the rain far around it. So people and animals are not in it, and every roof is.
func test_no_body_keeps_the_rain_off() -> void:
	var field: GPUParticlesCollisionHeightField3D = _weather.get_node("RainCeiling") as GPUParticlesCollisionHeightField3D
	for layer: int in [1, InnDressing.OUTSIDE_LAYER, HouseRoom.RENDER_LAYER, RoomFlames.LOFT_LAYER, RoomFlames.ROOM_LAYER]:
		assert_true(field.heightfield_mask & layer != 0, "layer %d keeps the rain off" % layer)
	for layer: int in [RainCover.LIVING_LAYER, OwnBody.LAYER, OwnBody.SHADE_LAYER, FpArms.LAYER_MASK]:
		assert_eq(field.heightfield_mask & layer, 0, "layer %d does not" % layer)
	for id: StringName in [&"npc_innkeeper", &"en_brigand"]:
		var a: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		_root.add_child(a)
		var skinned: int = 0
		for node: Node in a.find_children("*", "MeshInstance3D", true, false):
			var body: MeshInstance3D = node as MeshInstance3D
			if body.skin != null:
				skinned += 1
				assert_eq(body.layers & field.heightfield_mask, 0, "%s: %s" % [id, body.name])
				assert_true(body.layers & _lamps[0].light_cull_mask != 0, "%s: lamps light %s" % [id, body.name])
		assert_true(skinned > 0, "%s has a skinned body" % id)


func test_no_grave_keeps_the_rain_off() -> void:
	var pit: GravePit = (load(BurialDirector.pit_scene) as PackedScene).instantiate() as GravePit
	_root.add_child(pit)
	var common: CommonGrave = (load(BurialDirector.common_scene) as PackedScene).instantiate() as CommonGrave
	common.depth = 1.0
	common.dead = 3
	_root.add_child(common)
	for grave: Node3D in [pit, common]:
		var changing: int = 0
		for node: Node in grave.find_children("*", "MeshInstance3D", true, false):
			var it: MeshInstance3D = node as MeshInstance3D
			if it.get_blend_shape_count() > 0:
				changing += 1
				assert_eq(it.layers & RainCover.FIELD_MASK, 0, "%s of a %s changes its shape" % [it.name, grave.name])
		assert_true(changing > 0, "a %s has something that changes its shape" % grave.name)


func test_a_room_layer_stays_on_a_body_left_out() -> void:
	var body: MeshInstance3D = MeshInstance3D.new()
	_root.add_child(body)
	body.layers = RainCover.WORLD_LAYER | RoomFlames.ROOM_LAYER
	RainCover.spare(body)
	assert_eq(body.layers, RainCover.WORLD_LAYER | RoomFlames.ROOM_LAYER, "a thing without a skin keeps the rain off")
	body.skin = Skin.new()
	RainCover.leave_out(_root)
	assert_eq(body.layers, RainCover.LIVING_LAYER | RoomFlames.ROOM_LAYER)
