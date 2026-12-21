extends AiTestBase
## AN-3 (art-direction.md 5.6 Fluidity, architecture.md 6.5): no pops at 60 Hz. A pop is a frame where the speed of the weapon tip,
## of a hand bone, of the camera or of any bone changes by more than MotionRules.pop_speed_jump_mps (or the angular speed by more than
## pop_rot_jump_dps) between two consecutive 60 Hz samples. Player: every melee weapon and the three ranged weapons through the real Player
## of the combat arena, stepped by hand. NPC: every archetype through the clips and crossfades its brain uses.
## Pops that exist today and belong to another task are waived in tools/validate/content_waivers.json ("motion_pops").

const ARENA_SPAWN: Vector3 = Vector3(0.0, 0.05, 9.0)
const MELEE_COUNT: int = 5

var rules: MotionRules = load(MotionPopDetector.RULES_PATH) as MotionRules
var waivers: MotionWaivers = MotionWaivers.new()
var rig: MotionPlayerRig
var cases: Dictionary[String, Array] = {}       # key -> Array[MotionPopDetector.Pop]
var frames_by_case: Dictionary[String, int] = {}
var jumps_speed: PackedFloat32Array = PackedFloat32Array()
var jumps_rot: PackedFloat32Array = PackedFloat32Array()
var clean_speed: PackedFloat32Array = PackedFloat32Array()      # the jumps of the cases that have no pop at all
var clean_rot: PackedFloat32Array = PackedFloat32Array()


# --- shared -----------------------------------------------------------------------------------------------------------------

func _record(key: String, det: MotionPopDetector, frame_count: int) -> void:
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	cases[key] = pops
	frames_by_case[key] = frame_count
	_trace(key, det)
	jumps_speed.append_array(det.speed_jump_values)
	jumps_rot.append_array(det.rot_jump_values)
	if pops.is_empty():
		clean_speed.append_array(det.speed_jump_values)
		clean_rot.append_array(det.rot_jump_values)
	if OS.get_environment("MOTION_REPORT") != "":
		print("[REPORT] %s: %s" % [key, _tops(det)])
	det.tracks.clear()      # the samples are not needed after the scan


## Environment variable MOTION_TRACE=<substring of a case key> prints the speed (m/s) of every track of the case, one frame per line.
func _trace(key: String, det: MotionPopDetector) -> void:
	var want: String = OS.get_environment("MOTION_TRACE")
	if want == "" or not key.contains(want):
		return
	for n: String in det.tracks:
		var t: MotionPopDetector.Track = det.tracks[n]
		var line: String = "[TRACE] %s %s:" % [key, n]
		for i: int in range(1, t.positions.size()):
			line += " %.1f" % (t.positions[i].distance_to(t.positions[i - 1]) * 60.0)
		print(line)
		var rline: String = "[TRACE] %s %s rot deg/s:" % [key, n]
		for i: int in range(1, t.rotations.size()):
			rline += " %.0f" % (rad_to_deg(t.rotations[i].angle_to(t.rotations[i - 1])) * 60.0)
		print(rline)


