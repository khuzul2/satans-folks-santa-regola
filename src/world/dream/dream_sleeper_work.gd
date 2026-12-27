class_name DreamSleeperWork
extends RefCounted
## The slow works of the drowned village, each as a pure function of time: where the hips stand, how the back bends, what
## the right hand does and where the thing it holds is. DreamSleeperPose lays it on the bones, DreamSleeperTools moves
## the things. Every work is led by the weight: the hips go first, the loins and the chest follow, then the hand, and the
## head of the tool last; it is eased, and it rests in held poses that still creep a little.
##
## Frame: the skeleton's (the body faces +Z, its left is +X, metres of a body 1.6 m to the eyes; small people and their
## things are smaller together). Turns are (forward, to the left, leaning to the right) in radians.

## How long one round of each work takes.
const PERIOD_S: Dictionary[DreamSleeperPose.Act, float] = {
	DreamSleeperPose.Act.HAUL: 6.4, DreamSleeperPose.Act.DIG: 6.0, DreamSleeperPose.Act.CHOP: 5.2,
	DreamSleeperPose.Act.WASH: 7.0, DreamSleeperPose.Act.SPIN: 9.0, DreamSleeperPose.Act.STIR: 12.5,
	DreamSleeperPose.Act.SCRAPE: 5.4, DreamSleeperPose.Act.SOW: 6.2, DreamSleeperPose.Act.OFFER: 9.5,
	DreamSleeperPose.Act.KNOCK: 8.4, DreamSleeperPose.Act.RING: 7.4, DreamSleeperPose.Act.WATCH: 15.0,
}
const PACE_SPREAD: float = 0.15
## The hoe of DIG and the axe of CHOP: from the fist to the iron along the shaft, and out to its edge.
const HOE_HEAD: float = 0.74
const HOE_BLADE: float = 0.19
const AXE_HEAD: float = 0.25
const AXE_EDGE: float = 0.181
## Where the things stand that a work is done at (DreamSleeperTools builds them there).
const STAKE: Vector3 = Vector3(-0.17, 0.72, 0.8)            # HAUL: the fork the rope runs over
const TAIL: Vector3 = Vector3(-0.46, 0.0, 0.02)             # ...and where its slack goes back into the water
const BLOCK: Vector3 = Vector3(-0.13, 0.76, 0.68)           # CHOP: the top of the billet
const BOARD_NEAR: Vector3 = Vector3(-0.08, 0.89, 0.4)       # WASH: the board's upper and lower end
const BOARD_FAR: Vector3 = Vector3(-0.08, 0.63, 0.74)
const POT: Vector3 = Vector3(-0.05, 0.64, 0.61)             # STIR: the middle of the rim
const BEAM_NEAR: Vector3 = Vector3(-0.06, 0.96, 0.45)       # SCRAPE: the ridge of the beam
const BEAM_FAR: Vector3 = Vector3(-0.06, 0.46, 1.27)
const SPEAR_FOOT: Vector3 = Vector3(-0.4, -0.04, 0.27)
const BELL_ROPE: Vector2 = Vector2(-0.1, 0.37)              # RING: x, z of the rope; it hangs from HANG_Y, from nothing
const HANG_Y: float = 9.0

# the body
var hips: Vector3 = Vector3(0.0, 0.925, -0.04)
var tilt: Vector3 = Vector3.ZERO              # the pelvis
var low: Vector3 = Vector3.ZERO               # the loins, on top of the pelvis
var high: Vector3 = Vector3.ZERO              # the chest, on top of those
var gaze: Vector3 = Vector3(0.26, 0.0, 0.0)   # the head, for itself: bowed, turned, leaning
var shrug: float = 0.0                        # the right shoulder raised
var foot_l: Vector3 = Vector3(0.14, 0.16, 0.05)       # x, turned to the left, z
var foot_r: Vector3 = Vector3(-0.14, -0.22, -0.1)
# the right hand: the middle of the fist (or of the palm)
var hand: Vector3 = Vector3.ZERO
var axis: Vector3 = Vector3.UP                # along what the fist holds, toward its thumb; flat: out of the palm
var flat: bool = false                        # an open hand, its fingers along `fingers`
var fingers: Vector3 = Vector3.FORWARD
var elbow: Vector3 = Vector3(-0.55, -0.6, -0.6)       # which way it points
# the left hand, round the candle
var left: Vector3 = Vector3(0.2, 1.17, 0.3)
var elbow_l: Vector3 = Vector3(0.3, -0.9, -0.4)
# the things: the held one, and what only some works need
var tool: Transform3D = Transform3D.IDENTITY
var amount: float = 0.0                       # SPIN: how long the thread is; SOW: how far the seed has fallen (0: none)
var spin: float = 0.0                         # SPIN: how far the spindle has turned; HAUL: how far the rope has come


