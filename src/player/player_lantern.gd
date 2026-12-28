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
	"held_forged": "held/mat_held_forged.tres",
	"held_lantern": "held/mat_held_lantern.tres",    # the lantern's iron with its bail and grip, one painted sheet (tools/forge/lantern)
	"held_timber": "mat_timber.tres", "held_tow": "held/mat_held_tow.tres",     # P3-I: the stave and the pitch-soaked head of the sculpted torch
}
const HORN: String = "held/mat_lantern_horn.tres"
const PANE_GLOW: float = 0.55       # the horn panes glow at this share of the flame's emission (P3-I)
const FLAME_LEAN: float = 0.05      # metres the candle's flame trails behind per radian of the lantern's swing
const PANE_LAYER: int = 1 << 16     # the horn panes sit on a layer the flame and the fill do not light (the flame is 4 cm behind them): they show their own glow
const SWAY_FOLLOW: float = 6.0
const BAIL_RADIUS: float = 0.026    # metres, viewmodel scale: the ring the hand holds
const FILL_NEUTRAL: Color = Color(1.0, 0.86, 0.72)
const FILL_NEUTRAL_MIX: float = 0.5
const BAIL_TUBE: float = 0.0042
const MAX_PENDULUM_RAD: float = 0.30
const BAIL_TOP: float = 0.083       # height of the top bar above the lantern origin
## P3-V: the forged bail the authored fist holds (fp_arms_carried.json "off_lantern"): its grip bar in the model's own units, above the lantern origin.
const BAIL_SCENE: String = "res://assets/forged/held/lantern_bail.glb"
const BAIL_BAR_Y: float = 0.186
const CARRIED_ID: StringName = &"off_lantern"

signal lit_changed(lit: bool)

var flame: HeldFlame
var fill: OmniLight3D                # lights the arms only: the flame itself is a hand's breadth from them
var kind: StringName = KIND_LANTERN
var held: bool = true                # false while the off hand holds something else, or the light lies on the ground
var hand_offset: Vector3 = Vector3.ZERO:  # the off hand pushes (a shove) or raises it, camera space
	set(value):
		position += value - hand_offset       # P3-V: at once, so that the hand posed on it this tick is not a tick behind
		hand_offset = value
var burn_left_s: float = -1.0        # torches: seconds of pitch left (negative = burns for ever, the lantern)
var _glows: Dictionary[ShaderMaterial, float] = {}    # P3-V: the glowing panes and flame -> their full emission; it follows the flame
var _horn: ShaderMaterial
var _flame_rest: Vector3 = Vector3.ZERO
var lit: bool = true
var _t: float = 1.0                  # 0 lowered and dark, 1 raised and burning
var range_scale: float = 1.0         # the reach of the light, as a share of its own: a thick mist (AmbushMist) shortens it
var _base_range: float = 9.0
var _tuning: PlayerTuning
var _mood: MoodTuning
var _home: Basis = Basis.IDENTITY           # the authored carried turn of the lantern (P3-V)
var _pivot_y: float = BAIL_TOP              # the bar in the fist, above the origin: the lantern swings about it
var _raised: Vector3 = Vector3.ZERO
var _lowered: Vector3 = Vector3.ZERO
var _sway: Vector3 = Vector3.ZERO
var _player: Player
const HANG_CLEAR_DEG: float = 10.0          # P3-V: see _hang_clear
var _pend: Vector2 = Vector2.ZERO         # swing of the hanging lantern about the fist: x = pitch, y = roll (radians)
var _pend_vel: Vector2 = Vector2.ZERO
var _prev_local_v: Vector3 = Vector3.ZERO


