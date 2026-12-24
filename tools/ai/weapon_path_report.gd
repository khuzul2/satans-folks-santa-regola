extends Node3D
## Developer report (P3-50): what a grip of the weapon does to its path. For every attack clip of an armed body: how far in front of the body the
## tip comes (whole clip, and inside the hit window), its height at the peak of the windup, its speed when the hit starts, beside the attack's
## reach_m; and for the attacks and idle, walk, run, block: in how many of the sampled poses the weapon passes through the body (by the bone that
## moves the skin there) or the ground. For a blade also how its edge meets the blow (P3-51): the angle between the way it cuts and its wide
## side, 0 the edge leads, 90 the flat does; the mean over the hit window (the fast part of the swing weighs most) and at the hit's start. The pose is the one that is drawn: clip, then torch and weapon grip.
## Run: python tools/gd.py tool res://tools/ai/weapon_path_report.tscn [--ids=en_brigand:0,en_zealot] [--grips=content,none,<HandGripDef .tres>,..]

const IDS: String = "en_brigand:0,en_brigand:1,en_brigand:2,en_zealot"
const LOGICAL: Array[StringName] = [&"idle", &"walk", &"run", &"block"]
const SAMPLES: int = 24                     # poses per clip looked at for what the weapon passes through
const DT: float = 1.0 / 120.0
const SLICES: int = 10                      # of the weapon along its length: a pass-through is looked for along each slice's outline
const OWN_HAND: Array[String] = ["hand_r", "thumb", "index", "middle", "ring", "pinky"]

var _skin_verts: PackedVector3Array = PackedVector3Array()
var _skin_bones: PackedInt32Array = PackedInt32Array()          # skeleton bones, 4 a vertex
var _skin_binds: Array[Transform3D] = []                         # 4 a vertex
var _skin_weights: PackedFloat32Array = PackedFloat32Array()
var _tris: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.trim_prefix("--%s=" % key)
	return fallback


func _run() -> void:
	for entry: String in _arg("ids", IDS).split(","):
		for grip: String in _arg("grips", "none,content").split(","):
			WeaponTip._cache.clear()                   # kept by archetype id: every grip has a tip of its own
			WindupProfile._measure_cache.clear()
			var a: CombatActor = (load("res://scenes/actors/%s.tscn" % entry.get_slice(":", 0)) as PackedScene).instantiate() as CombatActor
			a.variant = entry.get_slice(":", 1).to_int() if entry.contains(":") else 0
			if grip != "content":
				var def: ArchetypeDef = (Content.get_def(a.archetype_id) as ArchetypeDef).duplicate() as ArchetypeDef
				def.weapon_grip = null if grip == "none" else load(grip) as HandGripDef
				a.archetype = def
			add_child(a)
			a.set_physics_process(false)
			a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			print("== %s  grip: %s" % [entry, grip.get_file()])
			_read_skin(a)
			_report(a)
			a.queue_free()
			await get_tree().process_frame
	get_tree().quit(0)


func _pose(a: CombatActor, clip: StringName, at: float) -> Transform3D:
	a.animator.play(clip, 1.0, true)
	a.animator.tick(5.0)
	a.animator.tree.advance(0.0)
	a.animator.tree.advance(at)
	if a.torch_grip != null:
		a.torch_grip.settle()
		a.torch_grip.apply(0.0)
	if a.weapon_grip != null:
		a.weapon_grip.apply(0.0)
	return a.skeleton.global_transform * a.skeleton.get_bone_global_pose(a.skeleton.find_bone(a.archetype.hand_bone)) * ActorGrip.weapon_place(a.archetype)


func _report(a: CombatActor) -> void:
	var outline: Array[PackedVector3Array] = _outline(a)
	var tip: Vector3 = outline[outline.size() - 1][0]
	for v: Vector3 in _faces(a):
		tip = v if v.length() > tip.length() else tip
	for atk: AttackDef in a.archetype.attacks:
		var plan: Brain.Plan = a.brain._plan(atk)
		var length: float = a.animator.length_of(atk.clip)
		var far: float = -INF
		var far_hit: float = -INF
		var speed: float = 0.0
		var n: int = ceili(length / DT)
		for i: int in range(n + 1):
			var t: float = minf(float(i) * DT, length)
			var p: Vector3 = a.to_local(_pose(a, atk.clip, t) * tip)
			far = maxf(far, -p.z)
			if t >= plan.hit_s and t <= plan.hit_s + plan.active:
				far_hit = maxf(far_hit, -p.z)
		speed = (_pose(a, atk.clip, plan.hit_s + DT) * tip).distance_to(_pose(a, atk.clip, plan.hit_s - DT) * tip) / (2.0 * DT)
		var edge: String = _edge(a, atk.clip, plan.hit_s, plan.hit_s + plan.active)
		var top: Vector3 = a.to_local(_pose(a, atk.clip, plan.apex_s) * tip)
		print("%-22s reach %.2f | tip forward %.2f, in the hit window %.2f | at the peak of the windup (%.2f s) height %.2f | speed at the hit %.1f m/s, highest %.1f%s | through: %s" % [
				atk.clip, atk.reach_m, far, far_hit, plan.apex_s, top.y, speed, _fastest(a, atk.clip, length, tip), edge, _through(a, atk.clip, outline)])
	for l: StringName in LOGICAL:
		if a.clip_of(l) != &"":
			print("%-22s through: %s" % ["%s (%s)" % [l, a.clip_of(l)], _through(a, a.clip_of(l), outline)])


