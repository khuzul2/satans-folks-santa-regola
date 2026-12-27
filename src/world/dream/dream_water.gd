class_name DreamWater
extends MeshInstance3D
## The Dream's water plane and what moves it (shaders/dream_water.gdshader): rings round the player, a mirror once
## they have stood still for a while, and now and then a large slow shadow passing under the surface.

const SHADER: String = "res://shaders/dream_water.gdshader"
const SIZE_M: float = 700.0
## Below this speed the player stands; after STILL_AFTER_S the water begins to calm, over STILL_FADE_S.
const STILL_SPEED: float = 0.15
const STILL_AFTER_S: float = 3.0
const STILL_FADE_S: float = 5.0
## The shadow: seconds between two passes (first one sooner), how long a pass takes, how fast it goes.
const SHADOW_FIRST_S: float = 18.0
const SHADOW_GAP_S: Vector2 = Vector2(28.0, 55.0)
const SHADOW_PASS_S: float = 22.0
const SHADOW_SPEED: float = 1.3
const SHADOW_DARK: float = 0.9

var material: ShaderMaterial = null
var stillness: float = 0.0
var shadow_amount: float = 0.0
var _calm: float = 1.0
var _wake: float = 0.0
var _stood_s: float = 0.0
var _gap_s: float = SHADOW_FIRST_S
var _pass_t: float = -1.0
var _shadow_pos: Vector2 = Vector2.ZERO
var _shadow_dir: Vector2 = Vector2(0.0, 1.0)
var _rng: RandomNumberGenerator = DreamDressing._rng(31)


func build(reflection: Texture2D) -> void:
	name = "Water"
	material = ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	material.set_shader_parameter(&"haze_color", DreamLook.HAZE)
	material.set_shader_parameter(&"reflection_tex", reflection)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(SIZE_M, SIZE_M)
	mesh = plane
	material_override = material
	layers = DreamWorld.WATER_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 4000.0
	position = Vector3(0.0, 0.0, -20.0)


## Less and slower movement for reduced motion (`calm` below 1).
func set_calm(calm: float) -> void:
	_calm = calm
	material.set_shader_parameter(&"time_scale", calm)


## Once a physics tick while the player is in the Dream.
func follow(player_at: Vector3, speed: float, delta: float) -> void:
	_wake = lerpf(_wake, clampf(speed / 3.0, 0.0, 1.0), clampf(delta * 4.0, 0.0, 1.0))
	_stood_s = _stood_s + delta if speed < STILL_SPEED else 0.0
	var want: float = 1.0 if _stood_s >= STILL_AFTER_S else 0.0
	# it calms slowly and breaks at once, at the first step
	stillness = move_toward(stillness, want, delta / (STILL_FADE_S if want > stillness else 0.6))
	material.set_shader_parameter(&"player_pos", player_at)
	material.set_shader_parameter(&"wake", _wake * _calm)
	material.set_shader_parameter(&"stillness", stillness)
	_tick_shadow(Vector2(player_at.x, player_at.z), delta * _calm)


func _tick_shadow(player_xz: Vector2, delta: float) -> void:
	if _pass_t < 0.0:
		_gap_s -= delta
		if _gap_s > 0.0:
			return
		var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
		_shadow_dir = Vector2(-side * _rng.randf_range(0.5, 1.0), _rng.randf_range(-0.5, 0.5)).normalized()
		var middle: Vector2 = player_xz + Vector2(side * _rng.randf_range(0.0, 5.0), -_rng.randf_range(12.0, 18.0))
		_shadow_pos = middle - _shadow_dir * SHADOW_SPEED * SHADOW_PASS_S * 0.5
		_pass_t = 0.0
	_pass_t += delta
	_shadow_pos += _shadow_dir * SHADOW_SPEED * delta
	shadow_amount = sin(PI * clampf(_pass_t / SHADOW_PASS_S, 0.0, 1.0)) * SHADOW_DARK * _calm
	if _pass_t >= SHADOW_PASS_S:
		_pass_t = -1.0
		shadow_amount = 0.0
		_gap_s = _rng.randf_range(SHADOW_GAP_S.x, SHADOW_GAP_S.y)
	material.set_shader_parameter(&"shadow_pos", _shadow_pos)
	material.set_shader_parameter(&"shadow_dir", _shadow_dir)
	material.set_shader_parameter(&"shadow_amount", shadow_amount)
