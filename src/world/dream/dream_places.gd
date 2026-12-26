class_name DreamPlaces
extends Node3D
## The Dream's places (game-design.md 3): what each says and where it is used (`specs`), and the four that are
## built here: a made and empty sickbed, an open empty coffin, the parish book with a leaf torn out, and a
## chained door. Their meshes are baked once (DreamWorld.bake) and shared by every Dream; each has a candle
## with a small warm light, so the player is drawn to it from the nave, and box collisions.

const MAT: String = "res://assets/forged/materials/mat_%s.tres"
const CHAINS: String = "res://assets/forged/props/hanging_chains.glb"
const FLAME_SHADER: String = "res://shaders/dream_flame.gdshader"
const AMBER_LIGHT: Color = Color(1.0, 0.62, 0.28)
const LIGHT_RANGE_M: float = 4.0
const LIGHT_ENERGY: float = 2.2

const BED_AT: Vector3 = Vector3(-6.0, 0.0, -12.0)
const COFFIN_AT: Vector3 = Vector3(6.0, 0.0, -16.0)
const BOOK_AT: Vector3 = Vector3(-6.0, 0.0, -24.0)
const DOOR_AT: Vector3 = Vector3(6.6, 0.0, -28.0)
const BED_YAW: float = 0.3
const COFFIN_YAW: float = -0.55
## The book and the door are modelled facing +Z and turned to face the nave.
const BOOK_YAW: float = PI * 0.5
const DOOR_YAW: float = -PI * 0.5

## The candle stands: foot (local to the place) and height; the wax on them.
const BED_CANDLE: Vector3 = Vector3(0.82, 0.0, -1.28)
const BED_CANDLE_H: float = 1.12
const COFFIN_CANDLE: Vector3 = Vector3(-0.42, 0.0, -1.25)
const COFFIN_CANDLE_H: float = 1.0
const BOOK_CANDLE: Vector3 = Vector3(0.62, 0.0, -0.05)
const BOOK_CANDLE_H: float = 1.22
const DOOR_CANDLE: Vector3 = Vector3(1.05, 0.14, 0.34)
const DOOR_CANDLE_H: float = 0.8
const CANDLE_H: float = 0.2

static var _baked: ArrayMesh = null


## One usable place: the speech `id` of `lines` lines, the prompt, and the interaction volume (a box turned by
## `yaw`, or a sphere of radius `radius`). `stand` is a walkable spot it can be used from (all local to the Dream).
class Spec extends RefCounted:
	var id: StringName
	var lines: int
	var prompt: StringName
	var at: Vector3
	var yaw: float = 0.0
	var box: Vector3 = Vector3.ZERO
	var radius: float = 0.0
	var stand: Vector3

	func _init(p_id: StringName, p_lines: int, p_at: Vector3, p_stand: Vector3) -> void:
		id = p_id
		lines = p_lines
		prompt = StringName("PROMPT_DREAM_%s" % p_id)
		at = p_at
		stand = p_stand

	func sphere(r: float) -> Spec:
		radius = r
		return self

	func block(size: Vector3, turn: float) -> Spec:
		box = size
		yaw = turn
		return self


## The seven places, in the order of the walk down the nave.
static func specs() -> Array[Spec]:
	var tower_z: float = DreamWorld.TOWER_Z
	return [
		Spec.new(&"PEW", 3, Vector3(-2.6, 0.6, DreamWorld.PEW_Z + 1.0), Vector3(-1.2, 0.0, -6.4)).sphere(0.85),
		Spec.new(&"BED", 3, BED_AT + Vector3(0.0, 0.45, 0.0), Vector3(-4.5, 0.0, -11.5)).block(Vector3(1.3, 0.9, 2.3), BED_YAW),
		Spec.new(&"FONT", 3, Vector3(0.0, 1.5, DreamWorld.FONT_Z), Vector3(0.0, 0.0, -18.4)).sphere(0.85),
		Spec.new(&"COFFIN", 4, COFFIN_AT + Vector3(0.0, 0.5, 0.0), Vector3(4.4, 0.0, -15.4)).block(Vector3(1.15, 0.9, 2.25), COFFIN_YAW),
		Spec.new(&"REGISTER", 4, BOOK_AT + Vector3(0.0, 1.15, 0.0), Vector3(-4.8, 0.0, -24.0)).block(Vector3(0.95, 0.6, 0.8), BOOK_YAW),
		Spec.new(&"DOOR", 3, DOOR_AT + Vector3(-0.3, 1.25, 0.0), Vector3(5.0, 0.0, -28.0)).block(Vector3(1.6, 2.4, 0.4), DOOR_YAW),
		Spec.new(&"ALTAR", 4, Vector3(0.0, 0.7, tower_z), Vector3(0.0, 0.0, tower_z + 1.6)).sphere(0.95),
	]


