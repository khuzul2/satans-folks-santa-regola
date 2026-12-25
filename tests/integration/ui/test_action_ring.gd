extends TestCase
## P3-100: the action ring over the real player and HUD: lock picking, the bandage, the crossbow's crank; cancels; and what
## must not show it (Cede, the bow, the charged heavy blow). The ring is also ticked by hand so that frames are counted.

const YARD: String = "res://scenes/arenas/interact_yard.tscn"
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const HUD: String = "res://scenes/ui/hud.tscn"
const DT: float = 1.0 / 60.0
const BOW_SLOT: int = 5
const CROSSBOW_SLOT: int = 6

var _tree: SceneTree
var _root: Node3D
var _p: Player
var _ring: ActionRing
var _prompt: InteractPrompt


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	ProjectilePool.reset()
	_root = Node3D.new()
	_tree.root.add_child(_root)


func after_each() -> void:
	ProjectilePool.reset()
	_root.queue_free()
	_root = null
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _mount_hud() -> void:
	var hud: Node = (load(HUD) as PackedScene).instantiate()
	_root.add_child(hud)
	_ring = hud.get_node("ActionRing") as ActionRing
	_prompt = hud.get_node("InteractPrompt") as InteractPrompt


## The player before the simple locked door of the interact yard.
func _at_the_door() -> Door:
	var yard: Node3D = (load(YARD) as PackedScene).instantiate() as Node3D
	_root.add_child(yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	_p.global_position = Vector3(-3.0, 0.02, -4.5)
	_p.feed(PlayerCommand.new())
	_mount_hud()
	await _frames(8)
	var d: Vector3 = Vector3(-3.0, 1.6, -6.0) - _p.camera.global_position
	_p.rotation.y = atan2(-d.x, -d.z)
	_p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)
	return yard.get_node("DoorB") as Door


func _in_the_arena(slot: int = 0) -> void:
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	await _frames(3)
	_mount_hud()
	_step(40)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _down(action: StringName) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, held, held))


func _keep(action: StringName, frames: int) -> void:
	var held: Array[StringName] = [action]
	_step(frames, PlayerCommand.make(Vector2.ZERO, held))


func _hold_interact() -> void:
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))


func _tick(n: int = 8) -> void:
	for i: int in range(n):
		_ring._process(DT)


func test_picking_a_lock_shows_the_ring_in_place_of_the_prompt() -> void:
	var door: Door = await _at_the_door()
	_tick()
	await _frames(20)
	assert_false(_ring.is_showing(), "looking at the lock is not picking it")
	assert_true(_prompt.plate.visible)
	_hold_interact()
	await _frames(130)
	_tick()
	assert_true(_ring.is_showing())
	assert_eq(_ring.kind, ActionRing.Kind.INTERACT)
	assert_eq(_ring.line, "Picking the lock")
	assert_eq(_ring.key_text, InteractPrompt.key_name())
	assert_almost(_ring.total_s, door.interactable.hold_time, 0.0001)
	assert_almost(_ring.ratio, 129.0 / 360.0, 0.01)
	assert_eq(_ring.seconds_text(), "4 s")
	assert_false(_prompt.is_showing(), "the bottom prompt makes way")
	await _frames(240)
	_tick()
	assert_eq(door.state(), Enums.DoorState.OPEN, "picked")
	assert_false(_ring.is_showing(), "and gone")
	assert_true(_prompt.plate.visible, "the prompt is back")
	_p.feed(PlayerCommand.new())


func test_letting_go_or_a_hit_takes_the_ring_away_at_once() -> void:
	await _at_the_door()
	_hold_interact()
	await _frames(60)
	_tick()
	assert_true(_ring.is_showing())
	_p.feed(PlayerCommand.new())
	await _frames(1)
	assert_almost(_ring.modulate.a, 0.0, 0.0001, "no fade on a cancel")
	assert_true(_prompt.plate.visible)
	await _frames(3)
	_hold_interact()
	await _frames(60)
	_tick()
	assert_true(_ring.is_showing())
	Game.set_wounds(1, 0.0)
	await _frames(1)
	assert_almost(_ring.modulate.a, 0.0, 0.0001, "nor on a hit")


