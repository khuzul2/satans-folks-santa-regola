extends ExactCase
## The pitchfork's holes against the DRAWN tines (exact cuts): every tine that goes into the body leaves its hole where it
## goes in, a tine that misses leaves none, and a blow that no drawn tine touches lands the whole fork, its tines their own
## spacing apart. The paths are read tick by tick from BladePlane.tine_paths() and tried on the posed skin here, apart from
## ExactBody's own search. SFSR_FORK_FULL=1 in the environment: all seven bodies and nine blows, with the table printed.

const TINE_M: float = 0.25          # how much of the drawn shaft, back from the tip, is a tine
const NEAR_M: float = 0.02
const FOES: Array[StringName] = [&"en_brigand", &"en_penitent", &"en_struck", &"en_sister"]
const ALL_FOES: Array[StringName] = [&"en_brigand", &"en_villager", &"en_watchman", &"en_penitent", &"en_struck", &"en_sister",
		&"en_revived"]
## distance, sideways, heavy
const BLOWS: Array[Vector3] = [Vector3(1.3, 0.0, 0.0), Vector3(1.55, 0.16, 0.0), Vector3(1.8, 0.0, 0.0), Vector3(1.3, 0.0, 1.0),
		Vector3(1.8, -0.1, 1.0)]
const ALL_BLOWS: Array[Vector3] = [Vector3(1.3, 0.0, 0.0), Vector3(1.55, 0.0, 0.0), Vector3(1.8, 0.0, 0.0),
		Vector3(1.55, 0.16, 0.0), Vector3(1.55, -0.16, 0.0), Vector3(1.3, 0.0, 1.0), Vector3(1.55, 0.12, 1.0),
		Vector3(1.8, -0.1, 1.0), Vector3(1.55, 0.0, 1.0)]

var _table: Dictionary[String, int] = {}
var _off: PackedFloat32Array = PackedFloat32Array()
var _spread: float = 0.0             # the widest two holes of one blow


## Where the segment a..b crosses the posed mesh, and whether each crossing is on gear.
func _crossings(src: MeshSlicer.Source, posed: PackedVector3Array, tris: PackedInt32Array, a: Vector3, b: Vector3,
		flesh: PackedVector3Array, gear: PackedVector3Array) -> void:
	var long: float = a.distance_to(b)
	var dir: Vector3 = (b - a) / maxf(long, 0.000001)
	for t: int in tris:
		# (a ray of unit length, then the length checked: Geometry3D's segment test drops small triangles met at a slant)
		var hit: Variant = Geometry3D.ray_intersects_triangle(a, dir, posed[src.indices[t * 3]], posed[src.indices[t * 3 + 1]],
				posed[src.indices[t * 3 + 2]])
		if hit == null:
			continue
		var at: Vector3 = hit
		if (at - a).dot(dir) > long:
			continue
		if src.colors[src.indices[t * 3]].a < 0.5:
			gear.append(at)
		else:
			flesh.append(at)


func _count(key: String) -> void:
	_table[key] = _table.get(key, 0) + 1


func _nearest(points: PackedVector3Array, at: Vector3) -> float:
	var out: float = INF
	for p: Vector3 in points:
		out = minf(out, p.distance_to(at))
	return out


