extends AiTestBase
## AN-3 (art-direction.md 5.6 Fluidity, architecture.md 6.5): no pops at 60 Hz. A pop is a frame where the velocity of the weapon tip, of a hand
## or arm bone, of the camera or of any bone changes by more than the limit of its class (MotionRules.pop_*_mps / pop_*_dps) between two
## consecutive samples. Player: every melee weapon, the ranged weapons, locomotion, stagger, knock-down, block, parry and the render-rate
## blend of the hands, through the real Player of the combat arena, stepped by hand. NPC: every archetype through the clips and crossfades
## its brain uses. Pops that exist today and belong to another task are waived and pinned in tools/validate/content_waivers.json ("motion_pops").

const ARENA_SPAWN: Vector3 = Vector3(0.0, 0.05, 9.0)
const MELEE_COUNT: int = 5

var rules: MotionRules = load(MotionPopDetector.RULES_PATH) as MotionRules
var waivers: MotionWaivers = MotionWaivers.new()
var rig: MotionPlayerRig
var cases: Dictionary[String, Array] = {}       # key -> Array[MotionPopDetector.Pop]
var frames_by_case: Dictionary[String, int] = {}
var all_by_class: Dictionary[String, PackedFloat32Array] = {}   # per class: every speed jump (m/s) of every case
var all_rot_by_class: Dictionary[String, PackedFloat32Array] = {}
var clean_max: Dictionary[String, Vector2] = {}                  # per class: the largest jump (m/s, deg/s) of the cases that have no pop at all


# --- shared -----------------------------------------------------------------------------------------------------------------

func _record(key: String, det: MotionPopDetector, frame_count: int) -> void:
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	cases[key] = pops
	frames_by_case[key] = frame_count
	_trace(key, det)
	for cls: String in det.speed_by_class:
		var a: PackedFloat32Array = all_by_class.get(cls, PackedFloat32Array())
		a.append_array(det.speed_by_class[cls])
		all_by_class[cls] = a
		var r: PackedFloat32Array = all_rot_by_class.get(cls, PackedFloat32Array())
		r.append_array(det.rot_by_class[cls])
		all_rot_by_class[cls] = r
		if pops.is_empty():
			var m: Vector2 = clean_max.get(cls, Vector2.ZERO)
			clean_max[cls] = Vector2(maxf(m.x, MotionPopDetector.percentile(det.speed_by_class[cls], 1.0)), maxf(m.y, MotionPopDetector.percentile(det.rot_by_class[cls], 1.0)))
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
			var lim: Vector2 = det.limits(MotionPopDetector.class_of(n))
			rows.append({"s": "%s@%d v=%.1f" % [n, i + 2, sj[i]], "k": sj[i] / lim.x})
			rows.append({"s": "%s@%d w=%.0f" % [n, i + 2, rj[i]], "k": rj[i] / lim.y})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka: float = a["k"]
		var kb: float = b["k"]
		return ka > kb)
	var out: String = ""
	for i: int in range(mini(4, rows.size())):
		out += "  " + str(rows[i]["s"])
	return out


