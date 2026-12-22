class_name WoodcutDraw
extends RefCounted
## Linocut drawing helpers for the indicators: white-on-ink, one colour, no gradients (art-direction.md 12).

const INK: Color = Color(0.035, 0.03, 0.026, 0.86)
const BONE: Color = Color(0.93, 0.89, 0.78, 1.0)
const BONE_DIM: Color = Color(0.62, 0.58, 0.5, 1.0)


## A ring segment as a polyline (angles in radians, 0 = straight up, clockwise).
static func arc(ci: CanvasItem, centre: Vector2, radius: float, from_a: float, to_a: float, width: float, color: Color) -> void:
	if to_a <= from_a:
		return
	var steps: int = maxi(ceili((to_a - from_a) / 0.12), 2)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(steps + 1):
		var a: float = lerpf(from_a, to_a, float(i) / float(steps))
		pts.append(centre + Vector2(sin(a), -cos(a)) * radius)
	ci.draw_polyline(pts, color, width, true)


## A chisel gash: a thin tapering blade from `from` to `to`, widest a third along.
static func gash(ci: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	var d: Vector2 = to - from
	var n: Vector2 = d.orthogonal().normalized() * width * 0.5
	var mid: Vector2 = from + d * 0.35
	ci.draw_colored_polygon(PackedVector2Array([from, mid + n, to, mid - n]), color)


## A teardrop (a drop of blood in the cut) with its point up.
static func drop(ci: CanvasItem, tip: Vector2, size: float, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([tip])
	var c: Vector2 = tip + Vector2(0.0, size * 1.4)
	for i: int in range(0, 13):
		var a: float = lerpf(-2.6, 2.6, float(i) / 12.0)
		pts.append(c + Vector2(sin(a), cos(a)) * size * 0.6)
	ci.draw_colored_polygon(pts, color)


## A fixed value 0..1 for cut `i`: the same wobble every frame (this is drawing, not play, so no Rng stream).
static func wobble(i: int, salt: int) -> float:
	return float(posmod(hash(Vector2i(i, salt)), 1000)) / 999.0


## A hand-cut border: a band of uneven width round `rect`, its outer edge wandering up to `jitter` outwards.
static func frame(ci: CanvasItem, rect: Rect2, width: float, color: Color, step: float, jitter: float) -> void:
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for side: int in range(4):
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var along: Vector2 = (to - from).normalized()
		var inward: Vector2 = -along.orthogonal()
		var cuts: int = maxi(ceili(from.distance_to(to) / maxf(step, 1.0)), 1)
		var last_out: Vector2 = Vector2.ZERO
		var last_in: Vector2 = Vector2.ZERO
		for k: int in range(cuts + 1):
			var at: Vector2 = from.lerp(to, float(k) / float(cuts))
			var outer: Vector2 = at - inward * jitter * wobble(k, side * 2)
			var inner: Vector2 = at + inward * width * lerpf(0.5, 1.5, wobble(k, side * 2 + 1))
			if k > 0:
				ci.draw_colored_polygon(PackedVector2Array([last_out, outer, inner, last_in]), color)
			last_out = outer
			last_in = inner


## Diagonal strokes `spacing` apart, clipped to `rect`; `rising` strokes go up to the right.
static func hatch(ci: CanvasItem, rect: Rect2, spacing: float, width: float, color: Color, rising: bool) -> void:
	var at: float = rect.position.x - rect.size.y + spacing * 0.5
	while at < rect.end.x:
		var x0: float = maxf(at, rect.position.x)
		var x1: float = minf(at + rect.size.y, rect.end.x)
		if x1 > x0:
			var y0: float = rect.end.y - (x0 - at) if rising else rect.position.y + (x0 - at)
			var y1: float = rect.end.y - (x1 - at) if rising else rect.position.y + (x1 - at)
			ci.draw_line(Vector2(x0, y0), Vector2(x1, y1), color, width, true)
		at += maxf(spacing, 1.0)


## A roll of linen lying on its side: the wound coil seen on its right end, a loose frayed tail at the left. `used` (0..1) is the part
## already wound off: the coil thins and the tail grows.
static func bandage_roll(ci: CanvasItem, rect: Rect2, color: Color, used: float) -> void:
	var u: Vector2 = rect.size / Vector2(50.0, 34.0)             # drawn on a 50 x 34 block
	var o: Vector2 = rect.position
	var cut: Color = Color(INK, color.a)
	var r: float = 12.0 * (1.0 - 0.35 * clampf(used, 0.0, 1.0))
	var axis_y: float = 2.0 + r
	var left_x: float = 20.0
	var right_x: float = 40.0
	# the tail, hanging from under the roll to the left, its end torn
	var reach: float = 4.0 * clampf(used, 0.0, 1.0)
	var tail: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in [Vector2(left_x, axis_y), Vector2(left_x + 9.0, axis_y + r), Vector2(13.0 - reach, 33.0), Vector2(10.0 - reach, 29.5),
			Vector2(7.0 - reach, 33.0), Vector2(5.0 - reach, 28.0), Vector2(1.0 - reach, 29.0), Vector2(11.0, axis_y + 2.0)]:
		tail.append(o + p * u)
	ci.draw_colored_polygon(tail, color)
	ci.draw_line(o + Vector2(left_x + 3.0, axis_y + r * 0.6) * u, o + Vector2(7.0 - reach, 29.0) * u, cut, 1.4 * u.x, true)
	# the body: rounded at the far end
	var body: PackedVector2Array = PackedVector2Array()
	for i: int in range(13):
		var a: float = lerpf(PI * 0.5, PI * 1.5, float(i) / 12.0)
		body.append(o + Vector2(left_x + cos(a) * r * 0.5, axis_y + sin(a) * r) * u)
	body.append(o + Vector2(right_x, axis_y - r) * u)
	body.append(o + Vector2(right_x, axis_y + r) * u)
	ci.draw_colored_polygon(body, color)
	ci.draw_polyline(body + PackedVector2Array([body[0]]), cut, 1.4 * u.x, true)
	for k: int in range(4):                                       # the shade: short cuts along the belly
		var x: float = left_x + 1.0 + 4.0 * float(k)
		ci.draw_line(o + Vector2(x, axis_y + r - 1.0) * u, o + Vector2(x + 4.0, axis_y + r * 0.35) * u, cut, 1.6 * u.x, true)
	# the coiled end
	var face: PackedVector2Array = PackedVector2Array()
	for i: int in range(25):
		var a: float = TAU * float(i) / 24.0
		face.append(o + Vector2(right_x + cos(a) * r * 0.55, axis_y + sin(a) * r) * u)
	ci.draw_colored_polygon(face.slice(0, 24), color)
	ci.draw_polyline(face, cut, 1.8 * u.x, true)
	var coil: PackedVector2Array = PackedVector2Array()
	for i: int in range(41):
		var t: float = float(i) / 40.0
		var a: float = TAU * 2.0 * t
		coil.append(o + Vector2(right_x + cos(a) * r * 0.55 * 0.78 * t, axis_y + sin(a) * r * 0.78 * t) * u)
	ci.draw_polyline(coil, cut, 1.6 * u.x, true)


## The ink medallion every indicator sits on.
static func plate(ci: CanvasItem, centre: Vector2, radius: float, edge_alpha: float = 1.0) -> void:
	ci.draw_circle(centre, radius, INK)
	var edge: Color = BONE
	edge.a = edge_alpha
	ci.draw_arc(centre, radius - 1.5, 0.0, TAU, 40, edge, maxf(radius * 0.05, 1.5), true)
