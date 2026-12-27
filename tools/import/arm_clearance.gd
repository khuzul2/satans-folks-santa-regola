class_name ArmClearance
extends RefCounted
## Keeps forearms and hands out of the trunk. The clips were made for the slim first bodies; on the detailed ones, with their coats, breastplates and
## capes, a blow that follows through across the chest ran up to 30 cm through it. For every body that wears a clip the front of its trunk is
## measured, and where an arm runs into it elbow and wrist are moved out until the arm lies on the cloth. Shoulder and elbow follow by inverse
## kinematics; the hand keeps its turn in the world, so the weapon's edge leads as before. Two hands on one shaft move as one. The move swells and
## fades over SMOOTH_S, and a clip that begins or ends in the fighting stance still does. Legs, trunk, timing and hit windows stay as they are.
## enemy_clip_libraries.gd calls it for each library it builds.

const TRUNK: Array[StringName] = [&"pelvis", &"spine_01", &"spine_02", &"spine_03"]
const SIDES: Array[String] = ["l", "r"]
const CELL_M: float = 0.02
const TRUNK_SHARE: float = 0.85       # a vertex this much on the trunk's bones belongs to its front (no sleeves, no cloak on the arm)
const LIMB_M: float = 0.035           # half a forearm in its sleeve
const HZ: float = 60.0
const SMOOTH_S: float = 0.1           # the move's bell curve
const ROUNDS: int = 24
const EAGER: float = 1.25             # share of the missing move that a round adds (the smoothing takes some of it)
const MOVE_MAX_M: float = 0.6
const BEHIND_M: float = 0.5           # an arm that lies across the back came through the body, too
const ELBOW_EVERY: int = 6            # rounds after which the elbows are placed anew: turned round the line from shoulder to wrist...
const ELBOW_WAYS: int = 36            # ...to one of so many places
const ELBOW_COST: float = 4.0         # what a turn by one radian may cost, in square centimetres of depth...
const ELBOW_SPEED_COST: float = 400.0       # ...and one radian more than the clip has it between two looks, 1/30 s apart
const ELBOW_S: float = 0.07
const LEAVE_M: float = 0.07           # a clip whose arms run in no deeper, LIMB_M counted, is left alone...
const DONE_M: float = 0.03            # ...the others are cleared to this
const SAMPLES: int = 7                # from the elbow to the palm, one fifth of a forearm past the wrist
const STANCE_DEG: float = 2.0         # trunk and legs this near the stance's: the clip begins (or ends) in it...
const STANCE_S: float = 0.18          # ...and its arms come from there in this time
const ON_SHAFT_M: float = 0.05        # a left palm this near the shaft holds it, one twice as far off does not
const JOIN_S: float = 0.07
const HANDS_APART_M: float = 0.1
const SLIDE_MAX_M: float = 0.16
const SLIDE_S: float = 0.1
const ROLL_S: float = 0.06            # an upper arm that turns about itself does so over this
const WRIST_DEG: Vector2 = Vector2(45.0, 65.0)      # a wrist takes up the first of the forearm's turn whole, and never more than the second
const SHOULDER_M: float = 0.08          # a shoulder comes forward with a hand that is moved forward, by up to this
const SHOULDER_SOFT_M: float = 0.03
const REACH: Vector2 = Vector2(0.96, 0.985)         # an arm longer than the first share of its length nears the second ever slower
const BENT_M: Vector2 = Vector2(0.02, 0.07)         # an elbow this near the line from shoulder to wrist shows no side: the moments around it do
const BEND_S: float = 0.06


class Body:
	var skeleton: Skeleton3D
	var front: Dictionary[Vector2i, float] = {}      # cell of the rest pose (x, y) -> farthest z of the trunk
	var half: Dictionary[int, float] = {}            # row -> half its width
	var floors: PackedFloat32Array = PackedFloat32Array()      # rest height where each bone of TRUNK begins


class Pose:
	var trunk: Array[Transform3D] = []      # model space -> rest space, by bone of TRUNK
	var chest: Quaternion                   # rest space of the chest -> model space; the moves are kept in the former
	var collar: Vector3                     # where the collarbone begins (the shoulder itself, for a clip that doesn't move it)
	var shoulder: Vector3
	var elbow: Vector3
	var wrist: Vector3
	var bend: Vector3                       # the side of the elbow, square to the line from shoulder to wrist


class Grip:                                 # frame by frame
	var on: PackedFloat32Array = PackedFloat32Array()        # how far the left hand holds the shaft that the right one carries: 0..1
	var way: PackedVector3Array = PackedVector3Array()       # along the shaft, in the chest's rest space
	var place: PackedFloat32Array = PackedFloat32Array()     # of the left palm on it, from the weapon's own place


