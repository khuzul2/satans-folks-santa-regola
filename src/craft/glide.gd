class_name Glide
extends RefCounted
## A frame that goes from what it followed to what it follows now without ever jumping: asked for a new `key` it takes the speed it had with it and closes
## the gap to the new target in `seconds`, along the least jerky way there is (a quintic that ends at rest); from then on it is where the target is, however
## that moves. Hands and things at the bench and at the rite go by it (CraftHands, BrewMotion): overlapping, eased, nothing pops (art-direction.md 5.6).

var at: Transform3D = Transform3D.IDENTITY       # where it is now
var key: StringName = &""
var placed: bool = false                         # it was somewhere once
var share: float = 1.0                           # of the way to the last target

var _clock: float = 0.0
var _length: float = 0.001
var _gap: Vector3 = Vector3.ZERO                 # where it was, seen from the new target
var _gap_speed: Vector3 = Vector3.ZERO
var _turn: Vector3 = Vector3.ZERO                # the same for its turn, as axis times angle
var _turn_speed: Vector3 = Vector3.ZERO
var _over: Vector3 = Vector3.ZERO                # a detour on the way: over what lies between
var _speed: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO


func place(to: Transform3D) -> void:
	at = to
	placed = true
	share = 1.0
	_clock = _length
	_gap = Vector3.ZERO
	_gap_speed = Vector3.ZERO
	_turn = Vector3.ZERO
	_turn_speed = Vector3.ZERO
	_over = Vector3.ZERO
	_speed = Vector3.ZERO
	_spin = Vector3.ZERO


## One step of `delta` seconds after `target`. `over`: how far it swings out on the way when the key is new.
func follow(delta: float, to_key: StringName, target: Transform3D, seconds: float, over: Vector3 = Vector3.ZERO) -> Transform3D:
	if not placed:
		place(target)
		key = to_key
		return at
	if delta <= 0.0:
		return at
	if to_key != key:
		key = to_key
		_clock = 0.0
		_length = maxf(seconds, 0.001)
		_gap = at.origin - target.origin
		_gap_speed = _speed
		_turn = _vector_of(at.basis * target.basis.inverse())
		_turn_speed = _spin
		_over = over
	_clock = minf(_clock + delta, _length)
	var s: float = _clock / _length
	share = s
	var stay: float = 1.0 - s * s * s * (10.0 - 15.0 * s + 6.0 * s * s)
	var carry: float = _length * s * (1.0 - s * s * (6.0 - 8.0 * s + 3.0 * s * s))
	var swing: float = pow(sin(PI * s), 2.0)
	var next: Transform3D = Transform3D(_basis_of(_turn * stay + _turn_speed * carry) * target.basis,
			target.origin + _gap * stay + _gap_speed * carry + _over * swing)
	# the speed it takes along to the next target is its own, without the target's jumps
	_speed = (next.origin - at.origin) / delta
	_spin = _vector_of(next.basis * at.basis.inverse()) / delta
	at = next
	return at


func arrived() -> bool:
	return share >= 1.0


static func _vector_of(b: Basis) -> Vector3:
	var q: Quaternion = b.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var angle: float = q.get_angle()
	return Vector3.ZERO if angle < 0.00001 else q.get_axis() * angle


static func _basis_of(v: Vector3) -> Basis:
	var angle: float = v.length()
	return Basis.IDENTITY if angle < 0.00001 else Basis(v / angle, angle)
