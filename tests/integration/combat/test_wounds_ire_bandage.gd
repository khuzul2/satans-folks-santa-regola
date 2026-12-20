extends TestCase
## P2-C: the blood bar in the real receiver, the bandage hold (completes, cures, cancels, hints), Cede to Ire on screen (flash, timer,
## "seeing red" pass on and off) and what the wound indicator shows. The player is stepped by hand in the combat arena.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const HUD: String = "res://scenes/ui/hud.tscn"
const DT: float = 1.0 / 60.0

var _root: Node
var _arena: CombatArena
var _p: Player
var _hud: CanvasLayer
var _tree: SceneTree


func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	for i: int in range(3):
		await _tree.physics_frame
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	_root.add_child(_hud)
	_step(40)
	await _frames(2)


func after_each() -> void:
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	if _root != null:
		_root.queue_free()
		_root = null
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


## Steps the player and the clock together (Ire runs on world seconds). The harness runs the physics frame before the player
## update, so a command is held for two frames or more.
func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _hold(action: StringName, frames: int) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, held, held))
	_step(frames - 1, PlayerCommand.make(Vector2.ZERO, held))


func _blow(damage: float, severity: int = 1) -> HitResult:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"test_attacker"
	info.damage = damage
	info.severity = severity
	info.point = _p.camera.global_position + Vector3(0.0, -0.2, -0.6)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)
	return result


func _points() -> int:
	return Game.state.player.wound_points


# --- the blood bar -----------------------------------------------------------------------------------------------

func test_blows_drain_the_bar_and_a_strong_one_is_worth_more_points() -> void:
	await _setup()
	_blow(8.0)
	assert_eq(_points(), 0, "a fodder rake is not a wound yet")
	assert_almost(_p.wounds.blood, 0.6, 0.001)
	_blow(8.0)
	_blow(8.0)
	assert_eq(_points(), 1, "the third empties the bar")
	_p.wounds._set_points(0)
	_blow(44.0, 2)
	assert_eq(_points(), 2, "a heavy sword blow crosses two bars")
	assert_almost(_p.wounds.blood, 0.8, 0.001)
	print("[P2C] bar after 3 x 8: ok; heavy 44 = 2 points")


func test_the_wound_indicator_draws_the_bar() -> void:
	await _setup()
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	_blow(10.0)
	await _frames(40)
	assert_almost(wound.blood, 0.5, 0.01, "the indicator reads the bar")
	assert_true(wound.is_showing(), "a drained bar alone shows the medallion")


# --- the bandage -------------------------------------------------------------------------------------------------

func test_bandage_hold_cures_one_point_and_costs_one_bandage() -> void:
	await _setup()
	Game.state.player.bandage_charge = 3
	_p.wounds._set_points(3)
	var prompt: BandagePrompt = _hud.get_node("BandagePrompt") as BandagePrompt
	_hold(InputActions.BANDAGE, 2)
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE, "H starts a bandage on a Minor wound")
	_hold(InputActions.BANDAGE, 60 * 2)
	await _frames(3)
	assert_true(prompt.is_showing(), "the hold bar shows")
	assert_almost(prompt.ratio, 0.5, 0.1, "half way after 2 of 4 s: %.2f" % prompt.ratio)
	assert_eq(_points(), 3, "not yet")
	_hold(InputActions.BANDAGE, 60 * 2 + 10)
	assert_eq(_points(), 2, "one wound point is cured")
	assert_eq(Game.state.player.bandage_charge, 2, "one bandage used")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE)
	assert_almost(Game.state.player.bleed_out_left_s, 0.0, 0.0001, "bleeding stopped")
	await _frames(40)
	assert_false(prompt.is_showing(), "the bar is gone")


func test_attacking_or_blocking_cancels_the_bandage_and_keeps_the_bandage() -> void:
	await _setup()
	Game.state.player.bandage_charge = 3
	_p.wounds._set_points(4)
	_hold(InputActions.BANDAGE, 60)
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE)
	var both: Array[StringName] = [InputActions.BANDAGE, InputActions.BLOCK]
	_step(3, PlayerCommand.make(Vector2.ZERO, both))
	assert_ne(_p.state_id, PlayerFsm.Id.BANDAGE, "blocking cancels")
	assert_false(_p.wounds.bandaging)
	assert_eq(_points(), 4)
	assert_eq(Game.state.player.bandage_charge, 3, "no bandage spent")
	_step(5)
	_hold(InputActions.BANDAGE, 60)
	assert_eq(_p.state_id, PlayerFsm.Id.BANDAGE, "it can start again")
	var atk: Array[StringName] = [InputActions.BANDAGE, InputActions.ATTACK]
	_step(1, PlayerCommand.make(Vector2.ZERO, atk, atk))
	_step(2, PlayerCommand.make(Vector2.ZERO, atk))
	assert_false(_p.wounds.bandaging, "attacking cancels")