## Moves the arms of the clips `names` of `lib` (all when empty) as the bodies of the archetypes that name `lib_path` need it. Returns how many clips changed.
static func clear(host: Node, lib: AnimationLibrary, lib_path: String, names: Array[StringName] = []) -> int:
	var worn: Dictionary[StringName, Array] = {}
	var all: Array[Body] = []
	var stances: Array[StringName] = []
	var shaft: Dictionary[StringName, Transform3D] = {}          # clips of a stance with both hands on the weapon -> its place on the right hand
	for arch: ArchetypeDef in _wearers(lib_path):
		var bodies: Array[Body] = []
		for path: String in arch.model_candidates:
			bodies.append(measure(host, path))
		all.append_array(bodies)
		for role: StringName in [&"guard", &"idle"]:
			if arch.clips.has(role) and lib.has_animation(arch.clips[role]) and not stances.has(arch.clips[role]):
				stances.append(arch.clips[role])
		var both: bool = _both_hands(arch, lib, bodies[0].skeleton)
		for clip: StringName in clips_of(arch):
			var list: Array = worn.get(clip, [])
			list.append_array(bodies)
			worn[clip] = list
			if both:
				shaft[clip] = ActorGrip.weapon_place_in_clip(arch)
	var order: Array[StringName] = stances.duplicate()           # what begins in a stance needs it finished
	for clip: StringName in lib.get_animation_list():
		if not order.has(clip):
			order.append(clip)
	var changed: int = 0
	for clip: StringName in order:
		if not names.is_empty() and not names.has(clip):
			continue
		var bodies: Array[Body] = []
		var wearing: Array = worn.get(clip, all)
		bodies.assign(wearing)
		var from: Array[Animation] = []
		for stance: StringName in stances:
			if stance != clip:
				from.append(lib.get_animation(stance))
		var weapon: Transform3D = shaft[clip] if shaft.has(clip) else Transform3D()
		if not bodies.is_empty() and _clear_clip(lib.get_animation(clip), bodies, String(clip), from, weapon, shaft.has(clip)):
			changed += 1
	for b: Body in all:
		b.skeleton.queue_free()
	return changed


static func _both_hands(arch: ArchetypeDef, lib: AnimationLibrary, sk: Skeleton3D) -> bool:
	if arch.loose_arm_l > 0.0 or not arch.clips.has(&"guard") or not lib.has_animation(arch.clips[&"guard"]):
		return false
	return SecondHand.of(sk, lib.get_animation(arch.clips[&"guard"]), ActorGrip.weapon_place_in_clip(arch), [] as Array[Animation]) != null


static func _wearers(lib_path: String) -> Array[ArchetypeDef]:
	var out: Array[ArchetypeDef] = []
	for f: String in DirAccess.get_files_at("res://content/actors/"):
		if f.begins_with("arch_") and f.ends_with(".tres"):
			var arch: ArchetypeDef = load("res://content/actors/" + f) as ArchetypeDef
			if arch != null and arch.clip_library == lib_path and not arch.model_candidates.is_empty():
				out.append(arch)
	return out


static func clips_of(arch: ArchetypeDef) -> Array[StringName]:
	var out: Array[StringName] = []
	for logical: StringName in arch.clips:
		if not out.has(arch.clips[logical]):
			out.append(arch.clips[logical])
	var attacks: Array[AttackDef] = arch.attacks.duplicate()
	attacks.append(arch.unarmed_attack)
	for atk: AttackDef in attacks:
		if atk != null and not out.has(atk.clip):
			out.append(atk.clip)
	return out


static func measure(host: Node, path: String) -> Body:
	var root: Node = (load(path) as PackedScene).instantiate()
	var b: Body = Body.new()
	b.skeleton = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var index: Dictionary[int, bool] = {}
	for bone: StringName in TRUNK:
		index[b.skeleton.find_bone(bone)] = true
		b.floors.append(b.skeleton.get_bone_global_rest(b.skeleton.find_bone(bone)).origin.y)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		_add_front(b, node as MeshInstance3D, index)
	b.skeleton.get_parent().remove_child(b.skeleton)
	b.skeleton.owner = null
	host.add_child(b.skeleton)
	root.free()
	return b


static func _add_front(b: Body, mi: MeshInstance3D, trunk: Dictionary[int, bool]) -> void:
	if mi.skin == null:
		return
	var on_trunk: Array[bool] = []
	for i: int in range(mi.skin.get_bind_count()):
		var bone: StringName = mi.skin.get_bind_name(i)
		on_trunk.append(trunk.has(b.skeleton.find_bone(bone) if bone != &"" else mi.skin.get_bind_bone(i)))
	var cells: Dictionary[Vector2i, float] = {}
	for s: int in range(mi.mesh.get_surface_count()):
		var arrays: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride: int = floori(float(bones.size()) / float(maxi(verts.size(), 1)))
		for v: int in range(verts.size()):
			var share: float = 0.0
			for j: int in range(stride):
				if on_trunk[bones[v * stride + j]]:
					share += weights[v * stride + j]
			if share >= TRUNK_SHARE:
				var c: Vector2i = _cell(verts[v])
				if not cells.has(c) or verts[v].z > cells[c]:
					cells[c] = verts[v].z
	for c: Vector2i in cells:                      # large triangles leave gaps between their corners
		for dx: int in range(-1, 2):
			for dy: int in range(-1, 2):
				var at: Vector2i = c + Vector2i(dx, dy)
				if (at == c or not cells.has(at)) and (not b.front.has(at) or cells[c] > b.front[at]):
					b.front[at] = cells[c]
	for c: Vector2i in b.front:
		if not b.half.has(c.y) or absf(c.x * CELL_M) > b.half[c.y]:
			b.half[c.y] = absf(c.x * CELL_M)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL_M), roundi(p.y / CELL_M))


