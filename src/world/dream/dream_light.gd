class_name DreamLight
extends Node3D
## The Dream's light: a cold moon from behind the altar (the only shadow), faint cold light from under the water,
## a warm light at the altar and two small ones on the way, and cold light behind the rose window of the end wall.
## It answers the places (`answer`): the window and the moon grow a little, and when the altar has spoken the shaft
## draws in on it (`narrow_to_altar`).

const COLD: Color = Color(0.74, 0.85, 1.0)
const WARM: Color = Color(1.0, 0.56, 0.22)
const UNDER: Color = Color(0.45, 0.62, 0.70)
const FONT_COLD: Color = Color(0.6, 0.85, 1.0)
const MOON_DEGREES: Vector3 = Vector3(-52.0, 148.0, 0.0)
const MOON_ENERGY: float = 1.5
const MOON_FOG_ENERGY: float = 3.0
## Each place heard adds this much to the moon, and this share to the rose window.
const MOON_PER_ANSWER: float = 0.06
const WAY_ENERGY: float = 1.3
const ROSE_ENERGY: float = 3.0
const ROSE_PER_ANSWER: float = 0.18
const ROSE_AT: Vector3 = Vector3(0.0, 8.6, -51.0)
## The shaft on the altar: where it comes from (back along the moon's way), and its cone before and after.
const SHAFT_DISTANCE: float = 13.0
const SHAFT_ANGLE_WIDE: float = 22.0
const SHAFT_ANGLE_NARROW: float = 7.0
const SHAFT_ENERGY: float = 9.0
const SHAFT_FOG_ENERGY: float = 8.0
## The moon's own shafts give way to the one on the altar.
const MOON_FOG_NARROWED: float = 1.4
const CHANGE_PER_S: float = 0.25

var moon: DirectionalLight3D = null
var rose: OmniLight3D = null
var shaft: SpotLight3D = null
var answers: int = 0
var narrowed: float = 0.0              # 0 to 1: how far the shaft has drawn in
var _narrowing: bool = false
var _dark_from_z: float = INF
var _way: Array[OmniLight3D] = []


func build() -> void:
	name = "Lights"
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = COLD
	moon.light_energy = MOON_ENERGY
	# everything but the village overhead, which stays dark against the haze
	moon.light_cull_mask = 0xFFFFF & ~DreamWorld.VILLAGE_LAYER
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	moon.light_volumetric_fog_energy = MOON_FOG_ENERGY
	moon.light_angular_distance = 0.0         # any width weaves a pattern into the lit stone
	moon.shadow_blur = 1.6
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = MOON_DEGREES
	add_child(moon)
	for x: float in [-10.0, 10.0]:
		for z: float in [-8.0, -24.0, -40.0]:
			_omni("Under", Vector3(x, -1.5, z), UNDER, 1.6, 13.0, 0.3)
	var tower_z: float = DreamWorld.TOWER_Z
	_omni("AltarLight", Vector3(0.0, 1.9, tower_z + 1.0), WARM, 5.0, 14.0, 1.2)
	_omni("FontLight", Vector3(0.0, 2.4, DreamWorld.FONT_Z), FONT_COLD, 1.0, 5.0, 0.6)
	for z: float in [-3.0, -11.0]:
		_way.append(_omni("WayLight", Vector3(0.0, 0.7, z), WARM, WAY_ENERGY, 7.0, 0.4))
	rose = _omni("RoseLight", ROSE_AT, COLD, ROSE_ENERGY, 16.0, 0.35)
	var target: Vector3 = Vector3(0.0, 1.1, tower_z)
	shaft = SpotLight3D.new()
	shaft.name = "Shaft"
	shaft.light_color = COLD
	shaft.light_energy = 0.0
	shaft.visible = false
	shaft.spot_range = SHAFT_DISTANCE * 1.5
	shaft.spot_attenuation = 0.5              # a moonbeam: it hardly fades on the way down
	shaft.spot_angle = SHAFT_ANGLE_WIDE
	shaft.light_volumetric_fog_energy = SHAFT_FOG_ENERGY
	var back: Vector3 = Basis.from_euler(MOON_DEGREES * PI / 180.0).z
	shaft.transform = Transform3D(Basis.looking_at(-back, Vector3.UP), target + back * SHAFT_DISTANCE)
	add_child(shaft)


## `count` places have spoken; the way's lights behind the player (at `player_z`) go down with their candles.
func answer(count: int, player_z: float) -> void:
	answers = count
	_dark_from_z = minf(_dark_from_z, player_z)


func narrow_to_altar() -> void:
	_narrowing = true
	shaft.visible = true


func _process(delta: float) -> void:
	var rate: float = delta * CHANGE_PER_S
	for lamp: OmniLight3D in _way:
		if lamp.position.z > _dark_from_z:
			lamp.light_energy = move_toward(lamp.light_energy, 0.0, rate * WAY_ENERGY)
	rose.light_energy = move_toward(rose.light_energy, ROSE_ENERGY * (1.0 + ROSE_PER_ANSWER * float(answers)), rate * ROSE_ENERGY)
	moon.light_energy = move_toward(moon.light_energy, MOON_ENERGY + MOON_PER_ANSWER * float(answers), rate)
	if _narrowing and narrowed < 1.0:
		narrowed = minf(narrowed + rate, 1.0)
		var k: float = smoothstep(0.0, 1.0, narrowed)
		shaft.light_energy = SHAFT_ENERGY * k
		shaft.spot_angle = lerpf(SHAFT_ANGLE_WIDE, SHAFT_ANGLE_NARROW, k)
		moon.light_volumetric_fog_energy = lerpf(MOON_FOG_ENERGY, MOON_FOG_NARROWED, k)


func _omni(node_name: String, at: Vector3, color: Color, energy: float, range_m: float, fog: float) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = node_name
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.4
	light.light_volumetric_fog_energy = fog
	add_child(light, true)
	return light