## Failures for every pop of a case that is not waived, and a note for every waived one.
func _judge(player_side: bool, label: String, prefix: String = "", slice_ids: Array[StringName] = []) -> void:
	var keys: Array = cases.keys()
	keys.sort()
	var waived: int = 0
	var frames_total: int = 0
	for k: String in keys:
		var pops: Array[MotionPopDetector.Pop] = cases[k]
		frames_total += frames_by_case.get(k, 0)
		if pops.is_empty():
			continue
		var worst: MotionPopDetector.Pop = pops[0]
		var tracks: Dictionary[String, bool] = {}
		var max_speed: float = 0.0
		var max_rot: float = 0.0
		for p: MotionPopDetector.Pop in pops:
			tracks[p.track] = true
			if p.kind == "speed":
				max_speed = maxf(max_speed, p.jump)
			else:
				max_rot = maxf(max_rot, p.jump)
			if p.jump / p.limit > worst.jump / worst.limit:
				worst = p
		if OS.get_environment("MOTION_DUMP") != "":
			print("[POPCASE] %s|%s|%s|%.2f|%d|%.2f|%.2f" % [k, worst.track, worst.kind, worst.jump, tracks.size(), max_speed, max_rot])
		if waivers.covers(k):
			var why: String = waivers.check_pin(k, pops)
			if why != "":
				fail("waiver of %s no longer holds: %s" % [k, why])
			else:
				waived += 1
				print("[MOTION] waived %s: %d pop(s), worst %s -- %s" % [k, pops.size(), worst.describe(), waivers.reason(k)])
			continue
		fail("pop in %s: %d frame(s) on %d track(s), worst %s" % [k, pops.size(), tracks.size(), worst.describe()])
	for k: String in waivers.unused(player_side, prefix):
		if not slice_ids.is_empty() and not slice_ids.has(StringName(k.get_slice(":", 0))):
			continue
		fail("unused waiver %s (no case pops there now: delete the entry)" % k)
	var ragdolls: int = 0
	for k: String in keys:
		if k.ends_with("->ragdoll"):
			ragdolls += 1
	if not player_side:
		assert_true(ragdolls >= 1, "ragdoll hand-overs sampled: %d" % ragdolls)
	print("[MOTION] %s (%d ragdoll hand-overs): %d transitions, %d samples, %d waived" % [label, ragdolls, keys.size(), frames_total, waived])
	for cls: String in MotionPopDetector.CLASSES:
		if not all_by_class.has(cls):
			continue
		var lim: Vector2 = MotionPopDetector.new(rules).limits(cls)
		var cm: Vector2 = clean_max.get(cls, Vector2.ZERO)
		print("[MOTION]   class %-6s all frames p99 %.2f m/s %.0f deg/s, max %.1f m/s %.0f deg/s; pop-free cases max %.2f m/s %.0f deg/s; limit %.1f m/s %.0f deg/s" % [
				cls, MotionPopDetector.percentile(all_by_class[cls], 0.99), MotionPopDetector.percentile(all_rot_by_class[cls], 0.99),
				MotionPopDetector.percentile(all_by_class[cls], 1.0), MotionPopDetector.percentile(all_rot_by_class[cls], 1.0), cm.x, cm.y, lim.x, lim.y])


# --- player -----------------------------------------------------------------------------------------------------------------

func _player_world() -> void:
	await make_world()
	player.global_position = ARENA_SPAWN
	player.set_look(0.0, 0.0)
	player.set_lantern_lit(true)
	rig = MotionPlayerRig.new(player, MotionPopDetector.new())
	rig.sampling = false
	rig.steps(40)
	rig.sampling = true


## A fresh detector; the previous case ended with 40 settled frames (the chain forgets after 27).
func _begin() -> void:
	rig.refill_stamina()
	rig.det = MotionPopDetector.new()
	rig.frames = 0
	rig.steps(4)


func _end(key: String) -> void:
	rig.settle(40)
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
	rig.until(func() -> bool: return player.combat.phase == PlayerCombat.Phase.CHARGE and player.combat.charge >= 1.0, 200, hold)
	rig.steps(30, hold)                      # held at the top: the tremble
	rig.until(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, 30, rig.cmd([] as Array[StringName]))
	rig.until(_free, 240)
	_end(key)


func _into_recover() -> void:
	rig.step(_press())
	rig.until(func() -> bool: return player.combat.phase == PlayerCombat.Phase.RECOVER, 200)


func _cancel_block(key: String) -> void:
	_begin()
	_into_recover()
	rig.steps(16, rig.cmd(MotionPlayerRig.BLOCK))
	rig.steps(10)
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
	_judge(true, "player", "player:wpn_")


## The smallest one-frame excursion (m) a class catches: limit / (2 hz).
func _smallest_excursion(cls: String) -> float:
	return MotionPopDetector.new(rules).limits(cls).x / (2.0 * rules.sample_hz)