func build() -> void:
	name = "Places"
	if _baked == null:
		var root: Node3D = Node3D.new()
		_bed(_frame(root, BED_AT, BED_YAW))
		_coffin(_frame(root, COFFIN_AT, COFFIN_YAW))
		_book(_frame(root, BOOK_AT, BOOK_YAW))
		_door(_frame(root, DOOR_AT, DOOR_YAW))
		_baked = DreamWorld.bake(root)
		root.free()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "PlacesMesh"
	node.mesh = _baked
	node.layers = DreamWorld.RENDER_LAYER
	add_child(node)
	_collisions()
	_candle_lights()


static func _frame(root: Node3D, at: Vector3, yaw: float) -> Node3D:
	var node: Node3D = Node3D.new()
	node.position = at
	node.rotation.y = yaw
	root.add_child(node)
	return node


# --- the sickbed ----------------------------------------------------------------------------------------

## Long axis along Z, head toward -Z; a stool with the bowl stands by the head on +X, a candle stand behind it.
static func _bed(f: Node3D) -> void:
	var wood: Material = _mat("inn_wood_aged")
	var linen: Material = _mat("paper")
	var wool: Material = _mat("inn_wool")
	for x: float in [-0.52, 0.52]:
		_box(f, Vector3(0.1, 0.92, 0.1), Vector3(x, 0.46, -1.04), wood, 0.02)          # head posts
		_box(f, Vector3(0.1, 0.62, 0.1), Vector3(x, 0.31, 1.04), wood, 0.02)           # foot posts
		_box(f, Vector3(0.06, 0.16, 2.0), Vector3(x, 0.3, 0.0), wood)                  # side rails
	_box(f, Vector3(0.96, 0.34, 0.05), Vector3(0.0, 0.62, -1.04), wood)
	_box(f, Vector3(0.96, 0.2, 0.05), Vector3(0.0, 0.4, 1.04), wood)
	_box(f, Vector3(0.98, 0.04, 2.0), Vector3(0.0, 0.34, 0.0), wood, 0.008)
	_box(f, Vector3(0.96, 0.2, 1.96), Vector3(0.0, 0.45, 0.0), _mat("inn_straw_tick"), 0.08, 0.008)
	# the blanket drawn up, its top turned down in linen, and a pillow: made, and nobody in it
	_box(f, Vector3(1.04, 0.17, 1.36), Vector3(0.0, 0.52, 0.32), wool, 0.055, 0.006)
	_box(f, Vector3(1.06, 0.07, 0.24), Vector3(0.0, 0.605, -0.39), linen, 0.03, 0.004)
	_box(f, Vector3(0.66, 0.16, 0.34), Vector3(0.0, 0.62, -0.76), linen, 0.075, 0.006, Vector3(0.0, 0.05, 0.0))
	# the stool, the bowl of water
	var stool: Vector3 = Vector3(0.92, 0.0, -0.78)
	_box(f, Vector3(0.44, 0.06, 0.4), stool + Vector3(0.0, 0.47, 0.0), wood)
	for x: float in [-0.16, 0.16]:
		for z: float in [-0.14, 0.14]:
			_box(f, Vector3(0.055, 0.46, 0.055), stool + Vector3(x, 0.23, z), wood)
	var bowl: PackedVector2Array = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.135, 0.085),
			Vector2(0.118, 0.09), Vector2(0.065, 0.02), Vector2(0.0, 0.02)])
	_lathe(f, bowl, stool + Vector3(0.05, 0.5, 0.03), _mat("church_stone"))
	_lathe(f, PackedVector2Array([Vector2(0.105, 0.066), Vector2(0.0, 0.066)]), stool + Vector3(0.05, 0.5, 0.03), _water())
	_candle_stand(f, BED_CANDLE, BED_CANDLE_H)


