class_name PlayerLantern
extends Node3D
## The hand lantern the player carries in the left hand (game-design.md 8, art-direction.md 8; PM1-02).
## Built from the forged scene scenes/props/held/hand_lantern.tscn: only its mesh and flame light are
## kept, so there is no RigidBody and no collision. The light is NOT in group `lamp`: LampRegistry has
## no priority concept, so this light always casts its own shadow and the registry never touches it;
## the rain multiplier of the WeatherSystem is applied here instead. Raise/lower takes RAISE_S.

const SCENE: String = "res://scenes/props/held/hand_lantern.tscn"
const TORCH_SCENE: String = "res://scenes/props/held/torch.tscn"
const KIND_LANTERN: StringName = &"lantern"
const KIND_TORCH: StringName = &"torch"
const RAISE_S: float = 0.3
const TUNING_PATH: String = "res://content/moves/player_tuning.tres"
const MAT_DIR: String = "res://assets/forged/materials/"
## glTF material name of the forged mesh -> the shared kit material it takes (iron cage, pewter cap, wax).
const MATERIALS: Dictionary[String, String] = {
	"held_iron": "mat_iron.tres", "held_pewter": "mat_brass.tres", "held_wax": "mat_wax.tres",
}
const SWAY_FOLLOW: float = 6.0

signal lit_changed(lit: bool)

var flame: HeldFlame
var kind: StringName = KIND_LANTERN
var held: bool = true                # false while the off hand holds something else, or the light lies on the ground
var hand_offset: Vector3 = Vector3.ZERO   # the off hand pushes (a shove) or raises it, camera space
var burn_left_s: float = -1.0        # torches: seconds of pitch left (negative = burns for ever, the lantern)
var lit: bool = true
var _t: float = 1.0                  # 0 lowered and dark, 1 raised and burning
var _base_range: float = 9.0
var _tuning: PlayerTuning
var _raised: Vector3 = Vector3.ZERO
var _lowered: Vector3 = Vector3.ZERO
var _sway: Vector3 = Vector3.ZERO
var _player: Player


## `player` supplies velocity for the sway; `start_lit` comes from Game.state.player.lantern_lit.
func setup(player: Player, start_lit: bool, light_kind: StringName = KIND_LANTERN) -> void:
	_player = player
	kind = light_kind
	_tuning = player.tuning if player != null and player.tuning != null else load(TUNING_PATH) as PlayerTuning
	var torch: bool = kind == KIND_TORCH
	_raised = _tuning.torch_raised_pos if torch else _tuning.lantern_raised_pos
	_lowered = _tuning.torch_lowered_pos if torch else _tuning.lantern_lowered_pos
	if torch:
		burn_left_s = _tuning.torch_burn_s
	var packed: PackedScene = load(TORCH_SCENE if torch else SCENE) as PackedScene
	var src: Node = packed.instantiate()
	var mesh: Node = src.get_node("Mesh")
	var light: HeldFlame = src.get_node("Light") as HeldFlame
	src.remove_child(mesh)
	src.remove_child(light)
	src.free()                                  # the RigidBody and its CollisionShape3D go with it
	add_child(mesh)
	add_child(light)
	light.remove_from_group(GroupNames.LAMP)
	light.position = light.position * _tuning.torch_scale if torch else Vector3(0.0, -0.1244, 0.0)
	light.shadow_enabled = true
	light.shadow_opacity = 1.0
	light.layers = 1
	flame = light
	light.omni_range = _tuning.torch_range if torch else _tuning.lantern_range
	_base_range = light.omni_range
	light.base_energy = _tuning.torch_energy if torch else _tuning.lantern_energy
	var body: Node3D = mesh as Node3D
	if body != null:
		body.scale = Vector3.ONE * (_tuning.torch_scale if torch else _tuning.lantern_scale)
	_dress(mesh)
	lit = start_lit
	_t = 1.0 if lit else 0.0
	_apply()


