class_name ActorAnimator
extends RefCounted
## The AnimationTree of an actor (architecture.md 6.5). Full-body clips play in two slots with a crossfade between them (so that a
## restart, a second hit or an attack that starts blends instead of cutting): the length of every fade comes from MotionRules by the kind
## of change (into a hit reaction fade_hit_s, between locomotion clips fade_locomotion_s, every other fade_default_s). A TimeScale node in
## front of the slots lets an attack clip be stretched until its hit marker lands on the AttackDef's windup. On top of that, a flinch is an
## additive upper-body layer (the delta of the actor's flinch clip) plus a spring lean of spine and pelvis away from the blow (ActorHitLean):
## it plays over whatever runs, so an attack in progress goes on.
##
## Graph: slot A and slot B (animation -> time seek -> own TimeScale) -> Blend2 "mix" -> Add2 "add" (+ the flinch delta) -> output.

const LIBRARY_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const RULES_PATH: String = "res://content/moves/motion_rules.tres"
const ADD_SUFFIX: String = "~add"
const CUT_FADE_S: float = 0.0001             # an inertialized change: the mix is over in one tick, and waits for it
const HZ: float = 60.0                      # sample rate of the generated flinch clip
## Bones the flinch layer leaves alone: the legs and the root keep walking, and spine and pelvis belong to the directional lean (a blow from the front must lean the body back, not double it over).
const LOWER_BODY: PackedStringArray = ["spine", "thigh", "calf", "foot", "ball", "toe", "pelvis", "hips", "root", "leg"]

static var _rules: MotionRules
static var _merged: Dictionary[String, AnimationLibrary] = {}

var tree: AnimationTree
var current: StringName = &""
var speed: float = 1.0
var lean: ActorHitLean
var flows: bool = true                            # changes of clip in a fight are inertialized; false: crossfaded (clips that begin with a snap, which only a crossfade hides)
var inertia: PoseInertia                          # fighting bodies: changes of clip and the loose arm (see PoseInertia)
var start_s: Dictionary[StringName, float] = {}   # loop clip -> where it starts, so that two bodies are not in step ("no twins")

var _swap: Dictionary[StringName, StringName] = {}   # clip asked for -> the clip made from it that is played instead
var _then_clip: StringName = &""
var _then_in_s: float = -1.0
var _library: AnimationLibrary
var _clips: Array[StringName] = []
var _slot_node: Array[AnimationNodeAnimation] = []
var _slot_clip: Array[StringName] = [&"", &""]
var _slot_time: Array[float] = [0.0, 0.0]               # seconds into the clip of each slot (what the TimeScale nodes have carried it by)
var _slot_scale: Array[float] = [1.0, 1.0]
var _target_slot: int = 0
var _mix: float = 0.0                       # weight of slot B (0 = A only)
var _mix_from: float = 0.0
var _fade_s: float = 0.0
var _fade_t: float = 0.0
var _loco: Array[StringName] = []
var _hit_clips: Array[StringName] = []
var _skeleton: Skeleton3D
var _owner_node: Node3D
var _hold_node: AnimationNodeAnimation       # made at the first hold: most bodies never have one
var _hold_clip: StringName = &""
# The flinch layer.
var _flinch_node: AnimationNodeAnimation
var _flinch_name: StringName = &""
var _flinch_len: float = 0.0
var _fl_w: float = 0.0                      # current weight of the layer
var _fl_peak: float = 0.0                   # weight it rises to
var _fl_t: float = -1.0                     # time in the delta clip; -1 = off
var _fl_in: float = 0.0                     # fade-in progress 0..1
var _fl_restart_peak: float = -1.0          # a second flinch waits for the first to fade out
var _fl_fading_out: bool = false
# The spring of the lean (skeleton-space degrees).
var _spring_x: Vector3 = Vector3.ZERO
var _spring_v: Vector3 = Vector3.ZERO
var _spring_to: Vector3 = Vector3.ZERO      # what the spring is pulled to: a blow sets it for a moment, so the lean starts with no jump in speed
var _buckle: float = 0.0
var _buckle_v: float = 0.0
var _buckle_to: float = 0.0
var _drive_left_s: float = 0.0
static var _peak_sig: Vector3 = Vector3.ZERO
static var _peak_per_drive: float = -1.0    # peak of the spring's reply to a unit drive of `_drive_s`, measured once per tuning (0.8 ms)