# --- the coffin -----------------------------------------------------------------------------------------

## Six-sided, head toward -Z, on two trestles; the lid stands against its +X side; grave soil lies in it.
static func _coffin(f: Node3D) -> void:
	var planks: Material = _mat("planks")
	var wood: Material = _mat("inn_wood_aged")
	var shape: PackedVector2Array = PackedVector2Array([Vector2(-0.21, -0.98), Vector2(0.21, -0.98),
			Vector2(0.43, -0.45), Vector2(0.24, 0.98), Vector2(-0.24, 0.98), Vector2(-0.43, -0.45)])
	for z: float in [-0.55, 0.55]:
		_box(f, Vector3(0.9, 0.08, 0.12), Vector3(0.0, 0.29, z), wood)
		for x: float in [-0.36, 0.36]:
			_box(f, Vector3(0.09, 0.3, 0.1), Vector3(x, 0.13, z), wood, 0.012, 0.004, Vector3(0.0, 0.0, x * 0.35))
	_prism(f, shape, 0.33, 0.37, planks)
	for i: int in range(shape.size()):
		var a: Vector2 = shape[i]
		var b: Vector2 = shape[(i + 1) % shape.size()]
		var mid: Vector2 = (a + b) * 0.5
		var turn: float = -atan2(b.y - a.y, b.x - a.x)
		_box(f, Vector3(a.distance_to(b) + 0.03, 0.34, 0.045), Vector3(mid.x, 0.52, mid.y), planks, 0.01, 0.003, Vector3(0.0, turn, 0.0))
		_box(f, Vector3(a.distance_to(b) + 0.06, 0.035, 0.075), Vector3(mid.x, 0.695, mid.y), wood, 0.012, 0.002, Vector3(0.0, turn, 0.0))
	_soil(f, Vector3(0.0, 0.405, 0.05), Vector2(0.44, 1.6))
	# the lid: stood on its foot and leaning against the far side, the iron cross on its inner face showing
	var lid: Node3D = Node3D.new()
	lid.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(12.0)) * Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN),
			Vector3(0.66, 0.96, -0.15))
	f.add_child(lid)
	_prism(lid, shape, -0.025, 0.025, planks)
	_box(lid, Vector3(0.07, 0.03, 1.2), Vector3(0.0, 0.035, -0.1), _mat("iron"))
	_box(lid, Vector3(0.46, 0.03, 0.07), Vector3(0.0, 0.035, -0.46), _mat("iron"))
	# a tall iron candle stand at its head
	_candle_stand(f, COFFIN_CANDLE, COFFIN_CANDLE_H)


static func _soil(f: Node3D, at: Vector3, size: Vector2) -> void:
	var nx: int = 10
	var nz: int = 24
	var rng: RandomNumberGenerator = DreamDressing._rng(11)
	var points: Array[Vector3] = []
	for j: int in range(nz + 1):
		for i: int in range(nx + 1):
			var u: float = float(i) / float(nx)
			var v: float = float(j) / float(nz)
			var mound: float = sin(u * PI) * (0.5 + 0.5 * sin(v * PI))
			points.append(at + Vector3((u - 0.5) * size.x, 0.09 * mound + rng.randf_range(-0.02, 0.025), (v - 0.5) * size.y))
	_sheet(f, points, nx, nz, _mat("grave_soil"))
	for k: int in range(22):
		var clod: float = rng.randf_range(0.025, 0.06)
		_box(f, Vector3(clod, clod, clod), at + Vector3(rng.randf_range(-0.17, 0.17), rng.randf_range(0.05, 0.1),
				rng.randf_range(-0.7, 0.7)), _mat("grave_soil"), clod * 0.4, 0.004,
				Vector3(rng.randf_range(0.0, 1.0), rng.randf_range(0.0, 3.0), 0.0))


