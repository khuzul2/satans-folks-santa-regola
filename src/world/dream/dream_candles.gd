class_name DreamCandles
extends Node3D
## The Dream's candles: on the altar and its step, afloat on the water along the way and at the sides, and hanging
## in the air overhead. One MultiMesh for the wax, one for the flames, one for their halos; the three share their
## instance order, and every flame stands on the wick of its own candle (the places' candles, which DreamPlaces
## builds, get their flames and halos here too, at the end of that order). The way's candles go out behind the
## player, one after another, when a place has spoken (`snuff_behind`).

const FLAME_SHADER: String = "res://shaders/dream_flame.gdshader"
const HALO_SHADER: String = "res://shaders/dream_glow.gdshader"
const WAX_SHADER: String = "res://shaders/dream_wax.gdshader"
const FLAME_SIZE: Vector2 = Vector2(0.075, 0.15)
## The flame's card starts this far under the wick's foot: its lowest tenth draws nothing.
const FLAME_SINK: float = 0.012
const FLAME_INTENSITY: float = 3.4
const HALO_M: float = 0.9
const HALO_OVERHEAD_M: float = 0.7
const LEAN: float = 0.22

## Where candles may not stand: the player's way (|x|), the pews, the columns, the altar's step, and round
## every place (its interaction volume and this margin).
const WAY_HALF: float = 0.8
const PEW_X: Vector2 = Vector2(1.5, 3.9)
const PEW_Z: Vector2 = Vector2(-17.0, -2.0)
const COLUMN_X: float = 8.2
const COLUMN_R: float = 1.2
const PLACE_MARGIN: float = 0.7
const ALTAR_TOP_Y: float = 1.075
const STEP_Y: float = 0.16
const STEP_HALF: Vector2 = Vector2(1.8, 0.95)
const OVERHEAD_Y: Vector2 = Vector2(9.5, 15.5)

const SNUFF_GAP_S: float = 0.35
const SNUFF_FADE_S: float = 0.5

enum Where { ALTAR, STEP, WAY, WATER, OVERHEAD, PLACE }


class Candle extends RefCounted:
	var where: Where
	var at: Vector3            # the foot of the wax (PLACE: the wick itself)
	var h: float = 0.0
	var r: float = 0.0
	var lit: float = 1.0

	func _init(p_where: Where, p_at: Vector3, p_h: float, p_r: float) -> void:
		where = p_where
		at = p_at
		h = p_h
		r = p_r

	## Where the flame stands.
	func wick() -> Vector3:
		return at + Vector3(0.0, h, 0.0)

	## Where the wax (1 m tall and 1 m in radius as built) stands, scaled to this candle.
	func wax_transform() -> Transform3D:
		return Transform3D(Basis.IDENTITY.scaled(Vector3(r, h, r)), at)

	## Where its flame's card stands: the card turns and leans about this point.
	func flame_transform() -> Transform3D:
		return Transform3D(Basis.IDENTITY, wick())


var candles: Array[Candle] = []
var wax: MultiMesh = null
var flames: MultiMesh = null
var halos: MultiMesh = null
var flame_material: ShaderMaterial = null
var _to_snuff: Array[int] = []
var _snuffing: Array[int] = []
var _snuff_wait: float = 0.0

static var _wax_mesh: ArrayMesh = null


## `own`: another place's candles (DreamTown); none for the Dream's own.
func build(own: Array[Candle] = []) -> void:
	name = "Candles"
	candles = layout() if own.is_empty() else own
	var bodies: int = 0
	for c: Candle in candles:
		if c.where != Where.PLACE:
			bodies += 1
	var rng: RandomNumberGenerator = DreamDressing._rng(22)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = FLAME_SIZE
	quad.center_offset = Vector3(0.0, FLAME_SIZE.y * 0.5 - FLAME_SINK, 0.0)
	flame_material = ShaderMaterial.new()
	flame_material.shader = load(FLAME_SHADER) as Shader
	flame_material.set_shader_parameter(&"intensity", FLAME_INTENSITY)
	flame_material.set_shader_parameter(&"from_multimesh", true)
	flame_material.set_shader_parameter(&"lean", LEAN)
	var halo_material: ShaderMaterial = ShaderMaterial.new()
	halo_material.shader = load(HALO_SHADER) as Shader
	wax = _multi("Wax", _candle_mesh(), null, bodies)
	flames = _multi("Flames", quad, flame_material, candles.size())
	halos = _multi("Halos", QuadMesh.new(), halo_material, candles.size())
	for i: int in range(candles.size()):
		var c: Candle = candles[i]
		var data: Color = Color(rng.randf(), 1.0, 0.0, 0.0)
		if i < bodies:
			wax.set_instance_transform(i, c.wax_transform())
			wax.set_instance_custom_data(i, data)
		flames.set_instance_transform(i, c.flame_transform())
		flames.set_instance_custom_data(i, data)
		var halo: float = HALO_OVERHEAD_M if c.where == Where.OVERHEAD else HALO_M
		halos.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * halo),
				c.wick() + Vector3(0.0, FLAME_SIZE.y * 0.35, 0.0)))
		halos.set_instance_custom_data(i, data)


