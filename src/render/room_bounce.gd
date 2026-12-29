class_name RoomBounce
extends Node3D
## Baked bounced light in one room, a child of the building's root. The shaders hold one room at a time: each frame the
## room nearest the camera writes its box, its texture and what its lamps give now (they flicker) into the g_room_*
## globals. With no room in reach, or when that room leaves the tree, the size is zero and the shaders add nothing.
## Village homes stand close together: seen from between two of them, the light of the nearer one comes in with the distance to the other
## (share_of); and outside, a home gives way to the inn, the church and the smithy (RoomBounceDef.yields_m).

const GROUP: StringName = &"room_bounce"
const OUT_M: float = 0.8                         # this far from its box one is outside a room

@export var def: RoomBounceDef

## What the globals were last given (the texture as its RID). Reading them back from the server is slow.
static var written: Dictionary[StringName, Variant] = {}
static var _active: RoomBounce
static var _held: Texture3D                      # the materials keep its RID after the room is gone, so it has to stay alive
static var _frame: int = -1
static var _share: float = 0.0                   # of the active room's light that is shown, 0 to 1

var _tuning: RoomBounceTuning
var _curve: NightLightsCurve
var _flames: RoomFlameTuning
var _colors: Dictionary[NodePath, Color] = {}   # each lamp's hue, linear, at luminance 1
var _colors_day: float = -1.0                   # the day's share they were read at


func _init() -> void:
	process_priority = FlameMotion.ORDER_FLAMES + 1      # after the flames have written the lamps


func _enter_tree() -> void:
	add_to_group(GROUP)
	_tuning = load(RoomBounceTuning.PATH) as RoomBounceTuning
	_curve = load(NightLights.CURVE_PATH) as NightLightsCurve
	_flames = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_colors.clear()


func _exit_tree() -> void:
	if _active == self:
		_clear()


func _process(_delta: float) -> void:
	var frame: int = Engine.get_process_frames()
	if frame == _frame:      # one room chooses for all
		return
	_frame = frame
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		_clear()
		return
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	step(get_tree(), camera.global_position, controller.hour() if controller != null else Clock.now_hours())


## Chooses the room for an eye at `eye` (world) and writes its light (tests call it directly).
static func step(tree: SceneTree, eye: Vector3, hour: float) -> void:
	var best: RoomBounce = null
	var best_m: float = INF
	var next_m: float = INF
	for n: Node in tree.get_nodes_in_group(GROUP):
		var room: RoomBounce = n as RoomBounce
		var m: float = room.distance_to(eye)
		if room.def != null:
			m += room.def.yields_m * smoothstep(0.0, OUT_M, m)
		if m < best_m:
			next_m = best_m
			best = room
			best_m = m
		else:
			next_m = minf(next_m, m)
	if best != null and best_m > best._tuning.reach_m:
		best = null
	if best == null:
		_clear()
		return
	_active = best
	var clear: float = smoothstep(0.0, best._tuning.fade_m, minf(next_m - best_m, best._tuning.reach_m - best_m))
	_share = lerpf(1.0, clear, smoothstep(0.0, OUT_M, best_m))      # whoever stands in a room sees all of its light
	best._write(hour, eye)


## How much of its baked light the building `root` shows now: 0 for all but the one whose room the shaders hold.
static func share_of(root: Node) -> float:
	return _share if is_instance_valid(_active) and _active.get_parent() == root else 0.0


## Metres from `eye` (world) to the room's box, 0 inside; INF for a room with nothing to show.
func distance_to(eye: Vector3) -> float:
	var root: Node3D = get_parent() as Node3D
	if root == null or def == null or def.texture == null or not def.box.has_volume():
		return INF
	var at: Vector3 = root.global_transform.affine_inverse() * eye
	return at.distance_to(at.clamp(def.box.position, def.box.end))


static func _clear() -> void:
	_active = null
	_share = 0.0
	_set_global(&"g_room_size", Vector3.ZERO)


static func _set_global(key: StringName, value: Variant) -> void:
	if written.has(key) and written[key] == value:
		return
	written[key] = value
	RenderingServer.global_shader_parameter_set(key, value)


func _write(hour: float, eye: Vector3) -> void:
	var root: Node3D = get_parent() as Node3D
	var day: float = DayWindow.day_share(hour, _curve, _flames)
	if not is_equal_approx(day, _colors_day):      # RoomFlames turns a lamp's colour with the evening
		_colors_day = day
		_colors.clear()
	var lo: Vector3 = def.box.position
	var size: Vector3 = def.box.size
	var to_box: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE / size), -lo / size) * root.global_transform.affine_inverse()
	var lamps: Vector3 = Vector3.ZERO
	for path: NodePath in def.lamps:
		lamps += _light_of(root, path) / float(def.lamps.size())
	var sky: Color = _tuning.sky_color * (_tuning.sky_day * def.sky * day)
	_held = def.texture
	_set_global(&"g_room_bounce", _held.get_rid())
	_set_global(&"g_room_from_world", Projection(to_box))
	_set_global(&"g_room_size", size)
	var at: Vector3 = root.global_transform.affine_inverse() * eye
	_set_global(&"g_room_eye", at - at.clamp(lo, def.box.end))
	_set_global(&"g_room_hearth", _light_of(root, def.hearth) * _share)
	_set_global(&"g_room_lamps", lamps * _share)
	_set_global(&"g_room_window", Vector3(sky.r, sky.g, sky.b) * _share)
	var kept: float = lerpf(_tuning.ambient_kept_night, _tuning.ambient_kept_day, day) * def.ambient
	_set_global(&"g_room_ambient", Vector2(lerpf(1.0, kept, _share), _tuning.follow * _share))


## Colour times energy of the lamp at `path`, now; a missing or hidden lamp gives nothing. The energy is weighed by the
## colour's luminance, so that `warmth` changes the hue and not the brightness.
func _light_of(root: Node3D, path: NodePath) -> Vector3:
	var lamp: OmniLight3D = root.get_node_or_null(path) as OmniLight3D
	if lamp == null or not lamp.is_visible_in_tree():
		return Vector3.ZERO
	var linear: Color = lamp.light_color.srgb_to_linear()
	var y: float = linear.get_luminance()
	if y <= 0.0:
		return Vector3.ZERO
	if not _colors.has(path):
		_colors[path] = Color.WHITE.lerp(linear * (1.0 / y), _tuning.warmth)
	var hue: Color = _colors[path]
	var home: HouseRoom = lamp as HouseRoom
	var energy: float = home.fire if home != null else lamp.light_energy
	return Vector3(hue.r, hue.g, hue.b) * (energy * _tuning.gain * def.fire * y)