## End to end: a hand bone of the real Player moved for one frame by 1.2 times the smallest excursion the hand class catches is caught; the same
## idle without it is clean.
func test_seeded_hand_pop_is_caught() -> void:
	await _player_world()
	rig.equip(4)
	rig.steps(40)
	var clean: MotionPopDetector = MotionPopDetector.new()
	rig.det = clean
	rig.steps(24)
	assert_eq(clean.scan().size(), 0, "an idle player is clean")
	var size: float = _smallest_excursion("hand") * 1.2
	var dirty: MotionPopDetector = MotionPopDetector.new()
	rig.det = dirty
	rig.steps_done = 0
	rig.after_step = func(n: int) -> void:
		if n == 12:
			rig.nudge_hand(&"r", Vector3(size, 0.0, 0.0))
	rig.steps(24)
	rig.after_step = Callable()
	var pops: Array[MotionPopDetector.Pop] = dirty.scan()
	var caught: bool = false
	for p: MotionPopDetector.Pop in pops:
		if p.track == "hand_r" and p.frame >= 12 and p.frame <= 14:
			caught = true
	assert_true(caught, "a %.1f cm one-frame hand excursion shows as a hand_r pop at the frame (%d pops in all)" % [size * 100.0, pops.size()])
	print("[MOTION] seeded hand pop: %.1f cm (1.2 x the smallest catchable %.1f cm) -> %s" % [size * 100.0, size * 100.0 / 1.2, pops[0].describe() if not pops.is_empty() else "NOT CAUGHT"])
	# and the tip: a 40 cm offset of the weapon
	var tip_det: MotionPopDetector = MotionPopDetector.new()
	rig.det = tip_det
	rig.steps_done = 0
	rig.after_step = func(n: int) -> void:
		if n == 12:
			rig.player.combat.rig.anchor.global_position += Vector3(0.4, 0.0, 0.0)
	rig.steps(24)
	rig.after_step = Callable()
	var tip_caught: bool = false
	for p: MotionPopDetector.Pop in tip_det.scan():
		if p.track == "tip":
			tip_caught = true
	assert_true(tip_caught, "a 40 cm weapon offset shows as a tip pop")


func _bow(key: String, steady: bool) -> void:
	_begin()
	var held: PlayerCommand = rig.cmd(MotionPlayerRig.ATTACK + (MotionPlayerRig.BLOCK if steady else MotionPlayerRig.NONE))
	rig.step(rig.cmd(held.held.keys() as Array[StringName], MotionPlayerRig.ATTACK))
	rig.steps(80, held)                    # nock, full draw, a moment at full draw
	rig.steps(24)                           # let go: the arrow flies, the string comes home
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
	rig.steps(24)
	rig.step(rig.cmd(MotionPlayerRig.NONE, toggle))
	rig.steps(24)
	_end(key)


# --- player: the body (locomotion, hits taken, defence) and the render-rate blend of the hands ------------------------------------------

func _body_case(key: String, run: Callable) -> void:
	player.global_position = ARENA_SPAWN
	player.velocity = Vector3.ZERO
	player.set_look(0.0, 0.0)
	_begin()
	run.call()
	_end(key)


func _strike() -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"motion"
	info.severity = 1
	info.point = player.camera.global_position + player.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = CombatRules.resolve(info, player.defender_state(), player.combat.rules)
	player.apply_hit(info, result)


func test_player_body_states_have_no_pops() -> void:
	await _player_world()
	rig.equip(4)
	rig.steps(40)
	var fwd: Vector2 = Vector2(0.0, 1.0)
	var sprint: Array[StringName] = [InputActions.SPRINT]
	var crouch: Array[StringName] = [InputActions.CROUCH]
	var jump: Array[StringName] = [InputActions.JUMP_MANTLE]
	var block: Array[StringName] = [InputActions.BLOCK]
	_body_case("player:body:walk", func() -> void: rig.steps(50, rig.cmd(MotionPlayerRig.NONE, MotionPlayerRig.NONE, fwd)))
	_body_case("player:body:sprint", func() -> void: rig.steps(50, rig.cmd(sprint, MotionPlayerRig.NONE, fwd)))
	_body_case("player:body:crouch", func() -> void:
		rig.steps(30, rig.cmd(crouch))
		rig.steps(20))
	_body_case("player:body:jump_land", func() -> void:
		rig.step(rig.cmd(MotionPlayerRig.NONE, jump, fwd))
		rig.steps(50, rig.cmd(MotionPlayerRig.NONE, MotionPlayerRig.NONE, fwd)))
	_body_case("player:body:stagger", func() -> void:
		player.wounds.stagger_for(0.8)
		rig.steps(60))
	_body_case("player:body:knockdown", func() -> void:
		player.request_state(PlayerFsm.Id.DOWN)
		var wt: WoundTuning = player.wounds.tuning
		rig.steps(mini(ceili((wt.down_s + wt.get_up_s) * 60.0) + 4, 200)))
	_body_case("player:body:block_impact", func() -> void:
		rig.steps(20, rig.cmd(block))
		_strike()
		rig.steps(16, rig.cmd(block)))
	_body_case("player:body:parry", func() -> void:
		rig.step(rig.cmd(block, block))
		rig.steps(3, rig.cmd(block))
		_strike()
		rig.steps(24, rig.cmd(block)))
	_judge(true, "player body", "player:body:")