## Every candle of the Dream, the same each time; the places' come last (they have no wax here).
static func layout() -> Array[Candle]:
	var rng: RandomNumberGenerator = DreamDressing._rng(21)
	var out: Array[Candle] = []
	var altar: Vector3 = Vector3(0.0, 0.0, DreamWorld.TOWER_Z)
	# the altar: two dense clusters at its ends and a few between
	for k: int in range(20):
		var x: float = rng.randf_range(0.7, 1.24) * (-1.0 if k % 2 == 0 else 1.0) if k < 15 else rng.randf_range(-0.45, 0.45)
		out.append(Candle.new(Where.ALTAR, altar + Vector3(x, ALTAR_TOP_Y, rng.randf_range(-0.42, 0.35)),
				rng.randf_range(0.12, 0.5), rng.randf_range(0.022, 0.038)))
	for k: int in range(12):
		var x: float = rng.randf_range(0.9, 1.7) * (-1.0 if k % 2 == 0 else 1.0)
		out.append(Candle.new(Where.STEP, altar + Vector3(x, STEP_Y, rng.randf_range(0.66, 0.86)),
				rng.randf_range(0.1, 0.32), rng.randf_range(0.025, 0.04)))
	# two loose lines afloat beside the way
	for side: float in [-1.0, 1.0]:
		var z: float = 2.2
		while z > DreamWorld.TOWER_Z + 2.0:
			var r: float = rng.randf_range(0.028, 0.04)
			var at: Vector3 = Vector3(side * rng.randf_range(0.86, 1.38), -0.02, z + rng.randf_range(-0.35, 0.35))
			var h: float = rng.randf_range(0.07, 0.15)
			if is_free(at, r * 1.25):
				out.append(Candle.new(Where.WAY, at, h, r))
			z -= rng.randf_range(1.3, 2.3) if side > 0.0 else rng.randf_range(2.0, 3.6)
	var afloat: int = 0
	while afloat < 52:
		var r: float = rng.randf_range(0.03, 0.045)
		var at: Vector3 = Vector3(rng.randf_range(1.3, 11.5) * (-1.0 if rng.randf() < 0.5 else 1.0), -0.02,
				rng.randf_range(-43.0, 3.0))
		var h: float = rng.randf_range(0.06, 0.16)
		if is_free(at, r * 1.25):
			out.append(Candle.new(Where.WATER, at, h, r))
			afloat += 1
	var above: int = 0
	while above < 40:
		var at: Vector3 = Vector3(rng.randf_range(-6.5, 6.5), rng.randf_range(OVERHEAD_Y.x, OVERHEAD_Y.y), rng.randf_range(-44.0, 0.0))
		if absf(at.x) < 2.6 and at.z < -30.0:
			continue                                           # the spire hangs there
		out.append(Candle.new(Where.OVERHEAD, at, rng.randf_range(0.14, 0.34), rng.randf_range(0.028, 0.04)))
		above += 1
	for at: Vector3 in DreamPlaces.wick_spots():
		out.append(Candle.new(Where.PLACE, at, 0.0, 0.0))
	return out


