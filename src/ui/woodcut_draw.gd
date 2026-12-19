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


## The ink medallion every indicator sits on.
static func plate(ci: CanvasItem, centre: Vector2, radius: float, edge_alpha: float = 1.0) -> void:
	ci.draw_circle(centre, radius, INK)
	var edge: Color = BONE
	edge.a = edge_alpha
	ci.draw_arc(centre, radius - 1.5, 0.0, TAU, 40, edge, maxf(radius * 0.05, 1.5), true)