## The hands as the renderer draws them between two physics ticks: render frames at 144 Hz, FpRig.blend_hands(fraction) before each sample
## (the weapon node itself is interpolated by the engine and is not part of this). Limits scale with the frame length.
func test_player_hands_have_no_pops_at_a_render_rate_that_is_not_the_physics_rate() -> void:
	await _player_world()
	rig.equip(4)
	rig.steps(40)
	var render_hz: float = 144.0
	_begin()
	rig.sampling = false
	var det: MotionPopDetector = MotionPopDetector.new()
	det.hz = render_hz
	rig.det = det
	var fig: FpRig = player.combat.rig
	var frames_n: int = 0
	var ticks: int = 0
	for r: int in range(int(render_hz * 1.4)):
		var t: float = float(r) / render_hz * 60.0
		var need: int = floori(t) + 1
		while ticks < need:
			rig.step(_press() if ticks == 6 else null)
			ticks += 1
		fig.blend_hands(t - floorf(t))
		rig.sample_hands()
		frames_n += 1
	fig.restore_tick_hands()
	_record("player:render:light_1_at_144hz", det, frames_n)
	_judge(true, "player render blend", "player:render:")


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
var _drive: WindupProfile              # the windup profile that sets the attack clip's speed frame by frame (null = constant speed)
var _drive_next: WindupProfile
var _drive_t: float = 0.0
var _drive_clip: StringName = &""
var _fighting: bool = false            # the next cases run as a fighting body moves (PoseInertia), as CombatActor._in_fight has it in the game


func _actor_ids() -> Array[StringName]:
	var names: PackedStringArray = PackedStringArray()
	for f: String in DirAccess.get_files_at("res://content/actors"):
		if f.begins_with("en_") and f.ends_with(".tres"):
			names.append(f.get_basename())
	names.sort()          # as text: StringNames sort by address, which changes with the order the scripts load in, and each death is seeded
	var ids: Array[StringName] = []
	for n: String in names:
		ids.append(StringName(n))
	return ids


func _npc_advance(sampled: bool) -> void:
	if _drive != null:      # an enemy windup as the brain plays it (AN-6): ease into the apex, hold, strike, then the clip at its own speed
		var after: float = maxf(1.0, _drive.strike_speed() - Brain.CLIP_SLEW_PER_S * (_drive_t - _drive.wind_s))     # as the brain settles it
		_actor.animator.play(_drive_clip, _drive.speed_at(_drive_t, DT) if _drive_t < _drive.wind_s else after)
		_drive_t += DT
	_actor.animator.tick(DT)
	_actor.animator.tree.advance(DT)
	if _actor.animator.lean != null:
		_actor.animator.lean.apply_lean()       # on top of the pose, as the skeleton does every frame in the game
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
	_drive = _drive_next
	_drive_t = 0.0
	if _actor.animator.inertia != null:
		_actor.animator.inertia.stop()
		_actor.animator.set_fighting(_fighting)
	_actor.play(from_logical, from_scale, true)
	_npc_frames_run(warm, false)


func _npc_end(key: String) -> void:
	_drive = null
	_drive_next = null
	_record(key, _det, _npc_frames)


## `start`: plays the old clip (logical name or attack clip); `change`: what the brain or the body does at the switch; the frames of the
## old clip before it and of the new one after it are sampled.
func _npc_case(key: String, sig_extra: String, from_logical: StringName, from_scale: float, lead: int, change: Callable, tail: int = TAIL_FRAMES, warm: int = WARM_FRAMES) -> void:
	# Archetypes that share a model and play the same clips give the same samples: the first one's verdict stands for the others.
	var sig: String = "%s|%s|%s|%.3f|%d|%s|%s" % [_model_sig, _actor.clip_of(from_logical), sig_extra, from_scale, warm, key.get_slice(":", 1), _fight_sig()]
	if _verdicts.has(sig):
		_drive_next = null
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


func _start_attack(a: CombatActor, clip: StringName, speed: float, prof: WindupProfile) -> void:
	a.animator.play(clip, speed, true)
	_drive = prof
	_drive_t = 0.0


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


