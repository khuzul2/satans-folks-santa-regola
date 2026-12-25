class_name FleshPieces
extends Node3D
## Pieces of flesh thrown by the player's blows (gore Extreme). One node per world, a child of BloodFx, made at the first
## throw with all its pieces: CAP of them, the oldest used again. A piece flies by script with one ray per tick (as a clot),
## bounces, leaves blood where it touches, lies LIE_S and shrinks away. Its own dice: no game stream is drawn from.

enum Shape { LUMP, KNOB, FLAP, STRIP, SPLINTER, SCALP }
enum State { FREE, FLYING, LYING }

const NAME: String = "FleshPieces"
const SHADER_PATH: String = "res://shaders/flesh_piece.gdshader"
const CAP: int = 90
const LIE_S: float = 60.0
const SHRINK_S: float = 3.0
const LOST_S: float = 6.0                  # still in the air after this: gone
const GRAVITY: float = 9.8
const BOUNCE: float = 0.28
const SLIDE: float = 0.5
const BOUNCES: int = 2
const SHADOW_FROM_M: float = 0.03
const OVER_DECALS_M: float = 0.028           # it lies on the blood, not in it (BloodTuning.decal_lift_m, a pool's lift)
const POOLS: int = 24
const LIE_LIFT: float = 0.2                  # x its size: half its thickness
const BIG_LUMP_M: Vector2 = Vector2(0.075, 0.11)
const KIND_MEAT: float = 0.0
const KIND_SKIN: float = 1.0 / 3.0
const KIND_BONE: float = 2.0 / 3.0
const KIND_HAIR: float = 1.0
## Longest side in metres (fewest, most), per Shape.
const SIZES: Array[Vector2] = [Vector2(0.05, 0.08), Vector2(0.03, 0.05), Vector2(0.065, 0.1), Vector2(0.08, 0.13),
		Vector2(0.05, 0.08), Vector2(0.09, 0.12)]

static var _meshes: Array[ArrayMesh] = []
static var _material: ShaderMaterial = null

var thrown: int = 0                        # pieces thrown so far (tests)
var _dice: RandomNumberGenerator = RandomNumberGenerator.new()
var _nodes: Array[MeshInstance3D] = []
var _state: PackedInt32Array = PackedInt32Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _spin: PackedVector3Array = PackedVector3Array()
var _size: PackedFloat32Array = PackedFloat32Array()
var _time: PackedFloat32Array = PackedFloat32Array()      # flying: since the throw; lying: the clock when it goes
var _bounced: PackedInt32Array = PackedInt32Array()
var _flying: PackedInt32Array = PackedInt32Array()
var _lying: PackedInt32Array = PackedInt32Array()         # in the order they came to rest
var _next: int = 0
var _pools: Array[Vector4] = []                          # pools seen: their middle, and w their radius
var _pool_tops: PackedFloat32Array = PackedFloat32Array()   # ... and how high above the ground each rides
var _clock: float = 0.0
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


static func instance() -> FleshPieces:
	var blood: BloodFx = BloodFx.instance()
	return blood.get_node_or_null(NAME) as FleshPieces if blood != null else null


## The node and its pool under `blood`, and the material's pipeline drawn once on a speck.
static func prepare(blood: BloodFx) -> FleshPieces:
	var out: FleshPieces = blood.get_node_or_null(NAME) as FleshPieces
	if out != null:
		return out
	out = FleshPieces.new()
	out.name = NAME
	blood.add_child(out)
	var view: Camera3D = out.get_viewport().get_camera_3d() if out.is_inside_tree() else null
	if view != null:
		var speck: MeshInstance3D = MeshInstance3D.new()
		speck.name = "Warm"
		speck.mesh = mesh_of(Shape.LUMP)
		speck.material_override = material()
		speck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blood.add_child(speck)
		speck.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), view.global_position - view.global_basis.z)
		speck.get_tree().create_timer(0.5).timeout.connect(speck.queue_free)
	return out