func test_h_says_why_when_it_cannot_bandage() -> void:
	await _setup()
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.bandage_charge = 3
	_hold(InputActions.BANDAGE, 3)
	assert_eq(_p.wounds.hint_key, &"BANDAGE_UNHURT", "unhurt: nothing to bind")
	_step(5)
	Game.state.player.bandage_charge = 0
	_p.wounds._set_points(3)
	_p.wounds.hint_left_s = 0.0
	_hold(InputActions.BANDAGE, 3)
	assert_eq(_p.wounds.hint_key, &"BANDAGE_NONE")
	assert_true(_p.wounds.hint_left_s > 0.0)
	await _frames(12)
	assert_ne(wound.hint, "", "the indicator carries the line")
	assert_ne(_p.state_id, PlayerFsm.Id.BANDAGE)


func test_the_yard_hands_out_three_bandages() -> void:
	await _setup()
	Game.state.player.bandage_charge = 0
	YardFights.arm_weapon(_p, 0)
	assert_eq(Game.state.player.bandage_charge, 3, "Arm yourself")
	Game.state.player.bandage_charge = 1
	YardFights.rest(_p)
	assert_eq(Game.state.player.bandage_charge, 3, "Rest")


# --- Cede to Ire on screen -----------------------------------------------------------------------------------------

func test_ire_flash_timer_and_seeing_red_on_and_off() -> void:
	await _setup()
	var ire: IreVignette = _hud.get_node("IreVignette") as IreVignette
	assert_false(ire.red_showing(), "quiet: no red")
	assert_false(ire.plate.visible)
	_p.wounds._set_points(6)
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	var r: CedeResult = Soul.cede(Enums.Sin.IRE, ctx)
	assert_true(r.ok, "the Cede is made")
	_step(2)
	await _frames(2)
	assert_true(ire.active)
	assert_true(ire.red_showing(), "the red pass is on")
	assert_true(ire.flash > 0.2, "the red pulse fires at the moment: %.2f" % ire.flash)
	assert_true(ire.plate.visible, "the timer shows")
	assert_true(ire.red.material is ShaderMaterial, "a post effect pass")
	_step(60 * 6)
	await _frames(40)
	assert_almost(ire.timer_ratio, 0.5, 0.12, "the timer drains: %.2f" % ire.timer_ratio)
	assert_true(ire.flash < 0.05, "the pulse is over")
	_step(60 * 7)
	await _frames(2)
	assert_false(Soul.is_in_ire(), "Ire ended")
	assert_false(ire.plate.visible, "the timer is gone")
	await _frames(140)
	assert_false(ire.red_showing(), "the red has faded back")
	print("[P2C] ire: flash, timer and red pass on/off ok")


## P2-G: a press made a few frames before the player is free again (a swing's recover just after a fight) is not lost.
func test_a_bandage_press_made_in_a_swings_recover_still_starts() -> void:
	await _setup()
	Game.state.player.bandage_charge = 3
	_p.wounds._set_points(2)
	var atk: Array[StringName] = [InputActions.ATTACK]
	_step(1, PlayerCommand.make(Vector2.ZERO, atk, atk))
	_step(2, PlayerCommand.make(Vector2.ZERO, atk))
	_step(1)
	assert_ne(_p.state_id, PlayerFsm.Id.FREE, "a swing is under way")
	var started: bool = false
	_hold(InputActions.BANDAGE, 2)
	for i: int in range(90):
		_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.BANDAGE] as Array[StringName]))
		if _p.state_id == PlayerFsm.Id.BANDAGE:
			started = true
			break
	assert_true(started, "the held key starts the bandage as soon as the swing is over (state %s)" % PlayerFsm.Id.keys()[_p.state_id])
