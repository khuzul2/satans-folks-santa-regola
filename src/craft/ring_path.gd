class_name RingPath
extends RefCounted
## The way of the stick that scratches the circle of the first rite: the same strokes, in the same shares of the whole, as shaders/craft_ring.gdshader draws
## them. Places are metres in the ring's own frame (x, z); the hand's shake that the shader adds is left out.

const RING_R: float = 1.5
const RING_END: float = 0.70                     # the ring is round
const ROOT_END: float = 0.85                     # the root's mark is done, then the candle's
const BEGIN: float = 0.12                        # radians from +Z towards +X
const TURNS: float = 1.035
const ROOT_R: float = 0.215
const ROOT_BEGIN: float = 2.4
const ROOT_TURNS: float = 1.05
const ROOT_ARC_END: float = 0.77
## Strokes of the marks round each seat: [from, to, begins at, ends at].
const ROOT_STROKES: Array[Array] = [
	[Vector2(-0.15, -0.16), Vector2(-0.27, -0.33), 0.77, 0.79], [Vector2(0.15, -0.16), Vector2(0.28, -0.29), 0.79, 0.81],
	[Vector2(-0.15, 0.16), Vector2(-0.25, 0.35), 0.81, 0.83], [Vector2(0.15, 0.16), Vector2(0.30, 0.31), 0.83, 0.85],
]
const CANDLE_STROKES: Array[Array] = [
	[Vector2(-0.29, -0.13), Vector2(0.27, -0.16), 0.85, 0.90], [Vector2(0.21, -0.25), Vector2(-0.05, 0.30), 0.90, 0.95],
	[Vector2(0.05, 0.31), Vector2(-0.22, -0.24), 0.95, 1.0],
]


## Where the point of the stick is when `drawn` (0..1) of the circle is there. `seat_x`: how far the seats are from the middle.
static func tip(drawn: float, seat_x: float) -> Vector2:
	if drawn < RING_END:
		return _round(drawn / RING_END, RING_R, BEGIN, TURNS)
	if drawn < ROOT_ARC_END:
		return Vector2(-seat_x, 0.0) + _round((drawn - RING_END) / (ROOT_ARC_END - RING_END), ROOT_R, ROOT_BEGIN, ROOT_TURNS)
	var root: bool = drawn < ROOT_END
	var seat: Vector2 = Vector2(-seat_x if root else seat_x, 0.0)
	var last: Vector2 = seat
	for stroke: Array in (ROOT_STROKES if root else CANDLE_STROKES):
		var from: Vector2 = stroke[0]
		var to: Vector2 = stroke[1]
		var begins: float = stroke[2]
		var ends: float = stroke[3]
		if drawn <= ends:
			return seat + from.lerp(to, clampf((drawn - begins) / (ends - begins), 0.0, 1.0))
		last = seat + to
	return last


## Which stroke that is: 0 the ring, then the root's round and its four limbs, then the candle's three. Between two of them the stick is in the air.
static func stroke_of(drawn: float) -> int:
	if drawn < RING_END:
		return 0
	if drawn < ROOT_ARC_END:
		return 1
	var n: int = 2
	for strokes: Array[Array] in [ROOT_STROKES, CANDLE_STROKES]:
		for stroke: Array in strokes:
			var ends: float = stroke[3]
			if drawn <= ends:
				return n
			n += 1
	return n - 1


static func _round(share: float, radius: float, begin: float, turns: float) -> Vector2:
	var s: float = clampf(share, 0.0, 1.0)
	var way: float = s * turns
	var a: float = fposmod(way, 1.0)
	# the second time round the line lies a little further out: the hand goes over to it, it does not jump
	var again: float = smoothstep(0.985, 1.02, way)
	var wave: float = lerpf(_wave(way), _wave(a), again)
	var r: float = radius * (1.0 + wave + 0.045 * again - 0.05 * (1.0 - smoothstep(0.0, 0.05, s)))
	var angle: float = begin + way * TAU
	return Vector2(sin(angle), cos(angle)) * r


static func _wave(a: float) -> float:
	return 0.030 * sin(a * 9.0 + 1.0) + 0.018 * sin(a * 23.0)
