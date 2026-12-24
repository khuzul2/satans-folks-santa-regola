extends TestCase
## M2-K (M2-09): wound points and tiers through CombatRules, the effects of each tier, Grievous bleed-out in 45 s, the
## Emergency Bandage (10 s, three carried, interrupted by a blow, cancelled by releasing), glancing wounds fading, poise stagger and
## knock-down, death. The player is stepped by hand in the combat arena; blows go through the receiver contract.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _runs_ended: Array[int] = []
var _wounded: Array[Vector2i] = []
var _progress: Array[float] = []


func _setup() -> void:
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
	for i: int in range(3):
		await _tree.physics_frame
	_runs_ended.clear()
	_wounded.clear()
	_progress.clear()
	Bus.run_ended.connect(_on_run_ended)
	Bus.player_wounded.connect(_on_wounded)
	Bus.bandage_progress.connect(_on_progress)
	_step(40)


func after_each() -> void:
	if Bus.run_ended.is_connected(_on_run_ended):
		Bus.run_ended.disconnect(_on_run_ended)
	if Bus.player_wounded.is_connected(_on_wounded):
		Bus.player_wounded.disconnect(_on_wounded)
	if Bus.bandage_progress.is_connected(_on_progress):
		Bus.bandage_progress.disconnect(_on_progress)
	if _root != null:
		_root.queue_free()
		_root = null


func _on_run_ended(cause: Enums.RunEnd) -> void:
	_runs_ended.append(int(cause))


func _on_wounded(points: int, tier: Enums.WoundTier) -> void:
	_wounded.append(Vector2i(points, int(tier)))


func _on_progress(ratio: float) -> void:
	_progress.append(ratio)


func _step(n: int, cmd: PlayerCommand = null, dt: float = DT) -> void:
	for i: int in range(n):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(dt)


func _hold(action: StringName, first: bool) -> PlayerCommand:
	var held: Array[StringName] = [action]
	if first:
		return PlayerCommand.make(Vector2.ZERO, held, held)
	return PlayerCommand.make(Vector2.ZERO, held)


## A blow of `severity` into the player through the receiver contract. `stagger` 100 breaks the poise.
func _strike(severity: int, stagger: float = 0.0) -> HitResult:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"test_attacker"
	info.severity = severity
	info.stagger = stagger
	info.point = _p.camera.global_position + Vector3(0.0, -0.2, -0.6)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)
	return result


func _points() -> int:
	return Game.state.player.wound_points


func _set_points(p: int) -> void:
	_p.wounds._set_points(p)


func test_tier_thresholds_and_the_cap_from_below_grievous() -> void:
	await _setup()
	var expect: Array[Enums.WoundTier] = [Enums.WoundTier.UNHURT, Enums.WoundTier.GLANCING, Enums.WoundTier.GLANCING,
			Enums.WoundTier.MINOR, Enums.WoundTier.MINOR, Enums.WoundTier.MAJOR, Enums.WoundTier.MAJOR,
			Enums.WoundTier.GRIEVOUS, Enums.WoundTier.GRIEVOUS, Enums.WoundTier.DEAD]
	for pts: int in range(0, 10):
		assert_eq(WoundTrack.tier(pts, _p.combat.rules), expect[pts], "points %d" % pts)
	# One blow at a time: 1 point each; the wound track follows and Bus.player_wounded carries it.
	for n: int in range(1, 7):
		_strike(1)
		assert_eq(_points(), n, "after %d blows" % n)
		assert_eq(_wounded.back().y, int(expect[n]), "tier signalled at %d" % n)
	# 6 + a heavy blow (3) would be 9: the rule stops it at 8, Grievous, never a surprise death.
	_strike(3)
	assert_eq(_points(), 8, "6 + 3 stops at 8")
	assert_eq(_p.wounds.tier(), Enums.WoundTier.GRIEVOUS)
	assert_true(_runs_ended.is_empty(), "alive")
	assert_almost(Game.state.player.bleed_out_left_s, 45.0, 0.001, "the clock starts at 45 s")
	# From Grievous any blow can kill.
	_strike(1)
	assert_eq(_points(), 9, "8 + 1 is dead")
	assert_true(_p.wounds.dead)
	assert_eq(_runs_ended, [int(Enums.RunEnd.DEATH)] as Array[int], "run ended once by death")
	assert_eq(_p.state_id, PlayerFsm.Id.DOWN, "dead player is down")
	_step(240)
	assert_eq(_p.state_id, PlayerFsm.Id.DOWN, "a dead player never gets up")
	assert_true(_p.view_drop < -0.9, "eye on the floor: %.2f" % _p.view_drop)
	print("[WOUNDS] tiers 0..9 ok, cap 8, death at 9: run_ended=%s" % str(_runs_ended))


