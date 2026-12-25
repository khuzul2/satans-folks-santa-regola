extends Node
## Exact cuts on each body of the brigand, the watchman and the villager: the pieces of each body (which take no flesh
## wound), then per region 12 severing blows (how many slice cleanly, with a gap, or fail) and 12 light ones (how far a
## wound's points lie from the flesh). Headless:
## godot --headless --path . --fixed-fps 60 res://tools/capture/exact_model_check.tscn [-- --only=en_brigand]

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BODIES: Array[Array] = [[&"en_brigand", 0], [&"en_brigand", 1], [&"en_brigand", 2], [&"en_watchman", 0],
		[&"en_villager", 0], [&"en_villager", 1], [&"en_villager", 2], [&"en_villager", 3], [&"en_villager", 4]]
## [name, segments, parts]
const REGIONS: Array[Array] = [
	["torso", [0], [Enums.BodyPart.TORSO]],
	["arms", [3, 6, 4, 7], [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R, Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]],
	["legs", [9, 11, 10, 12], [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R, Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]],
	["head", [1], [Enums.BodyPart.HEAD]]]
const CUTS: int = 12
const FLOAT_M: float = 0.02

var _arena: CombatArena


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	ExactCuts.enabled = true
	ExactCuts.tuning().wait_ticks_max = 100000
	Game.new_game(1)
	Rng.configure(7, 1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for body: Array in BODIES:
		var id: StringName = body[0]
		var variant: int = body[1]
		if not only.is_empty() and String(id) != only:
			continue
		await _pieces(id, variant)
		for region: Array in REGIONS:
			await _region(id, variant, region)
	print("[MODEL] done")
	get_tree().quit()


func _spawn(id: StringName, variant: int) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 3.0), variant)
	await get_tree().physics_frame
	await get_tree().physics_frame
	a.set_physics_process(false)
	return a


func _pieces(id: StringName, variant: int) -> void:
	var a: CombatActor = await _spawn(id, variant)
	var mesh: MeshInstance3D = (a.get_node("Dismemberment") as Dismemberment).body_mesh()
	var name_: StringName = MeshSlicer.body_name(mesh.mesh)
	var e: ExactBody = ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(e._body.mesh as ArrayMesh)
	var gear: PackedByteArray = MeshSlicer.gear_components(src, name_)
	var count: PackedInt32Array = PackedInt32Array()
	count.resize(gear.size())
	for t: int in range(src.tri_seg.size()):
		count[src.tri_comp[t]] += 1
	var rows: PackedStringArray = PackedStringArray()
	for c: int in range(gear.size()):
		if count[c] >= 8:
			var box: AABB = _box(src, c)
			rows.append("%d%s%s(y%.2f x%.2f d%.2f)" % [count[c], ["body", "cloth", "rigid"][src.comp_kind[c]], "=gear" if gear[c] == 1 else "",
					box.get_center().y, box.get_center().x, box.size.length()])
	print("[MODEL] %s/%d %s: %d triangles, %d surfaces; pieces %s" % [id, variant, name_, src.tri_seg.size(),
			mesh.mesh.get_surface_count(), ", ".join(rows)])
	a.free()


func _box(src: MeshSlicer.Source, c: int) -> AABB:
	var out: AABB = AABB()
	var any: bool = false
	for t: int in range(src.tri_seg.size()):
		if src.tri_comp[t] != c:
			continue
		for j: int in range(3):
			var v: Vector3 = src.verts[src.indices[t * 3 + j]]
			out = out.expand(v) if any else AABB(v, Vector3.ZERO)
			any = true
	return out


func _blow(a: CombatActor, segment: int, i: int) -> BladePlane.Blow:
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, segment)
	var share: float = [0.35, 0.45, 0.55, 0.65][i % 4]
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], share)
	var axis: Vector3 = (a.skeleton.global_transform.basis * (line[1] - line[0])).normalized()
	var tilt: Vector3 = [Vector3(0.0, 0.25, 0.2), Vector3(0.3, -0.2, 0.0), Vector3(-0.25, 0.1, -0.3)][floori(float(i) / 4.0)]
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Content.weapon(&"wpn_sword").tags)
	blow.may_sever = true
	blow.may_part = true
	blow.plane = Plane((axis + tilt).normalized(), at)
	blow.eye = at + a.forward() * 1.2 + Vector3(0.0, 0.3, 0.0)
	blow.along = axis.cross((at - blow.eye).normalized()).normalized()
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - blow.along * 0.3, at + blow.along * 0.3])]
	return blow


