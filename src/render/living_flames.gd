class_name LivingFlames
extends Node
## MOOD-17: moves the lamps with flames that nobody else writes (street and door lanterns, the smithy), stands a small flame
## on every candle and lets sparks rise at the forge. It takes whatever energy a lamp was last given (NightLights) and writes
## the flame's share round it; range and visibility are not touched. Lamps RoomFlames owns are its business alone.

const CANDLE_SHADER: String = "res://shaders/candle_flame.gdshader"
## Window panes and forge coals move in their shader (glow.gdshader): held still with everything else for captures.
const GLOW_MATERIALS: Array[String] = ["res://scenes/world/buildings/window_glow.tres", "res://scenes/world/buildings/forge_glow.tres",
		"res://scenes/world/buildings/belfry_glow.tres"]
## The glass of the lanterns in baked places moves with their lamps through this material (iron_lantern.gdshader).
const LANTERN_GLASS: String = "res://scenes/world/buildings/iron_lantern_glow.tres"
const LANTERN_GLASS_FLAMES: int = 32     # the shader's array length
## The inn's and the gate's lantern is a node of its own beside `Lamps`: its glass is a standard material.
const GLASS_NODE: String = "LanternGlass"
const WICK_SINK_M: float = 0.008         # the card's foot starts a little under the wick's top

class Lamp:
	var light: OmniLight3D
	var kind: FlameMotion.Kind = FlameMotion.Kind.LANTERN
	var seed_value: float = 0.0
	var base: float = 0.0
	var written: float = -1.0
	var color: Color = Color.WHITE
	var home: Vector3 = Vector3.ZERO
	var resting: bool = false
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()
	var glass: StandardMaterial3D       # its own glass, if it has one (the inn, the gate)
	var glass_color: Color = Color.WHITE
	var slot: int = -1

class Candle:
	var card: MeshInstance3D
	var seed_value: float = 0.0
	var lamp: Light3D
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()

var tuning: LivingFlameTuning
var _rules: RoomFlameTuning
var _lamps: Array[Lamp] = []
var _candles: Array[Candle] = []
var _sparks: Array[CPUParticles3D] = []
var _candle_material: ShaderMaterial
var _time_s: float = 0.0
var _glass_material: ShaderMaterial      # held: the lantern panes of every baked place share it


func _init() -> void:
	process_priority = FlameMotion.ORDER_FLAMES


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
			l.light.remove_meta(FlameMotion.HOME)
		_glass_glows(l, 1.0)
	for c: Candle in _candles:
		if is_instance_valid(c.card):
			c.card.queue_free()
	for p: CPUParticles3D in _sparks:
		if is_instance_valid(p):
			p.queue_free()
	_lamps.clear()
	_write_lantern_glass(PackedVector4Array())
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
	lamp.seed_value = _lamp_seed(light, label)
	lamp.base = light.light_energy
	lamp.color = light.light_color
	lamp.home = light.position
	light.set_meta(FlameMotion.HOME, lamp.home)
	_find_glass(lamp)
	_lamps.append(lamp)
	if label == tuning.forge_lamp and tuning.sparks > 0 and not FlameMotion.frozen():
		_add_sparks(light)


static func _lamp_seed(light: Light3D, label: String) -> float:
	return FlameMotion.seed_of("%s %s" % [str(light.global_position.snappedf(0.1)), label])


