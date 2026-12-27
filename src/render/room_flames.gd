class_name RoomFlames
extends Node
## MOOD-3: at night one main flame lights each lived-in room, the other lamps sink to a faint point. It works on the lamps the
## places carry (no scene is rebuilt): it takes whatever energy a lamp was last given (the place's scene, NightLights) and writes
## the night's share of it. Ranges, positions and visibility are not touched, and a lamp that counted for a rule still counts
## (RoomFlameTuning.rule_energy).

const OWNED: StringName = &"room_flame"   # set on an adopted lamp: no other flicker writes it
const FLICKER: StringName = &"own_flicker"  # the factor another flicker (the hearth fire) would have written: kept by day
const FLAME_SHADER: String = "res://shaders/candle_flame.gdshader"
## MOOD-17: the FlameMotion.Sample a fire of its own (InnDressing's hearth) put on the lamp, so lamp and cards agree.
const SAMPLE: StringName = &"flame_sample"
const HEARTH_LAMP: String = "poi_inn/Hearth"
## At night a room's strong lamp leaves the fireplace and the ceiling to two shadowless fills with its own day values
## (InnDressing builds them and hands them over on the lamp): the fireplace's keeps them, the ceiling's fades to black. By
## day the lamp lights both itself. The fills are no lamps to any rule: in no group, not registered, never adopted.
const FIREPLACE_FILL: StringName = &"fireplace_fill"
const CEILING_FILL: StringName = &"ceiling_fill"
const FIREPLACE_LAYER: int = 1 << 9
const CEILING_LAYER: int = 1 << 8
const DOOR_LAYER: int = 1 << 7        # that room's door, seen from both sides: the corridor's lamps reach it, the hearth does not
const CORRIDOR_LAYER: int = 1 << 14   # the inn's upstairs corridor, with windows of its own (P3-105)
const LOFT_LAYER: int = 1 << 13       # the inn's loft, lit by day by its own window (P3-105); every lamp reaches it
const ROOM_LAYER: int = 1 << 6        # the inn's rented room: its walls, floor and things. The hearth lamp leaves it
                                      # out (VIS-24); by day the window's light falls on it alone (MOOD-12)

class Flame:
	var light: Light3D
	var night_energy: float = 0.0
	var is_main: bool = false
	var base: float = 0.0
	var day_energy: float = -1.0    # -1: by day the base
	var written: float = -1.0
	var seed_value: float = 0.0
	var kind: FlameMotion.Kind = FlameMotion.Kind.CANDLE
	var home: Vector3 = Vector3.ZERO
	var card: MeshInstance3D
	var stub: Node3D                # the candle under the card, where the holder was built empty
	var glow: MeshInstance3D        # its wax under the flame
	var color: Color = Color.WHITE    # as authored
	var night_color: Color = Color.WHITE
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()
	var slot: int = -1

var tuning: RoomFlameTuning
var _living: LivingFlameTuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
var controller: WorldEnvironmentController
var _curve: NightLightsCurve
var _flames: Array[Flame] = []
var _time_s: float = 0.0


## Set up on every entry, so a node that left and came back adopts the lamps again.
func _enter_tree() -> void:
	if tuning == null:
		tuning = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_curve = load(NightLights.CURVE_PATH) as NightLightsCurve
	if not tuning.stubs.is_empty():
		CandleStub.mesh()      # the model is loaded and cut here, not in the frame the inn first streams in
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
			f.light.remove_meta(SAMPLE)
			f.light.position = f.home
			f.light.remove_meta(FlameMotion.HOME)
			_write_fills(f, 0.0, 1.0)
		if f.card != null and is_instance_valid(f.card):
			f.card.get_parent().remove_child(f.card)
			f.card.queue_free()
		if f.stub != null and is_instance_valid(f.stub):
			f.stub.get_parent().remove_child(f.stub)
			f.stub.queue_free()
	_flames.clear()


## The light source goes where its flame goes, near the eye only.
func _move(f: Flame, s: FlameMotion.Sample) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var share: float = 0.0      # a lamp that is off stands at its place
	if camera != null and f.light.is_visible_in_tree() and f.light.light_energy > tuning.rule_energy:
		share = LivingFlames.move_share(f.light.global_position, camera.global_position, _living.move_near_m, _living.move_far_m)
	var offset: Vector3 = s.offset * share
	if f.kind == FlameMotion.Kind.CANDLE:
		offset = FlameMotion.pulled_offset(FlameMotion.home_of(f.light), offset, f.light.get_parent() as Node3D)
	var to: Vector3 = f.home + offset
	var slot: int = FlameMotion.move_slot(f.light, _time_s, f.seed_value, _living.shadow_move_hz) if share > 0.0 else -1
	if (slot < 0 or slot != f.slot) and not f.light.position.is_equal_approx(to):
		f.light.position = to
	f.slot = slot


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
		fill.light_energy = f.base * clampf(own, 1.0 - tuning.fill_flicker_amount, 1.0 + tuning.fill_flicker_amount) * (lerpf(1.0, tuning.fireplace_night, night) if fill == fire else 1.0 - night)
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
	_adopt_later.call_deferred(light.get_instance_id())