# --- the parish book ------------------------------------------------------------------------------------

## A lectern facing +Z, its board tipped to the reader, the book open on it with one leaf torn out.
static func _book(f: Node3D) -> void:
	var wood: Material = _mat("inn_wood_aged")
	_box(f, Vector3(0.6, 0.09, 0.5), Vector3(0.0, 0.05, 0.0), wood, 0.02)
	_box(f, Vector3(0.14, 0.98, 0.14), Vector3(0.0, 0.55, 0.0), wood, 0.025)
	_box(f, Vector3(0.3, 0.07, 0.24), Vector3(0.0, 1.02, 0.0), wood, 0.02)
	var top: Node3D = Node3D.new()
	top.position = Vector3(0.0, 1.12, 0.0)
	top.rotation.x = deg_to_rad(36.0)
	f.add_child(top)
	_box(top, Vector3(0.88, 0.045, 0.6), Vector3.ZERO, wood)
	_box(top, Vector3(0.88, 0.05, 0.035), Vector3(0.0, 0.04, 0.3), wood)
	_box(top, Vector3(0.78, 0.03, 0.52), Vector3(0.0, 0.035, -0.005), _mat("hide"), 0.012)
	var paper: Material = _mat("paper")
	var ink: Material = _mat("black")
	var rng: RandomNumberGenerator = DreamDressing._rng(12)
	for side: float in [-1.0, 1.0]:
		var nx: int = 10
		var points: Array[Vector3] = []
		for j: int in range(2):
			for i: int in range(nx + 1):
				var u: float = float(i) / float(nx)
				points.append(Vector3(side * (0.006 + u * 0.355), _page_y(u), -0.24 + 0.47 * float(j)))
		_sheet(top, points, nx, 1, paper)
		# the thickness of the leaves under the open page
		_box(top, Vector3(0.355, 0.022, 0.47), Vector3(side * 0.184, 0.058, -0.005), paper, 0.006, 0.001)
		# rows of names, each struck in ink
		for row: int in range(11):
			var u: float = 0.13
			var end: float = rng.randf_range(0.62, 0.9)
			while u < end:
				var word: float = minf(rng.randf_range(0.07, 0.2), end - u)
				var mid: float = u + word * 0.5
				_box(top, Vector3(word * 0.355, 0.002, 0.011), Vector3(side * (0.006 + mid * 0.355), _page_y(mid) + 0.0025,
						-0.2 + 0.038 * float(row)), ink, 0.0005, 0.0)
				u += word + 0.045
	# the torn leaf: a ragged stub standing up from the spine
	var teeth: int = 14
	var stub: Array[Vector3] = []
	for j: int in range(teeth + 1):
		stub.append(Vector3(0.004, 0.084, -0.235 + 0.46 * float(j) / float(teeth)))
	for j: int in range(teeth + 1):
		var w: float = rng.randf_range(0.08, 0.14) if j % 2 == 0 else rng.randf_range(0.035, 0.08)
		stub.append(Vector3(0.004 + w * 0.6, 0.09 + w * 0.85, -0.235 + 0.46 * float(j) / float(teeth) + rng.randf_range(-0.012, 0.012)))
	_sheet(top, stub, teeth, 1, paper)
	_box(top, Vector3(0.008, 0.008, 0.47), Vector3(0.0, 0.082, -0.005), ink, 0.002, 0.0)
	_candle_stand(f, BOOK_CANDLE, BOOK_CANDLE_H)