## What the actor does on a blow: a flinch is the additive layer and the spring lean (CombatActor._react_to_blow), a stagger the full-body clip
## through apply_stagger's own call.
func _react(a: CombatActor, react: StringName) -> void:
	if react == &"flinch":
		a.animator.hit(Vector3(0.6, 0.0, -0.8), 1.0, Enums.BodyPart.TORSO)
	else:
		_drive = null                    # as in the game: a staggered body's brain drives its attack no more
		a.animator.play_then(a.clip_of(react), a.clip_of(&"idle"))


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
	# A body that attacks is in a fight: its clips flow into each other by PoseInertia, not by the crossfade.
	_fighting = true
	# Attacks: the brain starts them from the locomotion clip, stretched so that the hit marker lands on the windup, and ends them in locomotion.
	var attacks: Array[AttackDef] = a.archetype.attacks.duplicate()
	if a.archetype.unarmed_attack != null:
		attacks.append(a.archetype.unarmed_attack)
	for atk: AttackDef in attacks:
		if not a.animator.has_clip(atk.clip):
			continue
		var length: float = a.animator.length_of(atk.clip)
		var plan: Brain.Plan = a.brain._plan(atk)
		var prof: WindupProfile = WindupProfile.build(atk.windup_s, plan.hit_s, plan.apex_s, null, a.archetype.hold_drift)
		var speed: float = prof.speed_at(0.0, DT)
		var frames_total: int = ceili((atk.windup_s + maxf(length - plan.hit_s, 0.0)) / DT)
		var aid: String = String(atk.id)
		var psig: String = "prof%.3f/%.3f/%.3f" % [atk.windup_s, plan.hit_s, plan.apex_s]
		_drive_clip = atk.clip
		if _has(&"idle"):
			_npc_case("%s:idle->attack_%s" % [key, aid], "%s@%s" % [atk.clip, psig], &"idle", 1.0, LEAD_FRAMES, func() -> void: _start_attack(a, atk.clip, speed, prof), mini(frames_total, 150))
			# the end of the attack: the brain returns to locomotion when the recovery is over
			_drive_next = prof
			_npc_case("%s:attack_%s->idle" % [key, aid], "%s@%s" % [atk.clip, psig], atk.clip, speed, LEAD_FRAMES, func() -> void: a.play(&"idle", 1.0),
					TAIL_FRAMES, maxi(frames_total - LEAD_FRAMES, 0))
		for react: StringName in [&"flinch", &"stagger"]:
			if _has(react):
				var at: int = clampi(int(float(frames_total) * 0.45), LEAD_FRAMES, 120)
				_drive_next = prof
				_npc_case("%s:attack_%s->%s" % [key, aid, react], "%s@%s>%s" % [atk.clip, psig, a.clip_of(react)], atk.clip, speed, LEAD_FRAMES,
						func() -> void: _react(a, react), TAIL_FRAMES + 10, at - LEAD_FRAMES)
	_fighting = false
	for react: StringName in [&"flinch", &"stagger", &"stagger_head", &"knockdown"]:
		if _has(react) and _has(&"idle"):
			var len_frames: int = ceili(a.animator.length_of(a.clip_of(react)) / DT)
			if react == &"flinch":
				_npc_case("%s:idle->%s" % [key, react], String(a.clip_of(react)), &"idle", 1.0, LEAD_FRAMES, func() -> void: _react(a, react), TAIL_FRAMES + 20)
			else:
				# stagger and knockdown run out and go back to idle (play_then / the get-up of the brain)
				_npc_case("%s:idle->%s" % [key, react], String(a.clip_of(react)), &"idle", 1.0, LEAD_FRAMES, func() -> void:
					a.animator.play_then(a.clip_of(react), a.clip_of(&"idle"))
					_npc_frames_run(mini(len_frames, 160), true), TAIL_FRAMES + 20)
	if a.animator.inertia != null and a.animator.flows:
		_npc_fight_clips_of(id)
	if _has(&"death") and not a.archetype.ragdoll:
		_npc_case("%s:idle->death" % key, String(a.clip_of(&"death")), &"idle", 1.0, LEAD_FRAMES, func() -> void: a.play(&"death", 1.0, true), mini(ceili(a.animator.length_of(a.clip_of(&"death")) / DT), 120))
	a.queue_free()