## A pool of blood spreads here, riding `lift` above the ground (it clears the bumps): the pieces lie on it, not under it.
func float_on(at: Vector3, radius: float, lift: float) -> void:
	_pools.append(Vector4(at.x, at.y, at.z, radius))
	_pool_tops.append(lift)
	if _pools.size() > POOLS:
		_pools.remove_at(0)
		_pool_tops.remove_at(0)
	for i: int in _lying:
		var piece: MeshInstance3D = _nodes[i]
		var p: Vector3 = piece.global_position
		var up: float = _on_pool(p, _size[i])
		if up > p.y:
			piece.global_position = Vector3(p.x, up, p.z)


## The height a piece of `size` lies at over the pools round `p`; -INF with none.
func _on_pool(p: Vector3, size: float) -> float:
	var out: float = -INF
	for k: int in range(_pools.size()):
		var pool: Vector4 = _pools[k]
		if Vector2(p.x - pool.x, p.z - pool.z).length() <= pool.w and absf(p.y - pool.y) < 0.3:
			out = maxf(out, pool.y + _pool_tops[k] + size * LIE_LIFT + 0.006)
	return out


## `count` pieces (fewest, most) off a blow at `at` that flew along `along`; `bones` adds splinters, `scalp` skin with hair.
## `spray`: a light blow's few, bigger, thrown on along it and back at the one who struck.
static func burst(at: Vector3, along: Vector3, count: Vector2i, bones: bool, scalp: bool = false, spray: bool = false) -> void:
	if count.y <= 0 or DismemberGuard.reduced_gore:
		return
	var out: FleshPieces = instance()
	if out == null:
		var blood: BloodFx = BloodFx.ensure_current()
		if blood == null:
			return
		out = prepare(blood)
	out._throw(at, along, count, bones, scalp, spray)


func _ready() -> void:
	_dice.seed = 8713
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_state.resize(CAP)
	_vel.resize(CAP)
	_spin.resize(CAP)
	_size.resize(CAP)
	_time.resize(CAP)
	_bounced.resize(CAP)
	_query.collision_mask = Layers.WORLD | Layers.DOOR
	build()
	for i: int in range(CAP):
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.name = "Piece%d" % i
		piece.material_override = _material
		piece.visible = false
		add_child(piece)
		_nodes.append(piece)


## The meshes and the material, made once (also to draw the pipeline ahead of the first blow).
static func build() -> void:
	if _material != null:
		return
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 4129
	_meshes = [_lump(dice, Vector3(1.0, 0.55, 0.72), 0.45), _lump(dice, Vector3(1.0, 0.7, 0.85), 0.6),
			_flap(dice, KIND_SKIN, 0.09), _strip(dice), _splinter(dice), _flap(dice, KIND_HAIR, 0.16)]


static func mesh_of(shape: Shape) -> ArrayMesh:
	build()
	return _meshes[shape]


static func material() -> ShaderMaterial:
	build()
	return _material


func alive() -> int:
	return _flying.size() + _lying.size()


func flying() -> int:
	return _flying.size()


func nodes() -> int:
	return _nodes.size()


func _throw(at: Vector3, along: Vector3, count: Vector2i, bones: bool, scalp: bool, spray: bool) -> void:
	var way: Vector3 = Vector3(along.x, 0.0, along.z)
	way = way.normalized() if way.length() > 0.01 else Vector3.FORWARD
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	var n: int = _dice.randi_range(count.x, count.y)
	for i: int in range(n):
		var shape: Shape = Shape.LUMP
		var roll: float = _dice.randf()
		if scalp and i < 3:
			shape = Shape.SCALP
		elif bones and roll < 0.18:
			shape = Shape.SPLINTER
		elif roll < 0.42:
			shape = Shape.KNOB
		elif roll < 0.6:
			shape = Shape.FLAP
		elif roll < 0.76:
			shape = Shape.STRIP
		# some go on with the blow, most come off the wound to the sides and back, where they are seen
		var v: Vector3 = way * _dice.randf_range(-1.5, 0.9) + side * _dice.randf_range(-1.4, 1.4) + Vector3.UP * _dice.randf_range(0.2, 1.9)
		if spray:          # half go on, half come back toward the eyes
			var go: float = _dice.randf_range(0.9, 2.2) * (1.0 if i % 2 == 0 else -0.8)
			v = way * go + side * _dice.randf_range(-1.1, 1.1) + Vector3.UP * _dice.randf_range(0.5, 1.9)
		_start(shape, at - way * 0.06 + Vector3(_dice.randf_range(-0.04, 0.04), _dice.randf_range(-0.04, 0.04), _dice.randf_range(-0.04, 0.04)), v,
				1.3 if spray else 1.0)
	thrown += n


