extends TestCase
## M1-09: the inn and the gate come in through PlaceLoader in the static slice; a bot walks from the
## doorstep through both doors to the bed; every room has a floor of the inn under it; the lantern pole
## light is a `lamp`; the indoor volume tells the ambience.

const WORLD: String = "res://scenes/world/slice_world_static.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const FLOOR_GROUND: float = 0.06
const FLOOR_UPPER: float = 3.0

var _tree: SceneTree
var _port: SubViewport
var _world: Node3D
var _inn: Node3D
var _p: Player


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_world = (load(WORLD) as PackedScene).instantiate() as Node3D
	_port.add_child(_world)
	await _frames(3)
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	if loader != null:
		_inn = loader.place(&"poi_inn")


func after_each() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_p = null
		_inn = null
		await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _spawn(local: Vector3) -> void:
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(_p)
	var has_interactor: bool = false
	for c: Node in _p.get_children():
		has_interactor = has_interactor or c is PlayerInteractor
	if not has_interactor:
		_p.add_child(PlayerInteractor.new())
	_p.global_position = _inn.to_global(local)
	_p.feed(PlayerCommand.new())
	await _frames(20)


func _walk_to_local(x: float, z: float, tol: float = 0.25) -> void:
	var target: Vector3 = _inn.to_global(Vector3(x, 0.0, z))
	_p.head.rotation.x = 0.0
	for i: int in range(1200):
		var dx: float = target.x - _p.global_position.x
		var dz: float = target.z - _p.global_position.z
		if Vector2(dx, dz).length() < tol:
			break
		_p.rotation.y = atan2(-dx, -dz)
		_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	_p.feed(PlayerCommand.new())
	await _frames(10)


func _aim_at_local(local: Vector3) -> void:
	var d: Vector3 = _inn.to_global(local) - _p.camera.global_position
	_p.rotation.y = atan2(-d.x, -d.z)
	_p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _open(door: Door, local_center: Vector3) -> void:
	_aim_at_local(local_center)
	await _frames(3)
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))
	await _frames(2)
	_p.feed(PlayerCommand.new())
	await _frames(50)
	assert_eq(door.state(), Enums.DoorState.OPEN, "%s opened" % door.name)


func _floor_hit(local: Vector3) -> Dictionary:
	var from: Vector3 = _inn.to_global(local + Vector3(0.0, 1.5, 0.0))
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, Layers.WORLD)
	return PhysicsServer3D.space_get_direct_state(_inn.get_world_3d().space).intersect_ray(q)


func test_places_load_through_the_loader() -> void:
	assert_not_null(_inn, "poi_inn placed")
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	assert_not_null(loader.place(&"poi_gate"), "poi_gate placed")
	assert_not_null(_inn.get_node_or_null("WakePoint"), "wake point")
	var found: Array[Node] = _inn.find_children("*", "SleepSpot", true, false)
	assert_eq(found.size(), 1, "one bed")
	var centre: Vector3 = _inn.global_position
	assert_almost(centre.x, 18.0, 0.01)
	assert_almost(centre.z, 92.0, 0.01)


func test_every_room_has_the_inns_floor_under_it() -> void:
	await _frames(10)
	var rooms: Dictionary = {
		"common": [Vector3(-1.0, FLOOR_GROUND, -0.8), FLOOR_GROUND],
		"common_back": [Vector3(-2.0, FLOOR_GROUND, -6.5), FLOOR_GROUND],
		"stair_foot": [Vector3(-4.8, FLOOR_GROUND, -2.0), FLOOR_GROUND],
		"corridor": [Vector3(1.0, FLOOR_UPPER, -7.0), FLOOR_UPPER],
		"loft": [Vector3(-2.5, FLOOR_UPPER, -3.0), FLOOR_UPPER],
		"safe_room": [Vector3(1.2, FLOOR_UPPER, -4.3), FLOOR_UPPER],
		"safe_room_front": [Vector3(3.3, FLOOR_UPPER, -2.0), FLOOR_UPPER],
	}
	var shell: Node = _inn.get_node("ShellBody")
	for key: String in rooms:
		var entry: Array = rooms[key]
		var local: Vector3 = entry[0]
		var want: float = entry[1]
		# the ray starts 1.5 m above the room floor, so it cannot start below the upper floor
		var hit: Dictionary = _floor_hit(local)
		assert_false(hit.is_empty(), "%s: ray down hits something" % key)
		if hit.is_empty():
			continue
		var collider: Node = hit["collider"]
		assert_true(collider == shell, "%s: floor is the inn (hit %s)" % [key, collider.name])
		var hit_pos: Vector3 = hit["position"]
		var local_hit: Vector3 = _inn.to_local(hit_pos)
		assert_almost(local_hit.y, want, 0.05, "%s: floor height" % key)


func test_lantern_pole_light_is_a_lamp() -> void:
	var light: OmniLight3D = _inn.get_node("Lamps/LanternPole") as OmniLight3D
	assert_not_null(light)
	assert_true(light.is_in_group(GroupNames.LAMP), "in group lamp")
	assert_true(light.omni_range >= 60.0, "carries 60 m")
	var night: NightLights = _inn.get_node("NightLights") as NightLights
	night.hour_override = 23.0
	night.apply(night.level)
	night.apply(1.0)
	assert_true(light.visible and light.light_energy > 1.0, "burns at night")
	night.apply(0.0)
	assert_false(light.visible, "off by day")