## Sets everything for `act` at `t` seconds; `near`: how much someone stands before them (0..1).
func set_to(act: DreamSleeperPose.Act, t: float, near: float) -> void:
	var c: float = t / PERIOD_S.get(act, 1.0)
	match act:
		DreamSleeperPose.Act.HAUL: _haul(c, t)
		DreamSleeperPose.Act.DIG: _dig(c, t)
		DreamSleeperPose.Act.CHOP: _chop(c, t)
		DreamSleeperPose.Act.WASH: _wash(c, t)
		DreamSleeperPose.Act.SPIN: _spin(c, t)
		DreamSleeperPose.Act.STIR: _stir(c, t)
		DreamSleeperPose.Act.SCRAPE: _scrape(c, t)
		DreamSleeperPose.Act.SOW: _sow(c, t)
		DreamSleeperPose.Act.OFFER: _offer(c, t, near)
		DreamSleeperPose.Act.KNOCK: _knock(c, t)
		DreamSleeperPose.Act.RING: _ring(c, t)
		DreamSleeperPose.Act.WATCH: _watch(c, t)
		DreamSleeperPose.Act.AWAKE: _awake()
	if act != DreamSleeperPose.Act.AWAKE:              # asleep, not dead: they breathe
		var breath: float = sin(t * 1.15)
		high.x -= 0.012 * breath
		left.y += 0.003 * breath


# --- curves -----------------------------------------------------------------------------------------

## Goes up between a and b, stays, and comes down between c and d; `k` may lie outside 0..1 (it goes round).
static func _swell(k: float, a: float, b: float, c: float, d: float) -> float:
	var u: float = fposmod(k, 1.0)
	return smoothstep(a, b, u) * (1.0 - smoothstep(c, d, u))


## Like _swell, but it falls as a weight falls: slowly at first, then all at once, and it settles in one small bounce.
static func _heave(k: float, a: float, b: float, c: float, d: float) -> float:
	var u: float = fposmod(k, 1.0)
	if u < c:
		return smoothstep(a, b, u) + 0.05 * smoothstep(b, c, u)      # the hold still creeps up
	if u < d:
		var f: float = (u - c) / (d - c)
		return 1.05 * (1.0 - f * f)
	var after: float = (u - d) / 0.05
	return 0.03 * sin(minf(after, 1.0) * PI)


## From a over b to c (a quadratic arc: b pulls, it is not passed).
static func _arc(a: Vector3, b: Vector3, c: Vector3, u: float) -> Vector3:
	return a.lerp(b, u).lerp(b.lerp(c, u), u)