## The curve of an open page: up out of the spine, down to the fore edge (u 0 to 1).
static func _page_y(u: float) -> float:
	return 0.068 + 0.032 * sin(minf(u * 1.7, 1.0) * PI * 0.5) - 0.022 * u * u


# --- the chained door -----------------------------------------------------------------------------------

## A shut plank door in a stone frame, facing +Z, two chains crossed over it and locked.
static func _door(f: Node3D) -> void:
	var stone: Material = _mat("church_stone")
	var planks: Material = _mat("planks")
	var iron: Material = _mat("iron")
	var rng: RandomNumberGenerator = DreamDressing._rng(13)
	_box(f, Vector3(2.5, 0.14, 0.75), Vector3(0.0, 0.07, 0.05), stone, 0.03, 0.01)
	for side: float in [-1.0, 1.0]:
		var y: float = 0.14
		while y < 2.1:
			var h: float = minf(rng.randf_range(0.3, 0.46), 2.1 - y)
			var w: float = rng.randf_range(0.36, 0.5)
			_box(f, Vector3(w, h - 0.015, rng.randf_range(0.42, 0.5)), Vector3(side * (0.72 + w * 0.5), y + h * 0.5, 0.0), stone, 0.035, 0.012)
			y += h
	# the round arch, stone by stone
	var stones: int = 9
	for k: int in range(stones):
		var a: float = PI * (float(k) + 0.5) / float(stones)
		_box(f, Vector3(0.42, PI * 0.93 / float(stones) - 0.012, 0.47), Vector3(cos(a) * 0.93, 2.1 + sin(a) * 0.93, 0.0),
				stone, 0.035, 0.012, Vector3(0.0, 0.0, a))
	# the leaf: upright planks cut to the arch, a dark backing so no light shows through
	for k: int in range(7):
		var x: float = -0.615 + 0.205 * float(k)
		var head: float = 2.1 + sqrt(maxf(0.0, 0.74 * 0.74 - x * x))
		_box(f, Vector3(0.192, head - 0.14, 0.09), Vector3(x, 0.14 + (head - 0.14) * 0.5, -0.04), planks, 0.012, 0.005)
	_box(f, Vector3(1.44, 2.1, 0.04), Vector3(0.0, 1.19, -0.09), _mat("black"))
	for y: float in [0.45, 1.3, 2.15]:
		_box(f, Vector3(1.4, 0.09, 0.025), Vector3(0.0, y, 0.012), iron, 0.008, 0.002)
		for k: int in range(7):
			_box(f, Vector3(0.035, 0.035, 0.03), Vector3(-0.6 + 0.2 * float(k), y, 0.032), iron, 0.012, 0.0)
	# two chains from corner to corner, and the lock where they cross
	for side: float in [-1.0, 1.0]:
		var from: Vector3 = Vector3(side * -0.85, 2.3, 0.3)
		var to: Vector3 = Vector3(side * 0.85, 0.55, 0.3)
		var step: Vector3 = (to - from) / 2.0
		var scale_y: float = step.length() / 1.04
		var down: Vector3 = step.normalized()
		var right: Vector3 = down.cross(Vector3.BACK).normalized()
		var basis: Basis = Basis(right * 1.5, -down * scale_y, right.cross(-down).normalized() * 1.5)
		for n: int in range(2):
			var chain: Node3D = (load(CHAINS) as PackedScene).instantiate() as Node3D
			chain.transform = Transform3D(basis, from + step * float(n))
			f.add_child(chain)
		for end: Vector3 in [from, to]:
			_box(f, Vector3(0.11, 0.11, 0.3), Vector3(end.x, end.y, 0.16), iron, 0.035)
	_box(f, Vector3(0.24, 0.27, 0.1), Vector3(0.0, 1.29, 0.35), iron, 0.035, 0.003)
	for x: float in [-0.065, 0.065]:
		_box(f, Vector3(0.035, 0.15, 0.035), Vector3(x, 1.48, 0.35), iron, 0.012, 0.0)
	_box(f, Vector3(0.165, 0.035, 0.035), Vector3(0.0, 1.56, 0.35), iron, 0.012, 0.0)
	_box(f, Vector3(0.04, 0.09, 0.012), Vector3(0.0, 1.27, 0.405), _mat("black"), 0.004, 0.0)
	_candle_stand(f, DOOR_CANDLE, DOOR_CANDLE_H)


