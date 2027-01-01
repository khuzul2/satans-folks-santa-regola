class_name CorpseCandle
extends Node3D
## The corpse-tallow candle of the first rite (scenes/props/craft/corpse_candle.tscn). Unlit it is a thing like any other. light_up() sets a flame on its
## wick; then whoever leads the rite says how it burns: `wind` leans it over, `gutter` drowns it, `blue` makes it burn small and blue, snuff() puts it out
## with a thread of smoke. The flame, its halo and its smoke are the ones of the candle in the hand (DreamCandle); nothing here asks for the time or the rules.

const FLAME_SHADER: String = "res://shaders/held_candle_flame.gdshader"
const SMOKE_SHADER: String = "res://shaders/held_candle_smoke.gdshader"
const FLAME_M: Vector2 = Vector2(0.017, 0.050)            # the calm flame; blue it stands at BLUE_SIZE of that
const BLUE_SIZE: float = 0.52
const SMOKE_S: float = 3.0
const TAKE_S: float = 0.8                                  # how long the wick takes to catch
const FOLLOW: float = 9.0                                  # how fast the flame goes to what it is told, per second
const PHASE: float = 71.0
const OWN_LAYER: int = 1 << 4                              # render layer 5: the tallow. Its own flame, a finger above it, leaves it out (it would burn it white)
const LEAN_MAX: float = 1.5                                # shares of the flame's height
const CORE: Array[Color] = [Color(1.0, 0.80, 0.46), Color(0.62, 0.80, 1.0)]        # burning, and blue
const AMBER: Array[Color] = [Color(0.86, 0.36, 0.06), Color(0.10, 0.26, 0.92)]
const EDGE: Array[Color] = [Color(0.34, 0.07, 0.012), Color(0.02, 0.05, 0.34)]
const LIGHT: Array[Color] = [Color(1.0, 0.60, 0.28), Color(0.30, 0.46, 1.0)]
const WARMTH: Array[Color] = [Color(1.0, 0.44, 0.14), Color(0.16, 0.30, 1.0)]

@export var light_energy: float = 0.75
@export var light_range_m: float = 5.0
@export var light_lift_m: float = 0.0                       # its light comes from so much over the flame: it reaches farther over the ground

## Where the air pushes the flame, world space: 1 lays its tip over by its own height.
var wind: Vector3 = Vector3.ZERO
## 0 calm .. 1 all but out: it sinks, jumps and tears.
var gutter: float = 0.0
## 0 as tallow burns .. 1 the small blue flame of the finished rite.
var blue: float = 0.0
var burning: bool = false

var _taken: float = 0.0                   # how far the wick has caught
var _time: float = 0.0
var _out_s: float = -1.0                  # since it went out; below 0 it never burned
var _lean: Vector3 = Vector3.ZERO
var _gutter: float = 0.0
var _blue: float = 0.0
var _sample: FlameMotion.Sample = FlameMotion.Sample.new()
var _flame: MeshInstance3D
var _halo: MeshInstance3D
var _smoke: MeshInstance3D
var _light: OmniLight3D
var _flame_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _smoke_mat: ShaderMaterial
var _tallow: ShaderMaterial


func _ready() -> void:
	var body: MeshInstance3D = $Tallow as MeshInstance3D
	_tallow = body.material_override as ShaderMaterial
	body.layers = OWN_LAYER
	set_process(_flame != null)


## `at_once`: it burns already, nobody sees it catch.
func light_up(at_once: bool = false) -> void:
	if _flame == null:
		_build()
	burning = true
	_out_s = -1.0
	_taken = 1.0 if at_once else maxf(_taken, 0.02)
	_smoke.visible = false
	if at_once:
		_lean = wind
		_gutter = gutter
		_blue = blue
	set_process(true)
	_draw()


func snuff() -> void:
	if not burning:
		return
	burning = false
	_taken = 0.0
	_out_s = 0.0
	_smoke.visible = true
	_smoke.reset_physics_interpolation()
	_draw()


## Everything it can show, once, so that its shaders are compiled before the rite (whoever prewarms calls it out of sight).
func prewarm() -> void:
	light_up(true)
	_smoke.visible = true


func _process(delta: float) -> void:
	_time += delta
	if burning:
		_taken = minf(_taken + delta / TAKE_S, 1.0)
	elif _out_s >= 0.0:
		_out_s += delta
		if _out_s > SMOKE_S:
			_out_s = -1.0
			_smoke.visible = false
			set_process(false)
	var w: float = 1.0 - exp(-FOLLOW * delta)
	_lean = _lean.lerp(wind, w)
	_gutter = lerpf(_gutter, gutter, w)
	_blue = lerpf(_blue, blue, w * 0.35)
	_draw()