static func rules() -> MotionRules:
	if _rules == null:
		_rules = load(RULES_PATH) as MotionRules
	return _rules


## `root`: the node the clip tracks are relative to (the glb root for the humanoids, the Model for the wolf).
## `library`: null = the humanoid library; otherwise the creature's own.
func _init(parent: Node, root: Node, library: AnimationLibrary, clips: Array[StringName], extra_library_path: String = "") -> void:
	_library = library if library != null else (load(LIBRARY_PATH) as AnimationLibrary)
	if library == null and extra_library_path != "" and ResourceLoader.exists(extra_library_path):
		if not _merged.has(extra_library_path):                 # P3-Z3: merged once: every body of the kind merged it anew, and made its clips anew
			var extra: AnimationLibrary = load(extra_library_path) as AnimationLibrary
			var merged: AnimationLibrary = AnimationLibrary.new()
			for shared: StringName in _library.get_animation_list():
				merged.add_animation(shared, _library.get_animation(shared))
			for own: StringName in extra.get_animation_list():
				merged.add_animation(own, extra.get_animation(own))
			_merged[extra_library_path] = merged
		_library = _merged[extra_library_path]
	_owner_node = parent as Node3D
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.add_animation_library(&"", _library)
	parent.add_child(tree)
	parent.move_child(tree, 0)                  # the tree poses the skeleton first in every frame, then the skeleton runs its modifiers (the hit lean) on that pose
	tree.root_node = tree.get_path_to(root)
	var skels: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		_skeleton = skels[0] as Skeleton3D
	if library == null and _skeleton != null:
		RiseClip.ensure(_library, root, _skeleton)
	for c: StringName in clips:
		if _library.has_animation(c) and not _clips.has(c):
			_clips.append(c)
	_build_graph()
	_build_inertia()
	_build_lean()
	_drive_of(1.0)                              # (measured here, not in the tick of the first hit)
	tree.active = true


## Which clips are locomotion (a long fade between them) and which are hit reactions (a short fade into them).
func set_roles(locomotion: Array[StringName], hit_reactions: Array[StringName]) -> void:
	_loco = locomotion.duplicate()
	_hit_clips = hit_reactions.duplicate()


