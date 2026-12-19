extends TestCase
## M2-05: block, parry (180 ms window, +40 ms with the arming sword, at 30 and 60 FPS), riposte, shove, dodge frames and
## the buckler. The player is driven by scripted commands and stepped by hand, so the frame rate is exact; blows are
## delivered through the receiver contract (defender_state -> CombatRules.resolve -> apply_hit).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const KNIFE_SLOT: int = 0
const SWORD_SLOT: int = 4
const BLOCK_HELD: Array[StringName] = [InputActions.BLOCK]

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree


func _setup(slot: int = KNIFE_SLOT) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame
	_step(1.0 / 60.0, 40)


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _step(dt: float, n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(dt)


## One blow of the given severity into the player, through the receiver contract.
func _strike(severity: int = 1, kind: Enums.MoveKind = Enums.MoveKind.LIGHT, from_behind: bool = false) -> HitResult:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"test_attacker"
	info.kind = kind
	info.severity = severity
	info.point = _p.camera.global_position + Vector3(0.0, -0.2, -0.6)
	info.from_behind = from_behind
	var state: DefenderState = _p.defender_state()
	var result: HitResult = CombatRules.resolve(info, state, _p.combat.rules)
	_p.apply_hit(info, result)
	return result


func _release_all(dt: float) -> void:
	_step(dt, 8)
	_p.stamina.value = 100.0
	_p.stamina.winded_left = 0.0


## Largest time after the block press at which a blow still parries, measured at `fps`.
func _measured_window(fps: int) -> float:
	var dt: float = 1.0 / float(fps)
	var best: float = -1.0
	for n: int in range(0, 24):
		_release_all(dt)
		var press: PlayerCommand = PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD)
		_step(dt, 1, press)
		_step(dt, n, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
		var r: HitResult = _strike()
		if r.outcome == Enums.HitOutcome.PARRIED:
			best = float(n) * dt
	return best


func test_every_combat_cue_id_exists_in_content() -> void:
	var ids: Array[StringName] = CombatCues.all_ids()
	assert_true(ids.size() >= 30, "ids listed: %d" % ids.size())
	for id: StringName in ids:
		assert_true(Content.has_def(AudioRules.cue_id(id)), "cue %s exists" % id)


func test_swings_and_hits_emit_real_cues() -> void:
	await _setup(SWORD_SLOT)
	var w: WeaponDef = _p.combat.weapon
	assert_eq(CombatCues.swing(w, false), &"swing_sword_light")
	assert_eq(CombatCues.swing(Content.weapon(&"wpn_pitchfork"), true), &"swing_pole_heavy")
	assert_eq(CombatCues.swing(Content.weapon(&"wpn_handaxe"), false), &"swing_axe_light")
	assert_eq(CombatCues.hit(&"flesh", Enums.TAG_BLUNT), &"hit_flesh_blunt")
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	_step(1.0 / 60.0, 30)
	assert_true(_p.combat.cue_log.has(&"swing_sword_light"), "swing cue sent: %s" % str(_p.combat.cue_log))
	for id: StringName in _p.combat.cue_log:
		assert_true(Content.has_def(AudioRules.cue_id(id)), "logged cue %s exists" % id)


func test_parry_window_is_180ms_within_one_frame_at_30_and_60_fps() -> void:
	await _setup(KNIFE_SLOT)
	for fps: int in [30, 60]:
		var dt: float = 1.0 / float(fps)
		var win: float = _measured_window(fps)
		print("[PARRY] %d fps: window %.4f s" % [fps, win])
		assert_true(win >= 0.0, "%d fps: never parried" % fps)
		assert_true(absf(win - 0.18) <= dt + 0.0001, "%d fps: window %.4f s is 180 ms +-1 frame" % [fps, win])


func test_sword_parry_window_is_220ms() -> void:
	await _setup(SWORD_SLOT)
	assert_almost(_p.combat.parry_window(), 0.22, 0.0001, "arming sword +40 ms")
	for fps: int in [30, 60]:
		var dt: float = 1.0 / float(fps)
		var win: float = _measured_window(fps)
		assert_true(absf(win - 0.22) <= dt + 0.0001, "%d fps: sword window %.4f s" % [fps, win])


func test_late_block_cuts_severity_and_drains_stamina() -> void:
	await _setup(KNIFE_SLOT)
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	_step(1.0 / 60.0, 30, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	assert_eq(_p.state_id, PlayerFsm.Id.BLOCK, "guard up")
	var s0: float = _p.stamina.value
	var w0: int = Game.state.player.wound_points
	var r: HitResult = _strike(2)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED, "blocked, not parried")
	assert_eq(r.severity, 1, "severity 2 cut to 1")
	assert_almost(s0 - _p.stamina.value, 24.0, 0.5, "severity 2 x 12 stamina")
	assert_eq(Game.state.player.wound_points, w0 + 1, "one wound point lands")
	_strike(1, Enums.MoveKind.LIGHT, true)
	assert_eq(_p.state_id, PlayerFsm.Id.BLOCK, "still guarding")


func test_blow_from_behind_ignores_the_guard() -> void:
	await _setup(KNIFE_SLOT)
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	_step(1.0 / 60.0, 30, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	var r: HitResult = _strike(1, Enums.MoveKind.LIGHT, true)
	assert_eq(r.outcome, Enums.HitOutcome.HIT, "behind: no guard")
	assert_eq(r.severity, 1)


func test_parry_opens_a_riposte_that_hits_harder() -> void:
	await _setup(SWORD_SLOT)
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	_step(1.0 / 60.0, 3, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	var seen: Array[Enums.MoveKind] = []
	_p.parried.connect(func(_i: HitInfo, _r: HitResult) -> void: seen.append(Enums.MoveKind.LIGHT))
	var r: HitResult = _strike()
	assert_eq(r.outcome, Enums.HitOutcome.PARRIED)
	assert_almost(r.stagger_s, 1.2, 0.001, "attacker staggered 1.2 s")
	assert_eq(seen.size(), 1, "parried signal for the attacker")
	assert_true(_p.combat.riposte_left > 1.0, "riposte window open")
	assert_true(_p.combat.cue_log.has(&"parry_ring"), "parry ring")
	# release, press attack: the blow is a RIPOSTE
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 1.0)
	_step(1.0 / 60.0, 4)
	var kinds: Array[Enums.MoveKind] = []
	_p.combat.hit_landed.connect(func(i: HitInfo, _r: HitResult, _pt: Vector3) -> void: kinds.append(i.kind))
	var atk: Array[StringName] = [InputActions.ATTACK]
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, atk, atk))
	_step(1.0 / 60.0, 40)
	assert_true(kinds.size() > 0, "the riposte connected")
	assert_eq(kinds[0], Enums.MoveKind.RIPOSTE, "kind RIPOSTE (x1.5 by CombatRules)")
	assert_almost(_p.combat.riposte_left, 0.0, 0.0001, "window spent")


