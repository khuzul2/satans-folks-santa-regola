class_name LampRegistry
extends Node
## At most GraphicsTuning.lamp_shadows lamps of the player's level (art-direction.md 9) cast shadows: the burning ones
## nearest the camera (RANK can move one ahead).
## A lamp farther off than its own range plus lamp_shadow_far_m takes no slot: nobody sees what it would cost.
## Lamps are Light3D nodes in group `lamp`; they register themselves by being in the group (a rescan
## every lamp_rescan_s) or through register(). The registry owns Light3D.shadow_enabled of every lamp.
##
## A lamp that loses its slot fades shadow_opacity 1 -> 0 over lamp_fade_s and only then gives the
## slot up; a lamp that wins one is switched on after a slot is free and fades 0 -> 1. So the number
## of lamps with shadow_enabled never exceeds the limit, not even for a frame; only after the level is lowered do the surplus
## holders stay until they have faded out.

const TUNING_PATH: String = "res://content/light/light_tuning.tres"
const RANK: StringName = &"shadow_rank"      # a lamp's meta: its distance counts this many times (a house's hearth under 1: without a shadow it lights the ground outside)

static var _current: LampRegistry = null

@export var follow_tree: bool = true      # false: tests call update() themselves

var tuning: LightTuning
var camera_override: Camera3D

var _lamps: Array[Light3D] = []
var _holders: Dictionary[Light3D, bool] = {}      # lamps that currently have shadow_enabled (slot taken)
var _wanted: Dictionary[Light3D, bool] = {}       # lamps that should hold a slot
var _scan_left: float = 0.0


static func current() -> LampRegistry:
	return _current


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _ready() -> void:
	tuning = load(TUNING_PATH) as LightTuning


func _process(delta: float) -> void:
	if not follow_tree:
		return
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = tuning.lamp_rescan_s
		scan_group()
	update(delta)


## Pulls in lamps that are in the `lamp` group and not registered yet.
func scan_group() -> void:
	for node: Node in get_tree().get_nodes_in_group(GroupNames.LAMP):
		var lamp: Light3D = node as Light3D
		if lamp != null and not _lamps.has(lamp):
			register(lamp)


func register(lamp: Light3D) -> void:
	if _lamps.has(lamp):
		return
	_lamps.append(lamp)
	lamp.tree_exited.connect(unregister.bind(lamp), CONNECT_ONE_SHOT)
	lamp.shadow_enabled = false
	lamp.shadow_opacity = 0.0
	if not lamp.is_in_group(GroupNames.LAMP):
		lamp.add_to_group(GroupNames.LAMP)


func unregister(lamp: Light3D) -> void:
	_lamps.erase(lamp)
	_holders.erase(lamp)
	_wanted.erase(lamp)
	if is_instance_valid(lamp):
		lamp.shadow_enabled = false
		if lamp.tree_exited.is_connected(unregister.bind(lamp)):
			lamp.tree_exited.disconnect(unregister.bind(lamp))


func lamp_count() -> int:
	return _lamps.size()


## Lamps with shadow_enabled right now.
func shadow_lamps() -> Array[Light3D]:
	var out: Array[Light3D] = []
	for lamp: Light3D in _lamps:
		if is_instance_valid(lamp) and lamp.shadow_enabled:
			out.append(lamp)
	return out


static func max_shadows() -> int:
	return GraphicsQuality.tuning().lamp_shadows[Settings.graphics_level]


## The lamps that should cast shadows: the nearest max_shadows() to the camera that are not too far, with hysteresis for holders.
func wanted_lamps() -> Array[Light3D]:
	var cam: Camera3D = camera_override
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	var from: Vector3 = cam.global_position if cam != null else Vector3.ZERO
	var scored: Array[Dictionary] = []
	for lamp: Light3D in _lamps:
		if not is_instance_valid(lamp) or not lamp.is_inside_tree() or not lamp.is_visible_in_tree() \
				or lamp.light_energy < tuning.lamp_shadow_min_energy:
			continue
		var d: float = lamp.global_position.distance_to(from)
		if cam != null and d > _reach(lamp) + tuning.lamp_shadow_far_m:
			continue
		var rank: float = lamp.get_meta(RANK, 1.0)
		d *= rank
		if _holders.has(lamp):
			d *= tuning.lamp_hysteresis
		scored.append({"lamp": lamp, "d": d})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = a["d"]
		var db: float = b["d"]
		return da < db)
	var out: Array[Light3D] = []
	for i: int in range(mini(max_shadows(), scored.size())):
		var picked: Light3D = scored[i]["lamp"]
		out.append(picked)
	return out


static func _reach(lamp: Light3D) -> float:
	var omni: OmniLight3D = lamp as OmniLight3D
	if omni != null:
		return omni.omni_range
	var spot: SpotLight3D = lamp as SpotLight3D
	return spot.spot_range if spot != null else 0.0


func update(delta: float) -> void:
	_wanted.clear()
	for lamp: Light3D in wanted_lamps():
		_wanted[lamp] = true
	var step: float = delta / maxf(tuning.lamp_fade_s, 0.001)
	# 1. Fade holders in or out; a holder that is no longer wanted and fully faded frees its slot.
	for lamp: Light3D in _holders.keys():
		if _wanted.has(lamp):
			lamp.shadow_opacity = minf(lamp.shadow_opacity + step, 1.0)
		else:
			lamp.shadow_opacity = maxf(lamp.shadow_opacity - step, 0.0)
			if lamp.shadow_opacity <= 0.0:
				lamp.shadow_enabled = false
				_holders.erase(lamp)
	# 2. Newcomers take free slots only.
	var most: int = max_shadows()
	for lamp: Light3D in _wanted.keys():
		if _holders.has(lamp):
			continue
		if _holders.size() >= most:
			break
		lamp.shadow_opacity = 0.0
		var omni: OmniLight3D = lamp as OmniLight3D
		if omni != null:
			# Two paraboloid passes instead of six cube faces: the scene is drawn 3x less often per lamp at night.
			# A lamp that shines at thin floors from close by asks for the cube: the paraboloids let light through them.
			var dual: bool = tuning.lamp_shadow_dual
			omni.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID if dual else OmniLight3D.SHADOW_CUBE
		lamp.shadow_enabled = true
		_holders[lamp] = true