## The reactions of a body with fight clips of its own, in a fight: thrown to either side, driven back, the parry and the blow that lands on it.
func _npc_fight_clips_of(id: StringName) -> void:
	var a: CombatActor = _actor
	_fighting = true
	for react: StringName in [&"stagger", &"stagger_l", &"stagger_r", &"stagger_head", &"block", &"block_hit"]:
		if not _has(react):
			continue
		var from_l: StringName = &"block" if react == &"block_hit" else &"idle"
		var to_l: StringName = &"idle" if react != &"block_hit" else &"block"
		var len_frames: int = ceili(a.animator.length_of(a.clip_of(react)) / DT)
		_npc_case("%s:%s->%s~fight" % [id, from_l, react], String(a.clip_of(react)), from_l, 1.0, LEAD_FRAMES, func() -> void:
			a.animator.play_then(a.clip_of(react), a.clip_of(to_l))
			_npc_frames_run(mini(len_frames, 160), true), TAIL_FRAMES)
	_fighting = false


## What the fighting layers of a body depend on (bodies with one model may have a free or a busy left hand).
func _fight_sig() -> String:
	var it: PoseInertia = _actor.animator.inertia
	return "" if it == null or not _fighting else "fight %.2f %s %s" % [it.loose, it.empty_r, _actor.animator.flows]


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
		# while the hit reaction still plays the bodies are not simulated and do not move: what is seen is the skeleton, modifiers and all
		var seen: Transform3D = _seen_pose[label] if _actor.ragdoll.handing_over() and _seen_pose.has(label) else pb.global_transform * pb.body_offset.affine_inverse()
		_det.sample("rd_" + label, seen)
	_npc_frames += 1


var _seen_pose: Dictionary[String, Transform3D] = {}       # the ragdoll's bones as last drawn


func _watch_skeleton() -> void:
	var sk: Skeleton3D = _actor.skeleton
	_seen_pose.clear()
	sk.skeleton_updated.connect(func() -> void:
		for entry: ActorRagdoll.Spec in ActorRagdoll.plan():
			var i: int = sk.find_bone(entry.bone)
			if i >= 0:
				_seen_pose[entry.bone] = sk.global_transform * sk.get_bone_global_pose(i))


## `pop_frame` >= 0: on that frame after the death the left upper arm is thrown 0.2 m aside, once (test_seeded_ragdoll_pop_is_caught).
func _npc_ragdoll(id: StringName, pop_frame: int = -1) -> void:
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
		for grip: ActorGrip in [_actor.torch_grip, _actor.weapon_grip]:
			if grip != null:
				grip.apply(DT)              # as the skeleton does every frame in the game: the arm raised with a torch is what is seen
		_ragdoll_sample(false)
	_actor.animator.tree.advance(0.0)       # the clip's pose back on the bones: the skeleton raises the arm again itself
	if _actor.animator.lean != null:
		_actor.animator.lean.apply_lean()
	_actor.set_physics_process(false)
	_watch_skeleton()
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
		if i == pop_frame:
			_throw_arm()
		_ragdoll_sample(true)
	if head_body != null:
		var moved: float = head_body.global_position.distance_to(head_before)
		assert_true(moved > 0.1, "%s: the ragdoll really moved in the samples (head moved %.3f m)" % [id, moved])
	_npc_end("%s:idle->ragdoll" % String(id))
	_actor.queue_free()


## The pop itself: the skeleton's pose while the hit reaction still plays, the physical body once it has taken over.
func _throw_arm() -> void:
	var aside: Vector3 = Vector3(0.2, 0.0, 0.0)
	if _actor.ragdoll.handing_over():
		var moved: Transform3D = _seen_pose["upperarm_l"]
		moved.origin += aside
		_seen_pose["upperarm_l"] = moved
		return
	var pb: PhysicalBone3D = _actor.ragdoll.body_of(&"upperarm_l")
	var there: Transform3D = pb.global_transform
	there.origin += aside
	PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, there)