## VIS-24: the pole lantern's glass burns amber, not white, behind iron; its light on the ground is as approved.
func test_the_pole_lantern_is_amber_glass_behind_iron() -> void:
	var glass: MeshInstance3D = _inn.get_node("LanternGlass") as MeshInstance3D
	var iron: MeshInstance3D = _inn.get_node("LanternIron") as MeshInstance3D
	var night: NightLights = _inn.get_node("NightLights") as NightLights
	var mat: StandardMaterial3D = glass.mesh.surface_get_material(0) as StandardMaterial3D
	assert_true(night.materials.has(mat), "the clock fades the glass")
	night.apply(1.0)
	assert_true(mat.emission_energy_multiplier > 1.0 and mat.emission_energy_multiplier <= 4.0, "amber, not burnt out")
	night.apply(0.0)
	assert_almost(mat.emission_energy_multiplier, 0.0, 0.001, "dark by day")
	assert_true(mat.albedo_color.get_luminance() < 0.15, "smoked glass by day")
	assert_true(mat.emission.r > 3.0 * mat.emission.b, "amber light")
	assert_false(mat.disable_fog, "fog weather dims it, as it dims all else")
	_assert_far_point(_inn, night)
	var pane: AABB = glass.get_aabb()
	var frame: AABB = iron.get_aabb()
	assert_true(frame.encloses(pane), "iron outside the glass on every side")
	var light: OmniLight3D = _inn.get_node("Lamps/LanternPole") as OmniLight3D
	assert_almost(light.position.distance_to(pane.get_center()), 0.0, 0.01, "the light stays in the lantern")
	assert_almost(light.omni_range, 60.0, 0.001)


## VIS-24: the far point is hidden while its place's lights are out, and never takes the engine's fog, which would add
## the fog's colour over the whole card (a pale oval by day or at dawn); it dims itself by the fog instead.
func _assert_far_point(place: Node3D, night: NightLights) -> void:
	var far: LanternFar = place.get_node("LanternFar") as LanternFar
	assert_true(far.night == night, "it follows the place's lights")
	night.apply(0.0)
	far.update(night.level, null)
	assert_false(far.visible, "hidden by day")
	night.apply(1.0)
	var air: Environment = Environment.new()
	air.fog_enabled = true
	air.fog_density = 0.9
	far.update(night.level, air)
	assert_true(far.visible, "lit at night")
	var mat: ShaderMaterial = far.material_override as ShaderMaterial
	var v: Variant = mat.get_shader_parameter(&"fog_density")
	var told: float = v if v is float else -1.0
	assert_almost(told, 0.9, 0.001, "it is told the scene's fog")
	var fade: Variant = mat.get_shader_parameter(&"fade_m")
	var fade_m: Vector2 = fade if fade is Vector2 else Vector2.ZERO
	var from_m: float = fade_m.x
	assert_true(from_m >= 18.0, "the near look is the lantern alone")
	var code: String = mat.shader.code
	assert_true(code.contains("fog_disabled") and code.contains("blend_add"), "no fog colour, only its own light")
	assert_false(code.contains("depth_test_disabled"), "walls hide it")


## P3-84: the north gate hangs the same lantern as the inn's pole; its light on the ground is as it was.
func test_the_gate_lantern_is_the_inns() -> void:
	var gate: Node3D = (load("res://scenes/world/poi/poi_gate.tscn") as PackedScene).instantiate() as Node3D
	_world.add_child(gate)     # its NightLights reads the lamps when it enters the tree
	var glass: MeshInstance3D = gate.get_node("LanternGlass") as MeshInstance3D
	var inn_glass: MeshInstance3D = _inn.get_node("LanternGlass") as MeshInstance3D
	assert_almost(glass.get_aabb().size.distance_to(inn_glass.get_aabb().size), 0.0, 0.001, "the same glass")
	assert_true((gate.get_node("LanternIron") as MeshInstance3D).get_aabb().encloses(glass.get_aabb()), "behind iron")
	var night: NightLights = gate.get_node("NightLights") as NightLights
	assert_true(night.materials.has(glass.mesh.surface_get_material(0)), "the clock fades the glass")
	_assert_far_point(gate, night)
	var far_mat: ShaderMaterial = (gate.get_node("LanternFar") as LanternFar).material_override as ShaderMaterial
	var share: Variant = far_mat.get_shader_parameter(&"fog_share")
	var held: float = share if share is float else 1.0
	assert_true(held < 1.0, "the gate point is held down in fog weather only")
	var light: OmniLight3D = gate.get_node("Lamps/GateLantern") as OmniLight3D
	assert_almost(light.light_energy, 2.0, 0.001)
	assert_almost(light.omni_range, 32.0, 0.001)
	assert_almost(light.position.y, 3.26, 0.001)
	assert_almost(light.position.z, 0.4, 0.001)
	gate.free()