## `stances`: finished clips this one may begin or end in. `weapon`: its place on the right hand, where the left hand holds it too (`both`).
static func _clear_clip(anim: Animation, bodies: Array[Body], clip: String, stances: Array[Animation], weapon: Transform3D, both: bool) -> bool:
	for bone: String in ["upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]:
		if _track(anim, bone) < 0:
			return false
	var loops: bool = anim.loop_mode != Animation.LOOP_NONE
	var frames: int = maxi(roundi(anim.length * HZ), 1) + 1
	var step: float = anim.length / float(frames - 1)
	var poses: Array[Array] = [[], []]                       # left and right: body after body
	var bend: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]       # the elbow's side of the line from shoulder to wrist...
	var wrist: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]      # ...and the wrist's move, in the chest's rest space...
	var asked: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]      # ...before the other hand and the stance have their say
	for s: int in range(2):
		for b: Body in bodies:
			poses[s].append_array(_poses(b.skeleton, anim, frames, step, SIDES[s]))
		for k: int in range(frames):
			var p: Pose = poses[s][k]
			bend[s].append(p.chest.inverse() * p.bend)
		wrist[s].resize(frames)
		asked[s].resize(frames)
	var first: float = 0.0
	var last: float = 0.0
	var grip: Grip = _grip(anim, bodies[0].skeleton, frames, step, weapon, both)
	var as_one: PackedFloat32Array = grip.on
	var pins: Array[PackedVector3Array] = []
	for r: int in range(ROUNDS):
		if r > 0 and (r - 1) % ELBOW_EVERY == 0:
			for s: int in range(2):
				bend[s] = _elbows(bodies, poses[s], frames, step, s, wrist[s], loops, pins)
		var more_w: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
		last = 0.0
		for s: int in range(2):
			more_w[s].resize(frames)
			for k: int in range(frames):
				last = maxf(last, _need(bodies, poses[s], frames, k, s, bend[s][k], wrist[s][k], more_w[s], as_one[k]))
		if r == 0:
			first = last
			if first < LEAVE_M:
				return false
			pins = _pins(anim, bodies[0].skeleton, stances)
		if last < DONE_M:
			break
		for k: int in range(frames):                         # what one hand on the shaft needs, both do
			var most: Vector3 = more_w[0][k] if more_w[0][k].length() > more_w[1][k].length() else more_w[1][k]
			for s: int in range(2):
				more_w[s][k] = more_w[s][k].lerp(most, as_one[k])
		for s: int in range(2):
			_smooth_onto(asked[s], more_w[s], step, loops)
		var weapon_by: PackedVector3Array = _weapon_moves(poses, asked, grip, step, loops)
		var slid: PackedFloat32Array = PackedFloat32Array()                    # the left hand slides down the shaft where its arm is too short
		for k: int in range(frames):
			var left: Pose = poses[0][k]
			slid.append(_slide(left, weapon_by[k], grip.way[k], grip.place[k]) if as_one[k] > 0.0 else 0.0)
		slid = _soft(slid, SLIDE_S, step, loops)
		for k: int in range(frames):
			for s: int in range(2):
				wrist[s][k] = asked[s][k].lerp(weapon_by[k] + (grip.way[k] * slid[k] if s == 0 else Vector3.ZERO), as_one[k])
				for end: int in range(2):
					if not pins[end].is_empty():
						wrist[s][k] = pins[end][s * 2 + 1].lerp(wrist[s][k], smoothstep(0.0, STANCE_S, step * (k if end == 0 else frames - 1 - k)))
	for s: int in range(2):
		_write(anim, bodies[0].skeleton, bend[s], wrist[s], step, SIDES[s])
	print("[ARMS] %s: %.0f cm in the body, %.1f left%s%s" % [clip, first * 100.0, last * 100.0, ", in the stance" if not pins[0].is_empty() else "", ", both hands" if both else ""])
	return true


## Adds to `more_w` the move of the wrist that brings out the deepest point of the arm in frame `k`, and returns how deep it is. `as_one`: how far both
## hands are on one shaft.
static func _need(bodies: Array[Body], poses: Array, frames: int, k: int, s: int, bend: Vector3, wrist: Vector3, more_w: PackedVector3Array, as_one: float) -> float:
	var worst: float = 0.0
	for i: int in range(bodies.size()):
		var p: Pose = poses[i * frames + k]
		var arm: PackedVector3Array = _moved(p, bend, wrist)
		for n: int in range(SAMPLES):
			var along: float = float(n) / float(SAMPLES - 2)
			var push: Vector4 = push_out(bodies[i], p.trunk, arm[0].lerp(arm[1], along), SIDES[s], as_one)
			if push.w > worst:
				worst = push.w
				more_w[k] = p.chest.inverse() * Vector3(push.x, push.y, push.z)
	return worst