## The seed of the flame that moves `lamp`, whoever writes it: the candle at its foot takes the same, so that they agree.
func _seed_behind(lamp: Light3D) -> float:
	var key: String = RoomFlames.key_of(lamp)
	var rooms: RoomFlameTuning = _rules if _rules != null else load(RoomFlameTuning.PATH) as RoomFlameTuning
	if rooms.main.has(key):
		return FlameMotion.seed_of(key)
	return _lamp_seed(lamp, label_of(lamp))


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
		if i == 0 and lamp != null:
			candle.seed_value = _seed_behind(lamp)      # the first wick is the lamp's own flame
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
	p.lifetime = tuning.spark_lifetime_s
	p.explosiveness = 0.55
	p.randomness = 1.0
	p.direction = Vector3.UP
	p.spread = tuning.spark_spread_deg
	p.initial_velocity_min = tuning.spark_speed.x
	p.initial_velocity_max = tuning.spark_speed.y
	p.gravity = Vector3(0.0, -tuning.spark_fall, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = tuning.spark_bed_m
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * tuning.spark_size_m
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = tuning.spark_color
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = tuning.candle_seen_m
	p.position = light.position + tuning.spark_offset
	light.get_parent().add_child(p)
	_sparks.append(p)


func _find_glass(l: Lamp) -> void:
	var lamps: Node = l.light.get_parent()
	if l.kind != FlameMotion.Kind.LANTERN or lamps == null or lamps.name != &"Lamps" or lamps.get_parent() == null:
		return
	var node: MeshInstance3D = lamps.get_parent().get_node_or_null(GLASS_NODE) as MeshInstance3D
	if node == null or node.mesh == null or node.mesh.get_surface_count() == 0:
		return
	l.glass = node.mesh.surface_get_material(0) as StandardMaterial3D
	if l.glass != null:
		l.glass_color = l.glass.emission


## NightLights owns the glass's emission energy; the flame has its colour, scaled in linear light.
func _glass_glows(l: Lamp, flame: float) -> void:
	if l.glass == null:
		return
	var color: Color = l.glass_color
	if not is_equal_approx(flame, 1.0):
		color = (l.glass_color.srgb_to_linear() * flame).linear_to_srgb()
		color.a = l.glass_color.a
	l.glass.emission = color


func _write_lantern_glass(flames: PackedVector4Array) -> void:
	if _glass_material == null:
		_glass_material = load(LANTERN_GLASS) as ShaderMaterial
	_glass_material.set_shader_parameter(&"flame_count", flames.size())
	if not flames.is_empty():
		flames.resize(LANTERN_GLASS_FLAMES)
		_glass_material.set_shader_parameter(&"flames", flames)


## How much a lamp at `at` moves its light for an eye at `eye`: all near, nothing far, blended between.
static func move_share(at: Vector3, eye: Vector3, near_m: float, far_m: float) -> float:
	return 1.0 - smoothstep(near_m, far_m, at.distance_to(eye))


func _process(delta: float) -> void:
	_time_s += delta
	update(_time_s)


## Writes every adopted lamp and candle for the flame time `t` (tests call it directly). A lamp that is out, as good as out
## (by day), hidden or far from the eye rests: it is put back once and then left alone.
func update(t: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var glass: PackedVector4Array = PackedVector4Array()
	for i: int in range(_lamps.size() - 1, -1, -1):
		var l: Lamp = _lamps[i]
		if not is_instance_valid(l.light) or l.light.has_meta(RoomFlames.OWNED):
			_lamps.remove_at(i)
			continue
		if not is_equal_approx(l.light.light_energy, l.written):
			l.base = l.light.light_energy      # NightLights set it: that is the new base
			l.written = l.base
			l.resting = false
		if l.base <= _rules.rule_energy or not l.light.is_visible_in_tree() or FlameMotion.unseen(l.light, tuning.flame_far_m):
			if not l.resting:
				_give_back(l)
			continue
		l.resting = false
		var s: FlameMotion.Sample = FlameMotion.sample(t, l.seed_value, l.kind, l.sample)
		l.light.light_energy = FlameMotion.lamp_energy(l.base, s.energy, _rules.rule_energy)
		l.written = l.light.light_energy
		l.light.light_color = FlameMotion.tint(l.color, s.energy)
		var flame: float = l.written / l.base
		_glass_glows(l, flame)
		if l.kind == FlameMotion.Kind.LANTERN and l.glass == null and glass.size() < LANTERN_GLASS_FLAMES:
			var at: Vector3 = FlameMotion.home_of(l.light)
			glass.append(Vector4(at.x, at.y, at.z, flame))
		var share: float = 0.0
		if camera != null:
			share = move_share(l.light.global_position, camera.global_position, tuning.move_near_m, tuning.move_far_m)
		var to: Vector3 = l.home + s.offset * share
		var slot: int = FlameMotion.move_slot(l.light, t, l.seed_value, tuning.shadow_move_hz)
		if (slot < 0 or slot != l.slot) and not l.light.position.is_equal_approx(to):
			l.light.position = to      # written only when it moves: a still lamp keeps its cached shadow
		l.slot = slot
	_write_lantern_glass(glass)
	for i: int in range(_candles.size() - 1, -1, -1):
		var c: Candle = _candles[i]
		if not is_instance_valid(c.card):
			_candles.remove_at(i)
			continue
		var burns: bool = c.lamp == null or not is_instance_valid(c.lamp) or c.lamp.is_visible_in_tree()
		if c.card.visible != burns:
			c.card.visible = burns
		if not burns or FlameMotion.unseen(c.card, tuning.candle_seen_m):
			continue
		var s: FlameMotion.Sample = FlameMotion.sample(t, c.seed_value, FlameMotion.Kind.CANDLE, c.sample)
		c.card.set_instance_shader_parameter(&"flame_lean", s.lean)
		c.card.set_instance_shader_parameter(&"flame_stretch", s.height)


func _give_back(l: Lamp) -> void:
	l.resting = true
	l.slot = -1
	l.light.light_energy = l.base
	l.written = l.base
	l.light.light_color = l.color
	l.light.position = l.home
	_glass_glows(l, 1.0)
