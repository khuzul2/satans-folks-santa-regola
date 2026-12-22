class_name MovePose
extends RefCounted
## Reads a MoveDef (architecture.md 6.2): normalised time u in 0..1 over windup, active and recover goes through
## `timing` to a position along `grip_path` (0..1 of its length); the orientation is interpolated between the
## per-point `grip_rotation`s by arc length. The result is the grip frame in camera space, in metres.

var move: MoveDef
var _length: float = 0.0
var _offsets: PackedFloat32Array = PackedFloat32Array()


func _init(m: MoveDef) -> void:
	move = m
	var path: Curve3D = m.grip_path
	if path == null or path.point_count == 0:
		return
	_length = path.get_baked_length()
	for i: int in range(path.point_count):
		_offsets.append(path.get_closest_offset(path.get_point_position(i)) if i > 0 and i < path.point_count - 1
			else (0.0 if i == 0 else _length))


## P3-V: the reader of the move's HIT path (grip_path itself for a move without one of its own).
static func of_hit(m: MoveDef) -> MovePose:
	if m.hit_path == null:
		return MovePose.new(m)
	var swept: MoveDef = m.duplicate()
	swept.grip_path = m.hit_path
	swept.grip_rotation = m.hit_rotation
	swept.timing = m.hit_timing
	return MovePose.new(swept)


## Total move time: windup + active + recover.
func duration() -> float:
	return move.windup_s + move.active_s + move.recover_s


## Normalised time at the end of the windup and of the active part.
func active_start() -> float:
	return move.windup_s / duration()


func active_end() -> float:
	return (move.windup_s + move.active_s) / duration()


func progress(u: float) -> float:
	var c: float = clampf(u, 0.0, 1.0)
	if move.timing == null:
		return c
	return clampf(move.timing.sample_baked(c), 0.0, 1.0)


func sample(u: float) -> Transform3D:
	var path: Curve3D = move.grip_path
	if path == null or path.point_count == 0:
		return Transform3D.IDENTITY
	var off: float = progress(u) * _length
	var pos: Vector3 = path.sample_baked(off) if path.point_count > 1 else path.get_point_position(0)
	return Transform3D(Basis(_rotation_at(off)), pos)


## Where the elbow points at time `u` (camera space; `off_hand`: the other arm of a two-handed weapon); zero when the move names no pole.
func pole_at(u: float, off_hand: bool = false) -> Vector3:
	var poles: Array[Vector3] = move.grip_pole_off if off_hand else move.grip_pole
	var n: int = mini(poles.size(), _offsets.size())
	if n == 0:
		return Vector3.ZERO
	var off: float = progress(u) * _length
	if n == 1 or off <= _offsets[0]:
		return poles[0]
	for i: int in range(1, n):
		if off <= _offsets[i]:
			var span: float = _offsets[i] - _offsets[i - 1]
			var k: float = (off - _offsets[i - 1]) / span if span > 0.00001 else 1.0
			return poles[i - 1].lerp(poles[i], clampf(k, 0.0, 1.0))
	return poles[n - 1]


func _rotation_at(off: float) -> Quaternion:
	var rots: Array[Quaternion] = move.grip_rotation
	var n: int = mini(rots.size(), _offsets.size())
	if n == 0:
		return Quaternion.IDENTITY
	if n == 1 or off <= _offsets[0]:
		return rots[0]
	for i: int in range(1, n):
		if off <= _offsets[i]:
			var span: float = _offsets[i] - _offsets[i - 1]
			var k: float = (off - _offsets[i - 1]) / span if span > 0.00001 else 1.0
			return rots[i - 1].slerp(rots[i], clampf(k, 0.0, 1.0))
	return rots[n - 1]


## The farthest the grip goes from `origin` over the whole move (a check that the arms can follow it).
func max_distance_from(origin: Vector3, steps: int = 48) -> float:
	var far: float = 0.0
	for i: int in range(steps + 1):
		far = maxf(far, (sample(float(i) / float(steps)).origin - origin).length())
	return far