## The elbows' sides of the line from shoulder to wrist: the cheapest way through the clip, where depth, a turn from the clip's own side and speed cost.
static func _elbows(bodies: Array[Body], poses: Array, frames: int, step: float, s: int, wrist: PackedVector3Array, loops: bool, pins: Array[PackedVector3Array]) -> PackedVector3Array:
	var looks: int = ceili(float(frames - 1) / 2.0) + 1
	var sides: PackedVector3Array = PackedVector3Array()                   # look after look, all ways of each
	var cost: PackedFloat32Array = PackedFloat32Array()
	var own_speed: PackedFloat32Array = PackedFloat32Array()
	for l: int in range(looks):
		var k: int = mini(l * 2, frames - 1)
		var p: Pose = poses[k]
		var before: Pose = poses[posmod(k - 2, frames - 1) if loops else maxi(k - 2, 0)]
		own_speed.append((p.chest.inverse() * p.bend).angle_to(before.chest.inverse() * before.bend))
		var was: Vector3 = p.wrist - p.shoulder
		var way: Vector3 = (was + p.chest * wrist[k]).normalized()
		var from: Vector3 = Quaternion(was.normalized(), way) * p.bend
		for w: int in range(ELBOW_WAYS):
			var turn: float = wrapf(TAU * w / ELBOW_WAYS, -PI, PI)
			var side: Vector3 = p.chest.inverse() * (Quaternion(way, turn) * from)
			var worst: float = 0.0
			for i: int in range(bodies.size()):
				var other: Pose = poses[i * frames + k]
				var arm: PackedVector3Array = _moved(other, side, wrist[k])
				for n: int in range(SAMPLES - 1):
					worst = maxf(worst, push_out(bodies[i], other.trunk, arm[0].lerp(arm[1], float(n) / float(SAMPLES - 2)), SIDES[s]).w)
			sides.append(side)
			cost.append(pow(maxf(worst - DONE_M, 0.0) * 100.0, 2.0) + turn * turn * ELBOW_COST)
	var turns: int = 3 if loops else 1                                     # a loop is gone through three times, the second counts
	var total: PackedFloat32Array = PackedFloat32Array()
	var came: PackedInt32Array = PackedInt32Array()
	for w: int in range(ELBOW_WAYS):
		total.append(cost[w] + (0.0 if loops or pins[0].is_empty() else 1000.0 * (1.0 - sides[w].dot(pins[0][s * 2]))))
	for l: int in range(1, looks * turns):
		var here: int = (l % looks) * ELBOW_WAYS
		var there: int = ((l - 1) % looks) * ELBOW_WAYS
		var next: PackedFloat32Array = PackedFloat32Array()
		for w: int in range(ELBOW_WAYS):
			var least: float = INF
			var from: int = w
			for v: int in range(ELBOW_WAYS):
				var fast: float = maxf(acos(clampf(sides[here + w].dot(sides[there + v]), -1.0, 1.0)) - own_speed[l % looks], 0.0)
				var c: float = total[v] + fast * fast * ELBOW_SPEED_COST
				if c < least:
					least = c
					from = v
			next.append(least + cost[here + w])
			came.append(from)
		total = next
	var at: int = 0
	for w: int in range(ELBOW_WAYS):
		if not loops and not pins[1].is_empty():
			total[w] += 1000.0 * (1.0 - sides[(looks - 1) * ELBOW_WAYS + w].dot(pins[1][s * 2]))
		if total[w] < total[at]:
			at = w
	var path: PackedInt32Array = PackedInt32Array()
	path.resize(looks * turns)
	for l: int in range(looks * turns - 1, -1, -1):
		path[l] = at
		if l > 0:
			at = came[(l - 1) * ELBOW_WAYS + at]
	var start: int = looks if loops else 0
	var rough: PackedVector3Array = PackedVector3Array()
	var moved: PackedFloat32Array = PackedFloat32Array()
	for k: int in range(frames):
		var l: int = floori(k / 2.0)
		var m: int = mini(ceili(k / 2.0), looks - 1)
		rough.append((sides[l * ELBOW_WAYS + path[start + l]] + sides[m * ELBOW_WAYS + path[start + m]]).normalized())
		moved.append(1.0 if path[start + l] != 0 or path[start + m] != 0 or wrist[k].length() > 0.01 else 0.0)
	var out: PackedVector3Array = PackedVector3Array()
	var reach: int = ceili(ELBOW_S * 3.0 / step)
	for k: int in range(frames):
		var sum: Vector3 = Vector3.ZERO
		var share: float = 0.0
		var weight: float = 0.0
		for d: int in range(-reach, reach + 1):
			var g: float = exp(-0.5 * pow(d * step / ELBOW_S, 2.0))
			var to: int = posmod(k + d, frames - 1) if loops else clampi(k + d, 0, frames - 1)
			sum += rough[to] * g
			share += moved[to] * g
			weight += g
		var p: Pose = poses[k]
		var side: Vector3 = (p.chest.inverse() * p.bend).slerp(sum.normalized(), smoothstep(0.0, 0.5, share / weight))
		for end: int in range(2):
			if not pins[end].is_empty():
				side = pins[end][s * 2].slerp(side, smoothstep(0.0, STANCE_S, step * (k if end == 0 else frames - 1 - k)))
		out.append(side)
	return out


