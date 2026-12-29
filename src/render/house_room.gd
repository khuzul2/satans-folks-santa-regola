class_name HouseRoom
extends OmniLight3D
## GLASS-1: the light in a village house, for whoever looks in through a window. One shadowless lamp a storey: by day a weak grey light
## from the middle of the room, which follows the sky; once the house's windows are lit (NightLights) a flame, at the hearth or on the table. It
## lights only the "Room" mesh of its house (RENDER_LAYER, split off by tools/world/bake_buildings.gd), so nothing leaks through the
## walls. It is no lamp of the group `lamp`: stealth, waves and shades do not know it. Drawn only as near as the panes are clear.
## P3-169: in the house whose baked bounce the shaders hold (RoomBounce.share_of) the daylight comes from there, through the windows, and
## the flame casts the shadows of what stands in the room.

enum Flame { NONE, CANDLE, HEARTH }

const RENDER_LAYER: int = 1 << 5
const CANDLE_SHADER: String = "res://shaders/candle_flame.gdshader"
const HEARTH_SHADER: String = "res://shaders/flame.gdshader"
const LIT_FROM: float = 0.05
const HEARTH_CARDS: int = 3
const SHADOW_FROM: float = 0.05

@export var flame: Flame = Flame.NONE
@export var flame_at: Vector3 = Vector3.ZERO     # the foot of the flame, in the frame of the house
@export var day_at: Vector3 = Vector3.ZERO       # the middle of the room

static var _materials: Dictionary[Flame, ShaderMaterial] = {}      # held: a shader nobody holds is compiled again

var tuning: HouseRoomTuning
var fire: float = 0.0                 # what the flame gives now, without the day's share
var _night: NightLights
var _cards: Array[MeshInstance3D] = []
var _seed: float = 0.0
var _sample: FlameMotion.Sample = FlameMotion.Sample.new()


func _ready() -> void:
	process_priority = FlameMotion.ORDER_FLAMES
	tuning = load(HouseRoomTuning.PATH) as HouseRoomTuning
	light_cull_mask = RENDER_LAYER
	shadow_enabled = false
	shadow_caster_mask = WorldEnvironmentController.SMALL_THINGS_LAYER      # the room's things (RoomShadow), not the house round them
	light_specular = 0.0
	omni_range = tuning.light_range_m
	omni_attenuation = tuning.light_falloff
	distance_fade_enabled = true
	distance_fade_begin = tuning.seen_m - tuning.fade_m * 0.5
	distance_fade_length = tuning.fade_m
	_seed = FlameMotion.seed_of(str(get_path()))
	if flame != Flame.NONE:
		_make_flame()
	_find_night.call_deferred()


func _find_night() -> void:
	if is_inside_tree() and get_parent() != null:
		_night = get_parent().get_node_or_null(^"NightLights") as NightLights


func _process(_delta: float) -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if FlameMotion.unseen(self, tuning.seen_m + tuning.fade_m):
		visible = false
		return
	var sky: float = 0.0
	if controller != null and controller.last != null:
		sky = DayWindow.sky_of(controller.last)
	show_at(_night.level if _night != null else 0.0, sky, Time.get_ticks_msec() * 0.001, RoomBounce.share_of(get_parent()))


## The room when the house's windows are lit to `evening` (0 to 1), under a sky of brightness `sky` (linear), at `t` seconds; `baked` is
## how much of the daylight the baked bounce gives instead.
func show_at(evening: float, sky: float, t: float, baked: float = 0.0) -> void:
	var burns: float = evening if flame != Flame.NONE else 0.0
	var hearth: bool = flame == Flame.HEARTH
	FlameMotion.sample(t, _seed, FlameMotion.Kind.HEARTH if hearth else FlameMotion.Kind.CANDLE, _sample)
	fire = (tuning.hearth_energy if hearth else tuning.candle_energy) * burns * _sample.energy * lerpf(1.0, tuning.shadowed, baked)
	var day: float = tuning.day_energy * sky * (1.0 - evening) * (1.0 - baked)
	light_energy = fire + day
	visible = light_energy > 0.001
	shadow_enabled = baked > SHADOW_FROM and fire > day
	var warm: Color = FlameMotion.tint(tuning.hearth_color if hearth else tuning.candle_color, _sample.energy)
	light_color = tuning.day_color.lerp(warm, fire / maxf(fire + day, 0.0001))
	var travel: Vector3 = _sample.offset
	if flame == Flame.CANDLE and FlameMotion.drawn_now() > 0.0:
		travel = FlameMotion.pulled_offset(global_position, travel, get_parent() as Node3D)
	position = day_at.lerp(flame_at + above(), burns) + travel * burns
	for card: MeshInstance3D in _cards:
		card.visible = burns > LIT_FROM
		card.set_instance_shader_parameter(&"flame_lean",
				_sample.lean if hearth else FlameMotion.pulled_lean(card.global_position, _sample.lean))
		card.set_instance_shader_parameter(&"flame_stretch", _sample.height * lerpf(0.4, 1.0, burns))


## Of the flame's light from its foot: a hearth's stands forward, or the piers would keep it from half of the room.
func above() -> Vector3:
	return Vector3(0.0, 0.35, 0.18) if flame == Flame.HEARTH else Vector3(0.0, 0.16, 0.0)


func _make_flame() -> void:
	var hearth: bool = flame == Flame.HEARTH
	var size: Vector2 = tuning.hearth_size if hearth else tuning.candle_size
	for i: int in range(HEARTH_CARDS if hearth else 1):
		var card: MeshInstance3D = MeshInstance3D.new()
		card.name = "Flame%d" % i
		var quad: QuadMesh = QuadMesh.new()
		quad.size = size * (1.0 - 0.28 * i)
		card.mesh = quad
		card.material_override = _material(flame, size.y)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.visibility_range_end = tuning.seen_m
		card.top_level = true      # the lamp moves with the flame, the flame stays on its wick
		card.visible = false
		add_child(card)
		var aside: float = 0.17 * (i + 1) / 2 * (1.0 if i % 2 == 1 else -1.0)
		var house: Node3D = get_parent() as Node3D
		var foot: Vector3 = flame_at + Vector3(aside, quad.size.y * 0.5, 0.02 * i)
		card.global_transform = house.global_transform * Transform3D(Basis.IDENTITY, foot) if house != null else Transform3D(Basis.IDENTITY, foot)
		card.set_instance_shader_parameter(&"flame_phase", fposmod(_seed * 0.137 + 0.31 * i, 1.0))
		if hearth and FlameMotion.frozen():
			card.set_instance_shader_parameter(&"flame_time", FlameMotion.FROZEN_TIME)
		_cards.append(card)


func _material(kind: Flame, height: float) -> ShaderMaterial:
	if not _materials.has(kind):
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = load(HEARTH_SHADER if kind == Flame.HEARTH else CANDLE_SHADER) as Shader
		material.set_shader_parameter(&"intensity", tuning.hearth_glow if kind == Flame.HEARTH else tuning.candle_glow)
		material.set_shader_parameter(&"card_height", height)
		_materials[kind] = material
	return _materials[kind]
