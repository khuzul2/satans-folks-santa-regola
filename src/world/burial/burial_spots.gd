class_name BurialSpots
extends RefCounted
## Free ground round the graves for BurialDirector: where one who has come out of a pit stands, where a dead one hauled out of
## it is laid, and where the hand bier goes. All clear of the openings and heaps, the crosses and old graves, the dead, the bier
## and people. Points are in the church's frame (`churchyard`), squared rectangles where the thing is turned.

const BODY_HALF: Vector2 = Vector2(0.55, 1.05)      # a lying man about his middle, arms spread (x) and feet to hands (y)
const STAND_M: float = 0.35                          # round one who stands, to things
const APART_M: float = 0.6                           # ...and to other people
const STEP_M: float = 0.3
const STEPS: int = 9
const ALONG: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 2.6, -2.6]
const BIER_HALF: Vector2 = Vector2(1.2, 0.55)        # in the common grave's frame: it lies along the pit
const BIER_PLACES: Array[Vector2] = [BurialDirector.BIER_LOCAL, Vector2(2.2, 3.1), Vector2(-2.2, 3.1), Vector2(0.0, 4.2), Vector2(2.2, 4.2),
		Vector2(-2.2, 4.2), Vector2(3.9, 2.2), Vector2(-3.0, 2.2)]
const SWING_AREA: Rect2 = Rect2(-2.2, 1.1, 4.4, 1.3)     # where the two stand to swing one in, in the common grave's frame


## Where a lying body goes: its middle, and the way from its feet to its head.
class Lie:
	var mid: Vector2 = Vector2.ZERO
	var way: Vector2 = Vector2(0.0, 1.0)


static func yard_rect(s: BurialRules.Site, rect: Rect2) -> Rect2:
	return PitCuts.world_rect(Transform3D(Basis(Vector3.UP, s.yaw), Vector3(s.at.x, 0.0, s.at.y)), rect)


## The spoil heap a grave of its own gets, in its frame.
static func heap_of(s: BurialRules.Site) -> Rect2:
	var out: Rect2 = BurialDirector.HEAP_RECT
	if s.heap < 0.0:
		out.position.x = -BurialDirector.HEAP_RECT.end.x
	return out


## Everything nobody lies or stands on this morning.
static func things(dir: BurialDirector) -> Array[Rect2]:
	var out: Array[Rect2] = BurialDirector.props()
	out.append(BurialRules.TOWER)
	out.append(BurialRules.tuning().nave)
	var filled: int = mini(BurialRules.burials_before(Game.state.valley.burial_days, Clock.day()), BurialRules.tuning().plots)
	for i: int in range(maxi(filled, dir.plot + 1)):           # today's cross is not set yet: its place is kept for it
		var s: BurialRules.Site = BurialRules.site(i)
		out.append(Rect2(BurialRules.head_of(s) - Vector2(0.3, 0.3), Vector2(0.6, 0.6)))
		if i < filled:
			out.append(BurialRules.old_ground(s))
	if dir.plot >= 0:
		var own: BurialRules.Site = dir.site_now()
		out.append(yard_rect(own, BurialDirector.PIT_OPEN.grow(0.08)))
		out.append(yard_rect(own, heap_of(own)))
	if dir.common != null or dir.facts.extras > 0:
		var c: BurialRules.Site = BurialRules.common_site()
		out.append(yard_rect(c, BurialDirector.COMMON_OPEN.grow(0.08)))
		out.append(yard_rect(c, CommonGrave.HEAP))
	out.append_array(dir.dead_rects())
	return out