static func _grip(anim: Animation, sk: Skeleton3D, frames: int, step: float, weapon: Transform3D, both: bool) -> Grip:
	var out: Grip = Grip.new()
	out.on.resize(frames)
	out.way.resize(frames)
	out.place.resize(frames)
	if not both:
		return out
	var way: Vector3 = weapon.basis.y.normalized()
	var palm: Vector3 = SecondHand.palm_of(sk)
	for k: int in range(frames):
		var p: Pose = pose_at(sk, anim, minf(step * k, anim.length), "l")
		var right: Transform3D = sk.get_bone_global_pose(sk.find_bone("hand_r"))
		var at: Vector3 = right.affine_inverse() * sk.get_bone_global_pose(sk.find_bone("hand_l")) * palm - weapon.origin
		out.on[k] = 1.0 - smoothstep(ON_SHAFT_M, ON_SHAFT_M * 2.0, (at - way * at.dot(way)).length())
		out.way[k] = p.chest.inverse() * (right.basis.orthonormalized() * way)
		out.place[k] = at.dot(way)
	out.on = _soft(out.on, JOIN_S, step, anim.loop_mode != Animation.LOOP_NONE)      # a hand that comes near in a moment joins the other's way before
	return out


## How far the left hand goes along the shaft (`way`, chest's rest space) to stay within its arm's reach when the shaft moves by `by`; it keeps
## HANDS_APART_M off the right hand.
static func _slide(p: Pose, by: Vector3, way: Vector3, place: float) -> float:
	var most: float = maxf(p.shoulder.distance_to(p.wrist), (p.shoulder.distance_to(p.elbow) + p.elbow.distance_to(p.wrist)) * REACH.x)
	var to: Vector3 = p.chest.inverse() * (p.wrist - _shoulder(p, by)) + by
	if to.length() <= most:
		return 0.0
	var along: float = to.dot(way)
	var root: float = sqrt(maxf(along * along - to.length_squared() + most * most, 0.0))      # (where the shaft is too far off, the nearest place on it)
	var slide: float = -along - root if absf(-along - root) < absf(-along + root) else -along + root
	var room: float = clampf(absf(place) - HANDS_APART_M, 0.0, SLIDE_MAX_M)
	return clampf(slide, -room, SLIDE_MAX_M) if place > 0.0 else clampf(slide, -SLIDE_MAX_M, room)


## The moves of a weapon in both hands: what the two ask for, as far as both arms reach. Where one is too short, the weapon comes over to its side: an arm
## that reaches across the body less far reaches farther out. The left hand may slide.
static func _weapon_moves(both: Array[Array], asked: Array[PackedVector3Array], grip: Grip, step: float, loops: bool) -> PackedVector3Array:
	var left: Array[Pose] = []
	var right: Array[Pose] = []
	left.assign(both[0].slice(0, grip.on.size()))
	right.assign(both[1].slice(0, grip.on.size()))
	var out: PackedVector3Array = PackedVector3Array()
	var over: PackedFloat32Array = PackedFloat32Array()                        # to the right
	var reached: PackedFloat32Array = PackedFloat32Array()
	for k: int in range(grip.on.size()):
		out.append((asked[0][k] + asked[1][k]) * 0.5)
		over.append((_left_share(left[k], out[k], grip, k) - _share_of(right[k], out[k])) * out[k].length() if grip.on[k] > 0.0 else 0.0)
	over = _soft(over, JOIN_S, step, loops)
	for k: int in range(grip.on.size()):
		out[k].x -= over[k]
		if grip.on[k] <= 0.0:
			reached.append(1.0)
			continue
		reached.append(minf(_share_of(right[k], out[k]), _left_share(left[k], out[k], grip, k)))
	reached = _soft(reached, JOIN_S, step, loops)
	for k: int in range(grip.on.size()):
		out[k] *= reached[k]
	return out


static func _left_share(p: Pose, by: Vector3, grip: Grip, k: int) -> float:
	var share: float = 1.0
	for i: int in range(20):
		var part: Vector3 = by * share
		if _share_of(p, part + grip.way[k] * _slide(p, part, grip.way[k], grip.place[k])) > 0.95:
			break
		share *= 0.9
	return share


## How much of the wrist's move the arm can make without being stretched: 0..1.
static func _share_of(p: Pose, wrist: Vector3) -> float:
	var arm: float = p.shoulder.distance_to(p.elbow) + p.elbow.distance_to(p.wrist)
	var most: float = maxf(p.shoulder.distance_to(p.wrist), arm * REACH.x)
	if (p.wrist + p.chest * wrist - _shoulder(p, wrist)).length() <= most:
		return 1.0
	var low: float = 0.0
	var high: float = 1.0
	for i: int in range(10):
		var mid: float = (low + high) * 0.5
		if (p.wrist + p.chest * wrist * mid - _shoulder(p, wrist * mid)).length() <= most:
			low = mid
		else:
			high = mid
	return low


