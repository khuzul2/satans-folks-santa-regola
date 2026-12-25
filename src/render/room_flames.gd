class_name RoomFlames
extends Node
## MOOD-3: at night one main flame lights each lived-in room, the other lamps sink to a faint point. It works on the lamps the
## places carry (no scene is rebuilt): it takes whatever energy a lamp was last given (the place's scene, NightLights) and writes
## the night's share of it. Ranges, positions and visibility are not touched, and a lamp that counted for a rule still counts
## (RoomFlameTuning.rule_energy).

const OWNED: StringName = &"room_flame"   # set on an adopted lamp: no other flicker writes it
const FLICKER: StringName = &"own_flicker"  # the factor another flicker (the hearth fire) would have written: kept by day
const FLAME_SHADER: String = "res://shaders/flame.gdshader"
## At night a room's strong lamp leaves the fireplace and the ceiling to two shadowless fills with its own day values
## (InnDressing builds them and hands them over on the lamp): the fireplace's keeps them, the ceiling's fades to black. By
## day the lamp lights both itself. The fills are no lamps to any rule: in no group, not registered, never adopted.
const FIREPLACE_FILL: StringName = &"fireplace_fill"
const CEILING_FILL: StringName = &"ceiling_fill"
const FIREPLACE_LAYER: int = 1 << 9
const CEILING_LAYER: int = 1 << 8
const DOOR_LAYER: int = 1 << 7        # that room's door, seen from both sides: the corridor's lamps reach it, the hearth does not
const ROOM_LAYER: int = 1 << 6        # the inn's rented room: its walls, floor and things. The hearth lamp leaves it
                                      # out (VIS-24); by day the window's light falls on it alone (MOOD-12)

class Flame:
	var light: Light3D
	var night_energy: float = 0.0
	var is_main: bool = false
	var base: float = 0.0
	var day_energy: float = -1.0    # -1: by day the base
	var written: float = -1.0
	var phase: float = 0.0
	var card: MeshInstance3D
	var color: Color = Color.WHITE    # as authored
	var night_color: Color = Color.WHITE

var tuning: RoomFlameTuning
var controller: WorldEnvironmentController
var _curve: NightLightsCurve
var _flames: Array[Flame] = []
var _time_s: float = 0.0


## Set up on every entry, so a node that left and came back adopts the lamps again.
func _enter_tree() -> void:
	if tuning == null:
		tuning = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_curve = load(NightLights.CURVE_PATH) as NightLightsCurve
	get_tree().node_added.connect(_on_node_added)
	for n: Node in get_tree().root.find_children("*", "OmniLight3D", true, false):
		_on_node_added(n)


## "<place scene>/<lamp name>" of a lamp that belongs to a place scene; "" for any other light.
static func key_of(light: Node) -> String:
	var place: Node = light.owner
	if place == null or place.scene_file_path == "":
		return ""
	var lamp: String = String(light.name)
	var cut: int = lamp.rfind("_")
	if cut > 0 and lamp.substr(cut + 1).is_valid_int():
		lamp = lamp.substr(0, cut)
	return "%s/%s" % [place.scene_file_path.get_file().get_basename(), lamp]


## The night's share in the room with one window: its lamps come up at dusk, before the village's (MOOD-12).
static func window_night(hour: float, night: float, t: RoomFlameTuning) -> float:
	return maxf(night, smoothstep(t.window_dusk_from, t.window_dusk_full, hour))


## The energy a lamp burns at `night` (0 day .. 1 night) when it was given `base`. Whether it counts for a rule does not change.
static func energy_at(base: float, night_energy: float, night: float, t: RoomFlameTuning) -> float:
	var e: float = lerpf(base, night_energy, night)
	if base <= t.rule_energy:
		return minf(e, base)      # off, or as good as off (NightLights by day): stays so
	return maxf(e, t.faint_min_energy)


## Leaving the tree gives every lamp back as it was found, so a night value is never taken for a day one and no card is left.
func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	for f: Flame in _flames:
		if is_instance_valid(f.light):
			f.light.light_energy = f.base
			f.light.light_color = f.color
			f.light.remove_meta(OWNED)
			f.light.remove_meta(FLICKER)
			_write_fills(f, 0.0, 1.0)
		if f.card != null and is_instance_valid(f.card):
			f.card.get_parent().remove_child(f.card)
			f.card.queue_free()
	_flames.clear()