## The held thing: `along` its shaft from the fist to its working end, `edge` the way its blade looks.
static func _held(at: Vector3, along: Vector3, edge: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = edge.cross(y).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


# --- the works --------------------------------------------------------------------------------------

## A wet rope out of the water over a forked stake: the hand goes out along it, takes hold, and the whole weight leans
## back and brings an arm's length home.
func _haul(c: float, t: float) -> void:
	var strain: float = 0.004 * sin(t * 9.0) * _swell(c, 0.42, 0.55, 0.7, 0.85)
	var h0: float = _pulled(c + 0.035)
	var b0: float = _pulled(c + 0.016)
	var w0: float = _pulled(c)
	foot_l = Vector3(0.15, 0.12, 0.16)
	foot_r = Vector3(-0.15, -0.5, -0.24)
	hips = Vector3(0.03, 0.885, 0.03).lerp(Vector3(-0.045, 0.87, -0.15), h0)
	hips.y -= 0.03 * sin(PI * h0)
	tilt = Vector3(0.24, 0.16, 0.02).lerp(Vector3(-0.06, -0.3, 0.02), h0)
	low = Vector3(0.12, 0.08, 0.0).lerp(Vector3(0.03, -0.12, 0.03), b0)
	high = Vector3(0.24, 0.16, 0.05).lerp(Vector3(-0.05, -0.22, 0.04), b0)
	gaze = Vector3(0.42, 0.05, 0.0).lerp(Vector3(0.24, 0.12, -0.05), _pulled(c - 0.03))
	hand = _arc(Vector3(-0.17, 0.87, 0.57), Vector3(-0.24, 0.98, 0.34), Vector3(-0.35, 0.95, 0.07), w0)
	hand.y += strain
	# going out again the hand slides loosely over the rope
	axis = (STAKE - hand).normalized()
	elbow = Vector3(-0.6, -0.5, -0.6).lerp(Vector3(-0.35, -0.1, -1.0), w0)
	left = Vector3(0.24, 1.1, 0.46).lerp(Vector3(0.27, 1.13, 0.26), b0)
	tool = Transform3D(Basis.IDENTITY, hand)
	# the rope only moves while it is pulled
	var u: float = fposmod(c, 1.0)
	spin = floorf(c) + (w0 if u >= 0.4 else 0.0)


## 0: the arm out at the stake; 1: the hand at the hip.
static func _pulled(k: float) -> float:
	var u: float = fposmod(k, 1.0)
	return 1.0 - smoothstep(0.03, 0.34, u) if u < 0.4 else smoothstep(0.42, 0.86, u)


## A hoe in the drowned ground: up with the whole back, down with its own weight, dragged home and turned over.
func _dig(c: float, t: float) -> void:
	foot_l = Vector3(0.17, 0.2, 0.14)
	foot_r = Vector3(-0.17, -0.4, -0.2)
	var up_h: float = _heave(c + 0.03, 0.04, 0.4, 0.5, 0.62)
	var up_b: float = _heave(c + 0.012, 0.04, 0.4, 0.5, 0.62)
	var up: float = _heave(c, 0.04, 0.4, 0.5, 0.62)
	var up_t: float = _heave(c - 0.018, 0.04, 0.4, 0.5, 0.62)
	var drag_h: float = _swell(c + 0.03, 0.68, 0.88, 0.94, 1.0)
	var u: float = fposmod(c, 1.0)
	var drag: float = smoothstep(0.68, 0.9, u) if u > 0.5 else 1.0 - smoothstep(0.02, 0.22, u)
	var turn_over: float = smoothstep(0.84, 0.95, u) if u > 0.5 else 1.0 - smoothstep(0.04, 0.2, u)
	hips = Vector3(0.0, 0.815, 0.0).lerp(Vector3(-0.03, 0.915, -0.07), up_h) + Vector3(-0.01, -0.015, -0.09) * drag_h
	tilt = Vector3(0.42, 0.08, 0.0).lerp(Vector3(-0.02, -0.16, 0.02), up_h)
	low = Vector3(0.18, 0.04, 0.0).lerp(Vector3(0.0, -0.08, 0.0), up_b)
	high = Vector3(0.28, 0.14 - 0.24 * drag, 0.0).lerp(Vector3(-0.02, -0.16, -0.03), up_b)
	gaze = Vector3(0.62, -0.05, 0.0).lerp(Vector3(0.2, -0.04, 0.0), up_b)
	# the blade in the ground, dragged from far to near; then the haft and the hand from it
	var bite: Vector3 = Vector3(-0.14, -0.05, 0.9).lerp(Vector3(-0.2, 0.0, 0.72), drag)
	var along_low: Vector3 = Vector3(0.05, -0.74, 0.67).lerp(Vector3(0.08, -0.78, 0.62), drag)
	var edge_low: Vector3 = Vector3(0.0, -0.78, -0.62).lerp(Vector3(-0.75, -0.3, -0.6), turn_over)
	along_low = along_low.normalized()
	edge_low = (edge_low - along_low * edge_low.dot(along_low)).normalized()
	var fist_low: Vector3 = bite - along_low * HOE_HEAD - edge_low * HOE_BLADE
	hand = _arc(fist_low, Vector3(-0.3, 1.1, 0.6), Vector3(-0.28, 1.27, 0.28), up)
	var along: Vector3 = along_low.slerp(Vector3(0.02, 0.6, 0.8).normalized(), minf(up_t * 1.15, 1.0)) if up_t < 0.87 \
			else Vector3(0.02, 0.6, 0.8).normalized().slerp(Vector3(0.02, 0.92, 0.38).normalized(), (up_t - 0.87) / 0.18)
	var edge: Vector3 = edge_low.lerp(Vector3(0.0, -0.6, 0.8), minf(up_t, 1.0))
	# the hand slides up the haft as the iron rises, and down again as it falls
	tool = _held(hand - along.normalized() * 0.2 * minf(up, 1.0), along, edge)
	axis = tool.basis.y
	elbow = Vector3(-0.75, 0.1, -0.65).lerp(Vector3(-0.8, -0.6, -0.1), up)
	left = Vector3(0.33, 1.02, 0.36).lerp(Vector3(0.24, 1.17, 0.26), up_b)


## A hatchet on a billet: a long slow rise, a held breath, a quick fall, and a long rest with the blade in the wood.
func _chop(c: float, t: float) -> void:
	foot_l = Vector3(0.16, 0.12, 0.08)
	foot_r = Vector3(-0.16, -0.4, -0.18)
	var up_h: float = _heave(c + 0.024, 0.05, 0.47, 0.6, 0.655)
	var up_b: float = _heave(c + 0.012, 0.05, 0.47, 0.6, 0.655)
	var up: float = _heave(c, 0.05, 0.47, 0.6, 0.655)
	var up_t: float = _heave(c - 0.012, 0.05, 0.47, 0.6, 0.655)
	# the blade sticks: a small wrench before it comes free
	var u: float = fposmod(c, 1.0)
	var wrench: float = sin(smoothstep(0.86, 0.99, u) * TAU) * 0.07
	hips = Vector3(0.02, 0.86, -0.02).lerp(Vector3(-0.045, 0.925, -0.07), up_h)
	tilt = Vector3(0.24, 0.1, 0.0).lerp(Vector3(-0.03, -0.2, 0.03), up_h)
	low = Vector3(0.12, 0.05, 0.0).lerp(Vector3(-0.02, -0.1, 0.0), up_b)
	high = Vector3(0.2, 0.14, 0.03).lerp(Vector3(-0.05, -0.22, -0.05), up_b)
	gaze = Vector3(0.46, -0.05, 0.0).lerp(Vector3(0.24, 0.0, 0.0), up_b)
	var along_low: Vector3 = Vector3(0.05, -0.2 + wrench * 0.6, 0.97).normalized()
	var edge_low: Vector3 = Vector3(wrench, -0.98, -0.2)
	edge_low = (edge_low - along_low * edge_low.dot(along_low)).normalized()
	var fist_low: Vector3 = BLOCK + Vector3(0.0, -0.03, 0.0) - along_low * AXE_HEAD - edge_low * AXE_EDGE
	hand = _arc(fist_low, Vector3(-0.27, 1.34, 0.6), Vector3(-0.31, 1.53, 0.08), up)
	var top: Vector3 = Vector3(-0.05, 0.72, -0.69).normalized()
	var mid: Vector3 = Vector3(0.0, 0.86, 0.5).normalized()
	var along: Vector3 = along_low.slerp(mid, minf(up_t * 2.0, 1.0)) if up_t < 0.5 else mid.slerp(top, (up_t - 0.5) * 2.0)
	var edge: Vector3 = edge_low.lerp(Vector3(0.0, 0.5, 0.87), clampf(up_t, 0.0, 1.0))
	tool = _held(hand, along, edge)
	axis = along
	elbow = Vector3(-0.6, -0.6, -0.5).lerp(Vector3(-0.85, -0.5, 0.3), up)
	left = Vector3(0.28, 1.09, 0.36).lerp(Vector3(0.24, 1.15, 0.24), up_b)
	shrug = 0.12 * up


## Stooped over a trough, a cloth on a slanted board: three rubs, then it is dipped, held under, and begun again.
func _wash(c: float, t: float) -> void:
	foot_l = Vector3(0.17, 0.2, 0.02)
	foot_r = Vector3(-0.17, -0.25, -0.1)
	var s_h: float = _rubbed(c + 0.025)
	var s_b: float = _rubbed(c + 0.012)
	var s: float = _rubbed(c)
	var dip: float = _swell(c, 0.66, 0.76, 0.86, 0.97)
	var dip_b: float = _swell(c + 0.015, 0.66, 0.76, 0.86, 0.97)
	hips = Vector3(0.0, 0.85, -0.2).lerp(Vector3(0.0, 0.835, -0.16), s_h) + Vector3(-0.01, -0.02, 0.0) * dip_b
	tilt = Vector3(0.54, 0.0, 0.0).lerp(Vector3(0.62, 0.06, 0.0), s_h)
	low = Vector3(0.16, 0.0, 0.0).lerp(Vector3(0.2, 0.04, 0.0), s_b)
	high = Vector3(0.16, -0.03, 0.0).lerp(Vector3(0.26, 0.12, 0.05), s_b) + Vector3(0.04, 0.04, 0.0) * dip_b
	gaze = Vector3(0.95, -0.06, 0.0)
	var slope: Vector3 = (BOARD_FAR - BOARD_NEAR).normalized()
	var out: Vector3 = Vector3(0.0, slope.z, -slope.y)
	hand = BOARD_NEAR + slope * (0.07 + 0.15 * s + 0.05 * dip) + out * 0.055
	hand.x += 0.02 * sin(t * 2.3)
	axis = Vector3(1.0, 0.0, 0.12 * sin(t * 2.3)).normalized()
	elbow = Vector3(-0.8, 0.35, -0.6)
	left = Vector3(0.36, 1.0, 0.44)
	elbow_l = Vector3(0.7, -0.6, -0.4)
	tool = Transform3D(Basis(Vector3.RIGHT, out, Vector3.RIGHT.cross(out)), hand - out * 0.03)
	amount = s + 0.45 * dip


## 0: the cloth at the top of the board; 1: at the water.
static func _rubbed(k: float) -> float:
	var u: float = fposmod(k, 1.0)
	return 0.5 - 0.5 * cos(u / 0.66 * TAU * 3.0) if u < 0.55 else 1.0 - smoothstep(0.85, 1.0, u)


## A distaff in the crook of the left arm, the right hand draws the wool out, the spindle turns and sinks.
func _spin(c: float, t: float) -> void:
	var u: float = fposmod(c, 1.0)
	foot_l = Vector3(0.13, 0.2, 0.05)
	foot_r = Vector3(-0.13, -0.22, -0.08)
	var draw: float = _drawn(c)
	var draw_b: float = _drawn(c + 0.02)
	var sway: float = sin(t * 0.47)
	hips = Vector3(0.025 * sway, 0.925, -0.05)
	tilt = Vector3(0.03, 0.0, 0.035 * sway)
	low = Vector3(0.03, 0.0, -0.02 * sway)
	high = Vector3(0.12, 0.06, -0.03 * sway).lerp(Vector3(0.05, -0.07, -0.05 - 0.02 * sway), draw_b)
	gaze = Vector3(0.5, -0.1, 0.0).lerp(Vector3(0.56, -0.12, 0.08), draw_b)
	# a flick of the fingers sets it turning
	var flick: float = _swell(c, 0.93, 0.965, 0.975, 1.0)
	hand = Vector3(-0.09, 1.1, 0.4).lerp(Vector3(-0.13, 1.33, 0.4), draw) + Vector3(0.012, -0.012, 0.0) * flick
	flat = true
	fingers = Vector3(0.45, -0.35 - 0.25 * flick, 0.82)
	axis = Vector3(0.75, -0.35, -0.55)
	elbow = Vector3(-0.75, -0.6, -0.3)
	left = Vector3(0.33, 1.1, 0.26)
	tool = Transform3D(Basis.IDENTITY, hand)
	amount = 0.17 + 0.68 * draw + 0.012 * sin(t * 1.9) * draw
	# fast from the flick, running down as it sinks, fast again while the thread is wound on
	spin = TAU * (floorf(c) * 24.0 + 16.0 * (1.0 - pow(1.0 - minf(u / 0.74, 1.0), 1.7)) + 8.0 * smoothstep(0.74, 1.0, u))


static func _drawn(k: float) -> float:
	var u: float = fposmod(k, 1.0)
	return smoothstep(0.0, 0.7, u) if u < 0.7 else 1.0 - smoothstep(0.74, 0.95, u)


## A paddle in a pot, slow rounds, the whole body going a little with them; then it stands, and is looked into.
func _stir(c: float, t: float) -> void:
	var u: float = fposmod(c, 1.0)
	foot_l = Vector3(0.15, 0.2, 0.03)
	foot_r = Vector3(-0.15, -0.25, -0.1)
	var at: float = TAU * 3.0 * _eased(u / 0.88)
	var still: float = _swell(c, 0.86, 0.92, 0.97, 1.0)
	hips = Vector3(0.022 * cos(at + 0.5), 0.9, -0.09 + 0.02 * sin(at + 0.5))
	tilt = Vector3(0.12, 0.03 * cos(at + 0.5), -0.02 * cos(at + 0.5))
	low = Vector3(0.1, 0.0, 0.0)
	high = Vector3(0.24 + 0.03 * sin(at + 0.2) + 0.05 * still, 0.08 * cos(at + 0.2), 0.0)
	gaze = Vector3(0.62 + 0.1 * still, -0.05, 0.05 * still)
	hand = Vector3(-0.12, 1.07, 0.41) + Vector3(0.075 * cos(at), 0.012 * sin(at * 2.0), 0.055 * sin(at))
	var tip: Vector3 = Vector3(POT.x + 0.12 * cos(at - 0.35), 0.4, POT.z + 0.11 * sin(at - 0.35))
	axis = (hand - tip).normalized()
	tool = _held(hand, -axis, Vector3(-sin(at - 0.35), 0.0, cos(at - 0.35)))
	elbow = Vector3(-0.85, -0.45, -0.3)
	left = Vector3(0.3, 1.12, 0.3)


## Goes from 0 to 1, eased only at its ends.
static func _eased(u: float) -> float:
	var v: float = clampf(u, 0.0, 1.0)
	const E: float = 0.18
	if v < E:
		return v * v / (2.0 * E * (1.0 - E))
	if v > 1.0 - E:
		return 1.0 - (1.0 - v) * (1.0 - v) / (2.0 * E * (1.0 - E))
	return (v - E * 0.5) / (1.0 - E)


## A hide over a beam: the scraper goes away from the body with the weight behind it, is lifted, and comes back.
func _scrape(c: float, t: float) -> void:
	foot_l = Vector3(0.16, 0.12, 0.1)
	foot_r = Vector3(-0.16, -0.4, -0.24)
	var s_h: float = _stroke(c + 0.03)
	var s_b: float = _stroke(c + 0.015)
	var s: float = _stroke(c)
	var off: float = _swell(c, 0.56, 0.68, 0.84, 0.97)
	hips = Vector3(-0.01, 0.9, -0.14).lerp(Vector3(0.015, 0.875, -0.02), s_h)
	tilt = Vector3(0.24, -0.08, 0.0).lerp(Vector3(0.44, 0.1, 0.0), s_h)
	low = Vector3(0.12, -0.04, 0.0).lerp(Vector3(0.18, 0.06, 0.0), s_b)
	high = Vector3(0.18, -0.08, 0.0).lerp(Vector3(0.24, 0.16, 0.05), s_b)
	gaze = Vector3(0.66, -0.04, 0.0).lerp(Vector3(0.82, -0.02, 0.0), s_b)
	var slope: Vector3 = (BEAM_FAR - BEAM_NEAR).normalized()
	var out: Vector3 = Vector3(0.0, slope.z, -slope.y)
	var edge_at: Vector3 = BEAM_NEAR + slope * lerpf(0.1, 0.4, s) + out * 0.085 * off
	# the handle stands steeply on the hide and leans over as the stroke runs out
	var along: Vector3 = (slope * lerpf(0.62, 0.95, s) - out * lerpf(0.8, 0.42, s)).normalized()
	along = along.lerp(slope, 0.25 * off).normalized()
	hand = edge_at - along * 0.13
	tool = _held(hand, along, out)
	axis = along
	elbow = Vector3(-0.8, 0.1, -0.7)
	left = Vector3(0.35, 1.08, 0.24).lerp(Vector3(0.36, 1.05, 0.38), s_b)
	elbow_l = Vector3(0.7, -0.6, -0.4)


## 0: the blade at the beam's near end; 1: as far as the arm goes.
static func _stroke(k: float) -> float:
	var u: float = fposmod(k, 1.0)
	return smoothstep(0.04, 0.56, u) if u < 0.6 else 1.0 - smoothstep(0.62, 0.95, u)


## A hand in the bag at the belt, then a wide throw from left to right, the weight going over with it.
func _sow(c: float, t: float) -> void:
	var u: float = fposmod(c, 1.0)
	foot_l = Vector3(0.18, 0.15, 0.1)
	foot_r = Vector3(-0.18, -0.35, -0.12)
	var w_h: float = _thrown(c + 0.05)
	var w_b: float = _thrown(c + 0.022)
	var w: float = _thrown(c)
	var dip: float = _swell(c, 0.84, 0.99, 1.0, 1.01) + (1.0 - smoothstep(0.06, 0.2, u))
	dip = minf(dip, 1.0)
	hips = Vector3(0.06, 0.905, 0.0).lerp(Vector3(-0.055, 0.905, -0.03), w_h)
	hips.y += 0.012 * sin(PI * w_h)
	tilt = Vector3(0.06, 0.16, 0.03).lerp(Vector3(0.02, -0.2, -0.03), w_h)
	low = Vector3(0.05, 0.06, 0.0).lerp(Vector3(0.0, -0.1, 0.0), w_b)
	high = Vector3(0.14, 0.1, 0.0).lerp(Vector3(0.0, -0.3, 0.05), w_b)
	gaze = Vector3(0.42, 0.12, 0.0).lerp(Vector3(0.26, -0.3, 0.0), _thrown(c - 0.02))
	# out of the bag, across the body and out to the side
	var a: Vector3 = Vector3(0.0, 1.13, 0.34)
	hand = _arc(a, Vector3(-0.24, 1.06, 0.6), Vector3(-0.64, 1.2, 0.2), w)
	hand = hand.lerp(Vector3(0.11, 0.905, 0.28), dip)       # the bag has gone to the left with the hips
	flat = true
	fingers = Vector3(0.3, -0.75, 0.6).lerp(Vector3(-0.3, 0.05, 1.0), minf(w * 2.0, 1.0)).lerp(Vector3(-1.0, 0.1, 0.35), maxf(w * 2.0 - 1.0, 0.0))
	axis = Vector3(0.6, -0.6, -0.55).lerp(Vector3(0.55, 0.8, 0.1), minf(w * 2.2, 1.0))
	elbow = Vector3(-0.85, -0.5, -0.3).lerp(Vector3(-0.3, -1.0, -0.3), w)
	left = Vector3(0.31, 1.13, 0.22)
	tool = Transform3D(Basis.IDENTITY, hand)
	amount = clampf((u - 0.36) / 0.24, 0.0, 1.0) if u < 0.6 else 0.0


## 0: over the bag; 1: the arm out to the right, where it hangs a moment.
static func _thrown(k: float) -> float:
	var u: float = fposmod(k, 1.0)
	return smoothstep(0.2, 0.5, u) + 0.03 * smoothstep(0.5, 0.62, u) if u < 0.62 else 1.03 * (1.0 - smoothstep(0.62, 0.92, u))


## Something under a cloth on the open hand, held out, a little nearer when someone comes, and kept from them again.
func _offer(c: float, t: float, near: float) -> void:
	foot_l = Vector3(0.13, 0.12, 0.09)
	foot_r = Vector3(-0.13, -0.25, -0.1)
	var o_h: float = maxf(_swell(c + 0.04, 0.05, 0.4, 0.68, 0.98), near)
	var o: float = maxf(_swell(c, 0.05, 0.4, 0.68, 0.98), near)
	var sway: float = sin(t * 0.63)
	hips = Vector3(0.012 * sway, 0.925, -0.04).lerp(Vector3(0.02 + 0.014 * sway, 0.915, 0.015), o_h)
	tilt = Vector3(0.0, 0.0, 0.02 * sway).lerp(Vector3(0.07, 0.08, 0.02 * sway), o_h)
	low = Vector3(0.03, 0.0, -0.015 * sway).lerp(Vector3(0.07, 0.05, -0.015 * sway), o_h)
	high = Vector3(0.06, -0.02, -0.02 * sway).lerp(Vector3(0.12, 0.12, -0.02 * sway), o)
	gaze = Vector3(0.34, -0.04, 0.0).lerp(Vector3(0.2, 0.0, 0.14), o)
	hand = _arc(Vector3(-0.12, 1.08, 0.29), Vector3(-0.1, 1.05, 0.4), Vector3(-0.07, 1.14, 0.49), o)
	hand += Vector3(0.012 * sin(t * 0.63 - 0.5), 0.006 * sin(t * 1.15 - 0.6), 0.0)
	flat = true
	fingers = Vector3(0.38, 0.0, 0.92)
	axis = Vector3(0.0, 1.0, -0.04)
	elbow = Vector3(-0.4, -1.0, -0.3)
	left = Vector3(0.29, 1.12, 0.24)
	tool = Transform3D(Basis(Vector3(0.0, 0.0, 1.0), 0.03 * sway), hand + Vector3(0.0, 0.028, 0.02))


## Three knocks on a door that is not there. Then an ear to it.
func _knock(c: float, t: float) -> void:
	foot_l = Vector3(0.12, 0.1, 0.12)
	foot_r = Vector3(-0.13, -0.3, -0.14)
	var raised: float = _swell(c, 0.0, 0.14, 0.86, 1.0)
	var hark: float = _swell(c, 0.44, 0.58, 0.8, 0.94)
	var hark_h: float = _swell(c + 0.03, 0.44, 0.58, 0.8, 0.94)
	var blow: float = 0.0
	var wrist: float = 0.0
	for i: int in range(3):
		blow += _rap(c, 0.2 + 0.1 * i)
		wrist += _rap(c - 0.007, 0.2 + 0.1 * i)
	hips = Vector3(0.0, 0.925, -0.02 + 0.012 * blow) + Vector3(0.03, -0.012, 0.055) * hark_h
	tilt = Vector3(0.03, 0.06, 0.0) + Vector3(0.05, -0.1, 0.03) * hark_h
	low = Vector3(0.03, 0.02, 0.0) + Vector3(0.05, -0.05, 0.03) * hark
	high = Vector3(0.05 + 0.025 * blow, 0.08 + 0.05 * blow, 0.0) + Vector3(0.09, -0.1, 0.05) * hark
	# the left ear to the wood, the knuckles still on it
	gaze = Vector3(0.24, 0.0, 0.0).lerp(Vector3(0.1, -0.8, -0.2), hark)
	hand = _arc(Vector3(-0.28, 0.87, 0.05), Vector3(-0.27, 1.0, 0.5), Vector3(-0.17, 1.46, 0.46), raised)
	hand += Vector3(0.0, -0.02 * absf(blow), 0.1 * blow) + Vector3(-0.02, -0.17, 0.07) * hark
	flat = true
	fingers = Vector3(0.05, -0.95, 0.3).lerp(Vector3(0.15, 0.0, 1.0), minf(raised * 2.0, 1.0)) \
			.lerp(Vector3(0.18, 0.75 - 0.6 * wrist, 0.75), maxf(raised * 2.0 - 1.0, 0.0))
	axis = Vector3(0.95, 0.0, -0.2).lerp(Vector3(0.8, -0.45, 0.1), raised)
	elbow = Vector3(-0.2, -0.3, -1.0).lerp(Vector3(-0.6, -0.9, -0.3), raised * raised)
	left = Vector3(0.27, 1.13, 0.27)


## One knock at `at`: the fist goes back, comes forward faster, touches, and falls away.
static func _rap(k: float, at: float) -> float:
	var u: float = (fposmod(k, 1.0) - at) / 0.05
	if u <= -1.2 or u >= 1.0:
		return 0.0
	if u < -0.35:
		return -0.55 * smoothstep(-1.2, -0.35, u)
	if u < 0.0:
		var f: float = (u + 0.35) / 0.35
		return lerpf(-0.55, 1.0, f * f)
	return 1.0 - smoothstep(0.0, 1.0, u)


## The bell's rope, from nowhere: the weight goes down with it, and it takes the arm up again, slowly.
func _ring(c: float, t: float) -> void:
	foot_l = Vector3(0.14, 0.2, 0.06)
	foot_r = Vector3(-0.14, -0.25, -0.08)
	var d_h: float = _swell(c + 0.045, 0.1, 0.46, 0.55, 0.98)
	var d_b: float = _swell(c + 0.022, 0.1, 0.46, 0.55, 0.98)
	var d: float = _swell(c, 0.1, 0.46, 0.55, 0.98)
	hips = Vector3(-0.015, 0.95, 0.0).lerp(Vector3(0.01, 0.83, -0.09), d_h)
	tilt = Vector3(-0.05, 0.1, -0.05).lerp(Vector3(0.24, -0.1, 0.0), d_h)
	low = Vector3(-0.04, 0.05, -0.05).lerp(Vector3(0.12, -0.05, 0.0), d_b)
	high = Vector3(-0.06, 0.12, -0.1).lerp(Vector3(0.15, -0.14, 0.05), d_b)
	gaze = Vector3(-0.12, -0.08, 0.0).lerp(Vector3(0.36, 0.06, 0.0), _swell(c - 0.02, 0.1, 0.46, 0.55, 0.98))
	hand = Vector3(BELL_ROPE.x, lerpf(1.88, 0.95, d), BELL_ROPE.y)
	hand += Vector3(-0.03 * sin(PI * d), 0.0, 0.02 * sin(PI * d))
	axis = (Vector3(BELL_ROPE.x, HANG_Y, BELL_ROPE.y) - hand).normalized()
	tool = _held(hand, axis, Vector3.BACK)
	elbow = Vector3(-0.6, -0.6, 0.35).lerp(Vector3(-0.75, -0.2, -0.6), d)
	left = Vector3(0.24, 1.14, 0.25).lerp(Vector3(0.27, 1.06, 0.34), d_b)
	shrug = 0.45 * (1.0 - d)


## On guard, asleep on their feet: the weight goes slowly from leg to leg, the head sinks and comes up again.
func _watch(c: float, t: float) -> void:
	foot_l = Vector3(0.15, 0.22, 0.05)
	foot_r = Vector3(-0.15, -0.38, -0.06)
	var s_h: float = _leaned(c + 0.02)
	var s: float = _leaned(c)
	hips = Vector3(0.055 * s_h, 0.928 - 0.008 * s_h * s_h, -0.04)
	tilt = Vector3(0.01, -0.05 * s_h, 0.055 * s_h)
	low = Vector3(0.0, 0.02 * s, -0.045 * s)
	high = Vector3(0.02, 0.05 * s, -0.045 * s)
	var nod: float = _swell(t / 21.0, 0.2, 0.72, 0.78, 0.9)
	gaze = Vector3(lerpf(0.16, 0.5, nod), 0.16 * sin(t * 0.21), 0.05 * s + 0.05 * nod)
	var top: Vector3 = Vector3(-0.35 + 0.02 * s, 2.0, 0.22)
	axis = (top - SPEAR_FOOT).normalized()
	hand = SPEAR_FOOT + axis * 1.27
	tool = _held(hand, axis, Vector3.BACK)
	elbow = Vector3(-0.35, -1.0, -0.15)
	left = Vector3(0.24 + 0.02 * s, 1.14, 0.27)


## -1: on the right leg; 1: on the left. It stays there, and goes over slowly.
static func _leaned(k: float) -> float:
	var s: float = sin(k * TAU)
	return s * (1.5 - 0.5 * s * s)


## Murdered, and awake: no work, no candle, not a breath. The arms hang from the shoulders (`hand` and `left` from where
## a hanging arm ends) and only the head follows (DreamSleeperPose).
func _awake() -> void:
	foot_l = Vector3(0.08, 0.1, -0.05)
	foot_r = Vector3(-0.08, -0.1, -0.05)
	hips = Vector3(0.0, 0.952, -0.052)
	tilt = Vector3.ZERO
	low = Vector3.ZERO
	high = Vector3(0.02, 0.0, 0.0)
	gaze = Vector3(0.0, 0.0, 0.0)
	flat = true
	hand = Vector3(-0.045, -0.088, 0.03)
	fingers = Vector3(0.03, -1.0, 0.1)
	axis = Vector3(1.0, 0.0, -0.25)
	elbow = Vector3(-0.35, 0.0, -1.0)
	left = Vector3(0.045, -0.088, 0.03)
	elbow_l = Vector3(0.35, 0.0, -1.0)