static func _soft(x: PackedFloat32Array, over_s: float, step: float, loops: bool) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var n: int = x.size()
	var reach: int = ceili(over_s * 3.0 / step)
	for k: int in range(n):
		var sum: float = 0.0
		var weight: float = 0.0
		for d: int in range(-reach, reach + 1):
			var g: float = exp(-0.5 * pow(d * step / over_s, 2.0))
			sum += x[posmod(k + d, n - 1) if loops else clampi(k + d, 0, n - 1)] * g
			weight += g
		out.append(sum / weight)
	return out


## For the clip's first and last frame what brings its arms to where the stance has them (left elbow's side, left wrist, right elbow's side, right wrist);
## empty where the clip is in no stance there.
static func _pins(anim: Animation, sk: Skeleton3D, stances: Array[Animation]) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	if anim.loop_mode != Animation.LOOP_NONE:
		return out
	for end: int in range(2):
		var t: float = anim.length * end
		var least: float = INF
		for stance: Animation in stances:
			if not _same_stand(anim, t, stance):
				continue
			var pin: PackedVector3Array = PackedVector3Array()
			var off: float = 0.0
			for side: String in SIDES:
				var own: Pose = pose_at(sk, anim, t, side)
				var to: Pose = pose_at(sk, stance, 0.0, side)
				off += to.wrist.distance_to(own.wrist)
				var bend: Vector3 = to.chest.inverse() * to.bend
				var move: Vector3 = Vector3.ZERO
				for i: int in range(12):                                     # (a stretched arm falls short of what it is asked)
					move += own.chest.inverse() * (to.wrist - _moved(own, bend, move)[1])
				pin.append(bend)
				pin.append(move)
			if off < least:
				least = off
				out[end] = pin
	return out


static func _same_stand(anim: Animation, t: float, stance: Animation) -> bool:
	for bone: String in ["pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r", "calf_l", "calf_r"]:
		var a: int = _track(anim, bone)
		var b: int = _track(stance, bone)
		if a < 0 or b < 0 or rad_to_deg(anim.rotation_track_interpolate(a, t).angle_to(stance.rotation_track_interpolate(b, 0.0))) > STANCE_DEG:
			return false
	return true


## Elbow and wrist after the moves (chest's rest space): the wrist where it is moved to, as far as the arm reaches, the elbow on the side `bend`.
static func _moved(p: Pose, bend: Vector3, wrist: Vector3) -> PackedVector3Array:
	var a: float = p.shoulder.distance_to(p.elbow)
	var b: float = p.elbow.distance_to(p.wrist)
	var from: Vector3 = _shoulder(p, wrist)
	var to: Vector3 = p.wrist - from + p.chest * wrist
	var knee: float = maxf(p.shoulder.distance_to(p.wrist), (a + b) * REACH.x)
	var far: float = maxf(_capped(to.length(), knee, maxf((a + b) * REACH.y, knee)), absf(a - b) + 0.02)
	var way: Vector3 = to.normalized()
	var side: Vector3 = p.chest * bend
	side = (side - way * side.dot(way)).normalized()
	var x: float = (a * a - b * b + far * far) / (2.0 * far)
	return PackedVector3Array([from + way * x + side * sqrt(maxf(a * a - x * x, 0.0)), from + way * far])


## The shoulder when the wrist is moved: the collarbone turns forward with it.
static func _shoulder(p: Pose, wrist: Vector3) -> Vector3:
	return p.collar + _shrug(p, wrist) * (p.shoulder - p.collar)


## The turn of the collarbone.
static func _shrug(p: Pose, wrist: Vector3) -> Quaternion:
	var bone: Vector3 = p.shoulder - p.collar
	if bone.length() < 0.05:
		return Quaternion.IDENTITY
	var ahead: float = (wrist.z + sqrt(wrist.z * wrist.z + SHOULDER_SOFT_M * SHOULDER_SOFT_M) - SHOULDER_SOFT_M) * 0.5      # (nothing for a hand moved back, with no kink)
	var by: float = SHOULDER_M * (1.0 - exp(-ahead / SHOULDER_M))
	return Quaternion(bone.cross(p.chest * Vector3.BACK).normalized(), by / bone.length())      # (model space: a body looks along +Z)


## `x` up to `knee`, from there on ever slower towards `most`.
static func _capped(x: float, knee: float, most: float) -> float:
	if x <= knee:
		return x
	var room: float = most - knee
	return knee + (room * (1.0 - exp((knee - x) / room)) if room > 0.0001 else 0.0)


static func _track(anim: Animation, bone: String) -> int:
	for t: int in range(anim.get_track_count()):
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(anim.track_get_path(t).get_concatenated_subnames()) == bone:
			return t
	return -1