func _write_fills(f: Flame, night: float, own: float) -> void:
	var fire: OmniLight3D = _fill(f.light, FIREPLACE_FILL)
	var ceiling: OmniLight3D = _fill(f.light, CEILING_FILL)
	if fire == null or ceiling == null:
		return
	var apart: bool = night > 0.0
	if apart:
		f.light.light_cull_mask &= ~(FIREPLACE_LAYER | CEILING_LAYER)
	else:
		f.light.light_cull_mask |= FIREPLACE_LAYER | CEILING_LAYER
	for fill: OmniLight3D in [fire, ceiling]:
		fill.light_color = f.color
		fill.omni_range = (f.light as OmniLight3D).omni_range    # rain shortens the lamp: its fills with it, and back
		fill.light_energy = f.base * own * (lerpf(1.0, tuning.fireplace_night, night) if fill == fire else 1.0 - night)
		fill.visible = apart and f.light.visible and fill.light_energy > 0.0


static func _fill(lamp: Light3D, key: StringName) -> OmniLight3D:
	if not lamp.has_meta(key):
		return null
	var fill: OmniLight3D = lamp.get_meta(key)
	return fill


func _on_node_added(n: Node) -> void:
	var light: OmniLight3D = n as OmniLight3D
	if light == null:
		return
	# a place's lamps enter the tree before its owner links are read: look again when the place is whole
	_adopt.call_deferred(light)


func _adopt(light: OmniLight3D) -> void:
	if not is_instance_valid(light) or not light.is_inside_tree():
		return
	for f: Flame in _flames:
		if f.light == light:
			return
	var key: String = key_of(light)
	var is_main: bool = tuning.main.has(key)
	if not is_main and not tuning.faint.has(key):
		return
	light.set_meta(OWNED, true)
	var flame: Flame = Flame.new()
	flame.light = light
	flame.base = light.light_energy
	flame.color = light.light_color
	flame.night_color = tuning.color.get(key, light.light_color)
	flame.is_main = is_main
	flame.night_energy = tuning.main[key] if is_main else tuning.faint[key]
	flame.day_energy = tuning.day.get(key, -1.0)
	flame.phase = float(absi(key.hash()) % 1000) / 1000.0 * TAU
	if tuning.flame_cards.has(key):
		flame.card = _make_card(light.owner as Node3D, tuning.flame_cards[key], flame.phase / TAU)
	_flames.append(flame)


func _make_card(place: Node3D, at: Vector3, phase: float) -> MeshInstance3D:
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "RoomFlame"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = tuning.flame_card_size
	card.mesh = quad
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(FLAME_SHADER) as Shader
	mat.set_shader_parameter(&"intensity", tuning.flame_card_intensity)
	mat.set_shader_parameter(&"turbulence", 0.4)
	mat.set_shader_parameter(&"flicker_speed", 1.4)
	mat.set_shader_parameter(&"flicker_amount", 0.3)
	card.material_override = mat
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.position = at
	card.visible = false
	place.add_child(card)
	card.set_instance_shader_parameter(&"flame_phase", phase)
	return card


func _process(delta: float) -> void:
	_time_s += delta
	update(controller.hour() if controller != null else Clock.now_hours())


## Writes every adopted lamp for `hour` (tests call it directly).
func update(hour: float) -> void:
	var night: float = _curve.level(hour, 0.5)
	for i: int in range(_flames.size() - 1, -1, -1):
		var f: Flame = _flames[i]
		if not is_instance_valid(f.light):
			_flames.remove_at(i)
			continue
		if not is_equal_approx(f.light.light_energy, f.written):
			f.base = f.light.light_energy      # the scene or NightLights set it: that is the new base
		var e: float = energy_at(f.base, f.night_energy, night, tuning)
		var k: float = night
		if f.day_energy >= 0.0:
			k = window_night(hour, night, tuning)
			e = lerpf(energy_at(f.base, f.day_energy, 1.0, tuning), energy_at(f.base, f.night_energy, 1.0, tuning), k)
		var own: float = f.light.get_meta(FLICKER, 1.0)     # by day the lamp flickers as its own fire does
		var slow: float = 1.0
		if f.is_main:
			var w: float = TAU * tuning.flicker_hz * _time_s
			slow = 1.0 + tuning.flicker_amount * (0.65 * sin(w + f.phase) + 0.35 * sin(2.0 * w * 1.07 + f.phase * 2.3))
		e *= lerpf(own, slow, night)
		var lamp: OmniLight3D = f.light as OmniLight3D
		var by_day: Color = tuning.day_color if f.day_energy >= 0.0 else f.color
		lamp.light_color = by_day.lerp(f.night_color, k)
		f.light.light_energy = e
		f.written = f.light.light_energy
		_write_fills(f, night, own)
		if f.card != null and is_instance_valid(f.card):
			f.card.visible = night > 0.5 and f.light.is_visible_in_tree()
