class_name DayWindow
extends Node3D
## MOOD-12 (trial): by day one small window lights the rented room. The room's own surfaces keep a small share of the
## sky's ambient light, a broad shadowless spot from the window lights them and whoever stands there, and a faint shaft
## with dust hangs in it. No probe, no global light in real time and no shadow map. All of it follows the sky (hour and
## weather) and is gone when the night's one flame takes over (MOOD-3), over the hours RoomFlameTuning gives. By night
## nothing differs from a room without a window. tools/world/build_inn.gd makes the children and the Room mesh.

const SHAFT_SHADER: String = "res://shaders/window_shaft.gdshader"
const WORLD_SHADER: String = "res://shaders/master_world.gdshader"
## Lamps of other places that shine through the walls by day: they skip the room while the window lights it.
const OTHER_LAMPS: PackedStringArray = ["Loft", "Corridor", "StairTop", "StairFoot", "TableA", "TableB"]

var tuning: DayWindowTuning
var _flame_tuning: RoomFlameTuning
var _curve: NightLightsCurve
var _door_fill: SpotLight3D
var _patch: SpotLight3D
var _shaft: MeshInstance3D
var _shaft_material: ShaderMaterial
var _dust: GPUParticles3D
var _dust_material: StandardMaterial3D
var _materials: Dictionary[Material, ShaderMaterial] = {}
var _people: Array[GeometryInstance3D] = []
var _scan_in: float = 0.0
var _day: float = 0.0
var _share: float = -1.0       # what the materials carry
var _masked: int = -1          # 1: the other lamps skip the room; 0: they do not; -1: not written yet