## By id: a lamp may be freed before the call arrives, and a freed object cannot be passed to a typed parameter.
func _adopt_later(id: int) -> void:
	var light: OmniLight3D = instance_from_id(id) as OmniLight3D
	if light != null:
		_adopt(light)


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
	flame.seed_value = FlameMotion.seed_of(key)
	flame.kind = FlameMotion.Kind.HEARTH if key == HEARTH_LAMP else FlameMotion.Kind.CANDLE
	flame.home = light.position
	light.set_meta(FlameMotion.HOME, flame.home)
	flame.day_energy = tuning.day.get(key, -1.0)
	if tuning.flame_cards.has(key):
		flame.card = _make_card(light.owner as Node3D, tuning.flame_cards[key], fposmod(flame.seed_value * 0.137, 1.0))
	if tuning.stubs.has(key):
		_add_stub(flame, light.owner as Node3D, tuning.stubs[key])
	_flames.append(flame)


## The candle stands by day and night; its wax glows only with the flame on it.
func _add_stub(f: Flame, place: Node3D, at: Vector3) -> void:
	f.stub = CandleStub.make(at, tuning.stub_scale)
	var candle: MeshInstance3D = f.stub.get_child(0) as MeshInstance3D
	for room: DayWindowRoom in DayWindowRoom.all():
		if room.holds(at):
			candle.layers = room.layer      # before it stands under any lamp (DayWindow.find_people)
	var wick: Vector3 = CandleStub.WICK * tuning.stub_scale
	var cut: Array[ArrayMesh] = LivingFlames.wax_meshes(f.stub, PackedVector3Array([wick]), _living.wax_radius_m, _living.wax_fade_m)
	if cut[0] != null:
		f.glow = MeshInstance3D.new()
		f.glow.name = "StubWaxGlow"
		f.glow.mesh = cut[0]
		f.glow.position = wick
		f.glow.material_override = LivingFlames.wax_material(_living)
		f.glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.glow.visibility_range_end = _living.candle_seen_m
		f.glow.visible = false
		f.stub.add_child(f.glow)
	place.add_child(f.stub)


func _make_card(place: Node3D, at: Vector3, phase: float) -> MeshInstance3D:
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "RoomFlame"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = tuning.flame_card_size
	card.mesh = quad
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(FLAME_SHADER) as Shader
	mat.set_shader_parameter(&"intensity", tuning.flame_card_intensity)
	mat.set_shader_parameter(&"card_height", tuning.flame_card_size.y)
	card.material_override = mat
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.position = at
	card.visible = false
	place.add_child(card)
	card.set_instance_shader_parameter(&"flame_phase", phase)
	return card


func _init() -> void:
	process_priority = FlameMotion.ORDER_FLAMES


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
		var s: FlameMotion.Sample = null
		var slow: float = 1.0
		# a lamp that is out, hidden or far from the eye rests: its night value is written, its flame is not asked
		var resting: bool = e <= tuning.rule_energy or not f.light.is_visible_in_tree() \
				or (f.day_energy >= 0.0 and k <= 0.0) or FlameMotion.unseen(f.light, _living.flame_far_m)
		if f.is_main:
			if resting:
				s = f.sample
				FlameMotion.rest(s)
			elif f.light.has_meta(SAMPLE):
				s = f.light.get_meta(SAMPLE)
			else:
				s = FlameMotion.sample(_time_s, f.seed_value, f.kind, f.sample)
			slow = 1.0 + clampf(s.energy - 1.0, -tuning.flicker_amount, tuning.flicker_amount)
		var factor: float = lerpf(own, slow, k)      # a room with a window takes to its own flame as its lamps come up
		e = FlameMotion.lamp_energy(e, factor, tuning.rule_energy)
		var lamp: OmniLight3D = f.light as OmniLight3D
		var by_day: Color = tuning.day_color if f.day_energy >= 0.0 else f.color
		lamp.light_color = FlameMotion.tint(by_day.lerp(f.night_color, k), factor)
		f.light.light_energy = e
		if s != null:
			_move(f, s)
		f.written = f.light.light_energy
		_write_fills(f, night, own)
		if f.card != null and is_instance_valid(f.card):
			f.card.visible = k > 0.5 and f.light.is_visible_in_tree()
			var lean: Vector2 = s.lean if s != null else Vector2.ZERO
			if f.kind == FlameMotion.Kind.CANDLE:
				lean = FlameMotion.pulled_lean(f.card.global_position, lean)
			f.card.set_instance_shader_parameter(&"flame_lean", lean)
			if s != null:
				f.card.set_instance_shader_parameter(&"flame_stretch", s.height)
			if f.glow != null and is_instance_valid(f.glow):
				f.glow.visible = f.card.visible
				if s != null:
					f.glow.set_instance_shader_parameter(&"flame_energy", s.energy)