# --- candles --------------------------------------------------------------------------------------------

## A wax stub of height `h` standing on `at`.
static func _candle_stub(f: Node3D, at: Vector3, h: float) -> void:
	_lathe(f, PackedVector2Array([Vector2(0.06, 0.0), Vector2(0.06, 0.012), Vector2(0.03, 0.02), Vector2(0.027, h),
			Vector2(0.012, h - 0.008), Vector2(0.0, h - 0.006)]), at, _mat("wax"))


## An iron stand of height `h` with a candle on it.
static func _candle_stand(f: Node3D, at: Vector3, h: float) -> void:
	var iron: Material = _mat("iron")
	_lathe(f, PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.15, 0.025), Vector2(0.03, 0.05), Vector2(0.022, h - 0.03),
			Vector2(0.075, h - 0.01), Vector2(0.075, h), Vector2(0.0, h)]), at, iron)
	_candle_stub(f, at + Vector3(0.0, h, 0.0), CANDLE_H)


## Where each candle's flame burns (local to the Dream): the bed's, the coffin's, the book's, the door's.
static func flame_spots() -> Array[Vector3]:
	return [
		_flame(BED_AT, BED_YAW, BED_CANDLE, BED_CANDLE_H),
		_flame(COFFIN_AT, COFFIN_YAW, COFFIN_CANDLE, COFFIN_CANDLE_H),
		_flame(BOOK_AT, BOOK_YAW, BOOK_CANDLE, BOOK_CANDLE_H),
		_flame(DOOR_AT, DOOR_YAW, DOOR_CANDLE, DOOR_CANDLE_H),
	]


static func _flame(at: Vector3, yaw: float, foot: Vector3, h: float) -> Vector3:
	return at + Basis(Vector3.UP, yaw) * (foot + Vector3(0.0, h + CANDLE_H + 0.07, 0.0))


func _candle_lights() -> void:
	var shader: Shader = load(FLAME_SHADER) as Shader
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.09, 0.17)
	var rng: RandomNumberGenerator = DreamDressing._rng(14)
	for at: Vector3 in flame_spots():
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter(&"intensity", 2.6)
		var flame: MeshInstance3D = MeshInstance3D.new()
		flame.name = "Flame"
		flame.mesh = quad
		flame.material_override = mat
		flame.layers = DreamWorld.RENDER_LAYER
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = at
		flame.set_instance_shader_parameter(&"flame_phase", rng.randf())
		add_child(flame)
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "CandleLight"
		light.light_color = AMBER_LIGHT
		light.light_energy = LIGHT_ENERGY
		light.omni_range = LIGHT_RANGE_M
		light.shadow_enabled = false
		light.position = at + Vector3(0.0, 0.1, 0.0)
		add_child(light)


# --- collisions -----------------------------------------------------------------------------------------

## Each box is smaller than the place's interaction volume on the side it is used from, so it never hides it.
func _collisions() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "PlacesCollision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	_shape(body, BED_AT, BED_YAW, Vector3(0.0, 0.4, 0.0), Vector3(1.16, 0.8, 2.18))
	_shape(body, BED_AT, BED_YAW, Vector3(0.92, 0.27, -0.78), Vector3(0.44, 0.54, 0.4))
	_shape(body, COFFIN_AT, COFFIN_YAW, Vector3(0.0, 0.37, 0.0), Vector3(0.92, 0.74, 2.05))
	_shape(body, COFFIN_AT, COFFIN_YAW, Vector3(0.66, 0.96, -0.15), Vector3(0.45, 1.92, 0.86))
	_shape(body, BED_AT, BED_YAW, BED_CANDLE + Vector3(0.0, 0.6, 0.0), Vector3(0.18, 1.2, 0.18))
	_shape(body, COFFIN_AT, COFFIN_YAW, COFFIN_CANDLE + Vector3(0.0, 0.55, 0.0), Vector3(0.18, 1.1, 0.18))
	_shape(body, BOOK_AT, BOOK_YAW, BOOK_CANDLE + Vector3(0.0, 0.65, 0.0), Vector3(0.18, 1.3, 0.18))
	_shape(body, BOOK_AT, BOOK_YAW, Vector3(0.0, 0.5, 0.0), Vector3(0.6, 1.0, 0.45))
	_shape(body, DOOR_AT, DOOR_YAW, Vector3(0.0, 1.55, 0.0), Vector3(2.4, 3.1, 0.5))