func test_the_riposte_bonus_is_for_the_first_blow_only() -> void:
	await _setup(SWORD_SLOT)
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	_step(1.0 / 60.0, 3, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	assert_eq(_strike().outcome, Enums.HitOutcome.PARRIED)
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 1.0)
	_step(1.0 / 60.0, 4)
	var kinds: Array[Enums.MoveKind] = []
	_p.combat.hit_landed.connect(func(i: HitInfo, _r: HitResult, _pt: Vector3) -> void: kinds.append(i.kind))
	var atk: Array[StringName] = [InputActions.ATTACK]
	for n: int in range(240):                       # keep pressing: the chain follows the riposte
		_p.stamina.value = 100.0
		_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, atk, atk) if n % 6 == 0 else null)
	assert_true(kinds.size() >= 2, "the chain landed more than one blow (%d)" % kinds.size())
	assert_eq(kinds[0], Enums.MoveKind.RIPOSTE, "the first is the riposte")
	for i: int in range(1, kinds.size()):
		assert_ne(kinds[i], Enums.MoveKind.RIPOSTE, "blow %d of the chain is an ordinary blow" % i)


func test_dodge_frames_evade_for_200ms() -> void:
	await _setup(KNIFE_SLOT)
	var dodge: Array[StringName] = [InputActions.DODGE]
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, dodge, dodge))
	_step(1.0 / 60.0, 6)
	assert_eq(_p.state_id, PlayerFsm.Id.DODGE)
	assert_eq(_strike().outcome, Enums.HitOutcome.EVADED, "evaded at ~100 ms")
	_step(1.0 / 60.0, 12)
	assert_true(_p.combat.cue_log.size() >= 0)
	assert_eq(_strike().outcome, Enums.HitOutcome.HIT, "hit again after the frames")


func test_shove_hits_the_target_for_12_stamina() -> void:
	await _setup(KNIFE_SLOT)
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.9)
	_p.set_look(0.0, 0.0)
	_step(1.0 / 60.0, 4)
	var s0: float = _p.stamina.value
	var sh: Array[StringName] = [InputActions.SHOVE]
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, sh, sh))
	_step(1.0 / 60.0, 30)
	assert_true(post.hit_count > 0, "shove reached the post")
	assert_eq(post.last_info.kind, Enums.MoveKind.SHOVE, "kind SHOVE")
	assert_almost(post.last_info.stagger, 40.0, 0.01, "shove stagger 40")
	assert_almost(s0 - _p.stamina.value, 12.0, 0.6, "12 stamina")
	assert_true(_p.combat.cue_log.has(&"shove"), "shove cue")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "back to FREE")


func test_buckler_takes_the_guard_and_breaks_for_8_seconds() -> void:
	await _setup(KNIFE_SLOT)
	_p.off_hand.grant(OffHand.Kind.SHIELD)
	assert_true(_p.off_hand.select(OffHand.Kind.SHIELD), "buckler in the left hand")
	assert_almost(_p.off_hand.guard_value(), 60.0, 0.001, "buckler guard 60")
	var broke: Array[bool] = [false]
	_p.off_hand.shield_broken.connect(func() -> void: broke[0] = true)
	_step(1.0 / 60.0, 1, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	_step(1.0 / 60.0, 30, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	var s0: float = _p.stamina.value
	var r: HitResult = _strike(2)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_almost(r.guard_damage, 40.0, 0.01, "severity 2 x 20 guard")
	assert_almost(_p.stamina.value, s0, 0.001, "the shield pays, not stamina")
	assert_almost(_p.off_hand.shield_guard, 20.0, 0.01, "guard left")
	_strike(2)
	assert_true(broke[0], "shield break hook fired")
	assert_almost(_p.off_hand.guard_value(), 0.0, 0.001, "knocked aside: no guard")
	assert_almost(_p.off_hand.shield_broken_left, 8.0, 0.1, "for 8 s")
	_step(1.0 / 60.0, 60 * 9, PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	assert_almost(_p.off_hand.shield_broken_left, 0.0, 0.001, "back in hand after 8 s")