func _ready() -> void:
	tuning = load(DayWindowTuning.PATH) as DayWindowTuning
	_flame_tuning = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_curve = load(NightLights.CURVE_PATH) as NightLightsCurve
	_patch = get_node("Patch") as SpotLight3D
	_shaft = get_node("Shaft") as MeshInstance3D
	_dust = get_node("Dust") as GPUParticles3D
	var quad: QuadMesh = _dust.draw_pass_1 as QuadMesh
	_dust_material = (quad.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	_dust.material_override = _dust_material
	_shaft_material = ShaderMaterial.new()
	_shaft_material.shader = load(SHAFT_SHADER) as Shader
	_shaft.material_override = _shaft_material
	_patch.spot_range = tuning.light_range_m
	_patch.spot_angle = tuning.light_angle_deg
	_patch.spot_angle_attenuation = tuning.light_softness
	_patch.spot_attenuation = tuning.light_falloff
	_patch.light_color = tuning.light_color
	_make_door_fill()
	adopt.call_deferred()


func _make_door_fill() -> void:
	_door_fill = SpotLight3D.new()
	_door_fill.name = "DoorFill"
	_door_fill.transform = Transform3D(Basis.IDENTITY, tuning.door_fill_from).looking_at(tuning.door_fill_at, Vector3.UP)
	_door_fill.light_cull_mask = RoomFlames.DOOR_LAYER      # no shadow: the door and nothing else
	_door_fill.light_color = tuning.light_color
	_door_fill.light_specular = 0.0
	_door_fill.spot_range = tuning.door_fill_range_m
	_door_fill.spot_angle = tuning.door_fill_angle_deg
	_door_fill.shadow_enabled = false
	add_child(_door_fill)


## The day's share in the room: 1 by day, 0 once its night lamps are up.
static func day_share(hour: float, curve: NightLightsCurve, flames: RoomFlameTuning) -> float:
	return 1.0 - RoomFlames.window_night(hour, curve.level(hour, 0.5), flames)


## The sky's brightness, linear, which the hour and the weather set.
static func sky_of(key: LightKey) -> float:
	return key.sky_horizon_color.srgb_to_linear().get_luminance() * key.sky_energy


## The room's own things (on RoomFlames.ROOM_LAYER) get their own copy of their materials. The door has a layer of its
## own (InnDressing) and keeps its full ambient light: it is used from both sides and must not sink into the dark.
func adopt() -> void:
	var inn: Node3D = get_parent() as Node3D
	if inn == null or not inn.is_inside_tree():
		return
	for n: Node in inn.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = n as MeshInstance3D
		# the room's things were put on their layer when the inn was built and dressed: changing a mesh's layers here,
		# with lamps already on it, made the engine crash at shutdown
		if mesh.mesh == null:
			continue
		if mesh.layers & RoomFlames.ROOM_LAYER == 0:
			continue
		for surface: int in range(mesh.mesh.get_surface_count()):
			var own: ShaderMaterial = mesh.get_active_material(surface) as ShaderMaterial
			if own == null or own.shader == null or own.shader.resource_path != WORLD_SHADER:
				continue
			if not _materials.has(own):
				_materials[own] = own.duplicate() as ShaderMaterial
			mesh.set_surface_override_material(surface, _materials[own])
	_share = -1.0


func _process(delta: float) -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller == null or controller.last == null:
		return
	_scan_in -= delta
	if _scan_in <= 0.0 and _day > 0.0:     # by night the window takes no part
		_scan_in = tuning.scan_s
		find_people()
	update(controller.hour(), sky_of(controller.last), controller.weather_mix(tuning.weather_share))


## People standing in the room take the window's light too; those who have left it give the layer back. Only who came
## or went is touched: a change of layers under lamps is not free and once crashed the engine at shutdown.
func find_people() -> void:
	var inn: Node3D = get_parent() as Node3D
	var here: Dictionary[GeometryInstance3D, bool] = {}
	if inn != null and inn.is_inside_tree():
		for actor: Node in get_tree().get_nodes_in_group(GroupNames.ACTOR):
			var body: Node3D = actor as Node3D
			if body == null or not _inside(inn, AABB(body.global_position + Vector3(0.0, 1.0, 0.0), Vector3.ZERO)):
				continue
			for n: Node in body.find_children("*", "GeometryInstance3D", true, false):
				here[n as GeometryInstance3D] = true
	for i: int in range(_people.size() - 1, -1, -1):
		var gone: GeometryInstance3D = _people[i]
		if not is_instance_valid(gone):
			_people.remove_at(i)
		elif not here.has(gone):
			gone.layers &= ~RoomFlames.ROOM_LAYER
			_people.remove_at(i)
	for g: GeometryInstance3D in here:
		if g.layers & RoomFlames.ROOM_LAYER == 0:
			g.layers |= RoomFlames.ROOM_LAYER
			_people.append(g)


## Writes the room's light for `hour` under a sky of brightness `sky`; `weather` is the share of it the weather lets
## through (tests call it directly).
func update(hour: float, sky: float, weather: float = 1.0) -> void:
	var day: float = day_share(hour, _curve, _flame_tuning)
	var raw: float = sky / maxf(tuning.sky_at_full, 0.001)
	var bright: float = clampf(raw, tuning.sky_floor, 1.0) * weather
	# under a low sky (morning, early evening) the room keeps more of the ambient light, or it goes black
	var kept: float = lerpf(tuning.ambient_share_dim, tuning.ambient_share, smoothstep(0.35, 0.95, raw)) * weather
	var share: float = lerpf(1.0, kept, day)
	_day = day
	if not is_equal_approx(share, _share):
		_share = share
		for m: ShaderMaterial in _materials.values():
			m.set_shader_parameter(&"ambient_share", share)
	_patch.light_energy = tuning.light_energy * bright * day
	_patch.visible = _patch.light_energy > 0.01
	# whatever the weather: the way out has to be found
	_door_fill.light_energy = tuning.door_fill_energy * day
	_door_fill.visible = day > 0.0
	_shaft.visible = _patch.visible
	_dust.visible = _patch.visible
	_shaft_material.set_shader_parameter(&"tint", Color(tuning.light_color, tuning.shaft_alpha * bright * day))
	_dust_material.albedo_color = Color(tuning.light_color, tuning.dust_alpha * bright * day)
	var lamps: Node = get_parent().get_node_or_null("Lamps")
	var masked: int = 1 if day > 0.0 else 0
	if lamps == null or masked == _masked:
		return
	_masked = masked
	for lamp_name: String in OTHER_LAMPS:
		var lamp: Light3D = lamps.get_node_or_null(lamp_name) as Light3D
		if lamp == null:
			continue
		if day > 0.0:
			lamp.light_cull_mask &= ~RoomFlames.ROOM_LAYER
		else:
			lamp.light_cull_mask |= RoomFlames.ROOM_LAYER


static func _inside(inn: Node3D, box: AABB) -> bool:
	return InnDressing.ROOM_BOX.grow(0.2).has_point((inn.global_transform.affine_inverse() * box).get_center())
