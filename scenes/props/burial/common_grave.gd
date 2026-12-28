class_name CommonGrave
extends BurialEarth
## The common grave: 4.5 m along X, 2.2 m along Z, 1.6 m deep. Origin: ground level in its middle; the spoil heap lies on -Z, the bearers swing
## the dead in from the +Z edge (`swing_from`). `depth` as in GravePit. `dead`: how many lie in it; `landing(i)` says where the i-th comes to
## rest. The last dozen lie to be seen as they were thrown, on those before them, over whom lime and earth have risen. `covered`: so many of them are
## under earth already, set it to the number of yesterday; `earth` 0..1 then brings the thin layer over the rest.

const LONG_M: float = 4.5
const WIDE_M: float = 2.2
const DEEP_M: float = 1.6
const MOST: int = 60
const SINGLE: int = 12                                   # so many lie to be seen one by one; the older ones are under the layer
const TOP_M: float = 0.5                                 # nothing lies nearer to the rim
const HALF: Vector2 = Vector2(2.25, 1.1)
const CUT: Vector2 = Vector2(2.29, 1.14)
const FLOORS: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.04, 0.10), Vector2(TURF, 0.15), Vector2(KNEE, 0.55), Vector2(WAIST, 1.05), Vector2(1.0, DEEP_M)]
const HEAP: Rect2 = Rect2(-2.7, -3.75, 5.4, 2.65)        # what heap and rim take of the ground, at most (x, z)
const RIM: Rect2 = Rect2(-2.85, -1.7, 5.7, 3.4)
const LYING: LyingDead = preload("res://assets/forged/props/burial/common_grave_lying.tres")
const DEAD: PackedScene = preload("res://scenes/props/burial/wrapped_dead.tscn")
const STEP_M: float = 0.1                                # of the layer's grid
const THICK_M: float = 0.04                              # earth over a body

@export_range(0, MOST) var dead: int = 0:
	set(value):
		dead = clampi(value, 0, MOST)
		_changed()
@export_range(0, MOST) var covered: int = 0:
	set(value):
		covered = clampi(value, 0, MOST)
		_changed()
@export_range(0.0, 1.0) var earth: float = 0.0:          # the thin layer over the last ones
	set(value):
		earth = clampf(value, 0.0, 1.0)
		_changed()

var _lying: Array[WrappedDead] = []
var _shape: Vector2i = Vector2i(-1, -1)                  # covered and dead the layer was last made for
var _uneven: FastNoiseLite
var _layer_mat: ShaderMaterial

@onready var layer: MeshInstance3D = $Layer


static func metres(share: float) -> float:
	return along(FLOORS, share)


## The hole the ground needs, x and z in this node's own frame; it grows from the -X end.
func cut_rect() -> Rect2:
	if depth <= 0.0:
		return Rect2()
	return Rect2(-HALF.x - (CUT.x - HALF.x) * opened(), -CUT.y, CUT.x * 2.0 * opened(), CUT.y * 2.0)


## Where the feet of a man in it are (its own frame): on the bare floor, or on the layer.
func floor_y() -> float:
	return maxf(-metres(depth), LYING.level(_under()))


## Where the `i`-th (from 0) comes to rest, in this node's own frame; as a WrappedDead stands: the middle of the body, the head to -Z.
func landing(i: int) -> Transform3D:
	return LYING.place(i)


## The place of the two bearers who swing in the `i`-th, as BurialPair has it: -Z to the head of the dead, the grave on +X.
func swing_from(i: int) -> Transform3D:
	var to: Transform3D = landing(i)
	var x: float = clampf(to.origin.x, -1.1, 1.1)
	return Transform3D(Basis(Vector3(0.0, 0.0, -1.0), Vector3.UP, Vector3(1.0, 0.0, 0.0)), Vector3(x, 0.0, HALF.y + 0.55))


func _under() -> int:
	return mini(maxi(covered, dead - SINGLE), dead)


func _footprint() -> Rect2:
	return RIM