## `player` supplies velocity for the sway; `start_lit` comes from Game.state.player.lantern_lit.
func setup(player: Player, start_lit: bool, light_kind: StringName = KIND_LANTERN) -> void:
	_player = player
	kind = light_kind
	_tuning = player.tuning if player != null and player.tuning != null else load(TUNING_PATH) as PlayerTuning
	_mood = load(MoodTuning.PATH) as MoodTuning
	var torch: bool = kind == KIND_TORCH
	_raised = _tuning.torch_raised_pos if torch else _tuning.lantern_raised_pos
	_lowered = _tuning.torch_lowered_pos if torch else _tuning.lantern_lowered_pos
	var authored: FpPoseTable.CarriedData = null if torch else FpPoseTable.carried(CARRIED_ID)
	if authored != null:
		var at: Transform3D = PlayerRanged.transform_of(authored.idle_pose)
		_lowered = at.origin + (_lowered - _raised)
		_raised = at.origin
		_home = at.basis
		_pivot_y = BAIL_BAR_Y * _tuning.lantern_scale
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
	light.light_cull_mask = 0xFFFFF & ~FpArms.LAYER_MASK & ~PANE_LAYER
	fill = OmniLight3D.new()
	fill.name = "HandFill"
	fill.light_cull_mask = FpArms.LAYER_MASK
	fill.shadow_enabled = false
	fill.omni_attenuation = 1.6
	fill.position = light.position
	add_child(fill)
	light.omni_range = _tuning.torch_range if torch else _tuning.lantern_range
	_base_range = light.omni_range
	light.base_energy = _tuning.torch_energy if torch else _tuning.lantern_energy
	var body: Node3D = mesh as Node3D
	if body != null:
		body.scale = Vector3.ONE * (_tuning.torch_scale if torch else _tuning.lantern_scale)
	_dress(mesh)
	_on_arms_layer(mesh)
	if not torch:
		_add_bail()
	if authored != null:
		_hang_clear()
	lit = start_lit
	_t = 1.0 if lit else 0.0
	_apply()


## P3-V: the lantern hangs a little away from the arm that holds it: hung straight, its back face cut into the sleeve. It is turned about the top bar of
## the bail, so the bar stays where the fist closes on it.
func _hang_clear() -> void:
	var pivot: Vector3 = Vector3(0.0, _pivot_y, 0.0)
	var turn: Basis = Basis(Vector3.RIGHT, deg_to_rad(HANG_CLEAR_DEG))
	for c: Node in get_children():
		var n: Node3D = c as Node3D
		if n != null:
			n.transform = Transform3D(turn, pivot - turn * pivot) * n.transform


## The body of the light is lit like the arms: by the capped fill, not by the flame in its middle (which would white the horn out).
## Its pan, a hand below the fill, would stand there as a white plate: no lamp of the lantern's own lights it.
func _on_arms_layer(node: Node) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		gi.layers = PANE_LAYER if gi.name == "Panes" or gi.name == "Pan" else FpArms.LAYER_MASK
	for c: Node in node.get_children():
		_on_arms_layer(c)


## The bail: an iron ring on the cap, across the view. The fist closes on its top bar and the lantern hangs below it
## (CombatFeel.lantern_grip is that top bar). The forged mesh has the cap only.
func _add_bail() -> void:
	if FpPoseTable.carried(CARRIED_ID) != null:
		var bail: Node3D = (load(BAIL_SCENE) as PackedScene).instantiate() as Node3D
		bail.name = "Bail"
		bail.scale = Vector3.ONE * _tuning.lantern_scale
		add_child(bail)
		_dress(bail)
		_on_arms_layer(bail)
		return
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = BAIL_RADIUS - BAIL_TUBE
	ring.outer_radius = BAIL_RADIUS + BAIL_TUBE
	ring.rings = 20
	ring.ring_segments = 6
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Bail"
	mi.mesh = ring
	mi.material_override = _kit("mat_iron.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = FpArms.LAYER_MASK
	mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)               # the torus lies flat: stand it up, its hole facing along the view
	mi.position = Vector3(0.0, BAIL_TOP - BAIL_RADIUS, 0.0)
	add_child(mi)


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
				elif key == "held_pane":
					mi.set_surface_override_material(s, _horn_material())
	for c: Node in node.get_children():
		_dress(c)


func _kit(file: String) -> Material:
	if file == MATERIALS["held_lantern"]:
		return load(MAT_DIR + file) as Material          # painted for the firelight already
	var m: ShaderMaterial = (load(MAT_DIR + file) as ShaderMaterial).duplicate() as ShaderMaterial
	var tint: Variant = m.get_shader_parameter(&"tint")
	if tint is Color:
		var c: Color = tint
		m.set_shader_parameter(&"tint", Color(c.r * 0.9, c.g * 0.8, c.b * 0.62))   # forged by firelight: warm, not blue
	return m


## The horn sheets: shaders/horn_pane.gdshader draws the flame that stands behind them.
func _horn_material() -> Material:
	var m: ShaderMaterial = (load(MAT_DIR + HORN) as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"emission_energy", _tuning.lantern_glow_energy * PANE_GLOW)
	_glows[m] = _tuning.lantern_glow_energy * PANE_GLOW
	_horn = m
	_flame_rest = m.get_shader_parameter(&"flame_at") if m.get_shader_parameter(&"flame_at") is Vector3 else Vector3(0.0, -0.1244, 0.0)
	return m