## The ragdoll track is not blind: the same death is clean as it is, and fails with one thrown arm, both before and after the bodies take over.
func test_seeded_ragdoll_pop_is_caught() -> void:
	await make_world()
	var found: Array[int] = []
	for pop_frame: int in [-1, 2, 24]:
		await _npc_ragdoll(&"en_brigand", pop_frame)
		var pops: Array[MotionPopDetector.Pop] = cases["en_brigand:idle->ragdoll"]
		var on_arm: int = 0
		for p: MotionPopDetector.Pop in pops:
			if p.track.begins_with("rd_upperarm_l"):
				on_arm += 1
		found.append(on_arm)
		cases.clear()
		await frames(2)
	print("[MOTION] seeded ragdoll pop: clean %d, thrown in the hand-over %d, thrown after it %d" % [found[0], found[1], found[2]])
	assert_eq(found[0], 0, "clean without the throw")
	assert_true(found[1] > 0, "a jump during the hand-over is caught")
	assert_true(found[2] > 0, "a jump of a physical body is caught")


## The death whose folding knee the motor once beat into the ground (rd_calf_l 5 m/s against a limit of 4.5): the villager with the draws
## of the fourth death.
func test_a_folding_leg_does_not_slam_its_knee() -> void:
	await make_world()
	var rng: RandomNumberGenerator = Rng.stream(&"ai_ragdoll")
	for i: int in range(3 * (RagdollTuning.load_default().joints.size() + 4)):
		rng.randf_range(-1.0, 1.0)
	await _npc_ragdoll(&"en_villager")
	var pops: Array[MotionPopDetector.Pop] = cases["en_villager:idle->ragdoll"]
	assert_eq(pops.size(), 0, "no pop: %s" % ("" if pops.is_empty() else pops[0].describe()))


const NPC_SLICES: int = 4


## Every NPC_SLICES-th archetype (sorted by id), so the slices cost about the same and the workers can run them in parallel.
func _npc_slice(slice: int) -> void:
	await make_world()
	var mine: Array[StringName] = []
	var all_ids: Array[StringName] = _actor_ids()
	for i: int in range(all_ids.size()):
		if i % NPC_SLICES == slice:
			mine.append(all_ids[i])
	var tested: int = 0
	for id: StringName in mine:
		if await _spawn_npc(id):
			_npc_clips_of(id)
			tested += 1
		await frames(1)
	for id: StringName in mine:
		await _npc_ragdoll(id)
	assert_true(tested >= 3, "archetypes sampled: %d" % tested)
	_judge(false, "npc slice %d (%d archetypes)" % [slice, tested], "", mine)


func test_npc_pops_slice_0() -> void:
	await _npc_slice(0)


func test_npc_pops_slice_1() -> void:
	await _npc_slice(1)


func test_npc_pops_slice_2() -> void:
	await _npc_slice(2)


func test_npc_pops_slice_3() -> void:
	await _npc_slice(3)


## End to end on an NPC: a hand bone moved for one frame by 1.2 times the smallest excursion the hand class catches is caught, and the same idle
## without it is clean.
func test_seeded_npc_bone_pop_is_caught() -> void:
	await make_world()
	assert_true(await _spawn_npc(&"en_watchman"), "a watchman")
	var size: float = MotionPopDetector.new(rules).limits("hand").x / (2.0 * rules.sample_hz) * 1.2
	var hand: int = -1
	for i: int in range(_actor.skeleton.get_bone_count()):
		var bname: String = _actor.skeleton.get_bone_name(i).to_lower()
		if hand < 0 and bname.ends_with("hand_r") and MotionPopDetector.class_of(_bones[i]) == "hand":
			hand = i
	assert_true(hand >= 0, "the watchman has a right hand bone")
	var results: Array[int] = []
	for seeded: bool in [false, true]:
		_npc_begin(&"idle", 1.0)
		for i: int in range(24):
			_npc_advance(false)
			var home: Transform3D = _actor.skeleton.get_bone_global_pose(hand)
			if seeded and i == 12:                  # one frame out, back on the next (the pose is put back after the sample)
				var moved: Transform3D = home
				moved.origin += Vector3(size, 0.0, 0.0)
				_actor.skeleton.set_bone_global_pose(hand, moved)
			_npc_sample()
			_actor.skeleton.set_bone_global_pose(hand, home)
		var hits: int = 0
		var scanned: Array[MotionPopDetector.Pop] = _det.scan()
		for p: MotionPopDetector.Pop in scanned:
			if p.track.ends_with(_actor.skeleton.get_bone_name(hand)) and p.frame >= 12 and p.frame <= 14:
				hits += 1
		results.append(hits)
	assert_eq(results[0], 0, "the idle watchman's hand is clean")
	assert_true(results[1] >= 1, "a %.1f cm one-frame excursion of the NPC hand bone is caught" % (size * 100.0))