func _show() -> void:
	visible = depth > 0.0
	ground.basis = _leaning()
	var open: float = maxf(opened(), 0.001)
	var from_end: Vector3 = Vector3(-HALF.x * (1.0 - open), 0.0, 0.0)
	walls.transform = Transform3D(Basis.from_scale(Vector3(open, 1.0, 1.0)), from_end)
	_raise_rim()
	rim.transform = Transform3D(Basis.from_scale(Vector3(open, 1.0, 1.0)), from_end)
	_lay_bed(Transform3D(Basis.from_scale(Vector3(open, _raised(), 1.0)), from_end), -metres(depth), 1.0 - smoothstep(0.0, KNEE, depth))
	_pile(metres(depth) / DEEP_M * opened())
	_lay_dead()
	_lay_layer()


func _lay_dead() -> void:
	var first: int = _under()
	var many: int = dead - first if earth < 1.0 else 0
	while _lying.size() < many:
		var one: WrappedDead = DEAD.instantiate() as WrappedDead
		add_child(one)
		_lying.append(one)
	while _lying.size() > many:
		_lying[_lying.size() - 1].queue_free()
		_lying.resize(_lying.size() - 1)
	for i: int in range(many):
		var one: WrappedDead = _lying[i]
		one.variant = (first + i) % WrappedDead.VARIANTS
		one.transform = landing(first + i)
		one.position.y += DEEP_M - metres(depth)
		one.light = light_at(-one.position.y - 0.1)
		one.soiled = lerpf(WrappedDead.SOILED_THROWN, 1.0, earth)


func _lay_layer() -> void:
	var under: int = _under()
	layer.visible = dead > 0 and (under > 0 or earth > 0.0)
	layer.position.y = DEEP_M - metres(depth)
	if not layer.visible:
		return
	if _layer_mat == null:
		_layer_mat = layer.material_override.duplicate() as ShaderMaterial
		layer.material_override = _layer_mat
	if _shape != Vector2i(under, dead):
		_shape = Vector2i(under, dead)
		layer.mesh = _made(_heights(under), _heights(dead))
	layer.set_blend_shape_value(0, earth)
	_dim(_layer_mat, -layer.position.y - lerpf(LYING.level(under), LYING.level(dead), earth))


## The top of lime and earth, once the first `n` are covered, on the grid: between them as high as LyingDead says, over them as thin as it is thrown.
func _heights(n: int) -> PackedFloat32Array:
	var size: Vector2i = _grid()
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(size.x * size.y)
	out.fill(LYING.level(n) if n > 0 else -DEEP_M - 0.06)
	for i: int in range(n):
		_heap_over(out, LYING.place(i))
	for turn: int in range(2):                            # it does not stand steeper than earth does
		for k: int in range(size.x, size.x * (size.y - 1)):
			var beside: float = maxf(maxf(out[k - 1], out[k + 1]), maxf(out[k - size.x], out[k + size.x]))
			out[k] = maxf(out[k], beside - STEP_M * 0.9)
	if _uneven == null:
		_uneven = FastNoiseLite.new()
		_uneven.frequency = 2.2
	for k: int in range(out.size()):
		out[k] += 0.028 * _uneven.get_noise_2dv(_spot(k, size))
	return out