## P3-W: a death clip that ends with the body still up (sunk to the waist, slumped on its knees) is tipped over at the hips as it plays:
## `degrees` forward (negative: onto its back), eased in over the clip. From here on `play(clip)` plays the tipped copy. `forward` is the
## actor's forward in skeleton space.
func lay_down(clip: StringName, degrees: float, forward: Vector3) -> void:
	if degrees == 0.0 or _skeleton == null or not _clips.has(clip):
		return
	var bone: int = _skeleton.find_bone(&"pelvis")
	if bone < 0:
		return
	var name: StringName = StringName("%s~lay%d" % [clip, roundi(degrees)])
	if not _library.has_animation(name):
		var src: Animation = _library.get_animation(clip)
		var out: Animation = src.duplicate() as Animation
		var parent: int = _skeleton.get_bone_parent(bone)
		var base: Quaternion = _skeleton.get_bone_global_rest(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		var axis: Vector3 = Vector3.UP.cross(forward).normalized()
		for i: int in range(out.get_track_count()):
			if out.track_get_type(i) != Animation.TYPE_ROTATION_3D or String(out.track_get_path(i).get_concatenated_subnames()) != "pelvis":
				continue
			while out.track_get_key_count(i) > 0:
				out.track_remove_key(i, 0)
			var steps: int = maxi(ceili(src.length * HZ), 1)
			for k: int in range(steps + 1):
				var at: float = src.length * float(k) / float(steps)
				var tip: Quaternion = Quaternion(axis, deg_to_rad(degrees) * smoothstep(0.0, 1.0, at / src.length))
				out.rotation_track_insert_key(i, at, base.inverse() * tip * base * src.rotation_track_interpolate(i, at))
		_library.add_animation(name, out)
	_clips.append(name)
	_swap[clip] = name


## The additive flinch layer is made from `clip` (the actor's flinch clip) when the library has it.
func set_flinch_clip(clip: StringName) -> void:
	if _flinch_node == null or not _library.has_animation(clip):
		return
	_flinch_name = _make_delta(clip)
	if _flinch_name == &"":
		return
	_flinch_node.animation = _flinch_name
	_flinch_len = _library.get_animation(_flinch_name).length


func _build_graph() -> void:
	var blend: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	for s: int in range(2):
		var node: AnimationNodeAnimation = AnimationNodeAnimation.new()    # empty until the first play(): the body keeps its bind pose until then, as before
		_slot_node.append(node)
		var tag: String = "a" if s == 0 else "b"
		blend.add_node(StringName("slot_" + tag), node, Vector2(0.0, float(s) * 120.0))
		blend.add_node(StringName("seek_" + tag), AnimationNodeTimeSeek.new(), Vector2(200.0, float(s) * 120.0))
		blend.connect_node(StringName("seek_" + tag), 0, StringName("slot_" + tag))
	var mix: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	blend.add_node(&"mix", mix, Vector2(600.0, 0.0))
	for tag: String in ["a", "b"]:       # the time scale belongs to the slot: the clip that fades out keeps the speed it had
		blend.add_node(StringName("ts_" + tag), AnimationNodeTimeScale.new(), Vector2(400.0, 0.0))
		blend.connect_node(StringName("ts_" + tag), 0, StringName("seek_" + tag))
	blend.connect_node(&"mix", 0, &"ts_a")
	blend.connect_node(&"mix", 1, &"ts_b")
	_flinch_node = AnimationNodeAnimation.new()
	blend.add_node(&"flinch", _flinch_node, Vector2(400.0, 300.0))
	blend.add_node(&"flinch_seek", AnimationNodeTimeSeek.new(), Vector2(600.0, 300.0))
	blend.connect_node(&"flinch_seek", 0, &"flinch")
	blend.add_node(&"add", AnimationNodeAdd2.new(), Vector2(800.0, 0.0))
	blend.connect_node(&"add", 0, &"mix")
	blend.connect_node(&"add", 1, &"flinch_seek")
	blend.connect_node(&"output", 0, &"add")
	tree.tree_root = blend
	tree.set(&"parameters/add/add_amount", 0.0)


func _build_inertia() -> void:
	if _skeleton == null or _owner_node == null or _skeleton.find_bone(&"pelvis") < 0 or _skeleton.find_bone(&"upperarm_l") < 0:
		return                                   # the body of a man; a beast keeps its crossfades (its paws hang on bones that are moved, not turned)
	inertia = PoseInertia.new()
	inertia.setup(_skeleton, tree, _owner_node)


## In a fight a change of clip is inertialized instead of crossfaded, and the body is never quite still.
func set_fighting(on: bool) -> void:
	if inertia != null:
		inertia.set_fighting(on)


func _build_lean() -> void:
	if _skeleton == null:
		return
	var l: ActorHitLean = ActorHitLean.new()
	l.name = "HitLean"
	var hr: HitReactionRules = HitReactionRules.load_default()
	if not l.setup(_skeleton, hr.share_pelvis, hr.share_spine):
		l.free()
		return
	_skeleton.add_child(l)
	lean = l


func has_clip(clip: StringName) -> bool:
	return _clips.has(clip)


func length_of(clip: StringName) -> float:
	return _library.get_animation(clip).length if _library.has_animation(clip) else 0.0


## Seconds into the current clip (the playhead of the state machine).
func playhead() -> float:
	return _slot_time[_target_slot]


func animation_of(clip: StringName) -> Animation:
	return _library.get_animation(clip) if _library.has_animation(clip) else null


func marker_time(clip: StringName, marker: StringName) -> float:
	if not _library.has_animation(clip):
		return -1.0
	var a: Animation = _library.get_animation(clip)
	return a.get_marker_time(marker) if a.has_marker(marker) else -1.0


## Seconds of the crossfade to `to`: MotionRules by the kind of change (a poise break fades in over fade_poise_break_s; the additive flinch layer
## has its own, fade_hit_s).
func fade_between(from: StringName, to: StringName) -> float:
	var r: MotionRules = rules()
	if _hit_clips.has(to):
		return r.fade_poise_break_s
	if _loco.has(to):                                   # into idle, walk, run or a stance (block, cower, kneel), from anything: the slow fade
		return r.fade_locomotion_s
	return r.fade_default_s


## Plays `clip` at `time_scale`. Asking for the clip that is already playing keeps it going unless `restart`; a restart, like any change of
## clip, is a crossfade (the new run starts in the slot that is less visible now), never a cut.
func play(clip: StringName, time_scale: float = 1.0, restart: bool = false) -> void:
	if _swap.has(clip):
		clip = _swap[clip]
	if not _clips.has(clip) or tree == null:
		return
	if clip == current and not restart:
		_set_scale(_target_slot, time_scale)
		return
	_then_in_s = -1.0
	var fade: float = fade_between(current, clip)
	if current == &"":
		_start_slot(0, clip)
		_set_scale(0, time_scale)
		_target_slot = 0
		_mix = 0.0
		_fade_t = _fade_s
	else:
		if inertia != null and inertia.fighting and flows:        # the new clip at the next tick; PoseInertia carries the body over to it
			var t: FightMotionTuning = FightMotionTuning.load_default()
			inertia.cut(fade * (t.settle_per_hit if _hit_clips.has(clip) else t.settle_per_fade))
			fade = CUT_FADE_S
		var low: int = 0 if _mix > 0.5 else 1             # the slot that weighs less now takes the new clip
		if _fade_t >= _fade_s:                            # settled: the one that is not on screen
			low = 1 - _target_slot
		_start_slot(low, clip)
		_set_scale(low, time_scale)
		_target_slot = low
		_mix_from = _mix
		_fade_t = 0.0
		_fade_s = fade
		if fade <= 0.0:
			_mix = float(low)
			_fade_t = 0.0
	current = clip
	if inertia != null:
		inertia.clip = _library.get_animation(clip)


## The playing speed of the clip in `slot`; the other slot (the one fading out) keeps its own.
func _set_scale(slot: int, time_scale: float) -> void:
	speed = time_scale
	_slot_scale[slot] = time_scale
	tree.set(&"parameters/ts_%s/scale" % ("a" if slot == 0 else "b"), time_scale)


func _start_slot(slot: int, clip: StringName) -> void:
	_slot_clip[slot] = clip
	var at: float = start_s.get(clip, 0.0)
	_slot_time[slot] = at
	_slot_node[slot].animation = clip
	tree.set(&"parameters/seek_%s/seek_request" % ("a" if slot == 0 else "b"), at)


## Plays `clip`, and `next` when it has run out (a stagger that ends in an idle instead of holding its last frame).
func play_then(clip: StringName, next: StringName, time_scale: float = 1.0) -> void:
	play(clip, time_scale, true)
	_then_clip = next
	_then_in_s = length_of(clip) / maxf(time_scale, 0.01)


func tick(delta: float) -> void:
	if delta >= 1.0 and inertia != null:
		inertia.reset()                          # a body laid out: no motion to carry over
	elif inertia != null:
		inertia.tick(delta)
	for i: int in range(2):
		_slot_time[i] += delta * _slot_scale[i]
	_tick_fade(delta)
	_tick_flinch(delta)
	_tick_spring(delta)
	if _then_in_s < 0.0:
		return
	_then_in_s -= delta
	if _then_in_s <= 0.0:
		_then_in_s = -1.0
		play(_then_clip, 1.0)


func _tick_fade(delta: float) -> void:
	if _fade_t >= _fade_s:
		_mix = float(_target_slot)
	else:
		_fade_t += delta
		var k: float = smoothstep(0.0, 1.0, clampf(_fade_t / maxf(_fade_s, 0.0001), 0.0, 1.0))
		_mix = lerpf(_mix_from, float(_target_slot), k)
	tree.set(&"parameters/mix/blend_amount", _mix)


func stop() -> void:
	tree.active = false


# --- a hold: the arms over whatever the legs do ------------------------------------------------------------------

## Plays `clip` over the upper body (the hips and legs keep whatever runs), &"" to let go. A clip the library has not: nothing.
func set_hold(clip: StringName) -> void:
	if clip != &"" and not _library.has_animation(clip):
		clip = &""
	if clip == _hold_clip or tree == null:
		return
	var blend: AnimationNodeBlendTree = tree.tree_root as AnimationNodeBlendTree
	if clip == &"":
		tree.set(&"parameters/hold/blend_amount", 0.0)
	else:
		if _hold_node == null:
			_build_hold(blend)
		var over: AnimationNodeBlend2 = blend.get_node(&"hold") as AnimationNodeBlend2
		var animation: Animation = _library.get_animation(clip)
		for i: int in range(animation.get_track_count()):
			var path: NodePath = animation.track_get_path(i)
			over.set_filter_path(path, not _of_the_legs(String(path.get_concatenated_subnames())))
		_hold_node.animation = clip
		tree.set(&"parameters/hold/blend_amount", 1.0)
	_hold_clip = clip


func hold_clip() -> StringName:
	return _hold_clip


func _build_hold(blend: AnimationNodeBlendTree) -> void:
	_hold_node = AnimationNodeAnimation.new()
	blend.add_node(&"hold_clip", _hold_node, Vector2(600.0, -200.0))
	var over: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	over.filter_enabled = true
	blend.add_node(&"hold", over, Vector2(700.0, -100.0))
	blend.disconnect_node(&"add", 0)
	blend.connect_node(&"hold", 0, &"mix")
	blend.connect_node(&"hold", 1, &"hold_clip")
	blend.connect_node(&"add", 0, &"hold")


func _of_the_legs(bone: String) -> bool:
	var name: String = bone.to_lower()
	return ["thigh", "calf", "foot", "ball", "toe", "pelvis", "hips", "root", "leg"].any(func(part: String) -> bool: return name.contains(part))


# --- the flinch: additive upper-body layer and a spring lean ----------------------------------------------------

## A blow lands: `direction` is the way it travels (world), `strength` 0..1.5 its weight, `part` where. The flinch clip is layered on top
## (never replacing the clip that runs) and the body leans away from the blow, more at the head for a head shot, at the hips for the legs.
func hit(direction: Vector3, strength: float, part: Enums.BodyPart, flinch: bool = true) -> void:
	var r: MotionRules = rules()
	var hr: HitReactionRules = HitReactionRules.load_default()
	if flinch and _flinch_name != &"":
		var peak: float = clampf(r.hit_flinch_weight * strength, 0.0, hr.strength_max)
		if _fl_t >= 0.0 and _fl_w > 0.02:
			_fl_restart_peak = peak                       # the second blow: the first fades out, then the layer runs again
			_fl_fading_out = true
		else:
			_flinch_start(peak)
	if lean == null or _skeleton == null:
		return
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat.length() < 0.01:
		return
	var inv: Basis = _skeleton.global_transform.basis.orthonormalized().inverse()
	var d: Vector3 = inv * flat.normalized()
	var up: Vector3 = (inv * Vector3.UP).normalized()
	d = (d - up * d.dot(up))
	if d.length_squared() < 0.0001:
		return
	d = d.normalized()
	lean.up_dir = up
	if _owner_node != null:
		lean.forward_dir = (inv * (-_owner_node.global_transform.basis.z)).normalized()
	var prof: Vector3 = hr.profile_of(part)
	lean.pelvis_mult = prof.x
	lean.spine_mult = prof.y
	lean.head_mult = prof.z
	var peak_deg: float = r.hit_lean_max_deg * strength
	_spring_to += d * _drive_of(peak_deg)
	_drive_left_s = r.hit_lean_hold_s
	if part == Enums.BodyPart.LEG_L or part == Enums.BodyPart.LEG_R:
		lean.buckle_leg_left = part == Enums.BodyPart.LEG_L
		lean.buckle_deg = hr.leg_buckle_deg
		lean.calf_ratio = hr.buckle_calf_ratio
		_buckle_to += _drive_of(strength)
		_drive_left_s = r.hit_lean_hold_s


## The drive (a level held for hit_lean_hold_s) that makes the lean peak at `peak`: the reply of the spring to a unit pulse, measured again
## whenever the tuning changes.
func _drive_of(peak: float) -> float:
	var r: MotionRules = rules()
	var sig: Vector3 = Vector3(r.hit_lean_spring_hz, r.hit_lean_damping, r.hit_lean_hold_s)
	if _peak_per_drive < 0.0 or sig != _peak_sig:
		_peak_sig = sig
		var x: float = 0.0
		var v: float = 0.0
		var top: float = 0.0
		var step: float = 1.0 / 480.0
		var t: float = 0.0
		var window: float = r.hit_lean_hold_s + 3.0 / maxf(r.hit_lean_spring_hz, 0.1)       # long enough for the first peak whatever the frequency
		while t < window:
			var pulled: float = 1.0 if t < r.hit_lean_hold_s else 0.0
			var res: Vector2 = _spring_step(x, v, pulled, step)
			x = res.x
			v = res.y
			top = maxf(top, x)
			t += step
		_peak_per_drive = maxf(top, 0.0001)
	return peak / _peak_per_drive


## One step of the lean spring towards `to`: x'' = -2 z w x' - w^2 (x - to), exact for a constant `to`.
func _spring_step(x: float, v: float, to: float, delta: float) -> Vector2:
	var r: MotionRules = rules()
	var w: float = TAU * maxf(r.hit_lean_spring_hz, 0.1)
	var z: float = clampf(r.hit_lean_damping, 0.0, 0.95)
	var wd: float = w * sqrt(1.0 - z * z)
	var a: float = z * w
	var e: float = exp(-a * delta)
	var c: float = cos(wd * delta)
	var s: float = sin(wd * delta)
	var y: float = x - to
	var nx: float = (y * c + (v + a * y) / wd * s) * e
	var nv: float = (v * c - (a * v + w * w * y) / wd * s) * e
	return Vector2(nx + to, nv)


func _tick_spring(delta: float) -> void:
	if lean == null:
		return
	if _drive_left_s > 0.0:
		_drive_left_s -= delta
		if _drive_left_s <= 0.0:
			_spring_to = Vector3.ZERO
			_buckle_to = 0.0
	if _spring_x.length_squared() < 0.0001 and _spring_v.length_squared() < 0.01 and _spring_to == Vector3.ZERO \
			and absf(_buckle) < 0.0005 and absf(_buckle_v) < 0.001 and _buckle_to == 0.0:
		if not lean.is_at_rest():
			lean.lean_vec = Vector3.ZERO
			lean.buckle = 0.0
		return
	var sx: Vector2 = _spring_step(_spring_x.x, _spring_v.x, _spring_to.x, delta)
	var sy: Vector2 = _spring_step(_spring_x.y, _spring_v.y, _spring_to.y, delta)
	var sz: Vector2 = _spring_step(_spring_x.z, _spring_v.z, _spring_to.z, delta)
	_spring_x = Vector3(sx.x, sy.x, sz.x)
	_spring_v = Vector3(sx.y, sy.y, sz.y)
	var sb: Vector2 = _spring_step(_buckle, _buckle_v, _buckle_to, delta)
	_buckle = sb.x
	_buckle_v = sb.y
	lean.lean_vec = _spring_x
	lean.buckle = maxf(_buckle, 0.0)


func _flinch_start(peak: float) -> void:
	_fl_peak = peak
	_fl_t = 0.0
	_fl_in = 0.0
	_fl_fading_out = false
	_fl_restart_peak = -1.0
	tree.set(&"parameters/flinch_seek/seek_request", 0.0)


func _tick_flinch(delta: float) -> void:
	if _fl_t < 0.0:
		return
	var r: MotionRules = rules()
	var hr: HitReactionRules = HitReactionRules.load_default()
	if _fl_fading_out:
		_fl_w = move_toward(_fl_w, 0.0, _fl_peak * delta / maxf(r.fade_hit_s, 0.001))
		if _fl_w <= 0.001:
			if _fl_restart_peak >= 0.0:
				_flinch_start(_fl_restart_peak)
			else:
				_fl_t = -1.0
				_fl_w = 0.0
	else:
		_fl_t += delta
		_fl_in = minf(_fl_in + delta / maxf(r.fade_hit_s, 0.001), 1.0)
		var out_s: float = r.fade_default_s
		var left: float = _flinch_len - _fl_t
		var out: float = clampf(left / maxf(out_s, 0.001), 0.0, 1.0)
		_fl_w = _fl_peak * smoothstep(0.0, 1.0, _fl_in) * smoothstep(0.0, 1.0, out)
		if left <= 0.0:
			_fl_t = -1.0
			_fl_w = 0.0
	tree.set(&"parameters/add/add_amount", _fl_w)


## The additive version of `clip`: the rotation of the bones above the hips as a change from the clip's first frame, added to whatever runs.
func _make_delta(clip: StringName) -> StringName:
	var name: StringName = StringName(String(clip) + ADD_SUFFIX)
	if _library.has_animation(name):
		return name
	var src: Animation = _library.get_animation(clip)
	var out: Animation = Animation.new()
	out.length = src.length
	out.loop_mode = Animation.LOOP_NONE
	var made: int = 0
	for i: int in range(src.get_track_count()):
		if src.track_get_type(i) != Animation.TYPE_ROTATION_3D or src.track_get_key_count(i) == 0:
			continue
		var bone: String = String(src.track_get_path(i).get_concatenated_subnames()).to_lower()
		var skip: bool = false
		for low: String in LOWER_BODY:
			if bone.contains(low):
				skip = true
				break
		if skip:
			continue
		var bone_idx: int = _skeleton.find_bone(StringName(src.track_get_path(i).get_concatenated_subnames())) if _skeleton != null else -1
		if bone_idx < 0:
			continue
		var rest: Quaternion = _skeleton.get_bone_rest(bone_idx).basis.get_rotation_quaternion()   # the mixer adds a track's change from the rest pose
		var t: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(t, src.track_get_path(i))
		var q0: Quaternion = src.rotation_track_interpolate(i, 0.0)
		var inv0: Quaternion = q0.inverse()
		var steps: int = maxi(ceili(src.length * HZ), 1)
		var deltas: Array[Quaternion] = []
		for k: int in range(steps + 1):
			deltas.append(inv0 * src.rotation_track_interpolate(i, minf(float(k) / HZ, src.length)))
		for pass_i: int in range(HitReactionRules.load_default().flinch_smooth_passes):
			deltas = _smooth(deltas)
		for k: int in range(steps + 1):
			out.rotation_track_insert_key(t, minf(float(k) / HZ, src.length), rest * deltas[k])
		made += 1
	if made == 0:
		return &""
	_library.add_animation(name, out)
	return name


## One binomial pass [1 2 1] / 4 over rotations near the identity (component average, normalised); the ends stay.
static func _smooth(q: Array[Quaternion]) -> Array[Quaternion]:
	var out: Array[Quaternion] = q.duplicate()
	for k: int in range(1, q.size() - 1):
		var a: Quaternion = q[k - 1]
		var b: Quaternion = q[k]
		var c: Quaternion = q[k + 1]
		if a.dot(b) < 0.0:
			a = -a
		if c.dot(b) < 0.0:
			c = -c
		out[k] = Quaternion(a.x + 2.0 * b.x + c.x, a.y + 2.0 * b.y + c.y, a.z + 2.0 * b.z + c.z, a.w + 2.0 * b.w + c.w).normalized()
	return out