static func _poses(sk: Skeleton3D, anim: Animation, frames: int, step: float, side: String) -> Array[Pose]:
	var loops: bool = anim.loop_mode != Animation.LOOP_NONE
	var out: Array[Pose] = []
	var offs: PackedVector3Array = PackedVector3Array()
	for k: int in range(frames):
		var p: Pose = pose_at(sk, anim, minf(step * k, anim.length), side)
		out.append(p)
		offs.append(p.chest.inverse() * _off_line(p))
	var reach: int = ceili(BEND_S * 3.0 / step)
	for k: int in range(frames):
		var sure: float = smoothstep(BENT_M.x, BENT_M.y, offs[k].length())
		if sure >= 1.0:
			continue
		var near: Vector3 = Vector3.ZERO
		for d: int in range(-reach, reach + 1):
			near += offs[posmod(k + d, frames - 1) if loops else clampi(k + d, 0, frames - 1)] * exp(-0.5 * pow(d * step / BEND_S, 2.0))
		var way: Vector3 = (out[k].wrist - out[k].shoulder).normalized()
		var bend: Vector3 = (out[k].chest * near).normalized().lerp(out[k].bend, sure)
		out[k].bend = (bend - way * bend.dot(way)).normalized()
	return out


static func _off_line(p: Pose) -> Vector3:
	var way: Vector3 = (p.wrist - p.shoulder).normalized()
	return p.elbow - p.shoulder - way * (p.elbow - p.shoulder).dot(way)


## Trunk and arm of the clip at time `t`, in model space.
static func pose_at(sk: Skeleton3D, anim: Animation, t: float, side: String) -> Pose:
	pose(sk, anim, t)
	var p: Pose = Pose.new()
	for bone: StringName in TRUNK:
		var i: int = sk.find_bone(bone)
		p.trunk.append(sk.get_bone_global_rest(i) * sk.get_bone_global_pose(i).affine_inverse())
	p.chest = p.trunk[-1].basis.get_rotation_quaternion().inverse()
	p.shoulder = sk.get_bone_global_pose(sk.find_bone("upperarm_" + side)).origin
	p.collar = sk.get_bone_global_pose(sk.find_bone("clavicle_" + side)).origin if _track(anim, "clavicle_" + side) >= 0 else p.shoulder
	p.elbow = sk.get_bone_global_pose(sk.find_bone("lowerarm_" + side)).origin
	p.wrist = sk.get_bone_global_pose(sk.find_bone("hand_" + side)).origin
	p.bend = _off_line(p).normalized()
	return p


## Puts the skeleton (inside the tree) into the clip's pose at time `t`.
static func pose(sk: Skeleton3D, anim: Animation, t: float) -> void:
	sk.reset_bone_poses()
	for i: int in range(anim.get_track_count()):
		var bone: int = sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if bone < 0:
			continue
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(i, t))
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			sk.set_bone_pose_position(bone, anim.position_track_interpolate(i, t))
	sk.force_update_all_bone_transforms()


## Which way, in model space, the point must move to leave the trunk: forwards or to its own side, whichever is nearer, and a bit of both between them.
## `forward` 0..1 takes the choice away (two hands on one shaft can't part). `w`: how deep it is.
static func push_out(b: Body, trunk: Array[Transform3D], at: Vector3, side: String, forward: float = 0.0) -> Vector4:
	for i: int in range(TRUNK.size()):
		var m: Vector3 = trunk[i] * at
		if m.y < b.floors[i] or (i + 1 < TRUNK.size() and m.y >= b.floors[i + 1]):
			continue
		var c: Vector2i = _cell(m)
		if not b.front.has(c) or m.z < -BEHIND_M:
			continue
		var ahead: float = b.front[c] + LIMB_M - m.z
		var out: float = -1.0 if side == "r" else 1.0
		var aside: float = b.half[c.y] + LIMB_M - m.x * out
		if ahead <= 0.0 or aside <= 0.0:
			return Vector4.ZERO
		var both: float = ahead * ahead + aside * aside
		var move: Vector3 = Vector3(out * aside * ahead * ahead / both, 0.0, ahead * aside * aside / both).lerp(Vector3(0.0, 0.0, ahead), forward)
		move = trunk[i].basis.inverse() * move
		return Vector4(move.x, move.y, move.z, minf(ahead, aside))
	return Vector4.ZERO


static func _smooth_onto(moves: PackedVector3Array, need: PackedVector3Array, step: float, loops: bool) -> void:
	var n: int = moves.size()
	var reach: int = ceili(SMOOTH_S * 3.0 / step)
	for k: int in range(n):
		var sum: Vector3 = Vector3.ZERO
		var weight: float = 0.0
		for d: int in range(-reach, reach + 1):
			var g: float = exp(-0.5 * pow(d * step / SMOOTH_S, 2.0))
			var at: int = posmod(k + d, n - 1) if loops else clampi(k + d, 0, n - 1)      # a loop's last frame is its first
			sum += need[at] * g
			weight += g
		moves[k] += sum / weight * EAGER * clampf(1.0 - moves[k].length() / MOVE_MAX_M, 0.0, 1.0)


