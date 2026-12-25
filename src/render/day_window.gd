class_name DayWindow
extends Node3D
## MOOD-12: by day one small window lights a room (which, and where its window is: DayWindowRoom). The room's own surfaces keep a small share of the
## sky's ambient light, a broad shadowless spot from the window lights them and whoever stands there, and a faint shaft
## with dust hangs in it. No probe, no global light in real time and no shadow map. All of it follows the sky (hour and
## weather) and is gone when the night's one flame takes over (MOOD-3), over the hours RoomFlameTuning gives. By night
## nothing differs from a room without a window. tools/world/build_inn.gd makes the children and the room's shell mesh.
## The rented room's window is lit all day; the others only while the eye is upstairs or at the stair (P3-105), coming
## and going softly, so that their spots cost nothing elsewhere.

const SHAFT_SHADER: String = "res://shaders/window_shaft.gdshader"
const WORLD_SHADER: String = "res://shaders/master_world.gdshader"
const JUMP_M: float = 1.5       # an eye that moved this far in one frame was put there: no soft change

@export var room: DayWindowRoom

var lit: float = 0.0            # 0..1: how much of its light the window gives, by where the eye stands
var _last_eye: Vector3 = Vector3(INF, INF, INF)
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
	if room == null:     # a scene built before the rooms were data holds the rented room's window only
		room = load(DayWindowRoom.PATHS[0]) as DayWindowRoom
	lit = 1.0 if room.always_lit else 0.0
	_patch = get_node("Patch") as SpotLight3D
	_shaft = get_node("Shaft") as MeshInstance3D
	_dust = get_node("Dust") as GPUParticles3D
	var quad: QuadMesh = _dust.draw_pass_1 as QuadMesh
	_dust_material = (quad.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	_dust.material_override = _dust_material
	_shaft_material = ShaderMaterial.new()
	_shaft_material.shader = load(SHAFT_SHADER) as Shader
	_shaft.material_override = _shaft_material
	_shaft_material.set_shader_parameter(&"edge_fade", room.shaft_edge_fade)
	_patch.spot_range = tuning.light_range_m
	_patch.spot_angle = room.light_angle_deg if room.light_angle_deg > 0.0 else tuning.light_angle_deg
	_patch.transform = Transform3D(Basis.IDENTITY, room.light_from).looking_at(room.light_to, Vector3.UP)
	_patch.spot_angle_attenuation = tuning.light_softness
	_patch.spot_attenuation = tuning.light_falloff
	_patch.light_color = tuning.light_color
	if room.door_fill:
		_make_door_fill()
	adopt.call_deferred()


func _make_door_fill() -> void:
	_door_fill = SpotLight3D.new()
	_door_fill.name = "DoorFill"
	_door_fill.transform = Transform3D(Basis.IDENTITY, room.door_fill_from).looking_at(room.door_fill_at, Vector3.UP)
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


## The room's own things (on its layer) get their own copy of their materials. The door has a layer of its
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
		if mesh.layers & room.layer == 0:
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
	var camera: Camera3D = get_viewport().get_camera_3d()
	var inn: Node3D = get_parent() as Node3D
	if camera != null and inn != null:
		stand(inn.to_local(camera.global_position), delta)
	_scan_in -= delta
	if _scan_in <= 0.0 and _day > 0.0:     # by night the window takes no part
		_scan_in = tuning.scan_s
		find_people()
	update(controller.hour(), sky_of(controller.last), controller.weather_mix(tuning.weather_share))


## The window follows the eye at `eye` (from the inn's origin).
func stand(eye: Vector3, delta: float) -> void:
	var wanted: float = 1.0 if room.always_lit or room.stands_in(eye) else 0.0
	var jumped: bool = eye.distance_to(_last_eye) > JUMP_M
	_last_eye = eye
	lit = wanted if jumped else move_toward(lit, wanted, delta / maxf(tuning.switch_s, 0.001))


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
			gone.layers &= ~room.layer
			_people.remove_at(i)
	for g: GeometryInstance3D in here:
		if g.layers & room.layer == 0:
			g.layers |= room.layer
			_people.append(g)


## Writes the room's light for `hour` under a sky of brightness `sky`; `weather` is the share of it the weather lets
## through (tests call it directly).
func update(hour: float, sky: float, weather: float = 1.0) -> void:
	var day: float = day_share(hour, _curve, _flame_tuning)
	var raw: float = sky / maxf(tuning.sky_at_full, 0.001)
	var bright: float = clampf(raw, tuning.sky_floor, 1.0) * weather
	# under a low sky (morning, early evening) the room keeps more of the ambient light, or it goes black
	var kept: float = lerpf(tuning.ambient_share_dim, tuning.ambient_share, smoothstep(0.35, 0.95, raw)) * weather
	var share: float = lerpf(1.0, kept, day * room.dim)
	_day = day
	if not is_equal_approx(share, _share):
		_share = share
		var door: Vector4 = _doorway()
		var beyond: float = lerpf(1.0, kept, day * room.doorway_dim)
		for m: ShaderMaterial in _materials.values():
			m.set_shader_parameter(&"ambient_share", share)
			if room.doorway_reach_m > 0.0:
				m.set_shader_parameter(&"ambient_door", door)
				m.set_shader_parameter(&"ambient_door_share", beyond)
	_patch.light_energy = tuning.light_energy * room.light_scale * bright * day * lit
	_patch.visible = _patch.light_energy > 0.01
	# whatever the weather: the way out has to be found
	if _door_fill != null:
		_door_fill.light_energy = tuning.door_fill_energy * day * lit
		_door_fill.visible = _door_fill.light_energy > 0.0
	_shaft.visible = _patch.visible
	_dust.visible = _patch.visible
	_shaft_material.set_shader_parameter(&"tint", Color(tuning.light_color, tuning.shaft_alpha * bright * day * lit))
	_dust_material.albedo_color = Color(tuning.light_color, tuning.dust_alpha * bright * day * lit)
	var lamps: Node = get_parent().get_node_or_null("Lamps")
	var masked: int = 1 if day > 0.0 else 0
	if lamps == null or masked == _masked:
		return
	_masked = masked
	for lamp_name: String in room.other_lamps:
		var lamp: Light3D = lamps.get_node_or_null(lamp_name) as Light3D
		if lamp == null:
			continue
		if day > 0.0:
			lamp.light_cull_mask &= ~room.layer
		else:
			lamp.light_cull_mask |= room.layer


func _doorway() -> Vector4:
	var inn: Node3D = get_parent() as Node3D
	var at: Vector3 = inn.to_global(room.doorway) if inn != null and inn.is_inside_tree() else room.doorway
	return Vector4(at.x, at.y, at.z, room.doorway_reach_m)


func _inside(inn: Node3D, box: AABB) -> bool:
	return room.holds((inn.global_transform.affine_inverse() * box).get_center(), 0.2)