func test_tier_effects_on_speed_stamina_sway_and_drips() -> void:
	await _setup()
	var t: PlayerTuning = _p.tuning
	var sway: Array[float] = []
	var drips: Array[int] = []
	for pts: int in [0, 1, 3, 5, 7]:
		_set_points(pts)
		Game.state.player.bleed_out_left_s = 45.0 if pts == 7 else 0.0
		_p.wounds.drips_made = 0
		_p.wounds.since_combat_s = 0.0
		var peak: float = 0.0
		for i: int in range(600):
			_p.wounds.since_combat_s = 0.0            # stays "in combat": no fading while measuring
			_p.feed(PlayerCommand.new())
			_p._physics_process(DT)
			peak = maxf(peak, _p.camera.rotation.length())
			Game.state.player.bleed_out_left_s = 45.0 if pts == 7 else 0.0
		sway.append(peak)
		drips.append(_p.wounds.drips_made)
	print("[WOUNDS] sway peak (rad) unhurt/glancing/minor/major/grievous: %s drips in 10 s: %s" % [str(sway), str(drips)])
	assert_almost(sway[0], 0.0, 0.0001, "no sway unhurt")
	assert_almost(sway[1], 0.0, 0.0001, "no sway glancing")
	assert_true(sway[2] > 0.001, "minor sways a little")
	assert_true(sway[3] > sway[2] * 1.5, "major sways more")
	assert_true(sway[4] > sway[3] * 1.5, "grievous sways most")
	assert_eq(drips[0], 0, "no drops unhurt")
	assert_eq(drips[1], 0, "no drops glancing")
	assert_true(drips[2] >= 2 and drips[2] < drips[3], "minor drips, major more: %s" % str(drips))
	assert_true(drips[4] > drips[3], "grievous drips most: %s" % str(drips))
	assert_true(_p.trail.count() > 0, "a Major or worse wound lays the steady trail")
	# speed, sprint, stamina cap through PlayerRules
	assert_almost(PlayerRules.speed_factor(t, 5), 0.9, 0.0001, "major -10% speed")
	assert_almost(PlayerRules.speed_factor(t, 7), 0.5, 0.0001, "grievous -50% speed")
	assert_false(PlayerRules.can_sprint(t, 7), "no sprint at grievous")
	assert_almost(PlayerRules.max_stamina_factor(t, 6), 0.75, 0.0001, "major -25% max stamina")
	assert_almost(PlayerRules.regen_factor(t, 3), 0.9, 0.0001, "minor -10% regen")


func test_bleed_out_takes_45_seconds_and_kills() -> void:
	await _setup()
	_set_points(7)
	assert_almost(Game.state.player.bleed_out_left_s, 45.0, 0.001, "starts at 45")
	_step(60 * 10)
	assert_almost(Game.state.player.bleed_out_left_s, 35.0, 0.05, "10 s later: %.2f" % Game.state.player.bleed_out_left_s)
	_step(60 * 34)
	assert_almost(Game.state.player.bleed_out_left_s, 1.0, 0.1, "44 s: about 1 s left (%.2f)" % Game.state.player.bleed_out_left_s)
	assert_false(_p.wounds.dead, "still alive at 44 s")
	_step(60 * 2)
	assert_true(_p.wounds.dead, "dead at 45 s")
	assert_eq(_points(), 9)
	assert_eq(_runs_ended, [int(Enums.RunEnd.DEATH)] as Array[int])
	assert_eq(_wounded.back(), Vector2i(9, int(Enums.WoundTier.DEAD)), "the HUD hears the death")
	print("[WOUNDS] bleed-out: dead after 45 s")