func _start(shape: Shape, at: Vector3, velocity: Vector3, bigger: float) -> void:
	var i: int = _next
	_next = (_next + 1) % CAP
	if _state[i] == State.FLYING:
		_flying.remove_at(_flying.find(i))
	elif _state[i] == State.LYING:
		_lying.remove_at(_lying.find(i))
	_state[i] = State.FLYING
	_flying.append(i)
	_size[i] = _dice.randf_range(SIZES[shape].x, SIZES[shape].y) * bigger
	if shape == Shape.LUMP and i % 2 == 0:          # (about a third of the lumps: big enough to be seen on a dark pool)
		_size[i] = _dice.randf_range(BIG_LUMP_M.x, BIG_LUMP_M.y)
	_vel[i] = velocity
	_spin[i] = Vector3(_dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0)).normalized() \
			* _dice.randf_range(5.0, 16.0)
	_time[i] = 0.0
	_bounced[i] = 0
	var piece: MeshInstance3D = _nodes[i]
	piece.mesh = _meshes[shape]
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _size[i] >= SHADOW_FROM_M \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var turn: Basis = Basis.from_euler(Vector3(_dice.randf() * TAU, _dice.randf() * TAU, _dice.randf() * TAU))
	piece.global_transform = Transform3D(turn.scaled(Vector3.ONE * _size[i]), at)
	piece.visible = true


func _physics_process(delta: float) -> void:
	_clock += delta
	if not _flying.is_empty():
		_fly(delta)
	while not _lying.is_empty() and _clock >= _time[_lying[0]] + SHRINK_S:
		_free(_lying[0])
		_lying.remove_at(0)
	for i: int in _lying:
		var left: float = _time[i] + SHRINK_S - _clock
		if left >= SHRINK_S:
			break
		var piece: MeshInstance3D = _nodes[i]
		piece.global_basis = piece.global_basis.orthonormalized().scaled(Vector3.ONE * _size[i] * maxf(left / SHRINK_S, 0.02))


func _free(i: int) -> void:
	_state[i] = State.FREE
	_nodes[i].visible = false


