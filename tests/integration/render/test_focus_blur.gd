extends TestCase
## The close-moment focus on the real player in the combat arena: the camera's attributes through quiet states, a near person,
## danger, the pause and the Graphics level. The node is stepped by hand.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var _root: Node
var _arena: CombatArena
var _p: Player
var _focus: FocusBlur
var _tree: SceneTree
var _was: int = 1


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_was = Settings.graphics_level
	Settings.graphics_level = 1


func _setup() -> void:
	Game.new_game(1)
	Audio.combat.set_combat(false)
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
	for i: int in range(3):
		await _tree.physics_frame
	_focus = _tree.get_first_node_in_group(FocusBlur.GROUP) as FocusBlur
	if _focus == null:
		_focus = FocusBlur.new()
		_root.add_child(_focus)
	_focus.set_process(false)


func after_each() -> void:
	_tree.paused = false
	Audio.combat.set_combat(false)
	Settings.graphics_level = _was
	if _root != null:
		_root.queue_free()
		_root = null
	for i: int in range(2):
		await _tree.process_frame


func _run(seconds: float) -> void:
	for i: int in range(ceili(seconds / DT)):
		_focus.advance(DT)


func _on() -> bool:
	var a: CameraAttributesPractical = _p.camera.attributes as CameraAttributesPractical
	return a != null and a.dof_blur_far_enabled


## A person `ahead_m` in front of the player: a villager of the village (civil), standing still.
func _person(ahead_m: float, hostile: bool = false) -> CombatActor:
	var at: Vector3 = _p.global_position + Vector3(0.0, 0.0, -ahead_m)
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_villager", at)
	a.set_physics_process(false)
	if not hostile:
		a.civil = true
		a.remove_from_group(GroupNames.HOSTILE)
	for i: int in range(2):
		await _tree.physics_frame
	a.global_position = at
	return a


func test_a_quiet_state_brings_the_far_blur_and_takes_it_away() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	assert_null(_p.camera.attributes, "as before while off")
	for state: int in FocusRules.QUIET_STATES:
		_p.debug_force_state(state)
		_run(t.state_delay_s * 0.5)
		assert_false(_on(), "instant %s" % PlayerFsm.name_of(state))
		_run(t.state_delay_s + t.ease_in_s)
		assert_true(_on(), PlayerFsm.name_of(state))
		var a: CameraAttributesPractical = _p.camera.attributes as CameraAttributesPractical
		assert_false(a.dof_blur_near_enabled)
		assert_false(a.auto_exposure_enabled)
		assert_eq(a.exposure_multiplier, 1.0)
		assert_eq(a.exposure_sensitivity, 100.0)
		assert_almost(a.dof_blur_amount, t.amount)
		assert_almost(a.dof_blur_far_distance, t.state_focus_m)
		_p.debug_force_state(PlayerFsm.Id.FREE)
		_run(t.ease_out_s + 0.05)
		assert_null(_p.camera.attributes, "off after %s" % PlayerFsm.name_of(state))
		assert_false(_focus.attributes.dof_blur_far_enabled, "disabled at 0")


func test_attack_block_and_stagger_take_it_fast() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	for state: int in [PlayerFsm.Id.ATTACK, PlayerFsm.Id.BLOCK, PlayerFsm.Id.STAGGER]:
		_p.debug_force_state(PlayerFsm.Id.BANDAGE)
		_run(t.state_delay_s + t.ease_in_s + 0.1)
		assert_true(_on())
		_p.debug_force_state(state)
		_run(t.ease_danger_s + 0.02)
		assert_false(_on(), PlayerFsm.name_of(state))


func test_a_near_person_after_the_dwell_sharp_and_not_a_far_one() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	var far: CombatActor = await _person(3.6)
	_run(t.person_dwell_s + 1.0)
	assert_false(_on(), "far")
	far.global_position = _p.global_position + Vector3(0.0, 0.0, -1.8)
	_run(t.person_dwell_s * 0.5)
	assert_false(_on(), "a glance")
	_run(t.person_dwell_s + t.ease_in_s)
	assert_true(_on(), "near")
	var a: CameraAttributesPractical = _p.camera.attributes as CameraAttributesPractical
	var head: Vector3 = far.global_position + Vector3.UP * (far.archetype.eye_height + t.head_above_eye_m)
	for end: Vector3 in [far.global_position, head]:
		assert_true(a.dof_blur_far_distance > -_p.camera.to_local(end).z + 0.4, "sharp %s < %s" % [end, a.dof_blur_far_distance])
	_p.set_look(PI, 0.0)
	_run(t.person_scan_s + t.ease_out_s + 0.05)
	assert_false(_on(), "looked away")


func test_off_at_once_when_an_enemy_turns_alert() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	var enemy: CombatActor = await _person(12.0, true)
	_p.debug_force_state(PlayerFsm.Id.BANDAGE)
	_run(t.state_delay_s + t.ease_in_s + 0.1)
	assert_true(_on(), "a calm enemy does not stop it")
	enemy.perception.alert_to(_p.global_position)
	_run(t.danger_scan_s + t.ease_danger_s + 0.02)
	assert_false(_on(), "alert")
	_run(2.0)
	assert_false(_on(), "stays off")


func test_off_in_a_fight_and_a_hostile_is_not_looked_at() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	await _person(1.8, true)
	_run(t.person_dwell_s + t.ease_in_s + 0.3)
	assert_false(_on(), "a calm enemy close by")
	_p.debug_force_state(PlayerFsm.Id.BANDAGE)
	_run(t.state_delay_s + t.ease_in_s + 0.1)
	assert_true(_on())
	Audio.combat.set_combat(true)
	_run(t.ease_danger_s + 0.02)
	assert_false(_on(), "in combat")


func test_off_on_low_and_while_paused() -> void:
	await _setup()
	var t: FocusBlurTuning = _focus.tuning
	_p.debug_force_state(PlayerFsm.Id.BANDAGE)
	_run(t.state_delay_s + t.ease_in_s + 0.1)
	_tree.paused = true
	_run(DT)
	assert_false(_on(), "paused")
	_tree.paused = false
	Settings.graphics_level = 0
	_run(3.0)
	assert_false(_on(), "Low")
	assert_eq(_focus.amount, 0.0)
	Settings.graphics_level = 2
	_run(t.state_delay_s + t.ease_in_s + 0.1)
	assert_true(_on(), "Cinematic")


func test_the_levels() -> void:
	var levels: Array[bool] = [false, true, true]
	assert_eq(GraphicsQuality.tuning().focus_blur, levels)
