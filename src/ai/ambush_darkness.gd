class_name AmbushDarkness
extends Node
## "Darkness falls deeper..." (game-design.md 8.8, Red Eyes in the Night; P3-B): a veil on the player's camera that closes in until,
## beyond `darkness_black_m` from the player, the world and the sky are near pitch black. It follows the player (it is the camera's
## own), spares what glows (the held flame lights what is inside it; eyes and lamp flames stay as points) and lifts after the wave.
## `amount` 0 = nothing .. 1 = down. The WaveDirector drives it from its stages.

const GROUP: StringName = &"ambush_darkness"
const SHADER_PATH: String = "res://content/actors/ambush_darkness.gdshader"
const CULL_MARGIN_M: float = 100000.0

var tuning: AmbushTuning
var amount: float = 0.0

var _quad: MeshInstance3D
var _material: ShaderMaterial


## A veil on `p_player`'s camera (the old one is freed first).
static func make(p_player: Player, p_tuning: AmbushTuning) -> AmbushDarkness:
	var tree: SceneTree = p_player.get_tree()
	for old: Node in tree.get_nodes_in_group(GROUP):
		old.free()
	var d: AmbushDarkness = AmbushDarkness.new()
	d.name = "AmbushDarkness"
	d.tuning = p_tuning
	var host: Node = p_player.camera if p_player.camera != null else p_player
	host.add_child(d)
	return d


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	_material.set_shader_parameter(&"max_alpha", tuning.darkness_max_alpha)
	_material.set_shader_parameter(&"sky_horizon_m", tuning.darkness_sky_horizon_m)
	_material.set_shader_parameter(&"sky_zenith_m", tuning.darkness_sky_zenith_m)
	_material.set_shader_parameter(&"glow_lo", tuning.darkness_glow_lo)
	_material.set_shader_parameter(&"glow_hi", tuning.darkness_glow_hi)
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	_quad = MeshInstance3D.new()
	_quad.name = "Veil"
	_quad.mesh = mesh
	_quad.material_override = _material
	_quad.extra_cull_margin = CULL_MARGIN_M
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	set_amount(amount)


func _process(_delta: float) -> void:
	if _material == null or not is_inside_tree():
		return
	var m: AmbushMist = get_tree().get_first_node_in_group(AmbushMist.GROUP) as AmbushMist
	_material.set_shader_parameter(&"mist_lift", tuning.darkness_mist_lift * (m.strength if m != null else 0.0))


## 0..1. The dark closes in by the same share of its distance every moment (a geometric ease), so that the change shows from the first second.
func set_amount(a: float) -> void:
	amount = clampf(a, 0.0, 1.0)
	if _material != null:
		_material.set_shader_parameter(&"inner_m", _closing(tuning.darkness_open_inner_m, tuning.darkness_start_m))
		_material.set_shader_parameter(&"outer_m", _closing(tuning.darkness_open_outer_m, tuning.darkness_black_m))
	if _quad != null:
		_quad.visible = amount > 0.001


## LOOK-8: a hole in the veil round the beam from `top` to `bottom` (a reveal): whole within `inner_r` of that line, none from
## `outer_r`. `amount_01` 0 puts it away.
func set_reveal(top: Vector3, bottom: Vector3, inner_r: float, outer_r: float, amount_01: float, back_k: float = 1.0) -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"reveal_back_k", back_k)
	_material.set_shader_parameter(&"reveal_top", top)
	_material.set_shader_parameter(&"reveal_bottom", bottom)
	_material.set_shader_parameter(&"reveal_r0", inner_r)
	_material.set_shader_parameter(&"reveal_r1", outer_r)
	_material.set_shader_parameter(&"reveal_k", clampf(amount_01, 0.0, 1.0))


## How far the player sees before it is black, in metres.
func black_from_m() -> float:
	return _closing(tuning.darkness_open_outer_m, tuning.darkness_black_m)


func _closing(open_m: float, closed_m: float) -> float:
	return open_m * pow(closed_m / open_m, amount)


func is_down() -> bool:
	return amount >= 0.999