func _fly(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var k: int = 0
	while k < _flying.size():
		var i: int = _flying[k]
		var piece: MeshInstance3D = _nodes[i]
		var at: Vector3 = piece.global_position
		var v: Vector3 = _vel[i]
		v.y -= GRAVITY * delta
		var next: Vector3 = at + v * delta
		var rest: bool = false
		_query.from = at
		_query.to = next + Vector3.DOWN * _size[i] * 0.12
		var hit: Dictionary = space.intersect_ray(_query)
		_time[i] += delta
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			var n: Vector3 = hit["normal"]
			BloodFx.spot(point, n, _size[i] * _dice.randf_range(1.6, 2.8), v)
			next = point + n * _size[i] * 0.14
			v = v.bounce(n) * BOUNCE + (v - n * v.dot(n)) * (SLIDE - BOUNCE)
			_spin[i] *= 0.5
			_bounced[i] += 1
			rest = n.y > 0.5 and (_bounced[i] > BOUNCES or v.length() < 0.5)
			if rest:
				_lay(i, point, n)
		if rest:
			_flying.remove_at(k)
			_state[i] = State.LYING
			_time[i] = _clock + LIE_S
			_lying.append(i)
			continue
		if _time[i] > LOST_S:
			_flying.remove_at(k)
			_free(i)
			continue
		_vel[i] = v
		var spin: float = _spin[i].length()
		var basis: Basis = piece.global_basis
		if spin > 0.01:
			basis = Basis(_spin[i] / spin, spin * delta) * basis
		piece.global_transform = Transform3D(basis, next)
		k += 1


## Flat on the ground (the meshes are thin along y), and the smear it lies in.
func _lay(i: int, at: Vector3, n: Vector3) -> void:
	var x: Vector3 = _nodes[i].global_basis.x
	x = x - n * x.dot(n)
	x = x.normalized() if x.length() > 0.001 else n.cross(Vector3.FORWARD).normalized()
	var basis: Basis = Basis(x, n, x.cross(n))
	var rest: Vector3 = at + n * (_size[i] * LIE_LIFT + OVER_DECALS_M)
	rest.y = maxf(rest.y, _on_pool(rest, _size[i]))
	_nodes[i].global_transform = Transform3D(basis.scaled(Vector3.ONE * _size[i]), rest)
	BloodFx.spot(at, n, _size[i] * 1.7, Vector3.ZERO)


# ------------------------------------------------------------------------------------------------ the shapes
# Longest side about 1, thinnest along y.

static func _tri(tool: SurfaceTool, kind: float, a: Vector3, b: Vector3, c: Vector3) -> void:
	# (front faces are clockwise: the corners are given counter-clockwise seen from outside)
	var normal: Vector3 = (b - a).cross(c - a).normalized()
	for p: Vector3 in [a, c, b]:
		tool.set_color(Color(kind, 0.0, 0.0))
		tool.set_normal(normal)
		tool.add_vertex(p)


## A torn lump: a ball pushed out and notched in a few ways and roughened, smooth shaded.
static func _lump(dice: RandomNumberGenerator, stretch: Vector3, rough: float) -> ArrayMesh:
	var lobes: Array[Vector4] = []
	for i: int in range(7):
		var d: Vector3 = Vector3(dice.randf_range(-1.0, 1.0), dice.randf_range(-0.5, 0.5), dice.randf_range(-1.0, 1.0)).normalized()
		lobes.append(Vector4(d.x, d.y, d.z, rough * (1.0 if i < 4 else -0.8) * dice.randf_range(0.6, 1.3)))
	var rings: int = 10
	var sides: int = 14
	var grid: PackedVector3Array = PackedVector3Array()
	for r: int in range(rings + 1):
		var lat: float = PI * float(r) / float(rings)
		for s: int in range(sides):
			var lon: float = TAU * float(s) / float(sides)
			var d: Vector3 = Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
			var out: float = 1.0
			for lobe: Vector4 in lobes:
				out += lobe.w * pow(maxf(d.dot(Vector3(lobe.x, lobe.y, lobe.z)), 0.0), 4.0)
			if r > 0 and r < rings:
				out *= dice.randf_range(0.9, 1.09)
			else:
				out = 0.85
			grid.append(d * maxf(out, 0.3) * 0.42 * stretch)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(grid.size()):
		tool.set_color(Color(KIND_MEAT, 0.0, 0.0))
		tool.add_vertex(grid[i])
	for r: int in range(rings):
		for s: int in range(sides):
			var a: int = r * sides + s
			var b: int = r * sides + (s + 1) % sides
			if r > 0:
				for v: int in [a, b + sides, b]:
					tool.add_index(v)
			else:
				for v: int in [0, a + sides, b + sides]:
					tool.add_index(v)
				continue
			if r < rings - 1:
				for v: int in [a, a + sides, b + sides]:
					tool.add_index(v)
			else:
				for v: int in [a, rings * sides, b]:
					tool.add_index(v)
	tool.generate_normals()
	return tool.commit()


## A flap with a torn, curling edge: skin (or hair) on top, flesh below and round the tears.
static func _flap(dice: RandomNumberGenerator, top_kind: float, thick: float) -> ArrayMesh:
	var n: int = 16
	var mid: PackedVector3Array = PackedVector3Array()
	var rim: PackedVector3Array = PackedVector3Array()
	var curl_at: float = dice.randf() * TAU
	for i: int in range(n):
		var a: float = TAU * (float(i) + dice.randf_range(-0.3, 0.3)) / float(n)
		var r: float = dice.randf_range(0.36, 0.56) * (0.6 if i % 3 == 1 else 1.0)          # torn in
		var curl: float = 0.26 * maxf(cos(a - curl_at), 0.0) + dice.randf_range(-0.05, 0.09)    # one side rolls up
		mid.append(Vector3(cos(a) * r * 0.55, curl * 0.3 + dice.randf_range(-0.03, 0.03), sin(a) * r * 0.4))
		rim.append(Vector3(cos(a) * r, curl, sin(a) * r * 0.7))
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: int in range(2):
		var kind: float = top_kind if face == 0 else KIND_MEAT
		var lift: float = thick * (0.5 if face == 0 else -0.5)
		var from: int = face * (2 * n + 1)
		var points: PackedVector3Array = PackedVector3Array([Vector3(0.02, lift * 2.0, -0.01)])
		for i: int in range(n):
			points.append(mid[i] + Vector3.UP * lift * 1.4)
		for i: int in range(n):
			points.append(rim[i] + Vector3.UP * lift * 0.25)
		for i: int in range(points.size()):
			tool.set_color(Color(kind if i <= n else KIND_MEAT, 0.0, 0.0))
			tool.add_vertex(points[i])
		for i: int in range(n):
			var j: int = (i + 1) % n
			var tris: Array[int] = [0, 1 + i, 1 + j, 1 + i, 1 + n + i, 1 + n + j, 1 + i, 1 + n + j, 1 + j]
			for t: int in range(0, tris.size(), 3):
				# (front faces are clockwise; the underside is wound the other way)
				tool.add_index(from + tris[t])
				tool.add_index(from + tris[t + (1 if face == 0 else 2)])
				tool.add_index(from + tris[t + (2 if face == 0 else 1)])
	tool.generate_normals()
	return tool.commit()


## A torn strip: thin, bent, ragged, narrowing to both ends.
static func _strip(dice: RandomNumberGenerator) -> ArrayMesh:
	var n: int = 7
	var rings: Array[PackedVector3Array] = []
	for i: int in range(n):
		var t: float = float(i) / float(n - 1)
		var wide: float = (0.035 + 0.1 * sin(PI * t)) * dice.randf_range(0.7, 1.35)
		var mid: Vector3 = Vector3(t - 0.5, sin(t * PI * 1.6) * 0.09, sin(t * PI * 2.3 + 1.0) * 0.1)
		rings.append(PackedVector3Array([mid + Vector3(0.0, 0.0, wide), mid + Vector3(0.0, wide * 0.55, 0.0),
				mid + Vector3(0.0, 0.0, -wide), mid + Vector3(0.0, -wide * 0.55, 0.0)]))
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(n - 1):
		for s: int in range(4):
			var a: Vector3 = rings[i][s]
			var b: Vector3 = rings[i][(s + 1) % 4]
			var c: Vector3 = rings[i + 1][(s + 1) % 4]
			var d: Vector3 = rings[i + 1][s]
			_tri(tool, KIND_MEAT, a, c, b)
			_tri(tool, KIND_MEAT, a, d, c)
	for end: int in [0, n - 1]:
		var r: PackedVector3Array = rings[end]
		if end == 0:
			_tri(tool, KIND_MEAT, r[0], r[1], r[2])
			_tri(tool, KIND_MEAT, r[0], r[2], r[3])
		else:
			_tri(tool, KIND_MEAT, r[0], r[2], r[1])
			_tri(tool, KIND_MEAT, r[0], r[3], r[2])
	return tool.commit()


## A splinter of bone, broken at an angle, with flesh still on its thick end.
static func _splinter(dice: RandomNumberGenerator) -> ArrayMesh:
	var n: int = 5
	var butt: PackedVector3Array = PackedVector3Array()
	var waist: PackedVector3Array = PackedVector3Array()
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		butt.append(Vector3(-0.5 + dice.randf_range(0.0, 0.18), cos(a) * 0.1, sin(a) * 0.13) * Vector3(1.0, dice.randf_range(0.7, 1.3), 1.0))
		waist.append(Vector3(dice.randf_range(-0.1, 0.18), cos(a) * 0.055, sin(a) * 0.075))
	var tip: Vector3 = Vector3(0.5, 0.02, 0.03)
	var end: Vector3 = Vector3(-0.42, 0.0, 0.0)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(n):
		var j: int = (i + 1) % n
		_tri(tool, KIND_MEAT if i < 2 else KIND_BONE, butt[i], butt[j], waist[j])
		_tri(tool, KIND_MEAT if i < 2 else KIND_BONE, butt[i], waist[j], waist[i])
		_tri(tool, KIND_BONE, waist[i], waist[j], tip)
		_tri(tool, KIND_MEAT, end, butt[j], butt[i])
	return tool.commit()
