class_name LivingFlames
extends Node
## MOOD-17: moves the lamps with flames that nobody else writes (street and door lanterns, the smithy), stands a small flame
## on every candle and lets sparks rise at the forge. It takes whatever energy a lamp was last given (NightLights) and writes
## the flame's share round it; range and visibility are not touched. Lamps RoomFlames owns are its business alone.

const CANDLE_SHADER: String = "res://shaders/candle_flame.gdshader"
## Window panes and forge coals move in their shader (glow.gdshader): held still with everything else for captures.
const GLOW_MATERIALS: Array[String] = ["res://scenes/world/buildings/window_glow.tres", "res://scenes/world/buildings/forge_glow.tres"]
const WICK_SINK_M: float = 0.008         # the card's foot starts a little under the wick's top

class Lamp:
	var light: OmniLight3D
	var kind: FlameMotion.Kind = FlameMotion.Kind.LANTERN
	var seed_value: float = 0.0
	var base: float = 0.0
	var written: float = -1.0
	var color: Color = Color.WHITE
	var home: Vector3 = Vector3.ZERO

class Candle:
	var card: MeshInstance3D
	var seed_value: float = 0.0
	var lamp: Light3D

var tuning: LivingFlameTuning
var _rules: RoomFlameTuning
var _lamps: Array[Lamp] = []
var _candles: Array[Candle] = []
var _sparks: Array[CPUParticles3D] = []
var _candle_material: ShaderMaterial
var _time_s: float = 0.0


func _enter_tree() -> void:
	if tuning == null:
		tuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
	_rules = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_hold_glow(FlameMotion.FROZEN_TIME if FlameMotion.frozen() else -1.0)
	get_tree().node_added.connect(_on_node_added)
	for n: Node in get_tree().root.find_children("*", "Node3D", true, false):
		_on_node_added(n)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	for l: Lamp in _lamps:
		if is_instance_valid(l.light):
			l.light.light_energy = l.base
			l.light.light_color = l.color
			l.light.position = l.home
	for c: Candle in _candles:
		if is_instance_valid(c.card):
			c.card.queue_free()
	for p: CPUParticles3D in _sparks:
		if is_instance_valid(p):
			p.queue_free()
	_lamps.clear()
	_candles.clear()
	_sparks.clear()


func _hold_glow(at: float) -> void:
	for path: String in GLOW_MATERIALS:
		var material: ShaderMaterial = load(path) as ShaderMaterial
		material.set_shader_parameter(&"hold_time", at)


func _on_node_added(n: Node) -> void:
	# a place's children and owner links are complete a little later: look again then
	if n is OmniLight3D:
		_adopt.call_deferred(n)
	elif n is Node3D and tuning.candles.has(n.scene_file_path):
		_place_candles.call_deferred(n)


## The label of a lamp: its name without the `_NN` the village builder appends.
static func label_of(light: Node) -> String:
	var lamp: String = String(light.name)
	var cut: int = lamp.rfind("_")
	if cut > 0 and lamp.substr(cut + 1).is_valid_int():
		lamp = lamp.substr(0, cut)
	return lamp


func _adopt(light: OmniLight3D) -> void:
	if not is_instance_valid(light) or not light.is_inside_tree() or light.has_meta(RoomFlames.OWNED):
		return
	var label: String = label_of(light)
	if not tuning.lamps.has(label):
		return
	for l: Lamp in _lamps:
		if l.light == light:
			return
	var lamp: Lamp = Lamp.new()
	lamp.light = light
	lamp.kind = tuning.lamps[label] as FlameMotion.Kind
	lamp.seed_value = FlameMotion.seed_of("%s %s" % [str(light.global_position.snappedf(0.1)), label])
	lamp.base = light.light_energy
	lamp.color = light.light_color
	lamp.home = light.position
	_lamps.append(lamp)
	if label == tuning.forge_lamp and tuning.sparks > 0 and not FlameMotion.frozen():
		_add_sparks(light)


