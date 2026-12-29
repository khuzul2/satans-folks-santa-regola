class_name CritterFlight
extends RefCounted
## One bird's way through the air: a smooth line seen from above (from the heading it leaves with to the heading it lands
## with, round a place first if it is to circle), and a height that stays over every roof on it (CritterRules.flight_heights).
## Sampled evenly; the arrays are filled once a flight and reused.

const STEP_M: float = 0.7
const MOST: int = 240                   # samples; a longer way is sampled more coarsely
const CURVE_STEPS: int = 12             # of each piece of the line before it is sampled evenly
const WIDTH_M: float = 0.55             # a roof this near under the line counts: half a raven's wings
const END_FREE_M: float = 0.9           # this near its ends the way is clear of roofs: it sits there
const NEAR_RISE: float = 1.2            # ...and the room over them grows this fast from there
const CLIMB: float = 0.8
const SINK: float = 0.55
const WINDOW: int = 1
const RAMP_M: float = 1.4

var points: PackedVector3Array = PackedVector3Array()
var length: float = 0.0
var step: float = STEP_M
var ridge: float = -INF                 # the highest roof under the way
var lifted: bool = false                # the heights are worked out

var _from_y: float = 0.0
var _to_y: float = 0.0
var _over: float = 0.0

var _line: PackedVector3Array = PackedVector3Array()
var _need: PackedFloat32Array = PackedFloat32Array()
var _heights: PackedFloat32Array = PackedFloat32Array()
var _near: Array[CritterPerches.Roof] = []


## From `from` heading `from_yaw` to `to` heading `to_yaw`, `over` m above the highest roof on the way; with `circle_r` above 0
## first `circle_turns` times round `circle`.
func plan(perches: CritterPerches, field: HeightField, from: Vector3, from_yaw: float, to: Vector3, to_yaw: float, over: float,
		circle: Vector3 = Vector3.ZERO, circle_r: float = 0.0, circle_turns: float = 0.0) -> void:
	draw(from, from_yaw, to, to_yaw, over, circle, circle_r, circle_turns)
	lift(perches, field)


## The line seen from above, without its heights: the first half of `plan`, for who can wait a tick for the second.
func draw(from: Vector3, from_yaw: float, to: Vector3, to_yaw: float, over: float,
		circle: Vector3 = Vector3.ZERO, circle_r: float = 0.0, circle_turns: float = 0.0) -> void:
	_from_y = from.y
	_to_y = to.y
	_over = over
	lifted = false
	var knots: PackedVector3Array = PackedVector3Array()
	var level: Vector3 = Vector3(1.0, 0.0, 1.0)
	var start: Vector3 = from * level
	var goal: Vector3 = to * level
	_line.clear()
	if circle_r <= 0.0:
		var reach: float = clampf(start.distance_to(goal) * 0.35, 0.8, 7.0)
		var a: Vector3 = start + CritterRules.forward(from_yaw) * reach
		var b: Vector3 = goal - CritterRules.forward(to_yaw) * reach
		for i: int in range(CURVE_STEPS * 3 + 1):
			var t: float = float(i) / float(CURVE_STEPS * 3)
			_line.append(start.bezier_interpolate(a, b, goal, t))
	else:
		var middle: Vector3 = circle * level
		var out: Vector3 = start - middle
		var bearing: float = atan2(out.z, out.x) if out.length_squared() > 0.01 else from_yaw
		knots.append(start - CritterRules.forward(from_yaw) * 2.0)
		knots.append(start)
		knots.append(start + CritterRules.forward(from_yaw) * 2.5)
		var sense: float = 1.0 if CritterRules.forward(from_yaw).dot(Vector3(-sin(bearing), 0.0, cos(bearing))) >= 0.0 else -1.0
		var n: int = ceili(circle_turns * 6.0)
		for k: int in range(1, n + 1):
			var at: float = bearing + sense * TAU * float(k) / 6.0
			knots.append(middle + Vector3(cos(at), 0.0, sin(at)) * circle_r)
		knots.append(goal - CritterRules.forward(to_yaw) * 4.0)
		knots.append(goal)
		knots.append(goal + CritterRules.forward(to_yaw) * 2.0)
		for k: int in range(1, knots.size() - 2):
			for i: int in range(CURVE_STEPS):
				_line.append(knots[k].cubic_interpolate(knots[k + 1], knots[k - 1], knots[k + 2], float(i) / float(CURVE_STEPS)))
		_line.append(goal)
	_sample()


func _sample() -> void:
	var whole: float = 0.0
	for i: int in range(1, _line.size()):
		whole += _line[i - 1].distance_to(_line[i])
	var n: int = clampi(ceili(whole / STEP_M) + 1, 2, MOST)
	step = maxf(whole, 0.01) / float(n - 1)
	points.resize(n)
	var seg: int = 1
	var walked: float = 0.0
	for i: int in range(n):
		var want: float = step * float(i)
		while seg < _line.size() - 1 and walked + _line[seg - 1].distance_to(_line[seg]) < want:
			walked += _line[seg - 1].distance_to(_line[seg])
			seg += 1
		var span: float = _line[seg - 1].distance_to(_line[seg])
		points[i] = _line[seg - 1].lerp(_line[seg], clampf((want - walked) / maxf(span, 0.0001), 0.0, 1.0))
	points[n - 1] = _line[_line.size() - 1]
	length = step * float(n - 1)


## The heights over the roofs.
func lift(perches: CritterPerches, field: HeightField) -> void:
	var from_y: float = _from_y
	var to_y: float = _to_y
	var over: float = _over
	lifted = true
	var n: int = points.size()
	_need.resize(n)
	ridge = -INF
	var highest: float = maxf(from_y, to_y)
	var box: Rect2 = Rect2(points[0].x, points[0].z, 0.0, 0.0)
	for p: Vector3 in points:
		box = box.expand(Vector2(p.x, p.z))
	perches.roofs_in(box, _near)
	for i: int in range(n):
		var p: Vector3 = points[i]
		var s: float = step * float(i)
		var end_m: float = minf(s, length - s)
		var room: float = minf(over, maxf(end_m - END_FREE_M, 0.0) * NEAR_RISE)
		var floor_y: float = field.height_at(p.x, p.z) + room
		var roof: float = perches.roof_over(p, WIDTH_M, _near)
		if roof > -INF and end_m > END_FREE_M:
			ridge = maxf(ridge, roof)
			floor_y = maxf(floor_y, roof + room)
		_need[i] = floor_y
		highest = maxf(highest, floor_y)
	var cruise: float = maxf(maxf(ridge + over, highest), minf(minf(from_y, to_y) + 4.0, maxf(from_y, to_y) + 1.5))
	CritterRules.flight_heights(_need, from_y, to_y, step, cruise, CLIMB, SINK, WINDOW, RAMP_M, _heights)
	for i: int in range(n):
		points[i].y = _heights[i]


## The point `s` metres along the way.
func at(s: float) -> Vector3:
	var x: float = clampf(s / step, 0.0, float(points.size() - 1))
	var i: int = mini(floori(x), points.size() - 2)
	return points[i].lerp(points[i + 1], x - float(i))