func _one_blow(id: StringName, c: Vector3) -> void:
	_step(150)
	_p.set_look(0.0, -0.12)
	var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(c.y, 0.0, -c.x), _p.global_position, 0)
	for i: int in range(4):
		await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 100000.0
	var had: int = a.hits_taken
	var attack: Array[StringName] = [InputActions.ATTACK]
	_p.stamina.value = 100.0
	_p.stamina.winded_left = 0.0
	_step(1, attack, attack)
	if c.z > 0.0:
		_step(34, attack)
	var tips: Array[PackedVector3Array] = []    # per tick, one of each tine
	var roots: Array[PackedVector3Array] = []
	var src: MeshSlicer.Source = null
	var posed: PackedVector3Array = PackedVector3Array()
	var counted: bool = false
	var landing: ExactBody.Landing = null
	for i: int in range(120):
		_step(1)
		var drawn: Array[PackedVector3Array] = BladePlane.tine_paths()
		if drawn.size() == 3 and (_p.combat.phase == PlayerCombat.Phase.ACTIVE or counted):
			tips.append(PackedVector3Array([drawn[0][1], drawn[1][1], drawn[2][1]]))
			roots.append(PackedVector3Array([drawn[0][0], drawn[1][0], drawn[2][0]]))
		await _tree.physics_frame
		if not counted and a.hits_taken > had:
			counted = true
			var e: ExactBody = _exact(a)
			src = MeshSlicer.read(e._body.mesh as ArrayMesh)
			posed = MeshSlicer.skin(src, e._seen_pose())
			var world: Transform3D = a.skeleton.global_transform
			for v: int in range(posed.size()):
				posed[v] = world * posed[v]
			if not e._fork_blows.is_empty():
				landing = e._fork_blows[0]
		if counted and _exact(a)._fork_blows.is_empty():
			break
	if not counted:
		a.free()
		return
	_count("blows")
	# the holes are laid on the body as it is drawn with the blow, a tick after it is counted (a flinch moves it 0.1 m in
	# that tick): the same pose here, taken from the blow once it has landed; the search on it is still this test's own
	if landing != null:
		posed = MeshSlicer.skin(src, landing.seen)
		for v: int in range(posed.size()):
			posed[v] = a.skeleton.global_transform * posed[v]
	var exact: ExactBody = _exact(a)
	exact.flush()
	var holes: PackedVector3Array = PackedVector3Array()
	if exact.last_wound != null:
		for p: Vector3 in exact.last_posed:
			holes.append(a.skeleton.global_transform * p)
	for h: Vector3 in holes:
		for other: Vector3 in holes:
			_spread = maxf(_spread, h.distance_to(other))
	var tris: PackedInt32Array = PackedInt32Array()
	for t: int in range(src.tri_seg.size()):
		if src.tri_cap[t] < 0:
			tris.append(t)
	var reached: Array[PackedVector3Array] = []
	var touched: int = 0
	for k: int in range(3):
		var flesh: PackedVector3Array = PackedVector3Array()
		var gear: PackedVector3Array = PackedVector3Array()
		for i: int in range(tips.size()):
			var tip: Vector3 = tips[i][k]
			var root: Vector3 = roots[i][k]
			_crossings(src, posed, tris, tip + (root - tip).normalized() * TINE_M, tip, flesh, gear)
			if i > 0:
				_crossings(src, posed, tris, tips[i - 1][k], tip, flesh, gear)
		var all: PackedVector3Array = flesh.duplicate()
		all.append_array(gear)
		reached.append(all)
		_count("tines")
		if all.is_empty():
			continue
		if flesh.is_empty():
			_count("gear only")
		else:
			touched += 1
		var near: float = _nearest(holes, all[0])
		for p: Vector3 in all:
			near = minf(near, _nearest(holes, p))
		if not flesh.is_empty():
			_count("touching, holed" if near <= NEAR_M else "touching, no hole")
			assert_true(near <= NEAR_M, "%s %s: tine %d goes in and leaves no hole (nearest %.3f m)" % [id, c, k, near])
	var on_gear: bool = not holes.is_empty()          # holes on gear that lies on the body, where a tine meets it
	for h: Vector3 in holes:
		var off: float = INF
		for k: int in range(3):
			off = minf(off, _nearest(reached[k], h))
		on_gear = on_gear and off <= NEAR_M
	if touched > 0 or on_gear:
		for h: Vector3 in holes:
			var off: float = INF
			for k: int in range(3):
				off = minf(off, _nearest(reached[k], h))
			_off.append(off)
			_count("holes near a tine" if off <= NEAR_M else "holes off")
			assert_true(off <= NEAR_M, "%s %s: a hole %.3f m from where any tine goes in" % [id, c, off])
	else:
		_count("blows no tine touches")
		assert_false(holes.is_empty(), "%s %s: a counted blow leaves a wound" % [id, c])
		# the fork's own shape: seen along the shaft, the holes lie as far apart as tines do
		var along: Vector3 = (tips[-1][1] - roots[-1][1]).normalized()
		var spans: PackedFloat32Array = PackedFloat32Array()
		for k: int in range(3):
			var gap: Vector3 = tips[-1][k] - tips[-1][(k + 1) % 3]
			spans.append((gap - along * gap.dot(along)).length())
		for i: int in range(holes.size()):
			for j: int in range(i + 1, holes.size()):
				var gap: Vector3 = holes[i] - holes[j]
				var apart: float = (gap - along * gap.dot(along)).length()
				var best: float = INF
				for s: float in spans:
					best = minf(best, absf(apart - s))
				assert_true(best < 0.04, "%s %s: two holes %.3f m apart, the tines %s" % [id, c, apart, spans])
	a.free()
	DismemberGuard.clear()


func test_the_fork_holes_lie_where_the_drawn_tines_go_in() -> void:
	var full: bool = OS.get_environment("SFSR_FORK_FULL") == "1"
	var foes: Array[StringName] = ALL_FOES if full else FOES
	var blows: Array[Vector3] = ALL_BLOWS if full else BLOWS
	_table.clear()
	_off.clear()
	for id: StringName in foes:
		await _setup(FORK)
		for c: Vector3 in blows:
			await _one_blow(id, c)
	_off.sort()
	if full and not _off.is_empty():
		print("[FORK] %s" % _table)
		print("[FORK] hole to its tine: median %.3f p90 %.3f max %.3f of %d" % [_off[floori(_off.size() / 2.0)],
				_off[floori(_off.size() * 0.9)], _off[-1], _off.size()])
		print("[FORK] widest two holes of a blow: %.3f m" % _spread)
		var cost: PackedInt32Array = ExactBody.stats["fork_land"].duplicate()
		cost.sort()
		print("[FORK] landing, us: median %d max %d" % [cost[floori(cost.size() / 2.0)], cost[-1]])
	var hit: int = _table.get("blows", 0)
	assert_true(hit >= foes.size() * 3, "blows that hit: %s" % _table)