## May a candle of radius `r` float at `at` (local to the Dream)?
static func is_free(at: Vector3, r: float) -> bool:
	var x: float = absf(at.x)
	if x < WAY_HALF + r or absf(x - COLUMN_X) < COLUMN_R + r:
		return false
	if x > PEW_X.x - r and x < PEW_X.y + r and at.z > PEW_Z.x - r and at.z < PEW_Z.y + r:
		return false
	if x < STEP_HALF.x + r and absf(at.z - DreamWorld.TOWER_Z) < STEP_HALF.y + r:
		return false
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		var local: Vector3 = Basis(Vector3.UP, -spec.yaw) * (at - spec.at)
		var margin: float = PLACE_MARGIN + r
		if spec.radius > 0.0:
			if Vector2(local.x, local.z).length() < spec.radius + margin:
				return false
		elif absf(local.x) < spec.box.x * 0.5 + margin and absf(local.z) < spec.box.z * 0.5 + margin:
			return false
	return true


## Flames lean toward the player (world position); `calm` below 1 (reduced motion) stops it.
func follow(player_at: Vector3, calm: float) -> void:
	flame_material.set_shader_parameter(&"player_pos", player_at)
	flame_material.set_shader_parameter(&"lean", LEAN if calm >= 1.0 else 0.0)


## The way's candles behind `z` (local; the player walks toward -z) go out, from the entrance on.
func snuff_behind(z: float) -> void:
	for i: int in range(candles.size()):
		var c: Candle = candles[i]
		if c.where == Where.WAY and c.at.z > z + 0.6 and c.lit >= 1.0 and not _to_snuff.has(i) and not _snuffing.has(i):
			_to_snuff.append(i)
	_to_snuff.sort_custom(func(a: int, b: int) -> bool: return candles[a].at.z > candles[b].at.z)


## These candles go out, in this order, one after another.
func put_out(indices: PackedInt32Array) -> void:
	for i: int in indices:
		if candles[i].lit >= 1.0 and not _to_snuff.has(i) and not _snuffing.has(i):
			_to_snuff.append(i)


## Moves a candle's flame and halo (one held in a hand); its wax, if it has any, stays.
func move(i: int, wick: Vector3) -> void:
	candles[i].at = wick - Vector3(0.0, candles[i].h, 0.0)
	flames.set_instance_transform(i, Transform3D(Basis.IDENTITY, wick))
	halos.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * HALO_M),
			wick + Vector3(0.0, FLAME_SIZE.y * 0.35, 0.0)))


## How many candles are going or gone.
func snuffed() -> int:
	var n: int = _to_snuff.size()
	for c: Candle in candles:
		if c.lit < 1.0:
			n += 1
	return n


func _process(delta: float) -> void:
	_snuff_wait -= delta
	if _snuff_wait <= 0.0 and not _to_snuff.is_empty():
		var next: int = _to_snuff.pop_front()
		_snuffing.append(next)
		_snuff_wait = SNUFF_GAP_S
	for k: int in range(_snuffing.size() - 1, -1, -1):
		var i: int = _snuffing[k]
		candles[i].lit = maxf(candles[i].lit - delta / SNUFF_FADE_S, 0.0)
		for mm: MultiMesh in [wax, flames, halos]:
			if i < mm.instance_count:
				var data: Color = mm.get_instance_custom_data(i)
				data.g = candles[i].lit
				mm.set_instance_custom_data(i, data)
		if candles[i].lit <= 0.0:
			_snuffing.remove_at(k)


func _multi(node_name: String, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.layers = DreamWorld.RENDER_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return mm


## A candle 1 m tall and 1 m in radius, scaled to each: the wax with its spreading foot and soft lip, the wick.
static func _candle_mesh() -> ArrayMesh:
	if _wax_mesh != null:
		return _wax_mesh
	var wax_material: ShaderMaterial = ShaderMaterial.new()
	wax_material.shader = load(WAX_SHADER) as Shader
	var wick_material: StandardMaterial3D = StandardMaterial3D.new()
	wick_material.albedo_color = Color(0.02, 0.015, 0.01)
	var root: Node3D = Node3D.new()
	DreamPlaces._lathe(root, PackedVector2Array([Vector2(1.25, 0.0), Vector2(1.05, 0.2), Vector2(1.0, 0.7), Vector2(1.06, 0.97),
			Vector2(0.85, 0.995), Vector2(0.4, 0.98), Vector2(0.0, 0.975)]), Vector3.ZERO, wax_material)
	DreamPlaces._lathe(root, PackedVector2Array([Vector2(0.08, 0.96), Vector2(0.06, 1.01), Vector2(0.0, 1.015)]),
			Vector3.ZERO, wick_material)
	_wax_mesh = DreamWorld.bake(root)
	root.free()
	return _wax_mesh