## No shadow from the own body, and the kit materials (dark iron, so the light 10 cm away cannot white it out) in place of the glTF flat colours.
func _dress(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var key: String = src.resource_name if src != null else ""
				if MATERIALS.has(key):
					mi.set_surface_override_material(s, _kit(MATERIALS[key]))
				elif key == "held_flame":
					mi.set_surface_override_material(s, _glow_material())
	for c: Node in node.get_children():
		_dress(c)


func _kit(file: String) -> Material:
	var m: ShaderMaterial = (load(MAT_DIR + file) as ShaderMaterial).duplicate() as ShaderMaterial
	var tint: Variant = m.get_shader_parameter(&"tint")
	if tint is Color:
		var c: Color = tint
		m.set_shader_parameter(&"tint", Color(c.r * 0.9, c.g * 0.8, c.b * 0.62))   # forged by firelight: warm, not blue
	return m


## Horn/glass and flame: amber emission, no more than lantern_glow_energy so the bloom never clips it.
func _glow_material() -> Material:
	var m: ShaderMaterial = (load(MAT_DIR + "mat_ember.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"tint", Color(0.55, 0.32, 0.12))
	m.set_shader_parameter(&"emission_color", Color(1.0, 0.55, 0.16))
	m.set_shader_parameter(&"emission_energy", _tuning.lantern_glow_energy)
	return m


func set_lit(value: bool) -> void:
	if value == lit:
		return
	lit = value
	lit_changed.emit(lit)


func toggle() -> void:
	set_lit(not lit)


## Current lit range in metres (authored range x the weather's lamp multiplier).
func current_range() -> float:
	return flame.omni_range if flame != null else 0.0


func is_burning() -> bool:
	return lit and held and _t > 0.0


func animation_progress() -> float:
	return _t


func _process(delta: float) -> void:
	if flame == null:
		return
	visible = held
	if lit and held and burn_left_s >= 0.0:
		burn_left_s = maxf(burn_left_s - delta, 0.0)
		if burn_left_s <= 0.0:
			set_lit(false)                  # the pitch is spent
	var goal: float = 1.0 if (lit and held) else 0.0
	_t = move_toward(_t, goal, delta / RAISE_S)
	# Sway: the lantern lags behind the body's velocity and swings a little while walking.
	var local_v: Vector3 = Vector3.ZERO
	if _player != null:
		local_v = _player.global_transform.basis.inverse() * _player.velocity
	var want: Vector3 = Vector3(-local_v.x, 0.0, -local_v.z) * 0.012
	_sway = _sway.lerp(want, clampf(SWAY_FOLLOW * delta, 0.0, 1.0))
	# The swing follows the footfalls of the body (HeadMotion phase, interpolated between physics ticks),
	# trailing them a little: a dip per step, a swing and roll per stride.
	var swing: Vector3 = Vector3.ZERO
	var roll: float = 0.0
	if _player != null and _player.head_motion != null:
		var hm: HeadMotion = _player.head_motion
		var ph: float = lerpf(hm.phase_prev, hm.phase, Engine.get_physics_interpolation_fraction()) - _tuning.lantern_swing_lag
		var k: float = hm.intensity() * hm.scale
		swing = Vector3(_tuning.lantern_swing_x * cos(PI * ph), -0.5 * _tuning.lantern_swing_y * cos(TAU * ph), 0.0) * k
		roll = deg_to_rad(_tuning.lantern_swing_roll_deg) * cos(PI * ph) * k
	var eased: float = smoothstep(0.0, 1.0, _t)
	position = _lowered.lerp(_raised, eased) + _sway + swing + hand_offset
	rotation = Vector3(0.0, 0.0, roll + _sway.x * 2.0)
	_apply()


func _apply() -> void:
	var mult: float = 1.0
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem if is_inside_tree() else null
	if weather != null:
		mult = weather.lamp_range_multiplier()
	flame.omni_range = _base_range * mult
	var on: bool = _t > 0.001
	if flame.lit != on:
		flame.lit = on
	flame.light_energy = flame.base_energy * smoothstep(0.0, 1.0, _t) if on else 0.0
