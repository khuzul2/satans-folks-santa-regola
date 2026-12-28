class_name MotionLint
extends RefCounted
## The motion rules of art-direction.md 5.6 / architecture.md 6.5 that are numbers, as pure functions over MoveDef and
## AttackDef. Every threshold is read from MotionRules (content/moves/motion_rules.tres); nothing is hard-coded here.
## Findings are `{rule, id, detail}`; ContentCheck turns them into `fail <rule> <detail>` lines after the waivers.
##
## The player's pose is sampled with MovePose exactly as PlayerCombat does (timing curve -> grip path -> rotation). The blade
## tip is the top of the sweep box that FpRig.equip builds from the held model (WeaponSweep.for_bounds): see `blade_top`.
## `blade_top` repeats the model placement of FpRig.equip (scale, yaw, slide, grip marker); a static `FpRig.held_bounds(w, feel)`
## would let both share it (asked for in the AN-2 report). The poses are the authored ones, before FpRig.fit_pose: where the arms
## cannot reach, the real tip path is flattened a little, which this lint does not see.

const STEPS_PER_SECOND: float = 240.0       # sampling of a move's curves (four per 60 Hz frame)
const EPS: float = 0.000001
const REFERENCE_HUMANOID: String = "res://assets/forged/characters/en_watchman/en_watchman.glb"

var rules: MotionRules
var feel: CombatFeel
var _tops: Dictionary[StringName, float] = {}
var _humanoid_library: AnimationLibrary
var _last_hit: float = -1.0                  # hit start (clip seconds) of the clip hand_travel measured last
var _last_apex: float = 0.0                  # apex (clip seconds) of the clip hand_travel measured last
var _tip: Vector3 = Vector3.ZERO      # the far end of the held weapon in the hand bone's frame: what the rules measure (zero for natural attacks)
var _last_long: PackedVector3Array = PackedVector3Array()   # the tip's samples from the clip's start to past the hit window
var _last_long_end: float = 0.0
var _last_peak: float = 0.0                  # clip second of the hand's fastest stretch
var _last_peak_mps: float = 0.0              # and its speed
var _last_end: float = 0.0                   # end of the hit window (clip seconds)
var _last_points: PackedVector3Array = PackedVector3Array()      # the weapon hand's positions over that clip, hit start last


func _init(motion_rules: MotionRules, combat_feel: CombatFeel) -> void:
	rules = motion_rules
	feel = combat_feel


static func finding(rule: String, id: String, detail: String) -> Dictionary:
	return {"rule": rule, "id": id, "detail": detail}


# --- player moves ---

