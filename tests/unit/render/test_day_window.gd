extends TestCase
## MOOD-12 (trial): the rented room's one window by day. It follows the sky, is gone at night without a step, casts no
## shadow, and the lamps it sends out by day still count for the rules that read lamps.

const PLACE: String = "res://scenes/world/poi/poi_inn.tscn"
const NOON_SKY: float = 0.766


func _made() -> Node3D:
	var place: Node3D = (load(PLACE) as PackedScene).instantiate() as Node3D
	(Engine.get_main_loop() as SceneTree).root.add_child(place)
	return place


func _done(place: Node3D) -> void:
	(Engine.get_main_loop() as SceneTree).root.remove_child(place)
	place.free()


func _outside() -> Environment:
	var e: Environment = Environment.new()
	e.ambient_light_color = Color(0.5, 0.55, 0.65)
	e.ambient_light_energy = 1.1
	return e


func test_noon_lights_the_room_and_night_takes_it_all_away() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var probe: ReflectionProbe = window.get_node("Probe") as ReflectionProbe
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	var dust: GPUParticles3D = window.get_node("Dust") as GPUParticles3D
	window.update(12.0, NOON_SKY, _outside())
	assert_true(probe.visible and patch.visible and dust.visible, "by day")
	assert_false(patch.shadow_enabled, "no shadow map")
	assert_false(patch.is_in_group(GroupNames.LAMP), "no lamp to any rule")
	var clear: float = patch.light_energy
	window.update(12.0, NOON_SKY * 0.45, _outside())
	assert_almost(patch.light_energy, clear * 0.45, 0.05, "a storm's sky gives less")
	window.update(23.0, 0.06, _outside())
	assert_false(probe.visible or patch.visible or dust.visible, "gone at night: the one flame has the room")
	_done(place)


func test_the_patch_does_not_reach_a_head_downstairs() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	var aim: Vector3 = -patch.global_transform.basis.z
	var steepest: float = maxf(acos(-aim.y) - deg_to_rad(patch.spot_angle), 0.0)    # the cone's ray closest to straight down
	var lowest: float = patch.global_position.y - patch.spot_range * cos(steepest) - place.global_position.y
	assert_true(lowest > 1.5, "no shadow, so the floor does not stop it: the cone ends at %.2f m" % lowest)
	_done(place)


func test_no_step_over_the_day() -> void:
	var place: Node3D = _made()
	var window: DayWindow = place.get_node("DayWindow") as DayWindow
	var probe: ReflectionProbe = window.get_node("Probe") as ReflectionProbe
	var patch: SpotLight3D = window.get_node("Patch") as SpotLight3D
	var out: Environment = _outside()
	var energy: float = -1.0
	var share: float = -1.0
	var hour: float = 0.0
	while hour <= 24.0:
		window.update(hour, NOON_SKY, out)
		var e: float = patch.light_energy
		var s: float = probe.intensity if probe.visible else 0.0
		if energy >= 0.0:
			assert_true(absf(e - energy) < 0.5, "patch at %.2f" % hour)
			assert_true(absf(s - share) < 0.06, "probe at %.2f" % hour)
		energy = e
		share = s
		hour += 0.005      # the lamps' own on and off take about a third of an hour; a step would show at any size
	_done(place)