func test_the_key_on_the_cap_follows_remapping() -> void:
	await _at_the_door()
	var was: Array[InputEvent] = InputMap.action_get_events(InputActions.INTERACT)
	InputMap.action_erase_events(InputActions.INTERACT)
	var f: InputEventKey = InputEventKey.new()
	f.physical_keycode = KEY_F
	InputMap.action_add_event(InputActions.INTERACT, f)
	_hold_interact()
	await _frames(20)
	_tick()
	var shown: String = _ring.key_text
	InputMap.action_erase_events(InputActions.INTERACT)
	for ev: InputEvent in was:
		InputMap.action_add_event(InputActions.INTERACT, ev)
	assert_eq(shown, "F")
	_p.feed(PlayerCommand.new())


func test_the_bandage_uses_the_ring_and_the_real_seconds() -> void:
	await _in_the_arena()
	Game.state.player.bandage_charge = 3
	_p.wounds._set_points(3)
	_down(InputActions.BANDAGE)
	_keep(InputActions.BANDAGE, 120)
	_tick()
	assert_true(_ring.is_showing())
	assert_eq(_ring.kind, ActionRing.Kind.BANDAGE)
	assert_eq(_ring.line, "Binding the wound")
	assert_eq(_ring.key_text, InteractPrompt.key_for(InputActions.BANDAGE))
	var total: float = _p.wounds.bandage_duration()
	assert_almost(_ring.total_s, total, 0.0001)
	assert_eq(_ring.seconds_text(), "%d s" % ActionRing.seconds_left(total, _ring.ratio))
	assert_true(_prompt.plate.visible, "the interact prompt is another action: left alone")
	_step(1)
	assert_false(_p.wounds.bandaging)
	assert_almost(_ring.modulate.a, 0.0, 0.0001, "cancelled: gone at once")
	_down(InputActions.BANDAGE)
	_keep(InputActions.BANDAGE, roundi(total / DT) + 10)
	_tick()
	assert_eq(Game.state.player.bandage_charge, 2, "bound")
	assert_false(_ring.is_showing())


func test_winding_the_crossbow_uses_the_ring_with_the_mouse_button() -> void:
	await _in_the_arena(CROSSBOW_SLOT)
	_down(InputActions.ATTACK)
	_step(89)
	_tick()
	assert_true(_ring.is_showing())
	assert_eq(_ring.kind, ActionRing.Kind.CRANK)
	assert_eq(_ring.line, "Winding the crossbow")
	assert_eq(_ring.mouse_button, MOUSE_BUTTON_LEFT)
	assert_eq(_ring.key_text, "")
	assert_almost(_ring.ratio, _p.ranged.crank_progress(), 0.0001)
	assert_eq(_ring.seconds_text(), "%d s" % ActionRing.seconds_left(_p.ranged.t.crank_s, _ring.ratio))
	_p.ranged.interrupt(&"hit")
	_ring._process(DT)
	assert_almost(_ring.modulate.a, 0.0, 0.0001, "broken off: gone at once")
	_down(InputActions.ATTACK)
	_step(30)
	_tick()
	assert_true(_ring.is_showing())
	_step(200)
	assert_true(_p.ranged.loaded)
	_tick()
	assert_false(_ring.is_showing(), "wound: gone")


func test_no_ring_for_the_bow_the_heavy_blow_or_cede() -> void:
	await _in_the_arena(BOW_SLOT)
	_down(InputActions.ATTACK)
	_keep(InputActions.ATTACK, 60)
	_tick()
	assert_false(_ring.is_showing(), "drawing the bow")
	_step(60)
	_p.combat.equip_slot(0)
	_step(20)
	_down(InputActions.ATTACK)
	_keep(InputActions.ATTACK, 45)
	_tick()
	assert_false(_ring.is_showing(), "charging a heavy blow")
	_step(120)
	Bus.cede_offered.emit(Enums.Sin.IRE, true)
	_down(InputActions.CEDE)
	_keep(InputActions.CEDE, 30)
	_tick()
	assert_false(_ring.is_showing(), "Cede keeps its red plate")
	Bus.cede_withdrawn.emit()