static func _write(anim: Animation, sk: Skeleton3D, bend: PackedVector3Array, wrist: PackedVector3Array, step: float, side: String) -> void:
	var collar: int = sk.find_bone("clavicle_" + side)
	var upper: int = sk.find_bone("upperarm_" + side)
	var lower: int = sk.find_bone("lowerarm_" + side)
	var hand: int = sk.find_bone("hand_" + side)
	var keys_c: Array[Quaternion] = []
	var keys_u: Array[Quaternion] = []
	var keys_l: Array[Quaternion] = []
	var keys_h: Array[Quaternion] = []
	var poses: Array[Pose] = _poses(sk, anim, wrist.size(), step, side)
	var arms: Array[PackedVector3Array] = []
	var turns_u: Array[Quaternion] = []                    # of the upper arm in the world
	var roll: PackedFloat32Array = PackedFloat32Array()    # about itself, beyond what its swing brings
	var moved: PackedFloat32Array = PackedFloat32Array()
	for k: int in range(wrist.size()):
		pose(sk, anim, minf(step * k, anim.length))
		var p: Pose = poses[k]
		arms.append(_moved(p, bend[k], wrist[k]))
		var now_u: Vector3 = (arms[k][0] - _shoulder(p, wrist[k])).normalized()
		var turn: Quaternion = _hinge((p.elbow - p.shoulder).normalized(), (p.wrist - p.elbow).normalized(), now_u, (arms[k][1] - arms[k][0]).normalized())
		turns_u.append(p.chest.inverse() * turn * sk.get_bone_global_pose(upper).basis.get_rotation_quaternion())
		moved.append(smoothstep(0.0, 0.05, arms[k][0].distance_to(p.elbow)))
		if k == 0:
			roll.append(0.0)
			continue
		var last_u: Vector3 = poses[k - 1].chest.inverse() * (arms[k - 1][0] - _shoulder(poses[k - 1], wrist[k - 1])).normalized()
		var axis: Vector3 = p.chest.inverse() * now_u
		var rest: Quaternion = turns_u[k] * (Quaternion(last_u, axis) * turns_u[k - 1]).inverse()
		roll.append(roll[k - 1] + wrapf(2.0 * atan2(Vector3(rest.x, rest.y, rest.z).dot(axis), rest.w), -PI, PI))
	var soft: PackedFloat32Array = _soft(roll, ROLL_S, step, false)
	for k: int in range(wrist.size()):
		pose(sk, anim, minf(step * k, anim.length))
		var p: Pose = poses[k]
		var was_l: Vector3 = (p.wrist - p.elbow).normalized()
		var now_u: Vector3 = (arms[k][0] - _shoulder(p, wrist[k])).normalized()
		var now_l: Vector3 = (arms[k][1] - arms[k][0]).normalized()
		var above: Quaternion = _shrug(p, wrist[k]) * sk.get_bone_global_pose(collar).basis.get_rotation_quaternion()
		_append(keys_c, sk.get_bone_global_pose(sk.get_bone_parent(collar)).basis.get_rotation_quaternion().inverse() * above)
		var ends: float = minf(k, wrist.size() - 1 - k) * step
		var new_u: Quaternion = Quaternion(now_u, (soft[k] - roll[k]) * moved[k] * smoothstep(0.0, ROLL_S * 2.0, ends)) * p.chest * turns_u[k]
		var new_l: Quaternion = Quaternion(was_l, now_l) * sk.get_bone_global_pose(lower).basis.get_rotation_quaternion()
		var on_arm: Quaternion = sk.get_bone_pose_rotation(hand)
		var kept: Quaternion = new_l.inverse() * sk.get_bone_global_pose(hand).basis.get_rotation_quaternion()
		var turned: float = rad_to_deg(on_arm.angle_to(kept))
		_append(keys_u, above.inverse() * new_u)
		_append(keys_l, new_u.inverse() * new_l)
		_append(keys_h, on_arm.slerp(kept, _capped(turned, WRIST_DEG.x, WRIST_DEG.y) / turned) if turned > WRIST_DEG.x else kept)
	if _track(anim, "clavicle_" + side) >= 0:
		_put(anim, _track(anim, "clavicle_" + side), keys_c, step)
	_put(anim, _track(anim, "upperarm_" + side), keys_u, step)
	_put(anim, _track(anim, "lowerarm_" + side), keys_l, step)
	if _track(anim, "hand_" + side) >= 0:
		_put(anim, _track(anim, "hand_" + side), keys_h, step)


## The turn of the upper arm that carries it from `was_u` to `now_u` and the plane it makes with the forearm along with it.
static func _hinge(was_u: Vector3, was_l: Vector3, now_u: Vector3, now_l: Vector3) -> Quaternion:
	var swing: Quaternion = Quaternion(was_u, now_u)
	var from: Vector3 = swing * was_u.cross(was_l)
	var to: Vector3 = now_u.cross(now_l)
	var sure: float = smoothstep(0.1, 0.6, minf(from.length(), to.length()))      # a straight arm has no plane
	if sure <= 0.0:
		return swing
	return Quaternion(now_u, sin(from.signed_angle_to(to, now_u)) * sure) * swing      # (no leap where the two planes stand opposite)


static func _append(keys: Array[Quaternion], q: Quaternion) -> void:
	var unit: Quaternion = q.normalized()
	keys.append(-unit if not keys.is_empty() and keys[-1].dot(unit) < 0.0 else unit)


static func _put(anim: Animation, track: int, keys: Array[Quaternion], step: float) -> void:
	for i: int in range(anim.track_get_key_count(track) - 1, -1, -1):
		anim.track_remove_key(track, i)
	for k: int in range(keys.size()):
		anim.rotation_track_insert_key(track, minf(step * k, anim.length), keys[k])