func test_the_indoor_zone_tells_the_ambience() -> void:
	await _spawn(Vector3(-1.0, 0.0, 3.0))
	await _walk_to_local(-1.0, 1.0)
	assert_false(Audio.ambience.indoors, "outside on the doorstep")
	var front: Door = _inn.get_node("Doors/FrontDoor") as Door
	front.set_state(Enums.DoorState.OPEN)
	await _frames(40)
	await _walk_to_local(-1.0, -3.0)
	await _frames(5)
	assert_true(Audio.ambience.indoors, "indoors in the common room")
	await _walk_to_local(-1.0, 3.0)
	await _frames(5)
	assert_false(Audio.ambience.indoors, "outside again")


func test_bot_walks_from_the_entrance_to_the_bed_through_both_doors() -> void:
	await _spawn(Vector3(-1.0, 0.0, 3.0))
	var front: Door = _inn.get_node("Doors/FrontDoor") as Door
	var room: Door = _inn.get_node("Doors/RoomDoor") as Door
	assert_eq(front.state(), Enums.DoorState.CLOSED)
	await _walk_to_local(-1.0, 1.3)
	await _open(front, Vector3(-1.0, 1.1, 0.0))
	await _walk_to_local(-1.0, -1.5)
	var l1: Vector3 = _inn.to_local(_p.global_position)
	assert_true(l1.z < -1.0 and l1.y < 0.5, "inside the common room %s" % l1)
	for wp: Vector2 in [Vector2(-2.6, -1.3), Vector2(-4.8, -1.3), Vector2(-4.8, -2.3), Vector2(-4.8, -5.0), Vector2(-4.8, -7.0)]:
		await _walk_to_local(wp.x, wp.y)
	var l2: Vector3 = _inn.to_local(_p.global_position)
	assert_true(l2.y > 2.8, "climbed the stair %s" % l2)
	await _walk_to_local(-3.0, -7.0)
	await _walk_to_local(0.0, -7.0)
	await _walk_to_local(1.0, -6.8)
	await _open(room, Vector3(1.0, FLOOR_UPPER + 1.1, -6.0))
	await _walk_to_local(1.0, -5.2)
	var wake: Marker3D = _inn.get_node("WakePoint") as Marker3D
	await _walk_to_local(wake.position.x, wake.position.z, 0.3)
	var l3: Vector3 = _inn.to_local(_p.global_position)
	assert_true(Vector2(l3.x - wake.position.x, l3.z - wake.position.z).length() < 0.4, "at the bed %s" % l3)
	assert_almost(l3.y, FLOOR_UPPER, 0.15, "upstairs")
	var spot: SleepSpot = _inn.find_children("*", "SleepSpot", true, false)[0] as SleepSpot
	_aim_at_local(spot.position)
	await _frames(3)
	assert_true(spot.global_position.distance_to(_p.global_position) < 2.5, "bed within reach")



func test_the_loft_is_reachable_from_the_corridor() -> void:
	await _spawn(Vector3(-2.0, FLOOR_UPPER + 0.1, -7.0))
	for wp: Vector2 in [Vector2(-1.0, -6.8), Vector2(-1.0, -5.0), Vector2(-2.5, -3.0), Vector2(-5.0, -1.5)]:
		await _walk_to_local(wp.x, wp.y)
	var l: Vector3 = _inn.to_local(_p.global_position)
	assert_true(Vector2(l.x + 5.0, l.z + 1.5).length() < 0.5, "in the loft's far corner %s" % l)
	assert_almost(l.y, FLOOR_UPPER, 0.15, "upstairs")


## P3-Z3: the bed is used from the room it stands in, not through the floor from the common room below (the playtest).
func test_the_bed_is_not_offered_from_the_room_below() -> void:
	var spot: SleepSpot = _inn.find_children("*", "SleepSpot", true, false)[0] as SleepSpot
	await _spawn(Vector3(spot.position.x, FLOOR_GROUND, spot.position.z + 0.6))
	var offered: Array[String] = []
	for dx: float in [-1.0, -0.5, 0.0, 0.5]:
		for dz: float in [-1.0, 0.0, 0.6, 1.2]:
			_p.global_position = _inn.to_global(Vector3(spot.position.x + dx, FLOOR_GROUND, spot.position.z + dz))
			for up: float in [0.0, -0.6, 0.6]:
				_aim_at_local(spot.position + Vector3(up, 0.0, up * 0.5))
				await _frames(2)
				if _interactor().focused() == spot.interactable:
					offered.append("%.1f,%.1f" % [dx, dz])
	assert_true(offered.is_empty(), "the bed offered from below at %s" % str(offered))
	# and beside it, upstairs, it is
	_p.global_position = _inn.to_global((_inn.get_node("WakePoint") as Marker3D).position)
	await _frames(20)
	_aim_at_local(spot.position)
	await _frames(3)
	assert_true(_interactor().focused() == spot.interactable, "offered beside the bed")


func _interactor() -> PlayerInteractor:
	for c: Node in _p.get_children():
		if c is PlayerInteractor:
			return c as PlayerInteractor
	return null