func _shape(body: StaticBody3D, at: Vector3, yaw: float, local: Vector3, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at + Basis(Vector3.UP, yaw) * local
	shape.rotation.y = yaw
	body.add_child(shape)


# --- meshes ---------------------------------------------------------------------------------------------

static func _mat(id: String) -> Material:
	return load(MAT % id) as Material


static var _water_mat: StandardMaterial3D = null


static func _water() -> Material:
	if _water_mat == null:
		_water_mat = StandardMaterial3D.new()
		_water_mat.albedo_color = Color(0.015, 0.02, 0.025)
		_water_mat.roughness = 0.03
	return _water_mat


## A box with rounded edges (`bevel`) and a little unevenness (`jitter`), the same wherever faces meet.
static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, bevel: float = 0.012, jitter: float = 0.003,
		turn: Vector3 = Vector3.ZERO) -> void:
	var half: Vector3 = size * 0.5
	var r: float = minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.9)
	var inner: Vector3 = half - Vector3.ONE * r
	var st: SurfaceTool = _begin()
	for axis: int in range(3):
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		var us: PackedFloat32Array = _steps(half[u], r)
		var vs: PackedFloat32Array = _steps(half[v], r)
		for side: float in [-1.0, 1.0]:
			for i: int in range(us.size() - 1):
				for j: int in range(vs.size() - 1):
					var quad: Array[Vector3] = []
					var normals: Array[Vector3] = []
					var uvs: Array[Vector2] = []
					for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var p: Vector3 = Vector3.ZERO
						p[axis] = side * half[axis]
						p[u] = us[i + c.x]
						p[v] = vs[j + c.y]
						var core: Vector3 = p.clamp(-inner, inner)
						var n: Vector3 = (p - core).normalized()
						var q: Vector3 = core + n * r
						var h: int = hash(Vector3i((q * 2000.0).round()))
						q += n * jitter * (float(h % 1000) / 500.0 - 1.0)
						quad.append(q)
						normals.append(n)
						uvs.append(Vector2(p[u], p[v]))
					_quad(st, quad, normals, uvs)
	_commit(parent, st, Transform3D(Basis.from_euler(turn), at), mat)


## Sample points across one side of a box: the edge, the end of its bevel, and the flat in thirds.
static func _steps(half: float, r: float) -> PackedFloat32Array:
	var flat: float = half - r
	return PackedFloat32Array([-half, -flat - r * 0.5, -flat, -flat / 3.0, flat / 3.0, flat, flat + r * 0.5, half])


## A flat-sided solid: the outline `shape` (x, z) between heights `y0` and `y1`.
static func _prism(parent: Node3D, shape: PackedVector2Array, y0: float, y1: float, mat: Material) -> void:
	var st: SurfaceTool = _begin()
	var count: int = shape.size()
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
	for y: float in [y0, y1]:
		var n: Vector3 = Vector3.UP if y == y1 else Vector3.DOWN
		for t: int in range(0, indices.size(), 3):
			var a: Vector2 = shape[indices[t]]
			var b: Vector2 = shape[indices[t + 1]]
			var c: Vector2 = shape[indices[t + 2]]
			_tri(st, [Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y)], [n, n, n], [a, b, c])
	for i: int in range(count):
		var a: Vector2 = shape[i]
		var b: Vector2 = shape[(i + 1) % count]
		var out: Vector2 = (b - a).orthogonal().normalized()
		if out.dot((a + b) * 0.5) < 0.0:
			out = -out
		var n: Vector3 = Vector3(out.x, 0.0, out.y)
		var len_m: float = a.distance_to(b)
		_quad(st, [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)],
				[n, n, n, n], [Vector2(0.0, y0), Vector2(len_m, y0), Vector2(len_m, y1), Vector2(0.0, y1)])
	_commit(parent, st, Transform3D.IDENTITY, mat)