func _info(a: CombatActor, kill: bool) -> HitInfo:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.HEAVY if kill else Enums.MoveKind.LIGHT
	info.damage = 42.0 if kill else 20.0
	info.tags = Content.weapon(&"wpn_sword").tags
	info.is_ire = kill
	info.direction = -a.forward()
	return info


func _result(part: Enums.BodyPart, kill: bool) -> HitResult:
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = part
	result.killed = kill
	result.wants_sever = kill
	result.damage_dealt = 40.0 if kill else 20.0
	return result


func _region(id: StringName, variant: int, region: Array) -> void:
	var clean: int = 0
	var gapped: int = 0
	var failed: int = 0
	var unbooked: int = 0
	var worst: float = 0.0
	var made: int = 0
	var floating: int = 0
	var farthest: float = 0.0
	var segments: Array = region[1]
	var parts: Array = region[2]
	for i: int in range(CUTS):
		var segment: int = segments[i % segments.size()]
		var part: Enums.BodyPart = parts[i % parts.size()]
		var a: CombatActor = await _spawn(id, variant)
		var e: ExactBody = ExactBody.of(a)
		e.on_hit(_blow(a, segment, i), _info(a, true), _result(part, true))
		if not e.pending():
			unbooked += 1
		else:
			e.flush()
			var r: MeshSlicer.Result = e.last_result
			if not r.ok:
				failed += 1
				print("[MODEL]   %s/%d %s cut %d failed: gap %.3f loops %d stray %d" % [id, variant, region[0], i, r.max_gap, r.loops, r.stray])
			elif r.clean:
				clean += 1
			else:
				gapped += 1
			worst = maxf(worst, r.max_gap if r.ok else 0.0)
		a.free()
		DismemberGuard.clear()
		a = await _spawn(id, variant)
		e = ExactBody.of(a)
		var src: MeshSlicer.Source = MeshSlicer.read(e._body.mesh as ArrayMesh)
		e.on_hit(_blow(a, segment, i), _info(a, false), _result(part, false))
		if e.last_wound != null:
			made += 1
			var off: float = _off_flesh(src, e.last_wound)
			farthest = maxf(farthest, off)
			floating += 1 if off > FLOAT_M else 0
		a.free()
		DismemberGuard.clear()
	print("[MODEL] %s/%d %s: cuts %d clean, %d with a gap (worst %.3f m), %d failed, %d not booked; light blows %d wounds, %d floating (farthest %.3f m)" % [
			id, variant, region[0], clean, gapped, worst, failed, unbooked, made, floating, farthest])


## The wound point that lies farthest from the flesh and cloth: from their triangles, in rest space.
func _off_flesh(src: MeshSlicer.Source, w: ExactWound) -> float:
	var worst: float = 0.0
	for p: Vector3 in w.points:
		var best: float = INF
		for t: int in range(src.tri_seg.size()):
			if src.colors[src.indices[t * 3]].a > 0.5:
				best = minf(best, _to_triangle(p, _rest(src, src.indices[t * 3]), _rest(src, src.indices[t * 3 + 1]),
						_rest(src, src.indices[t * 3 + 2])))
		worst = maxf(worst, best)
	return worst


static func _rest(src: MeshSlicer.Source, v: int) -> Vector3:
	return Vector3(src.rest[v * 3], src.rest[v * 3 + 1], src.rest[v * 3 + 2])


static func _to_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var face: Plane = Plane(a, b, c)
	if face.normal.length_squared() > 0.5:
		var on: Vector3 = face.project(p)
		var bary: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, a, b, c)
		if bary.x >= 0.0 and bary.y >= 0.0 and bary.z >= 0.0:
			return p.distance_to(on)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)),
			minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)),
			p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))
