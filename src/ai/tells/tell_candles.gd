class_name TellCandles
extends AmbushTell
## The Penitents (game-design.md 8.8): whips and a chanted Miserere come out of the dark, and a line of candles lights up one after
## another among the trees, coming nearer as the procession does. Tallow candles stood in the earth, three to a place, each with
## its own living flame (LivingFlames' card and motion); they burn until the band is on the player. At most four lamps among them.

const SPACING_M: float = 2.2
const FLAME: Color = Color(1.0, 0.66, 0.34)
const LIGHT_ENERGY: float = 0.55
const LIGHT_RANGE_M: float = 3.4
const WICK_M: float = 0.087              # the wax's top on the stub's model, unscaled: the flame covers the wick
const CARD_K: float = 3.2                # a flame made to be seen from 25 m
const RISE_S: float = 0.5
const FLAME_INTENSITY: float = 4.0         # over the house candle's: a small flame must carry into the dark
# offset from the place, height and girth of each of the three, as shares of the stub
const CLUSTER: Array[Vector4] = [Vector4(0.0, 0.0, 4.6, 0.85), Vector4(0.17, 0.09, 2.7, 0.7), Vector4(-0.12, 0.14, 1.5, 0.8)]

class Candle:
	var node: Node3D
	var flame: MeshInstance3D              # the tallest one's, the others hang under it
	var cards: Array[MeshInstance3D] = []
	var at: float = 0.0               # progress at which it is lit
	var seed_value: float = 0.0
	var tall: float = 1.0


var candles: Array[Candle] = []
var lights: Array[OmniLight3D] = []
var _material: ShaderMaterial
var _flames: LivingFlameTuning
var _sample: FlameMotion.Sample = FlameMotion.Sample.new()
var _time_s: float = 0.0


func _begin() -> void:
	var gates: Array[Vector3] = director.gates()
	var centre: Vector3 = gates[0] if not gates.is_empty() else director.player.global_position + Vector3(0.0, 0.0, -20.0)
	if not director.ground.makes_do() and not marks.is_empty():
		centre = marks[0]                 # real ground: where the first mark is seen, not at a gate 35 m off among the trees
	var to: Vector3 = centre - director.player.global_position
	to.y = 0.0
	var perp: Vector3 = Vector3(to.z, 0.0, -to.x).normalized() if to.length() > 0.1 else Vector3.RIGHT
	var n: int = maxi(type.tell_visuals, 1)
	_flames = load(LivingFlameTuning.PATH) as LivingFlameTuning
	_material = ShaderMaterial.new()
	_material.shader = load(LivingFlames.CANDLE_SHADER) as Shader
	_material.set_shader_parameter(&"intensity", FLAME_INTENSITY)
	_material.set_shader_parameter(&"card_height", _flames.candle_size.y * CARD_K)
	marks.clear()
	for i: int in range(n):
		var off: float = (float(i) - float(n - 1) * 0.5) * SPACING_M
		var p: Vector3 = director.ground.clamp_to(centre + perp * off)
		var ground: Vector3 = TellKit.open_ground(director, p)
		var c: Candle = Candle.new()
		c.node = Node3D.new()
		director.add_child(c.node)
		c.node.global_position = ground
		c.tall = 0.8 + 0.45 * director.rng().randf()
		c.seed_value = FlameMotion.seed_of("tell candle %d" % i)
		c.at = 0.1 + 0.8 * float(i) / float(n)
		candles.append(c)
		marks.append(ground)
	for k: int in range(mini(n, TellKit.MAX_FIGURES)):
		var light: OmniLight3D = OmniLight3D.new()
		light.light_color = FLAME
		light.omni_range = LIGHT_RANGE_M
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.visible = false
		director.add_child(light)
		lights.append(light)
	for k: int in range(lights.size()):
		var sum: Vector3 = Vector3.ZERO
		var count: int = 0
		for i: int in range(n):
			if _lamp_of(i, n) == k:
				sum += marks[i]
				count += 1
		lights[k].global_position = sum / float(maxi(count, 1)) + Vector3.UP * 0.65


## The lamp that lights candle `i` of `n`.
func _lamp_of(i: int, n: int) -> int:
	return floori(float(i * lights.size()) / float(n))


## A candle a tick, once the model is read: the wax stands in the dark before it is lit.
func _dress() -> void:
	for i: int in range(candles.size()):
		var c: Candle = candles[i]
		if c.flame != null:
			continue
		var scene: PackedScene = TellKit.take(director, TellKit.CANDLE_SCENE) as PackedScene
		if scene == null:
			return
		var turn: float = c.seed_value * 3.7
		for k: int in range(CLUSTER.size()):
			var v: Vector4 = CLUSTER[k]
			var spot: Vector3 = Vector3(v.x, 0.0, v.y).rotated(Vector3.UP, turn)
			var y: float = TellKit.on_ground(director, c.node.global_position + spot).y - c.node.global_position.y - 0.06
			var wax: Node3D = scene.instantiate() as Node3D
			wax.position = Vector3(spot.x, y, spot.z)
			wax.scale = Vector3(v.w, v.z * c.tall, v.w)
			wax.rotation.y = turn + float(k) * 2.0
			c.node.add_child(wax)
			var card: MeshInstance3D = MeshInstance3D.new()
			var quad: QuadMesh = QuadMesh.new()
			quad.size = _flames.candle_size * CARD_K
			card.mesh = quad
			card.material_override = _material
			card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			card.set_instance_shader_parameter(&"flame_phase", fposmod((c.seed_value + float(k) * 0.37) * 0.137, 1.0))
			var top: Vector3 = wax.position + Vector3(0.0, WICK_M * v.z * c.tall + quad.size.y * 0.5 - 0.012, 0.0)
			if c.flame == null:
				card.position = top
				card.visible = false
				c.node.add_child(card)
				c.flame = card
			else:
				card.position = top - c.flame.position
				c.flame.add_child(card)
			c.cards.append(card)
		return


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	_dress()
	var energy: PackedFloat32Array = PackedFloat32Array()
	energy.resize(lights.size())
	var n: int = candles.size()
	for i: int in range(n):
		var c: Candle = candles[i]
		if c.flame == null:
			continue
		var lit: bool = progress >= c.at and shown > 0.02
		c.flame.visible = lit
		if not lit:
			continue
		FlameMotion.sample(_time_s, c.seed_value, FlameMotion.Kind.CANDLE, _sample)
		for card: MeshInstance3D in c.cards:
			card.set_instance_shader_parameter(&"flame_lean", _sample.lean)
			card.set_instance_shader_parameter(&"flame_stretch", _sample.height)
		var k: int = _lamp_of(i, n)
		energy[k] += LIGHT_ENERGY * _sample.energy * clampf((progress - c.at) / 0.03, 0.0, 1.0) * 0.6
	for k: int in range(lights.size()):
		var want: float = minf(energy[k], LIGHT_ENERGY * 1.3) * shown
		lights[k].light_energy = move_toward(lights[k].light_energy, want, delta * LIGHT_ENERGY / RISE_S)
		lights[k].visible = lights[k].light_energy > 0.001


func _finish() -> void:
	pass                        # the candles stay while the band comes in


func _cleanup() -> void:
	for c: Candle in candles:
		if is_instance_valid(c.node):
			c.node.queue_free()
	candles.clear()
	for l: OmniLight3D in lights:
		if is_instance_valid(l):
			l.queue_free()
	lights.clear()


func visible_marks() -> int:
	var n: int = 0
	for c: Candle in candles:
		if is_instance_valid(c.flame) and c.flame.visible:
			n += 1
	return n