func _draw() -> void:
	_flame.visible = burning
	_halo.visible = burning
	_light.visible = burning
	_smoke_mat.set_shader_parameter(&"age", maxf(_out_s, 0.0))
	if not burning:
		_tallow.set_shader_parameter(&"lit", 0.0)
		return
	FlameMotion.sample(_time, PHASE, FlameMotion.Kind.CANDLE, _sample)
	var low: float = 1.0
	if _gutter > 0.01:
		var fast: float = 0.5 + 0.3 * sin(_time * 23.0) * sin(_time * 7.3 + 1.0) + 0.2 * sin(_time * 41.0 + 2.0)
		low = lerpf(1.0, 0.14 + 0.62 * clampf(fast, 0.0, 1.0), smoothstep(0.0, 0.5, _gutter)) * (1.0 - 0.40 * _gutter)
	var calm: float = 1.0 - 0.75 * _blue                 # blue it hardly moves
	var push: Vector3 = (_lean + Vector3(_sample.lean.x, 0.0, _sample.lean.y) * 0.6 * calm).limit_length(LEAN_MAX)
	var small: float = lerpf(1.0, BLUE_SIZE, _blue) * smoothstep(0.0, 1.0, _taken)
	var tall: float = FLAME_M.y * small * lerpf(1.0, _sample.height, calm) * lerpf(0.55, 1.0, low) * (1.0 - 0.18 * minf(push.length(), 1.0))
	_flame.scale = Vector3(FLAME_M.x * lerpf(1.0, 0.72, _blue) * lerpf(0.7, 1.0, low) * smoothstep(0.0, 0.6, _taken), maxf(tall, 0.001), 1.0)
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var seen: Basis = camera.global_basis.inverse() if camera != null else Basis.IDENTITY
	_flame_mat.set_shader_parameter(&"bend", seen * push)
	_flame_mat.set_shader_parameter(&"flare", clampf(maxf(_gutter, push.length() * 0.45), 0.0, 1.0) * calm)
	_flame_mat.set_shader_parameter(&"strength", clampf(0.45 + low, 0.0, 1.0))
	_tint(_flame_mat)
	_tint(_halo_mat)
	var power: float = lerpf(1.0, _sample.energy, calm) * low * _taken
	_halo.position = _flame.position + Vector3(0.0, tall * 0.4, 0.0)
	_halo_mat.set_shader_parameter(&"strength", lerpf(0.55, 0.40, _blue) * power)
	_light.position = _flame.position + Vector3(0.0, tall * 0.55 + 0.012 + light_lift_m, 0.0) + (_sample.offset * calm + push * tall * 0.5)
	_light.light_color = LIGHT[0].lerp(LIGHT[1], _blue)
	_light.light_energy = light_energy * power * lerpf(1.0, 0.45, _blue)
	_tallow.set_shader_parameter(&"lit", clampf(power, 0.0, 1.2) * lerpf(1.0, 0.7, _blue))
	_tallow.set_shader_parameter(&"warmth", WARMTH[0].lerp(WARMTH[1], _blue))


func _tint(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"core_color", CORE[0].lerp(CORE[1], _blue))
	m.set_shader_parameter(&"amber_color", AMBER[0].lerp(AMBER[1], _blue))
	m.set_shader_parameter(&"edge_color", EDGE[0].lerp(EDGE[1], _blue))


func _build() -> void:
	var wick: Vector3 = ($Wick as Node3D).position
	_flame_mat = _material(FLAME_SHADER)
	_flame = _card(_flame_mat, wick, Vector3(FLAME_M.x, FLAME_M.y, 1.0))
	_flame.name = "Flame"
	_halo_mat = _material(FLAME_SHADER)
	_halo_mat.set_shader_parameter(&"halo", true)
	_halo_mat.set_shader_parameter(&"intensity", 0.30)
	_halo = _card(_halo_mat, wick, Vector3(0.17, 0.17, 1.0))
	_halo.name = "Halo"
	_smoke_mat = _material(SMOKE_SHADER)
	_smoke = _card(_smoke_mat, wick - Vector3(0.0, 0.002, 0.0), Vector3(0.05, 0.24, 1.0))
	_smoke.name = "Smoke"
	_smoke.visible = false
	_light = OmniLight3D.new()
	_light.name = "FlameLight"
	_light.omni_range = light_range_m
	_light.omni_attenuation = 1.0
	_light.light_cull_mask = 0xFFFFF & ~OWN_LAYER
	_light.shadow_enabled = false                       # the rite may give it one; the candle's own foot would only darken the ground
	add_child(_light)


func _material(shader: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(shader) as Shader
	return m


func _card(m: ShaderMaterial, at: Vector3, extent: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.material_override = m
	mi.position = at
	mi.scale = extent
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 0.2
	add_child(mi)
	return mi