## A surface of revolution: the profile (radius, height) turned about the vertical axis through `at`.
static func _lathe(parent: Node3D, profile: PackedVector2Array, at: Vector3, mat: Material) -> void:
	var sides: int = 16
	var st: SurfaceTool = _begin()
	for k: int in range(profile.size() - 1):
		var a: Vector2 = profile[k]
		var b: Vector2 = profile[k + 1]
		var slope: Vector2 = Vector2(b.y - a.y, a.x - b.x).normalized()
		for i: int in range(sides):
			var t0: float = TAU * float(i) / float(sides)
			var t1: float = TAU * float(i + 1) / float(sides)
			var d0: Vector3 = Vector3(cos(t0), 0.0, sin(t0))
			var d1: Vector3 = Vector3(cos(t1), 0.0, sin(t1))
			var n0: Vector3 = d0 * slope.x + Vector3.UP * slope.y
			var n1: Vector3 = d1 * slope.x + Vector3.UP * slope.y
			_quad(st, [d0 * a.x + Vector3.UP * a.y, d1 * a.x + Vector3.UP * a.y, d1 * b.x + Vector3.UP * b.y, d0 * b.x + Vector3.UP * b.y],
					[n0, n1, n1, n0], [Vector2(t0 * 0.1, a.y), Vector2(t1 * 0.1, a.y), Vector2(t1 * 0.1, b.y), Vector2(t0 * 0.1, b.y)])
	_commit(parent, st, Transform3D(Basis.IDENTITY, at), mat)


## A thin sheet through a grid of (nx + 1) by (nz + 1) points, row by row; seen from both sides.
static func _sheet(parent: Node3D, points: Array[Vector3], nx: int, nz: int, mat: Material) -> void:
	var st: SurfaceTool = _begin()
	for j: int in range(nz):
		for i: int in range(nx):
			var k: int = j * (nx + 1) + i
			var quad: Array[Vector3] = [points[k], points[k + 1], points[k + nx + 2], points[k + nx + 1]]
			var n: Vector3 = (quad[2] - quad[0]).cross(quad[3] - quad[1]).normalized()
			if n.dot(Vector3.UP) < 0.0:
				n = -n
			var uvs: Array[Vector2] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				uvs.append(Vector2(float(i + c.x) / float(nx), float(j + c.y) / float(nz)))
			_quad(st, quad, [n, n, n, n], uvs)
			var under: Array[Vector3] = []
			for p: Vector3 in quad:
				under.append(p - n * 0.001)
			_quad(st, under, [-n, -n, -n, -n], uvs)
	_commit(parent, st, Transform3D.IDENTITY, mat)


static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _quad(st: SurfaceTool, p: Array[Vector3], n: Array[Vector3], uv: Array[Vector2]) -> void:
	_tri(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]])
	_tri(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]])


## One triangle, wound to face the way its normals point (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, p: Array[Vector3], n: Array[Vector3], uv: Array[Vector2]) -> void:
	var face: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	if face.length_squared() < 1e-12:
		return
	var order: PackedInt32Array = PackedInt32Array([0, 1, 2])
	if face.dot(n[0] + n[1] + n[2]) > 0.0:
		order = PackedInt32Array([0, 2, 1])
	for i: int in order:
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])


static func _commit(parent: Node3D, st: SurfaceTool, at: Transform3D, mat: Material) -> void:
	st.generate_tangents()
	st.index()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.transform = at
	parent.add_child(node)