## The three largest jumps of a case, "track@frame=value".
func _tops(det: MotionPopDetector) -> String:
	var rows: Array[Dictionary] = []
	for n: String in det.tracks:
		var t: MotionPopDetector.Track = det.tracks[n]
		var sj: PackedFloat32Array = det.speed_jumps(t.positions)
		var rj: PackedFloat32Array = det.rot_jumps(t.rotations)
		for i: int in range(sj.size()):
			var k: float = det.limit_scale(n)
			rows.append({"s": "%s@%d v=%.1f" % [n, i + 2, sj[i]], "k": sj[i] / (det.rules.pop_speed_jump_mps * k)})
			rows.append({"s": "%s@%d w=%.0f" % [n, i + 2, rj[i]], "k": rj[i] / (det.rules.pop_rot_jump_dps * k)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka: float = a["k"]
		var kb: float = b["k"]
		return ka > kb)
	var out: String = ""
	for i: int in range(mini(4, rows.size())):
		out += "  " + str(rows[i]["s"])
	return out


## Failures for every pop of a case that is not waived, and a note for every waived one.
func _judge(player_side: bool, label: String) -> void:
	var keys: Array = cases.keys()
	keys.sort()
	var waived: int = 0
	var frames_total: int = 0
	for k: String in keys:
		var pops: Array[MotionPopDetector.Pop] = cases[k]
		frames_total += frames_by_case.get(k, 0)
		if pops.is_empty():
			continue
		if waivers.covers(k):
			waived += 1
			print("[MOTION] waived %s: %d pop(s), worst %s -- %s" % [k, pops.size(), pops[0].describe(), waivers.reason(k)])
			continue
		var worst: MotionPopDetector.Pop = pops[0]
		for p: MotionPopDetector.Pop in pops:
			if p.jump / p.limit > worst.jump / worst.limit:
				worst = p
		fail("pop in %s: %d frame(s), worst %s" % [k, pops.size(), worst.describe()])
	for k: String in waivers.unused(player_side):
		fail("unused waiver %s (no case pops there now: delete the entry)" % k)
	var ragdolls: int = 0
	for k: String in keys:
		if k.ends_with("->ragdoll"):
			ragdolls += 1
	if not player_side:
		assert_true(ragdolls >= 8, "ragdoll hand-overs sampled: %d" % ragdolls)
	print("[MOTION] %s (%d ragdoll hand-overs): %d transitions, %d samples, %d waived. Clean transitions: p99 speed jump %.3f m/s, max %.3f (limit %.1f); rot jump p99 %.1f, max %.1f deg/s (limit %.0f). All frames: max %.1f m/s, %.0f deg/s" % [
			label, ragdolls, keys.size(), frames_total, waived, MotionPopDetector.percentile(clean_speed, 0.99), MotionPopDetector.percentile(clean_speed, 1.0),
			rules.pop_speed_jump_mps, MotionPopDetector.percentile(clean_rot, 0.99), MotionPopDetector.percentile(clean_rot, 1.0), rules.pop_rot_jump_dps,
			MotionPopDetector.percentile(jumps_speed, 1.0), MotionPopDetector.percentile(jumps_rot, 1.0)])


# --- player -----------------------------------------------------------------------------------------------------------------

func _player_world() -> void:
	await make_world()
	player.global_position = ARENA_SPAWN
	player.set_look(0.0, 0.0)
	player.set_lantern_lit(true)
	rig = MotionPlayerRig.new(player, MotionPopDetector.new())
	rig.sampling = false
	rig.steps(60)
	rig.sampling = true


func _begin() -> void:
	rig.refill_stamina()
	rig.sampling = false
	rig.steps(30)
	rig.sampling = true
	rig.det = MotionPopDetector.new()
	rig.frames = 0
	rig.steps(6)


func _end(key: String) -> void:
	rig.settle(60)
	_record(key, rig.det, rig.frames)


func _free() -> bool:
	return player.combat.phase == PlayerCombat.Phase.NONE and player.state_id == PlayerFsm.Id.FREE


func _press() -> PlayerCommand:
	return rig.cmd(MotionPlayerRig.ATTACK, MotionPlayerRig.ATTACK)


func _light_1(key: String) -> void:
	_begin()
	rig.step(_press())
	rig.until(_free, 240)
	_end(key)


func _chain(key: String) -> void:
	_begin()
	rig.step(_press())
	var presses: int = 0
	var in_recover: bool = false
	for i: int in range(500):
		var c: PlayerCommand = null
		if player.combat.phase == PlayerCombat.Phase.RECOVER:
			if not in_recover and presses < 2:
				c = _press()
				presses += 1
			in_recover = true
		else:
			in_recover = false
		rig.step(c)
		if _free():
			break
	_end(key)


func _heavy(key: String) -> void:
	_begin()
	rig.step(_press())
	var hold: PlayerCommand = rig.cmd(MotionPlayerRig.ATTACK)
	rig.until(func() -> bool: return player.combat.move != null and player.combat.move.kind == Enums.MoveKind.HEAVY and player.combat.phase == PlayerCombat.Phase.ACTIVE, 200, hold)
	rig.until(_free, 240)
	_end(key)


func _into_recover() -> void:
	rig.step(_press())
	rig.until(func() -> bool: return player.combat.phase == PlayerCombat.Phase.RECOVER, 200)


func _cancel_block(key: String) -> void:
	_begin()
	_into_recover()
	rig.steps(30, rig.cmd(MotionPlayerRig.BLOCK))
	rig.steps(20)
	_end(key)


func _cancel_dodge(key: String) -> void:
	_begin()
	_into_recover()
	rig.step(rig.cmd(MotionPlayerRig.NONE, MotionPlayerRig.DODGE))
	rig.until(_free, 120)
	_end(key)


func _equip(idx: int, key: String) -> void:
	rig.det = MotionPopDetector.new()
	rig.frames = 0
	rig.refill_stamina()
	rig.equip(idx)
	rig.steps(5)
	_end(key)


func test_player_has_no_pops_in_any_transition() -> void:
	await _player_world()
	var ids: Array[StringName] = CombatArena.WEAPON_IDS
	for idx: int in range(ids.size()):
		var id: String = String(ids[idx])
		_equip(idx, "player:%s:equip" % id)
		if idx < MELEE_COUNT:
			_light_1("player:%s:light_1" % id)
			_chain("player:%s:chain" % id)
			_heavy("player:%s:heavy" % id)
			_cancel_block("player:%s:recover->block" % id)
			_cancel_dodge("player:%s:recover->dodge" % id)
		elif id == "wpn_bow":
			_bow("player:%s:draw_release" % id, false)
			_bow("player:%s:steady_aim" % id, true)
		elif id == "wpn_crossbow":
			_crossbow("player:%s:crank_loose" % id)
		else:
			_throw("player:%s:throw" % id)
	_equip(4, "player:wpn_sword:equip_back")
	_lantern("player:wpn_sword:lantern_lower_raise")
	_judge(true, "player")


## End to end: a weapon offset for one frame (40 cm, set after the tick of the real Player) is caught by the sampler and the detector; the same
## idle without the offset is clean.
func test_seeded_pop_is_caught() -> void:
	await _player_world()
	rig.equip(4)
	rig.steps(60)
	var seed_at: int = 20
	var clean: MotionPopDetector = MotionPopDetector.new()
	rig.det = clean
	rig.steps(40)
	assert_eq(clean.scan().size(), 0, "an idle player is clean")
	var dirty: MotionPopDetector = MotionPopDetector.new()
	rig.det = dirty
	var offset: Vector3 = Vector3(0.4, 0.0, 0.0)
	rig.steps_done = 0
	rig.after_step = func(n: int) -> void:
		if n == seed_at:
			rig.player.combat.rig.anchor.global_position += offset
	rig.steps(40)
	rig.after_step = Callable()
	var pops: Array[MotionPopDetector.Pop] = dirty.scan()
	var tip_pops: int = 0
	for p: MotionPopDetector.Pop in pops:
		if p.track == "tip" and p.frame >= seed_at and p.frame <= seed_at + 3:
			tip_pops += 1
	assert_true(tip_pops >= 1, "the seeded 40 cm one-frame offset shows as a tip pop at the frame (%d pops in all)" % pops.size())
	print("[MOTION] seeded pop: 40 cm for one frame -> %s; clean idle max speed jump %.3f m/s" % [pops[0].describe() if not pops.is_empty() else "NOT CAUGHT", MotionPopDetector.percentile(clean.speed_jump_values, 1.0)])


func _bow(key: String, steady: bool) -> void:
	_begin()
	var held: PlayerCommand = rig.cmd(MotionPlayerRig.ATTACK + (MotionPlayerRig.BLOCK if steady else MotionPlayerRig.NONE))
	rig.step(rig.cmd(held.held.keys() as Array[StringName], MotionPlayerRig.ATTACK))
	rig.steps(100, held)                   # nock, full draw, a moment at full draw
	rig.steps(40)                           # let go: the arrow flies, the string comes home
	rig.until(_free, 240)
	_end(key)


func _crossbow(key: String) -> void:
	_begin()
	rig.step(_press())
	rig.steps(200)                          # the crank winds (3 s)
	rig.step(_press())                      # loose
	rig.until(_free, 300)
	_end(key)


func _throw(key: String) -> void:
	_begin()
	rig.step(_press())
	rig.until(_free, 300)
	_end(key)


func _lantern(key: String) -> void:
	_begin()
	var toggle: Array[StringName] = [InputActions.TOGGLE_LIGHT]
	rig.step(rig.cmd(MotionPlayerRig.NONE, toggle))
	rig.steps(40)
	rig.step(rig.cmd(MotionPlayerRig.NONE, toggle))
	rig.steps(40)
	_end(key)


# --- NPC --------------------------------------------------------------------------------------------------------------------

const NPC_POS: Vector3 = Vector3(0.0, 0.05, -4.0)
const LEAD_FRAMES: int = 15             # sampled frames in the old clip before the switch
const TAIL_FRAMES: int = 54             # sampled frames after the switch (three times the longest crossfade)
const WARM_FRAMES: int = 24             # unsampled frames to settle in the starting clip

var _actor: CombatActor
var _bones: PackedStringArray = PackedStringArray()
var _det: MotionPopDetector
var _npc_frames: int = 0
var _model_sig: String = ""
var _verdicts: Dictionary[String, Array] = {}


func _actor_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for f: String in DirAccess.get_files_at("res://content/actors"):
		if f.begins_with("en_") and f.ends_with(".tres"):
			ids.append(StringName(f.get_basename()))
	ids.sort()
	return ids


func _npc_advance(sampled: bool) -> void:
	_actor.animator.tick(DT)
	_actor.animator.tree.advance(DT)
	if sampled:
		_npc_sample()


func _npc_sample() -> void:
	var sk: Skeleton3D = _actor.skeleton
	for i: int in range(sk.get_bone_count()):
		_det.sample(_bones[i], sk.get_bone_global_pose(i))
	_npc_frames += 1


func _npc_frames_run(n: int, sampled: bool) -> void:
	for i: int in range(n):
		_npc_advance(sampled)


func _npc_begin(from_logical: StringName, from_scale: float, warm: int = WARM_FRAMES) -> void:
	_det = MotionPopDetector.new()
	_npc_frames = 0
	_actor.play(from_logical, from_scale, true)
	_npc_frames_run(warm, false)


func _npc_end(key: String) -> void:
	_record(key, _det, _npc_frames)


## `start`: plays the old clip (logical name or attack clip); `change`: what the brain or the body does at the switch; the frames of the
## old clip before it and of the new one after it are sampled.
func _npc_case(key: String, sig_extra: String, from_logical: StringName, from_scale: float, lead: int, change: Callable, tail: int = TAIL_FRAMES, warm: int = WARM_FRAMES) -> void:
	# Archetypes that share a model and play the same clips give the same samples: the first one's verdict stands for the others.
	var sig: String = "%s|%s|%s|%.3f|%d|%s" % [_model_sig, _actor.clip_of(from_logical), sig_extra, from_scale, warm, key.get_slice(":", 1)]
	if _verdicts.has(sig):
		var seen: Array = _verdicts[sig]
		var copy: Array[MotionPopDetector.Pop] = []
		for p: MotionPopDetector.Pop in seen[0]:
			copy.append(p)
		cases[key] = copy
		frames_by_case[key] = seen[1]
		return
	_npc_begin(from_logical, from_scale, warm)
	_npc_frames_run(lead, true)
	change.call()
	_npc_frames_run(tail, true)
	_npc_end(key)
	_verdicts[sig] = [cases[key], _npc_frames]


func _spawn_npc(id: StringName) -> bool:
	_actor = EnemySpawner.spawn(arena, id, NPC_POS, false, player.global_position, 0)
	if _actor == null:
		return false
	await frames(2)
	if _actor.animator == null or _actor.skeleton == null:
		_actor.queue_free()
		return false
	_actor.set_physics_process(false)
	var model: Node = _actor.get_node_or_null("Model")
	_model_sig = model.scene_file_path if model != null and model.scene_file_path != "" else String(id)
	_actor.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_bones = PackedStringArray()
	for i: int in range(_actor.skeleton.get_bone_count()):
		_bones.append("%03d_%s" % [i, _actor.skeleton.get_bone_name(i)])
	return true


func _has(logical: StringName) -> bool:
	return _actor.archetype.clips.has(logical) and _actor.animator.has_clip(_actor.clip_of(logical))


func _npc_clips_of(id: StringName) -> void:
	var a: CombatActor = _actor
	var key: String = String(id)
	var pairs: Array[Array] = [[&"idle", &"walk"], [&"walk", &"idle"], [&"walk", &"run"], [&"run", &"walk"], [&"idle", &"run"], [&"run", &"idle"],
			[&"idle", &"block"], [&"block", &"idle"], [&"idle", &"cower"], [&"cower", &"idle"]]
	for pair: Array in pairs:
		var from_l: StringName = pair[0]
		var to_l: StringName = pair[1]
		if _has(from_l) and _has(to_l) and a.clip_of(from_l) != a.clip_of(to_l):
			_npc_case("%s:%s->%s" % [key, from_l, to_l], String(a.clip_of(to_l)), from_l, 1.0, LEAD_FRAMES, func() -> void: a.play(to_l, 1.0))
	# Attacks: the brain starts them from the locomotion clip, stretched so that the hit marker lands on the windup, and ends them in locomotion.
	var attacks: Array[AttackDef] = a.archetype.attacks.duplicate()
	if a.archetype.unarmed_attack != null:
		attacks.append(a.archetype.unarmed_attack)
	for atk: AttackDef in attacks:
		if not a.animator.has_clip(atk.clip):
			continue
		var length: float = a.animator.length_of(atk.clip)
		var hs: float = a.animator.marker_time(atk.clip, &"hit_start")
		if hs <= 0.0:
			hs = length * 0.4
		var speed: float = clampf(hs / maxf(atk.windup_s, 0.05), 0.2, 2.5)
		var frames_total: int = ceili(length / speed / DT)
		var aid: String = String(atk.id)
		if _has(&"idle"):
			_npc_case("%s:idle->attack_%s" % [key, aid], "%s@%.3f" % [atk.clip, speed], &"idle", 1.0, LEAD_FRAMES, func() -> void: a.animator.play(atk.clip, speed, true), mini(frames_total, 150))
			# the end of the attack: the brain returns to locomotion when the recovery is over
			_npc_case("%s:attack_%s->idle" % [key, aid], "%s@%.3f" % [atk.clip, speed], atk.clip, speed, LEAD_FRAMES, func() -> void: a.play(&"idle", 1.0),
					TAIL_FRAMES, maxi(frames_total - LEAD_FRAMES, 0))
		for react: StringName in [&"flinch", &"stagger"]:
			if _has(react):
				var at: int = clampi(int(float(frames_total) * 0.45), LEAD_FRAMES, 120)
				_npc_case("%s:attack_%s->%s" % [key, aid, react], "%s@%.3f>%s" % [atk.clip, speed, a.clip_of(react)], atk.clip, speed, LEAD_FRAMES,
						func() -> void: a.play(react, 1.0, true), TAIL_FRAMES + 10, at - LEAD_FRAMES)
	for react: StringName in [&"flinch", &"stagger", &"stagger_head", &"knockdown"]:
		if _has(react) and _has(&"idle"):
			var len_frames: int = ceili(a.animator.length_of(a.clip_of(react)) / DT)
			if react == &"flinch":
				_npc_case("%s:idle->%s" % [key, react], String(a.clip_of(react)), &"idle", 1.0, LEAD_FRAMES, func() -> void: a.play(react, 1.0, true), TAIL_FRAMES + 20)
			else:
				# stagger and knockdown run out and go back to idle (play_then / the get-up of the brain)
				_npc_case("%s:idle->%s" % [key, react], String(a.clip_of(react)), &"idle", 1.0, LEAD_FRAMES, func() -> void:
					a.animator.play_then(a.clip_of(react), a.clip_of(&"idle"))
					_npc_frames_run(mini(len_frames, 160), true), TAIL_FRAMES + 20)
	if _has(&"death") and not a.archetype.ragdoll:
		_npc_case("%s:idle->death" % key, String(a.clip_of(&"death")), &"idle", 1.0, LEAD_FRAMES, func() -> void: a.play(&"death", 1.0, true), mini(ceili(a.animator.length_of(a.clip_of(&"death")) / DT), 120))
	a.queue_free()


## The death of a ragdoll archetype: the animation hands the body over to the physical bones. Real physics frames. The simulated pose is not
## read back by Skeleton3D.get_bone_global_pose, so the bones of the ragdoll are sampled through their bodies (the bone's world transform:
## body * body_offset^-1), and the animation's last frames the same way through the skeleton: one track per ragdoll bone, world space.
func _ragdoll_sample(use_bodies: bool) -> void:
	var sk: Skeleton3D = _actor.skeleton
	if not use_bodies:
		for entry: ActorRagdoll.Spec in ActorRagdoll.plan():
			var i: int = sk.find_bone(entry.bone)
			if i >= 0:
				_det.sample("rd_" + entry.bone, sk.global_transform * sk.get_bone_global_pose(i))
		_npc_frames += 1
		return
	for pb: PhysicalBone3D in _actor.ragdoll.bones:
		var label: String = pb.get(&"bone_name")
		_det.sample("rd_" + label, pb.global_transform * pb.body_offset.affine_inverse())
	_npc_frames += 1


func _npc_ragdoll(id: StringName) -> void:
	if not await _spawn_npc(id):
		return
	if not _actor.archetype.ragdoll:
		_actor.queue_free()
		return
	_actor.set_physics_process(true)           # the corpse tick; the brain is dead after die()
	_npc_begin(&"idle", 1.0)
	for i: int in range(LEAD_FRAMES):
		_actor.animator.tick(DT)
		_actor.animator.tree.advance(DT)
		_ragdoll_sample(false)
	_actor.set_physics_process(false)
	_actor.die(hit_info(60.0, 0.0, Enums.BodyPart.TORSO))
	if _actor.ragdoll == null:                  # the Revived go down and get up again: no ragdoll
		_actor.queue_free()
		return
	var head_body: PhysicalBone3D = null
	for pb: PhysicalBone3D in _actor.ragdoll.bones:
		var bone_label: String = pb.get(&"bone_name")
		if bone_label == "Head":
			head_body = pb
	var head_before: Vector3 = head_body.global_position if head_body != null else Vector3.ZERO
	for i: int in range(40):
		await tree.physics_frame
		_ragdoll_sample(true)
	if head_body != null:
		var moved: float = head_body.global_position.distance_to(head_before)
		assert_true(moved > 0.1, "%s: the ragdoll really moved in the samples (head moved %.3f m)" % [id, moved])
	_npc_end("%s:idle->ragdoll" % String(id))
	_actor.queue_free()


func test_npc_has_no_pops_in_any_transition() -> void:
	await make_world()
	var tested: int = 0
	for id: StringName in _actor_ids():
		if await _spawn_npc(id):
			_npc_clips_of(id)
			tested += 1
		await frames(1)
	for id: StringName in _actor_ids():
		await _npc_ragdoll(id)
	assert_true(tested >= 10, "archetypes sampled: %d" % tested)
	_judge(false, "npc (%d archetypes)" % tested)
