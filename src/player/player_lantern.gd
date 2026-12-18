class_name PlayerLantern
extends Node3D
## The hand lantern the player carries in the left hand (game-design.md 8, art-direction.md 8; PM1-02).
## Built from the forged scene scenes/props/held/hand_lantern.tscn: only its mesh and flame light are
## kept, so there is no RigidBody and no collision. The light is NOT in group `lamp`: LampRegistry has
## no priority concept, so this light always casts its own shadow and the registry never touches it;
## the rain multiplier of the WeatherSystem is applied here instead. Raise/lower takes RAISE_S.

const SCENE: String = "res://scenes/props/held/hand_lantern.tscn"
const RAISE_S: float = 0.3
const RAISED_POS: Vector3 = Vector3(-0.56, -0.30, -0.78)
const LOWERED_POS: Vector3 = Vector3(-0.34, -0.70, -0.55)
const ENERGY: float = 6.0   # the held light must read on a dark road; the forged scene's 1.0 is for display
const SWAY_FOLLOW: float = 6.0

signal lit_changed(lit: bool)

var flame: HeldFlame
var lit: bool = true
var _t: float = 1.0                  # 0 lowered and dark, 1 raised and burning
var _base_range: float = 9.0
var _sway: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _player: Player


## `player` supplies velocity for the sway; `start_lit` comes from Game.state.player.lantern_lit.
func setup(player: Player, start_lit: bool) -> void:
	_player = player
	var packed: PackedScene = load(SCENE) as PackedScene
	var src: Node = packed.instantiate()
	var mesh: Node = src.get_node("Mesh")
	var light: HeldFlame = src.get_node("Light") as HeldFlame
	src.remove_child(mesh)
	src.remove_child(light)
	src.free()                                  # the RigidBody and its CollisionShape3D go with it
	add_child(mesh)
	add_child(light)
	light.remove_from_group(GroupNames.LAMP)
	light.position = Vector3(0.0, -0.1244, 0.0)
	light.shadow_enabled = true
	light.shadow_opacity = 1.0
	light.layers = 1
	flame = light
	_base_range = light.omni_range
	light.base_energy = ENERGY
	_no_shadow_for_own_body(mesh)
	lit = start_lit
	_t = 1.0 if lit else 0.0
	_apply()


func _no_shadow_for_own_body(node: Node) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_no_shadow_for_own_body(c)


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
	return lit and _t > 0.0


func animation_progress() -> float:
	return _t


func _process(delta: float) -> void:
	if flame == null:
		return
	_time += delta
	var goal: float = 1.0 if lit else 0.0
	_t = move_toward(_t, goal, delta / RAISE_S)
	# Sway: the lantern lags behind the body's velocity and swings a little while walking.
	var local_v: Vector3 = Vector3.ZERO
	if _player != null:
		local_v = _player.global_transform.basis.inverse() * _player.velocity
	var want: Vector3 = Vector3(-local_v.x, 0.0, -local_v.z) * 0.012
	_sway = _sway.lerp(want, clampf(SWAY_FOLLOW * delta, 0.0, 1.0))
	var walk: float = clampf(Vector2(local_v.x, local_v.z).length() / 3.0, 0.0, 1.5)
	var swing: Vector3 = Vector3(sin(_time * 5.0) * 0.006, sin(_time * 10.0) * 0.008, 0.0) * walk
	var eased: float = smoothstep(0.0, 1.0, _t)
	position = LOWERED_POS.lerp(RAISED_POS, eased) + _sway + swing
	rotation = Vector3(0.0, 0.0, deg_to_rad(sin(_time * 5.0) * 2.0 * walk) + _sway.x * 2.0)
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