## Every rule of one MoveDef. `weapon` is the WeaponDef that lists it (null = no blade rules).
func check_move(m: MoveDef, weapon: WeaponDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var id: String = str(m.id)
	# 1. anticipation: the press to the active window (heavy: the end of the hold to the active window), blend included
	var to_active: float = m.windup_s + feel.blend_s
	if m.kind == Enums.MoveKind.HEAVY:
		if to_active > rules.player_heavy_active_max_s + EPS:
			out.append(finding("move_heavy_active", id, "%s reaches its active window %.3f s after the hold (windup %.3f + blend %.3f), limit %.3f s" % [id, to_active, m.windup_s, feel.blend_s, rules.player_heavy_active_max_s]))
	elif to_active > rules.player_light_active_max_s + EPS:
		out.append(finding("move_light_active", id, "%s reaches its active window %.3f s after the input (windup %.3f + blend %.3f), limit %.3f s" % [id, to_active, m.windup_s, feel.blend_s, rules.player_light_active_max_s]))
	out.append_array(_check_curve(m))
	if m.grip_path == null or m.grip_path.point_count < 2:
		return out
	var pose: MovePose = MovePose.new(m)
	if weapon != null:
		out.append_array(_check_tip(m, pose, weapon))
	return out


## 3. The timing curve: 0 to 1, never backwards, no flat stretch longer than flat_max_s (unless tagged `hold`).
func _check_curve(m: MoveDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if m.timing == null or m.timing.point_count == 0:
		return out
	var id: String = str(m.id)
	var head: float = m.timing.sample_baked(0.0)
	var tail: float = m.timing.sample_baked(1.0)
	if absf(head) > rules.curve_end_eps or absf(tail - 1.0) > rules.curve_end_eps:
		out.append(finding("curve_ends", id, "%s timing curve runs from %.3f to %.3f, must be 0 to 1 (+- %.3f)" % [id, head, tail, rules.curve_end_eps]))
	var duration: float = m.windup_s + m.active_s + m.recover_s
	var n: int = maxi(int(ceilf(duration * STEPS_PER_SECOND)), 32)
	var dt: float = duration / float(n)
	var prev: float = head
	var back: float = 0.0
	var back_at: float = 0.0
	var run: float = 0.0
	var run_from: float = 0.0
	var worst: float = 0.0
	var worst_from: float = 0.0
	var tagged_hold: bool = m.motion_tags.has(MotionRules.TAG_HOLD)
	for i: int in range(1, n + 1):
		var cur: float = m.timing.sample_baked(float(i) / float(n))
		var step: float = cur - prev
		if -step > back:
			back = -step
			back_at = float(i) * dt
		if step / dt * duration < rules.flat_slope_eps:
			if run <= 0.0:
				run_from = float(i - 1) * dt
			run += dt
			if run > worst:
				worst = run
				worst_from = run_from
		else:
			run = 0.0
		prev = cur
	if back > rules.curve_back_eps:
		out.append(finding("curve_monotonic", id, "%s timing curve goes backwards by %.3f at %.3f s" % [id, back, back_at]))
	if worst > rules.flat_max_s + dt and not tagged_hold:
		out.append(finding("curve_flat", id, "%s timing curve is flat for %.0f ms from %.3f s (limit %.0f ms; tag `hold` if it is a held pose)" % [id, worst * 1000.0, worst_from, rules.flat_max_s * 1000.0]))
	return out


## 4. The blade tip: fastest inside the active window; the path of the active window bows >= arc_bow_min of its chord (not for `thrust`).
func _check_tip(m: MoveDef, pose: MovePose, weapon: WeaponDef) -> Array[Dictionary]:
	var top: float = blade_top(weapon)
	if top <= 0.0:
		return []
	var duration: float = pose.duration()
	var n: int = maxi(int(ceilf(duration * STEPS_PER_SECOND)), 32)
	var tips: PackedVector3Array = PackedVector3Array()
	for i: int in range(n + 1):
		tips.append(pose.sample(float(i) / float(n)) * Vector3(0.0, top, 0.0))
	return _tip_rules(m, str(m.id), "", tips, duration / float(n))


## P3-V: rule 4 for the DRAWN tracks of a move (fp_arms_swings.json), one per authored direction: what the player sees swung. Findings are
## `track_tip_peak` and `track_swing_arc`, their id "<move>:<direction>". `tracks` is keyed as SwingTrack.from_data gives them.
func check_tracks(m: MoveDef, weapon: WeaponDef, tracks: Dictionary[String, SwingTrack]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var top: float = blade_top(weapon) if weapon != null else 0.0
	if top <= 0.0:
		return out
	var duration: float = m.windup_s + m.active_s + m.recover_s
	var n: int = maxi(int(ceilf(duration * STEPS_PER_SECOND)), 32)
	for direction: String in SwingTrack.DIRECTIONS:
		var key: String = "%s|%s" % [String(m.id).trim_prefix("mv_"), direction]
		if not tracks.has(key):
			continue
		var tips: PackedVector3Array = PackedVector3Array()
		for i: int in range(n + 1):
			tips.append(tracks[key].sample(float(i) / float(n)).frame * Vector3(0.0, top, 0.0))
		out.append_array(_tip_rules(m, "%s:%s" % [m.id, direction], "track_", tips, duration / float(n)))
	return out


func _tip_rules(m: MoveDef, id: String, prefix: String, tips: PackedVector3Array, dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = tips.size() - 1
	var peak: float = 0.0
	var peak_at: float = 0.0
	for i: int in range(1, n + 1):
		var speed: float = tips[i].distance_to(tips[i - 1]) / dt
		if speed > peak:
			peak = speed
			peak_at = (float(i) - 0.5) * dt
	var slack: float = 1.0 / rules.sample_hz
	var a0: float = m.windup_s
	var a1: float = m.windup_s + m.active_s
	if peak > 0.0 and (peak_at < a0 - slack or peak_at > a1 + slack):
		out.append(finding(prefix + "tip_peak", id, "%s tip is fastest (%.1f m/s) at %.3f s, outside its active window %.3f..%.3f s" % [id, peak, peak_at, a0, a1]))
	if not m.motion_tags.has(MotionRules.TAG_THRUST):
		var i0: int = clampi(roundi(a0 / dt), 0, n)
		var i1: int = clampi(roundi(a1 / dt), 0, n)
		var chord: Vector3 = tips[i1] - tips[i0]
		var length: float = chord.length()
		var bow: float = 0.0
		for i: int in range(i0, i1 + 1):
			var off: Vector3 = tips[i] - tips[i0]
			var along: float = off.dot(chord) / maxf(length, EPS) if length > EPS else 0.0
			var d: float = (off - chord.normalized() * along).length() if length > EPS else off.length()
			bow = maxf(bow, d)
		var ratio: float = bow / maxf(length, 0.01)
		if ratio < rules.arc_bow_min:
			out.append(finding(prefix + "swing_arc", id, "%s tip path over the active window bows %.0f %% of its chord (%.2f m), needs %.0f %% (tag `thrust` if it is a straight stab)" % [id, ratio * 100.0, length, rules.arc_bow_min * 100.0]))
	return out


## The tip of a held weapon in its grip frame: the top of the sweep box (what PlayerCombat.strike_reach uses).
func blade_top(w: WeaponDef) -> float:
	if _tops.has(w.id):
		return _tops[w.id]
	var top: float = 0.0
	if w.model != null:
		var model: Node3D = w.model.instantiate() as Node3D
		if model != null:
			var scale_up: float = feel.held_scale[w.id] if feel.held_scale.has(w.id) else 1.0
			var slide: float = feel.held_slide_m[w.id] if feel.held_slide_m.has(w.id) else 0.0
			var yaw: float = deg_to_rad(feel.held_yaw_deg[w.id]) if feel.held_yaw_deg.has(w.id) else 0.0
			var grip_main: Node3D = model.get_node_or_null("grip_main") as Node3D
			var grip_at: Vector3 = grip_main.position if grip_main != null else Vector3.ZERO
			if feel.held_grip_at.has(w.id):
				grip_at = feel.held_grip_at[w.id]
			var placed: Basis = Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * scale_up)
			var base: Transform3D = Transform3D(placed, -(placed * grip_at) + Vector3(0.0, slide, 0.0))
			var bounds: AABB = AABB()
			var found: bool = false
			var todo: Array[Array] = [[model, Transform3D.IDENTITY]]
			while not todo.is_empty():
				var item: Array = todo.pop_back()
				var node: Node3D = item[0]
				var at: Transform3D = item[1]
				var mi: MeshInstance3D = node as MeshInstance3D
				if mi != null and mi.mesh != null:
					var b: AABB = base * at * mi.mesh.get_aabb()
					bounds = b if not found else bounds.merge(b)
					found = true
				for c: Node in node.get_children():
					var c3: Node3D = c as Node3D
					if c3 != null:
						todo.append([c3, at * c3.transform])
			model.free()
			if w.hit_box.has_volume():
				bounds = base * w.hit_box
				found = true
			if found:
				var sweep: WeaponSweep = WeaponSweep.for_bounds(bounds, feel)
				top = sweep.centre.y + sweep.box.size.y * 0.5
	_tops[w.id] = top
	return top


## The carried pose of a weapon in the right hand (what PlayerCombat.idle_pose returns).
static func idle_of(w: WeaponDef, first: MoveDef) -> Transform3D:
	if w.idle_pose.size() == 6:
		return PlayerRanged.transform_of(w.idle_pose)
	return PlayerCombat.mirror_x(MovePose.new(first).sample(0.0))


## 5. Chain continuity: a move ends within chain_pos_max_m / chain_rot_max_deg of each next move's start; the last move of a chain,
## of the carried pose of its weapon (the guard is raised by the player, not by the chain; the carried pose is where every swing returns).
func check_chain(m: MoveDef, defs: Dictionary[StringName, Resource], weapon: WeaponDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if m.grip_path == null or m.grip_path.point_count < 2:
		return out
	var end: Transform3D = MovePose.new(m).sample(1.0)
	var id: String = str(m.id)
	for next_id: StringName in m.next_moves:
		var nxt: MoveDef = defs[next_id] as MoveDef if defs.has(next_id) else null
		if nxt == null or nxt.grip_path == null or nxt.grip_path.point_count < 2:
			continue
		out.append_array(_chain_gap(id, "start of %s" % next_id, end, MovePose.new(nxt).sample(0.0)))
	if m.next_moves.is_empty() and weapon != null and not weapon.move_ids.is_empty():
		var first: MoveDef = defs[weapon.move_ids[0]] as MoveDef if defs.has(weapon.move_ids[0]) else null
		if first != null and first.grip_path != null and first.grip_path.point_count >= 2:
			# P3-V: with an authored carried arm the path ends in the carried pose as written (the runtime mirrors nothing)
			var home: Transform3D = end if FpPoseTable.carried(weapon.id) != null else PlayerCombat.mirror_x(end)
			out.append_array(_chain_gap(id, "carried pose of %s" % weapon.id, home, idle_of(weapon, first)))
	return out


func _chain_gap(id: String, what: String, from: Transform3D, to: Transform3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pos: float = from.origin.distance_to(to.origin)
	var rot: float = rad_to_deg(from.basis.get_rotation_quaternion().angle_to(to.basis.get_rotation_quaternion()))
	if pos > rules.chain_pos_max_m or rot > rules.chain_rot_max_deg:
		out.append(finding("chain_continuity", id, "%s ends %.1f cm and %.1f deg from the %s (limit %.0f cm, %.0f deg)" % [id, pos * 100.0, rot, what, rules.chain_pos_max_m * 100.0, rules.chain_rot_max_deg]))
	return out


# --- enemy attacks ---

## Rules 2 of one AttackDef of `arch` (windup, start cue or tell, weapon hand travel).
func check_attack(arch: ArchetypeDef, atk: AttackDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var id: String = "%s/%s" % [arch.id, atk.id]
	var fodder: bool = arch.brain == ArchetypeDef.BrainKind.FODDER or arch.fodder_tier
	var need: float = rules.fodder_windup_min_s if fodder else rules.enemy_windup_min_s
	if atk.windup_s < need - EPS:
		out.append(finding("attack_windup", id, "%s windup %.2f s, needs %.2f s%s" % [id, atk.windup_s, need, " (fodder)" if fodder else ""]))
	if arch.brain == ArchetypeDef.BrainKind.PENITENT and arch.rage_tempo_mult > 1.0:
		var raged: float = atk.windup_s / arch.rage_tempo_mult      # PenitentBrain divides the windup by the rage tempo
		if raged < need - EPS:
			out.append(finding("attack_windup", id, "%s windup %.2f s raged (%.2f / tempo %.2f), needs %.2f s" % [id, raged, atk.windup_s, arch.rage_tempo_mult, need]))
	# the tell: the attack's own start cue, or the archetype's attack cue the brain falls back to (Brain._begin_windup)
	if atk.start_cue == &"" and arch.cue_attack == &"":
		out.append(finding("attack_cue", id, "%s has no start_cue (and the archetype has no cue_attack): nothing tells the player the blow is coming" % id))
	_last_hit = -1.0
	_last_peak = -1.0
	var travel: float = hand_travel(arch, atk)
	if _last_hit <= 0.0 and atk.clip_hit_start_s > 0.0:      # no body to measure (the wolf): the window is data, the apex the fallback
		_last_hit = atk.clip_hit_start_s
		_last_apex = _last_hit * WindupProfile.FALLBACK_APEX_FRAC
		_last_end = atk.clip_hit_end_s if atk.clip_hit_end_s > _last_hit else _last_hit + Brain.HIT_FALLBACK_WINDOW_S
	# the windup is a profile (WindupProfile): ease into the apex, hold, strike fast, the blow lands at windup_s
	if _last_hit > 0.0:
		var prof: WindupProfile = WindupProfile.build(atk.windup_s, _last_hit, _last_apex, rules, arch.hold_drift)
		out.append_array(check_profile(id, prof))
		if _last_peak >= 0.0:
			if _last_peak < _last_hit + rules.enemy_peak_eps_s or _last_peak > _last_end:
				out.append(finding("attack_peak", id, "%s clip %s: the %s tip is fastest at %.2f s of clip, the active window is %.2f to %.2f s: the blow peaks %s the window" % [id, atk.clip, arch.hand_bone, _last_peak, _last_hit, _last_end, "before" if _last_peak < _last_hit else "after"]))
			var windup_mps: float = prof.played_windup_peak(_last_long, _last_long_end)
			if windup_mps > _last_peak_mps * rules.enemy_blow_over_windup:
				out.append(finding("attack_windup_peak", id, "%s clip %s: the tip moves faster in the windup as played (%.1f m/s) than in the blow (%.1f m/s): the fastest part is before the active window" % [id, atk.clip, windup_mps, _last_peak_mps]))
			if _last_peak_mps < rules.enemy_peak_speed_min_mps - EPS:
				out.append(finding("attack_peak_speed", id, "%s clip %s: the %s tip peaks at %.1f m/s (needs %.1f m/s): a weak strike" % [id, atk.clip, arch.hand_bone, _last_peak_mps, rules.enemy_peak_speed_min_mps]))
	if travel >= 0.0 and travel < rules.enemy_hand_travel_min_m - EPS:
		out.append(finding("attack_hand_travel", id, "%s clip %s moves the %s tip %.0f cm before the hit (needs %.0f cm)" % [id, atk.clip, arch.hand_bone, travel * 100.0, rules.enemy_hand_travel_min_m * 100.0]))
	return out


## How far (m, model space) the hand bone gets from its farthest earlier position between the start of the clip and its hit start;
## -1 when it cannot be measured (no body, no such bone, no clip).
func hand_travel(arch: ArchetypeDef, atk: AttackDef) -> float:
	var packed: PackedScene = body_scene(arch)
	if packed == null:
		_last_hit = -1.0
		return -1.0
	var root: Node = packed.instantiate()
	var travel: float = -1.0
	var skels: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		var skeleton: Skeleton3D = skels[0] as Skeleton3D
		var bone: int = skeleton.find_bone(arch.hand_bone)
		var library: AnimationLibrary = library_of(arch, root)
		if bone >= 0 and library != null and library.has_animation(atk.clip):
			_tip = WeaponTip.of(arch)
			travel = _travel(skeleton, bone, library.get_animation(atk.clip), atk)
	root.free()
	return travel


## The archetype's body, or the shared humanoid body when it has none of its own (zealot); null for a creature without one (the wolf).
func body_scene(arch: ArchetypeDef) -> PackedScene:
	var packed: PackedScene = null
	for path: String in arch.model_candidates:
		if ResourceLoader.exists(path):
			packed = load(path) as PackedScene
			if packed != null:
				break
	if packed == null and not arch.models.is_empty():
		packed = arch.models[0]
	if packed == null and arch.brain != ArchetypeDef.BrainKind.WOLF and ResourceLoader.exists(REFERENCE_HUMANOID):
		packed = load(REFERENCE_HUMANOID) as PackedScene      # archetypes without a body of their own (zealot) share the humanoid rig
	return packed


func library_of(arch: ArchetypeDef, root: Node) -> AnimationLibrary:
	var own: AnimationPlayer = root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if own != null:
		return own.get_animation_library(&"")
	if _humanoid_library == null:
		_humanoid_library = load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary
	var lib: AnimationLibrary = AnimationLibrary.new()
	for c: StringName in _humanoid_library.get_animation_list():
		lib.add_animation(c, _humanoid_library.get_animation(c))
	if arch.clip_library != "" and ResourceLoader.exists(arch.clip_library):
		var extra: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		for c: StringName in extra.get_animation_list():
			if lib.has_animation(c):
				lib.remove_animation(c)
			lib.add_animation(c, extra.get_animation(c))
	return lib


func _travel(skeleton: Skeleton3D, bone: int, anim: Animation, atk: AttackDef) -> float:
	var hit: float = _hit_of(anim, atk)
	_last_hit = hit
	var points: PackedVector3Array = WindupProfile.hand_points(skeleton, bone, anim, hit, WindupProfile.SAMPLES, _tip)
	_last_points = points
	var end_win: float = _hit_end_of(anim, atk, hit)
	var end: float = minf(anim.length, end_win + WindupProfile.PEAK_TAIL_S)
	var long_pts: PackedVector3Array = WindupProfile.hand_points(skeleton, bone, anim, end, WindupProfile.APEX_SAMPLES, _tip)
	_last_apex = WindupProfile.apex_of(long_pts, end, hit)
	_last_peak = WindupProfile.peak_of(long_pts, end)
	_last_peak_mps = WindupProfile.peak_speed_of(long_pts, end)
	_last_end = end_win
	_last_long = long_pts
	_last_long_end = end
	var far: float = 0.0
	for i: int in range(points.size()):
		for j: int in range(i + 1, points.size()):
			far = maxf(far, points[i].distance_to(points[j]))
	return far


## Clip seconds of the hit window's start: the AttackDef's, else the clip's marker, else the brain's fallback share.
func _hit_of(anim: Animation, atk: AttackDef) -> float:
	var hit: float = atk.clip_hit_start_s
	if hit <= 0.0 and anim.has_marker(&"hit_start"):
		hit = anim.get_marker_time(&"hit_start")
	if hit <= 0.0:
		hit = anim.length * Brain.HIT_FALLBACK_FRAC
	return hit


## Clip seconds of the hit window's end, as Brain._plan reads it.
func _hit_end_of(anim: Animation, atk: AttackDef, hit: float) -> float:
	var he: float = atk.clip_hit_end_s
	if atk.clip_hit_start_s <= 0.0 and anim.has_marker(&"hit_end"):
		he = anim.get_marker_time(&"hit_end")
	return he if he > hit else hit + Brain.HIT_FALLBACK_WINDOW_S


## The telegraph rules of one windup profile (anticipation, slow in and slow out): a hold of enemy_hold_min_s at the apex (WindupProfile freezes the clip
## there), an ease into it that is neither a snap nor a crawl, (a clip that starts at its apex has no ease to judge).
func check_profile(id: String, prof: WindupProfile) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if prof.hold_s < rules.enemy_hold_min_s - EPS:
		out.append(finding("attack_hold", id, "%s holds the top of its windup %.2f s, needs %.2f s (windup %.2f s)" % [id, prof.hold_s, rules.enemy_hold_min_s, prof.wind_s]))
	if prof.ease_s < rules.enemy_ease_in_min_s - EPS:
		out.append(finding("attack_ease_in", id, "%s eases into the apex in %.2f s, needs %.2f s: raise windup_s" % [id, prof.ease_s, rules.enemy_ease_in_min_s]))
	if prof.ease_peak_speed() > rules.enemy_ease_speed_max + EPS:
		out.append(finding("attack_ease_speed", id, "%s raises its clip at up to %.1fx to reach the apex (limit %.1fx): raise windup_s or choose a shorter clip" % [id, prof.ease_peak_speed(), rules.enemy_ease_speed_max]))
	if prof.apex_s >= rules.enemy_apex_min_clip_s and prof.ease_mean_speed() < rules.enemy_ease_speed_min - EPS:
		out.append(finding("attack_ease_speed", id, "%s crawls into the apex at %.2fx of its clip (limit %.2fx): lower windup_s or choose a longer raise" % [id, prof.ease_mean_speed(), rules.enemy_ease_speed_min]))
	return out