func test_bandage_10_seconds_drops_to_major_and_spends_one() -> void:
	await _setup()
	assert_eq(Game.state.player.bandage_charge, 3, "a new game starts with three")
	_set_points(8)
	_step(60 * 3)
	_step(1, _hold(InputActions.BANDAGE, true))
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE, "bandaging")
	_step(60 * 5, _hold(InputActions.BANDAGE, false))
	assert_almost(_p.wounds.bandage_ratio(), 0.5, 0.03, "half way after 5 s: %.3f" % _p.wounds.bandage_ratio())
	assert_eq(_points(), 8, "not yet")
	# walking at 1 m/s while bandaging
	var fwd: Vector2 = Vector2(0.0, 1.0)
	for i: int in range(30):
		_p.feed(PlayerCommand.make(fwd, [InputActions.BANDAGE] as Array[StringName]))
		_p._physics_process(DT)
	var hspeed: float = Vector2(_p.velocity.x, _p.velocity.z).length()
	assert_true(hspeed > 0.5 and hspeed <= 1.05, "walks at about 1 m/s: %.2f" % hspeed)
	_step(60 * 5 - 30 + 10, _hold(InputActions.BANDAGE, false))
	assert_eq(_points(), 6, "bandage sets 6 (Major)")
	assert_eq(_p.wounds.tier(), Enums.WoundTier.MAJOR)
	assert_eq(Game.state.player.bandage_charge, 2, "one bandage spent")
	assert_almost(Game.state.player.bleed_out_left_s, 0.0, 0.0001, "bleeding stopped")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE)
	assert_true(_progress.size() > 100 and _progress.has(1.0), "progress went out on the Bus, %d values" % _progress.size())
	# a second Grievous wound the same night is bound like the first
	_bind_after(8, 60 * 10 + 10)
	assert_eq(_points(), 6, "the second Grievous wound of the night")
	assert_eq(Game.state.player.bandage_charge, 1)
	# a lighter wound: 4 s for one point
	_bind_after(3, 60 * 4 + 10)
	assert_eq(_points(), 2, "a lighter wound loses one point")
	assert_eq(Game.state.player.bandage_charge, 0, "the last one")
	# none left
	_set_points(7)
	assert_false(_p.wounds.can_bandage(), "none left")
	assert_eq(_p.wounds.bandage_block_reason(), &"BANDAGE_NONE")
	_step(1, _hold(InputActions.BANDAGE, true))
	assert_ne(_p.state_id, PlayerFsm.Id.BANDAGE, "nothing to bind with")
	# true healing brings the three back
	_p.wounds.apply_true_healing(2)
	assert_eq(_points(), 2, "inn heals down to 2")
	assert_eq(Game.state.player.bandage_charge, 3, "true healing fills the bandages")
	print("[WOUNDS] bandage ok: 8 -> 6, progress values=%d" % _progress.size())


## A wound of `points`, then the key held for `frames`: press, hold, let go.
func _bind_after(points: int, frames: int) -> void:
	_set_points(points)
	_step(2)
	_step(1, _hold(InputActions.BANDAGE, true))
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE, "binding %d points" % points)
	_step(frames, _hold(InputActions.BANDAGE, false))
	_step(2)


func test_bandage_count_has_one_value_and_an_old_save_reads_as_full() -> void:
	var wounds: WoundTuning = load("res://content/rules/wounds.tres") as WoundTuning
	assert_eq(wounds.bandage_count_max, 3)
	assert_eq(PlayerState.new().bandage_charge, wounds.bandage_count_max, "the contract default is the tuning's count")
	assert_eq(PlayerState.from_dict({}).bandage_charge, wounds.bandage_count_max, "a save without the field")
	assert_eq(PlayerState.from_dict({"bandage_charge": 0}).bandage_charge, 0, "a saved none stays none")