func _heap_over(out: PackedFloat32Array, at: Transform3D) -> void:
	var size: Vector2i = _grid()
	var a: Vector3 = at.basis.z
	var b: Vector3 = at.basis.x
	var det: float = a.x * b.z - a.z * b.x
	var last: int = LYING.slice_z.size() - 1
	var reach: Vector2 = Vector2(absf(a.x) + 0.3 * absf(b.x), absf(a.z) + 0.3 * absf(b.z))
	var lo: Vector2i = _cell(Vector2(at.origin.x, at.origin.z) - reach, size)
	var hi: Vector2i = _cell(Vector2(at.origin.x, at.origin.z) + reach, size)
	for j: int in range(lo.y, hi.y + 1):
		for i: int in range(lo.x, hi.x + 1):
			var p: Vector2 = _spot(j * size.x + i, size) - Vector2(at.origin.x, at.origin.z)
			var along_m: float = (p.x * b.z - p.y * b.x) / det
			if along_m < LYING.slice_z[0] - 0.05 or along_m > LYING.slice_z[last] + 0.05:
				continue
			var side: float = (p.y * a.x - p.x * a.z) / det
			var slice: float = clampf((along_m - LYING.slice_z[0]) / (LYING.slice_z[last] - LYING.slice_z[0]) * float(last), 0.0, float(last) - 0.001)
			var s: int = floori(slice)
			var half: float = lerpf(LYING.slice_half[s], LYING.slice_half[s + 1], slice - float(s)) + 0.03
			if absf(side) >= half:
				continue
			var top: float = lerpf(LYING.slice_top[s], LYING.slice_top[s + 1], slice - float(s)) * sqrt(1.0 - side * side / (half * half))
			var k: int = j * size.x + i
			out[k] = maxf(out[k], at.origin.y + a.y * along_m + b.y * side + top + THICK_M)


func _grid() -> Vector2i:
	return Vector2i(roundi((LONG_M + 0.24) / STEP_M) + 1, roundi((WIDE_M + 0.24) / STEP_M) + 1)


func _spot(k: int, size: Vector2i) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(float(k % size.x) - float(size.x - 1) * 0.5, float(k / size.x) - float(size.y - 1) * 0.5) * STEP_M


func _cell(p: Vector2, size: Vector2i) -> Vector2i:
	var q: Vector2 = p / STEP_M + Vector2(size - Vector2i.ONE) * 0.5
	return Vector2i(clampi(roundi(q.x), 0, size.x - 1), clampi(roundi(q.y), 0, size.y - 1))


func _made(low: PackedFloat32Array, high: PackedFloat32Array) -> ArrayMesh:
	var size: Vector2i = _grid()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points(low, size)
	arrays[Mesh.ARRAY_NORMAL] = _normals(low, size)
	var tone: PackedColorArray = PackedColorArray()
	var index: PackedInt32Array = PackedInt32Array()
	for k: int in range(low.size()):
		var at: Vector2 = _spot(k, size)
		var lime: float = smoothstep(-0.12, 0.30, _uneven.get_noise_2d(at.x * 0.55 + 40.0, at.y * 0.55))      # strewn by the shovel: here thick, there none
		var t: float = lerpf(0.42, 1.0, lime * (0.75 + 0.5 * _uneven.get_noise_2d(at.x * 2.0, at.y * 2.0 + 9.0)))
		tone.append(Color(t, t, t))
		if k % size.x < size.x - 1 and k < size.x * (size.y - 1):
			index.append_array(PackedInt32Array([k, k + 1, k + size.x, k + 1, k + size.x + 1, k + size.x]))
	arrays[Mesh.ARRAY_COLOR] = tone
	arrays[Mesh.ARRAY_INDEX] = index
	var over: Array = []
	over.resize(Mesh.ARRAY_MAX)
	over[Mesh.ARRAY_VERTEX] = _points(high, size)
	over[Mesh.ARRAY_NORMAL] = _normals(high, size)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_blend_shape(&"earth")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [over])
	return mesh


func _points(h: PackedFloat32Array, size: Vector2i) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for k: int in range(h.size()):
		var at: Vector2 = _spot(k, size)
		out.append(Vector3(at.x, h[k], at.y))
	return out


func _normals(h: PackedFloat32Array, size: Vector2i) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for k: int in range(h.size()):
		var x: int = k % size.x
		var l: float = h[k - 1] if x > 0 else h[k]
		var r: float = h[k + 1] if x < size.x - 1 else h[k]
		var u: float = h[k - size.x] if k >= size.x else h[k]
		var d: float = h[k + size.x] if k < h.size() - size.x else h[k]
		out.append(Vector3(l - r, 2.0 * STEP_M, u - d).normalized())
	return out