## An open flame: amber emission, no more than lantern_glow_energy so the bloom never clips it.
func _glow_material() -> Material:
	var m: ShaderMaterial = (load(MAT_DIR + "mat_ember.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"tint", Color(0.55, 0.32, 0.12))
	m.set_shader_parameter(&"emission_color", Color(1.0, 0.55, 0.16))
	m.set_shader_parameter(&"emission_energy", _tuning.lantern_glow_energy)
	_glows[m] = _tuning.lantern_glow_energy
	return m


func set_lit(value: bool) -> void:
	if value == lit:
		return
	lit = value
	lit_changed.emit(lit)


func toggle() -> void:
	set_lit(not lit)


## P3-60: the share of its night light the lantern gives at `hour`: `day_share` by day, 1 in the night and indoors (`inside` 0-1),
## blending over dusk and dawn as the night grade does.
static func day_factor(hour: float, inside: float, day_share: float, mood: MoodTuning) -> float:
	return lerpf(day_share, 1.0, maxf(MoodGrade.night_weight(hour, mood), clampf(inside, 0.0, 1.0)))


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
	_tick_pendulum(delta, local_v)
	var eased: float = smoothstep(0.0, 1.0, _t)
	basis = _home * Basis.from_euler(Vector3(_pend.x, 0.0, roll + _sway.x * 2.0 + _pend.y))
	# The lantern swings about the top bar of the bail, which stays in the fist: the origin moves, the hand does not.
	var pivot: Vector3 = Vector3(0.0, _pivot_y, 0.0)
	position = _lowered.lerp(_raised, eased) + _sway + swing + hand_offset + pivot - basis * pivot
	_apply()


## A damped pendulum hung from the fist: a start, a stop or a turn of the walk throws the lantern, and it settles in a couple
## of swings. Driven by the change of the body's velocity in its own frame.
func _tick_pendulum(delta: float, local_v: Vector3) -> void:
	if delta <= 0.0:
		return
	var accel: Vector3 = (local_v - _prev_local_v) / delta
	_prev_local_v = local_v
	var w: float = TAU * _tuning.lantern_pendulum_hz
	var drive: Vector2 = Vector2(accel.z, -accel.x) * _tuning.lantern_pendulum_gain          # pitch back when speeding up, roll away from a sidestep
	var spring: Vector2 = -_pend * w * w
	var damp: Vector2 = -_pend_vel * 2.0 * _tuning.lantern_pendulum_damping * w
	_pend_vel += (spring + damp + drive) * delta
	_pend += _pend_vel * delta
	_pend = Vector2(clampf(_pend.x, -MAX_PENDULUM_RAD, MAX_PENDULUM_RAD), clampf(_pend.y, -MAX_PENDULUM_RAD, MAX_PENDULUM_RAD))


func _apply() -> void:
	var mult: float = 1.0
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem if is_inside_tree() else null
	if weather != null:
		mult = weather.lamp_range_multiplier()
	mult *= range_scale
	flame.omni_range = _base_range * mult
	for glow: ShaderMaterial in _glows:
		glow.set_shader_parameter(&"emission_energy", _glows[glow] * _t * flame.motion)
	if _horn != null:
		_horn.set_shader_parameter(&"flame_at", _flame_rest + Vector3(_pend.y, 0.0, -_pend.x) * FLAME_LEAN)
	var on: bool = _t > 0.001
	if flame.lit != on:
		flame.lit = on
	var day: float = 1.0
	if kind == KIND_LANTERN:
		var env: WorldEnvironmentController = WorldEnvironmentController.current()
		day = day_factor(Clock.now_hours(), env.inside_weight if env != null else 0.0, _tuning.lantern_day_share, _mood)
	flame.share = smoothstep(0.0, 1.0, _t) * day if on else 0.0
	flame.light_energy = flame.base_energy * flame.share * flame.motion      # MOOD-17: HeldFlame keeps it moving
	fill.visible = on
	fill.light_color = flame.light_color.lerp(FILL_NEUTRAL, FILL_NEUTRAL_MIX)       # P3-O: the arms read as grey wool and dark leather, not as amber-painted: the fill is a warmer white than the flame
	fill.omni_range = _base_range * mult
	fill.light_energy = minf(flame.light_energy, _tuning.hand_fill_energy)