## Where people are, but for `except`.
static func people(dir: BurialDirector, except: Node3D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var tree: SceneTree = dir.get_tree()
	var nodes: Array[Node] = tree.get_nodes_in_group(&"combat_actor")
	var player: Node = tree.get_first_node_in_group(GroupNames.PLAYER)
	if player != null:
		nodes.append(player)
	for n: Node in nodes:
		var body: Node3D = n as Node3D
		if body == null or body == except:
			continue
		var at: Vector3 = body.global_position
		var actor: CombatActor = n as CombatActor
		if actor != null and actor.body == CombatActor.Body.DEAD:
			at = actor.global_transform * BurialDirector.DEATH_REACH
		var local: Vector3 = dir.to_local(at)
		out.append(Vector2(local.x, local.z))
	return out


static func _inside(p: Vector2, rects: Array[Rect2], margin: float) -> bool:
	for r: Rect2 in rects:
		if r.grow(margin).has_point(p):
			return true
	return false


static func _near(p: Vector2, others: Array[Vector2], least: float) -> bool:
	for q: Vector2 in others:
		if p.distance_to(q) < least:
			return true
	return false


static func _opening(in_common: bool) -> Rect2:
	return BurialDirector.COMMON_OPEN if in_common else BurialDirector.PIT_OPEN


## The nearest free ground to stand on beside a pit, from `from` (churchyard), for `who`: out of the wall round it, and reached
## without a step over the opening.
static func stand(dir: BurialDirector, from: Vector2, s: BurialRules.Site, in_common: bool, who: Node3D) -> Vector2:
	var open: Rect2 = _opening(in_common)
	var p: Vector2 = s.to_grave(from)
	var rects: Array[Rect2] = things(dir)
	var others: Array[Vector2] = people(dir, who)
	var spots: Array[Vector2] = []
	for k: int in range(STEPS):
		var out: float = BurialDirector.RIM_OUT_M + k * STEP_M
		for a: float in ALONG:
			var x: float = clampf(p.x, -open.size.x * 0.3, open.size.x * 0.3) + a
			var z: float = clampf(p.y, -open.size.y * 0.4, open.size.y * 0.4) + a
			spots.append_array([Vector2(open.position.x - out, z), Vector2(open.end.x + out, z),
					Vector2(x, open.position.y - out), Vector2(x, open.end.y + out)] as Array[Vector2])
	var best: Vector2 = Vector2.INF
	var fallback: Vector2 = Vector2(p.x, open.end.y + BurialDirector.RIM_OUT_M)
	var best_m: float = INF
	for q: Vector2 in spots:
		var m: float = q.distance_to(p)
		if m >= best_m:
			continue
		var yard: Vector2 = s.to_yard(q)
		if not BurialRules.tuning().yard.has_point(yard) or _inside(yard, rects, STAND_M) or _near(yard, others, APART_M):
			continue
		if not open.has_point(p) and BurialRules.crosses_rect(p, q, open):
			continue
		best = q
		best_m = m
	return s.to_yard(fallback if best == Vector2.INF else best)


## Where one who died in a pit is laid: beside it, along its edge, the whole of him on free ground.
static func lie(dir: BurialDirector, from: Vector2, s: BurialRules.Site, in_common: bool, who: Node3D) -> Lie:
	var open: Rect2 = _opening(in_common)
	var p: Vector2 = s.to_grave(from)
	var rects: Array[Rect2] = things(dir)
	var others: Array[Vector2] = people(dir, who)
	var best: Lie = null
	var best_m: float = INF
	for normal: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var edge: float = open.size.x * 0.5 if normal.x != 0.0 else open.size.y * 0.5
		var tangent: Vector2 = Vector2(-normal.y, normal.x)
		for k: int in range(STEPS):
			var out: float = edge + 0.15 + BODY_HALF.x + k * STEP_M
			for a: float in ALONG:
				var mid: Vector2 = normal * out + tangent * a
				var m: float = mid.distance_to(p)
				if m >= best_m or not _free_lie(s, mid, tangent, rects, others):
					continue
				best_m = m
				best = Lie.new()
				best.mid = s.to_yard(mid)
				best.way = s.to_yard(mid + tangent * (1.0 if a >= 0.0 else -1.0)) - best.mid
	if best == null:                                  # no free ground at all: at the foot of the pit
		best = Lie.new()
		best.mid = s.to_yard(Vector2(0.0, open.end.y + 0.15 + BODY_HALF.x))
		best.way = s.to_yard(Vector2(1.0, 0.0)) - s.at
	return best


static func _free_lie(s: BurialRules.Site, mid: Vector2, along: Vector2, rects: Array[Rect2], others: Array[Vector2]) -> bool:
	var across: Vector2 = Vector2(-along.y, along.x)
	for u: int in range(-1, 2):
		for v: int in range(-2, 3):
			var yard: Vector2 = s.to_yard(mid + across * (BODY_HALF.x * u) + along * (BODY_HALF.y * v * 0.5))
			if not BurialRules.tuning().yard.has_point(yard) or _inside(yard, rects, 0.05) or _near(yard, others, STAND_M):
				return false
	return true


## Where the hand bier stands by the common grave, in that grave's frame: clear of the morning's own grave, its heap and the
## places of those who work there.
static func bier(dir: BurialDirector) -> Vector2:
	var c: BurialRules.Site = BurialRules.common_site()
	var taken: Array[Rect2] = BurialDirector.props()
	var filled: int = mini(BurialRules.burials_before(Game.state.valley.burial_days, Clock.day()), BurialRules.tuning().plots)
	for i: int in range(filled):
		taken.append(BurialRules.old_ground(BurialRules.site(i)))
	var points: Array[Vector2] = []
	if dir.plot >= 0:
		var own: BurialRules.Site = dir.site_now()
		taken.append(yard_rect(own, BurialDirector.PIT_OPEN.grow(0.08)))
		taken.append(yard_rect(own, heap_of(own)))
		for v: Vector3 in GravePit.STANDS.values():
			points.append(own.to_yard(Vector2(v.x, v.y)))
		points.append_array([own.to_yard(BurialCrew.REST_A), own.to_yard(BurialCrew.REST_B),
				own.to_yard(Vector2(BurialDirector.OWN_DEAD_X, -0.6)), own.to_yard(Vector2(BurialDirector.OWN_DEAD_X, 0.6))] as Array[Vector2])
	for v: Vector3 in BurialCrew.COMMON_STANDS.values():
		points.append(c.to_yard(Vector2(v.x, v.y)))
	for v: Vector2 in BurialCrew.COMMON_REST:
		points.append(c.to_yard(v))
	for at: Vector2 in BIER_PLACES:
		var rect: Rect2 = yard_rect(c, Rect2(at - BIER_HALF, BIER_HALF * 2.0))
		if BurialRules.tuning().yard.encloses(rect) and not taken.any(func(r: Rect2) -> bool: return r.intersects(rect)) \
				and not points.any(func(p: Vector2) -> bool: return rect.grow(0.4).has_point(p)):
			return at
	return BIER_PLACES[0]