func test_bandage_release_cancels_and_a_blow_interrupts_without_losing_the_charge() -> void:
	await _setup()
	_set_points(7)
	_step(1, _hold(InputActions.BANDAGE, true))
	_step(60 * 4, _hold(InputActions.BANDAGE, false))
	assert_true(_p.wounds.bandage_ratio() > 0.3)
	_progress.clear()
	_step(2)           # key released
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "released: back to FREE")
	assert_eq(_progress.back(), 0.0, "cancel emits 0")
	assert_almost(_p.wounds.bandage_ratio(), 0.0, 0.0001)
	assert_eq(Game.state.player.bandage_charge, 3, "bandage kept")
	# again, then a blow
	_step(1, _hold(InputActions.BANDAGE, true))
	_step(60 * 6, _hold(InputActions.BANDAGE, false))
	assert_true(_p.wounds.bandage_ratio() > 0.5)
	_progress.clear()
	_strike(1)
	_step(2)
	assert_ne(_p.state_id, PlayerFsm.Id.BANDAGE, "a hit ends the bandage")
	assert_eq(_progress.back(), 0.0, "progress lost: 0 emitted")
	assert_eq(Game.state.player.bandage_charge, 3, "the bandage itself is not lost")
	assert_eq(_points(), 8, "7 + 1")
	# and it can start over at once
	_step(2)
	_step(1, _hold(InputActions.BANDAGE, true))
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE, "start over")
	assert_almost(_p.wounds.bandage_ratio(), 0.0, 0.02)
	print("[WOUNDS] bandage cancel and interrupt ok")


func test_bandage_time_follows_the_soul_modifier_not_twice() -> void:
	await _setup()
	assert_almost(_p.wounds.bandage_duration(), 10.0, 0.0001, "10 s")
	Game.state.run.marks[&"mrk_black_veins"] = 2      # stage 2 (hands and neck): bandaging takes 13 s
	var d: float = _p.wounds.bandage_duration()
	assert_almost(d, 13.0, 0.0001, "Black Veins: 13 s, counted once (%.2f)" % d)


func test_glancing_wounds_fade_only_out_of_combat_and_only_glancing() -> void:
	await _setup()
	_strike(2)
	assert_eq(_points(), 2)
	_step(30 * 40, null, 1.0 / 30.0)         # 40 s: still within 8 s + 40 s
	assert_eq(_points(), 2, "not yet at 40 s")
	_step(30 * 12, null, 1.0 / 30.0)         # 52 s total
	assert_eq(_points(), 1, "one point faded after 8 s + 40 s")
	_step(30 * 41, null, 1.0 / 30.0)
	assert_eq(_points(), 0, "and the next after 40 s more")
	assert_eq(_wounded.back(), Vector2i(0, int(Enums.WoundTier.UNHURT)))
	# a fresh blow while fading restarts it, and Minor does not fade
	_strike(1)
	_strike(2)
	assert_eq(_points(), 3, "minor")
	_step(30 * 130, null, 1.0 / 30.0)
	assert_eq(_points(), 3, "minor wounds do not fade")


func test_poise_stagger_and_knockdown() -> void:
	await _setup()
	var r: HitResult = _strike(1, 60.0)
	assert_eq(r.stagger_s, 0.0, "poise 100 - 60 is not broken")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE)
	r = _strike(1, 60.0)
	assert_true(r.stagger_s > 1.1, "second heavy breaks the poise")
	assert_eq(_p.state_id, PlayerFsm.Id.STAGGER, "staggered")
	_step(30)
	assert_eq(_p.state_id, PlayerFsm.Id.STAGGER, "0.5 s later still staggered")
	_step(60)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "free after 1.2 s")
	_step(240)
	assert_true(_p.wounds.poise >= 99.0, "poise refilled: %.1f" % _p.wounds.poise)
	# a heavy blow (severity 3) that breaks the poise knocks the player down, and he gets up
	_set_points(0)
	r = _strike(3, 100.0)
	assert_eq(_p.state_id, PlayerFsm.Id.DOWN, "knocked down")
	_step(20)
	assert_true(_p.view_drop < -0.5, "eye near the floor: %.2f" % _p.view_drop)
	_step(90)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "gets up")
	_step(5)
	assert_almost(_p.view_drop, 0.0, 0.001, "eye back up")
	assert_false(_p.wounds.dead)
	print("[WOUNDS] stagger 1.2 s, knock-down and get up ok")