func _place_candles(place: Node3D) -> void:
	if not is_instance_valid(place) or not place.is_inside_tree():
		return
	for c: Candle in _candles:
		if is_instance_valid(c.card) and c.card.get_parent() == place:
			return
	var lamp: Light3D = null
	if tuning.candle_lamp.has(place.scene_file_path):
		lamp = place.find_child(tuning.candle_lamp[place.scene_file_path], true, false) as Light3D
	var wicks: PackedVector3Array = tuning.candles[place.scene_file_path]
	for i: int in range(wicks.size()):
		var candle: Candle = Candle.new()
		candle.lamp = lamp
		candle.seed_value = FlameMotion.seed_of("%s %d" % [place.scene_file_path, i])
		candle.card = _make_card(candle.seed_value)
		candle.card.position = wicks[i] + Vector3(0.0, tuning.candle_size.y * 0.5 - WICK_SINK_M, 0.0)
		place.add_child(candle.card)
		_candles.append(candle)


func _make_card(seed_value: float) -> MeshInstance3D:
	if _candle_material == null:
		_candle_material = ShaderMaterial.new()
		_candle_material.shader = load(CANDLE_SHADER) as Shader
		_candle_material.set_shader_parameter(&"intensity", tuning.candle_intensity)
		_candle_material.set_shader_parameter(&"card_height", tuning.candle_size.y)
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "CandleFlame%d" % _candles.size()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = tuning.candle_size
	card.mesh = quad
	card.material_override = _candle_material
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visibility_range_end = tuning.candle_seen_m
	card.set_instance_shader_parameter(&"flame_phase", fposmod(seed_value * 0.137, 1.0))
	return card


func _add_sparks(light: OmniLight3D) -> void:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "ForgeSparks"
	p.amount = tuning.sparks
	p.lifetime = 0.9
	p.explosiveness = 0.55
	p.randomness = 1.0
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.gravity = Vector3(0.0, -0.6, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.3, 0.02, 0.05)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.012, 0.012)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.6, 0.8, 0.2)
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = tuning.candle_seen_m
	p.position = light.position + tuning.spark_offset
	light.get_parent().add_child(p)
	_sparks.append(p)


## How much a lamp at `at` moves its light for an eye at `eye`: all near, nothing far, blended between.
static func move_share(at: Vector3, eye: Vector3, near_m: float, far_m: float) -> float:
	return 1.0 - smoothstep(near_m, far_m, at.distance_to(eye))


func _process(delta: float) -> void:
	_time_s += delta
	update(_time_s)


## Writes every adopted lamp and candle for the flame time `t` (tests call it directly).
func update(t: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for i: int in range(_lamps.size() - 1, -1, -1):
		var l: Lamp = _lamps[i]
		if not is_instance_valid(l.light) or l.light.has_meta(RoomFlames.OWNED):
			_lamps.remove_at(i)
			continue
		if not is_equal_approx(l.light.light_energy, l.written):
			l.base = l.light.light_energy      # NightLights set it: that is the new base
		var s: FlameMotion.Sample = FlameMotion.sample(t, l.seed_value, l.kind)
		l.light.light_energy = FlameMotion.lamp_energy(l.base, s.energy, _rules.rule_energy)
		l.written = l.light.light_energy
		l.light.light_color = FlameMotion.tint(l.color, s.energy)
		var share: float = 0.0
		if camera != null and l.base > _rules.rule_energy:
			share = move_share(l.light.global_position, camera.global_position, tuning.move_near_m, tuning.move_far_m)
		var to: Vector3 = l.home + s.offset * share
		if not l.light.position.is_equal_approx(to):
			l.light.position = to      # written only when it moves: a still lamp keeps its cached shadow
	for i: int in range(_candles.size() - 1, -1, -1):
		var c: Candle = _candles[i]
		if not is_instance_valid(c.card):
			_candles.remove_at(i)
			continue
		c.card.visible = c.lamp == null or not is_instance_valid(c.lamp) or c.lamp.is_visible_in_tree()
		var s: FlameMotion.Sample = FlameMotion.sample(t, c.seed_value, FlameMotion.Kind.CANDLE)
		c.card.set_instance_shader_parameter(&"flame_lean", s.lean)
		c.card.set_instance_shader_parameter(&"flame_stretch", s.height)