## The highest speed of the tip anywhere in the clip.
func _fastest(a: CombatActor, clip: StringName, length: float, tip: Vector3) -> float:
	var top: float = 0.0
	var last: Vector3 = _pose(a, clip, 0.0) * tip
	for i: int in range(1, ceili(length / DT)):
		var now: Vector3 = _pose(a, clip, float(i) * DT) * tip
		top = maxf(top, now.distance_to(last) / DT)
		last = now
	return top


## How the edge of a blade meets the blow between two times of the clip; "" for a weapon without one. The blade is looked at three quarters up.
func _edge(a: CombatActor, clip: StringName, from: float, to: float) -> String:
	var box: AABB = AABB()
	var high: float = 0.0
	for v: Vector3 in _faces(a):
		high = maxf(high, v.y)
	for v: Vector3 in _faces(a):
		if v.y > high * 0.4:
			box = AABB(v, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(v)
	if minf(box.size.x, box.size.z) * 2.5 > maxf(box.size.x, box.size.z):
		return ""
	var wide: Vector3 = Vector3.RIGHT if box.size.x > box.size.z else Vector3.BACK
	var at: Vector3 = Vector3(0.0, high * 0.75, 0.0)
	var sum: float = 0.0
	var weights: float = 0.0
	var first: float = -1.0
	for i: int in range(floori((to - from) / DT) + 1):
		var t: float = from + float(i) * DT
		var before: Vector3 = _pose(a, clip, t - DT) * at
		var way: Vector3 = _pose(a, clip, t + DT) * at - before
		var now: Basis = _pose(a, clip, t).basis.orthonormalized()
		way -= now.y * way.dot(now.y)
		if way.length() < 0.0001:
			continue
		var side: float = way.dot(now.x if wide == Vector3.RIGHT else now.z)
		var turned: float = rad_to_deg(acos(clampf(absf(side) / way.length(), 0.0, 1.0)))
		first = turned if first < 0.0 else first
		sum += turned * way.length()
		weights += way.length()
	return " | edge off the blow %.0f deg, at the hit's start %.0f" % [sum / maxf(weights, 0.0001), first]


func _faces(a: CombatActor) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for node: Node in a.weapon_node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var to_weapon: Transform3D = a.weapon_node.global_transform.affine_inverse() * mi.global_transform
		for v: Vector3 in mi.mesh.get_faces():
			out.append(to_weapon * v)
	return out


## Per slice boundary along the weapon: its middle and four points of its section there (the median reach, so that thorns do not count).
func _outline(a: CombatActor) -> Array[PackedVector3Array]:
	var verts: PackedVector3Array = _faces(a)
	var lo: float = INF
	var hi: float = -INF
	for v: Vector3 in verts:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var out: Array[PackedVector3Array] = []
	for s: int in range(SLICES + 1):
		var y: float = lerpf(lo + 0.01, hi - 0.01, float(s) / float(SLICES))
		var far: Array[float] = []
		for v: Vector3 in verts:
			if absf(v.y - y) < (hi - lo) / float(SLICES):
				far.append(Vector2(v.x, v.z).length())
		far.sort()
		var r: float = 0.8 * far[far.size() / 2] if not far.is_empty() else 0.0
		out.append(PackedVector3Array([Vector3(0.0, y, 0.0), Vector3(r, y, 0.0), Vector3(0.0, y, r), Vector3(-r, y, 0.0), Vector3(0.0, y, -r)]))
	return out


func _read_skin(a: CombatActor) -> void:
	_skin_verts.clear()
	_skin_bones.clear()
	_skin_binds.clear()
	_skin_weights.clear()
	_tris.clear()
	for node: Node in a.skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.skin == null:
			continue
		var of_bind: PackedInt32Array = PackedInt32Array()
		for b: int in range(mi.skin.get_bind_count()):
			var named: StringName = mi.skin.get_bind_name(b)
			of_bind.append(a.skeleton.find_bone(named) if named != &"" else mi.skin.get_bind_bone(b))
		for s: int in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var first: int = _skin_verts.size()
			var per: int = bones.size() / verts.size()
			_skin_verts.append_array(verts)
			for i: int in range(verts.size()):
				for k: int in range(4):
					var b: int = bones[i * per + k]
					_skin_bones.append(of_bind[b])
					_skin_binds.append(mi.skin.get_bind_pose(b))
					_skin_weights.append(weights[i * per + k])
			for i: int in index:
				_tris.append(first + i)


## "lowerarm_r 5, thigh_r 2 (of 24)": the poses of a clip in which the weapon crosses the skin there, [with which stretch of its length]; "-" for none.
func _through(a: CombatActor, clip: StringName, outline: Array[PackedVector3Array]) -> String:
	var hits: Dictionary[String, int] = {}
	var from_y: Dictionary[String, float] = {}
	var to_y: Dictionary[String, float] = {}
	for f: int in range(SAMPLES):
		var weapon: Transform3D = _pose(a, clip, a.animator.length_of(clip) * float(f) / float(SAMPLES))
		var skel: Transform3D = a.skeleton.global_transform
		var poses: Array[Transform3D] = []
		for b: int in range(a.skeleton.get_bone_count()):
			poses.append(skel * a.skeleton.get_bone_global_pose(b))
		var now: PackedVector3Array = PackedVector3Array()
		for i: int in range(_skin_verts.size()):
			var p: Vector3 = Vector3.ZERO
			for k: int in range(4):
				var w: float = _skin_weights[i * 4 + k]
				if w > 0.0:
					p += w * (poses[_skin_bones[i * 4 + k]] * (_skin_binds[i * 4 + k] * _skin_verts[i]))
			now.append(p)
		var bounds: AABB = AABB(weapon * outline[0][0], Vector3.ZERO)
		for ring: PackedVector3Array in outline:
			for p: Vector3 in ring:
				bounds = bounds.expand(weapon * p)
		var near: PackedInt32Array = PackedInt32Array()
		for t: int in range(0, _tris.size(), 3):
			if bounds.intersects(AABB(now[_tris[t]], Vector3.ZERO).expand(now[_tris[t + 1]]).expand(now[_tris[t + 2]]).grow(0.001)):
				near.append(t)
		var seen: Dictionary[String, bool] = {}
		for s: int in range(outline.size() - 1):
			for k: int in range(5):
				var from: Vector3 = weapon * outline[s][k]
				var to: Vector3 = weapon * outline[s + 1][k]
				if minf(from.y, to.y) < a.global_position.y - 0.02:
					seen["ground"] = true
				var box: AABB = AABB(from, Vector3.ZERO).expand(to).grow(0.001)
				for t: int in near:
					var x: Vector3 = now[_tris[t]]
					var y: Vector3 = now[_tris[t + 1]]
					var z: Vector3 = now[_tris[t + 2]]
					if not box.intersects(AABB(x, Vector3.ZERO).expand(y).expand(z).grow(0.0001)):
						continue
					if Geometry3D.segment_intersects_triangle(from, to, x, y, z) != null:
						var hit: String = _part(a, _tris[t])
						seen[hit] = true
						from_y[hit] = minf(from_y[hit] if from_y.has(hit) else INF, outline[s][0].y)
						to_y[hit] = maxf(to_y[hit] if to_y.has(hit) else -INF, outline[s + 1][0].y)
		for part: String in seen:
			hits[part] = hits.get(part, 0) + 1
	hits.erase("own hand")
	if hits.is_empty():
		return "-"
	var words: PackedStringArray = PackedStringArray()
	for part: String in hits:
		words.append("%s %d%s" % [part, hits[part], " [%.2f to %.2f]" % [from_y[part], to_y[part]] if from_y.has(part) else ""])
	words.sort()
	return "%s (of %d)" % [", ".join(words), SAMPLES]


func _part(a: CombatActor, vert: int) -> String:
	var best: int = 0
	for k: int in range(1, 4):
		if _skin_weights[vert * 4 + k] > _skin_weights[vert * 4 + best]:
			best = k
	var bone: String = a.skeleton.get_bone_name(_skin_bones[vert * 4 + best])
	for own: String in OWN_HAND:
		if bone == own or (bone.begins_with(own) and bone.ends_with("_r")):
			return "own hand"
	return bone
