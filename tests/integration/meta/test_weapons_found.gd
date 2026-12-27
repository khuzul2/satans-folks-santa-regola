extends TestCase
## CHAR-1 in the real game: the weapons lie in their places, are taken with the interact key, stay owned and drawn over a save,
## are gone in the yard and found again in the next run; the character page; and a murder with the knife of the inn.

const MAIN: String = "res://scenes/main.tscn"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_weapons_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	await _close()
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int = 2400) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _open() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")
	_main.opening.stage = OpeningDirector.Stage.DONE
	_main.player.feed(PlayerCommand.new())


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _spots() -> WeaponSpots:
	return _main.world.get_node("WeaponSpots") as WeaponSpots


func _press(action: StringName) -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev


## Stands the player in front of `spot`, looks at it and presses interact. Tries the four sides.
func _take_by_hand(id: String) -> bool:
	var spot: Interactable = _spots().spots[id]
	var shape: CollisionShape3D = spot.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
	var at: Vector3 = shape.global_position
	var interactor: PlayerInteractor = _main.player.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
	for k: int in range(8):
		var out: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 8.0)
		var p: Player = _main.player
		p.global_position = Vector3(at.x, at.y - 0.9, at.z) + out * 1.0
		p.velocity = Vector3.ZERO
		await _frames(20)
		var to: Vector3 = at - p.camera.global_position
		p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		await _frames(3)
		if interactor.focused() == spot:
			p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT] as Array[StringName], [InputActions.INTERACT] as Array[StringName]))
			await _frames(3)
			p.feed(PlayerCommand.new())
			return true
	return false


func _key(number: int) -> void:
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = number
	_main.player.feed(cmd)
	await _frames(3)


func test_the_weapons_are_found_kept_saved_and_found_again_in_the_next_run() -> void:
	await _open()
	var all: int = WeaponSpots.load_entries().size()
	assert_eq(_spots().spots.size(), all)
	for e: Dictionary in WeaponSpots.load_entries():
		var id: String = JsonUtil.get_string(e, "id")
		var mesh: MeshInstance3D = _spots().spots[id].find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		assert_eq(mesh.layers & HouseRoom.RENDER_LAYER != 0, JsonUtil.get_bool(e, "in_room"), "%s takes the light of a room" % id)
	assert_true(_main.player.combat.weapons.is_empty())
	_spots().spots["spot_bow"].trigger(_main.player)
	_spots().spots["spot_buckler"].trigger(_main.player)
	assert_eq(Game.state.player.items.get(&"itm_arrow"), 10)
	assert_eq(_spots().spots.size(), all - 2)
	assert_true(_main.player.off_hand.owned.has(OffHand.Kind.SHIELD))
	var notice: WeaponNotice = _main.get_node("Hud/WeaponNotice") as WeaponNotice
	assert_true(notice.is_showing() and notice.label.text.contains("[X]"), notice.label.text)
	assert_eq(_main.player.combat.weapon, null)
	await _key(6)
	assert_eq(_main.player.combat.weapon.id, &"wpn_bow")
	# the yard gives nothing and takes nothing, and has no character page
	var before: Dictionary = Game.state.player.items.duplicate()
	_main.pause_menu.yard_requested.emit()
	assert_true(await _wait_until(func() -> bool: return _main.in_yard and not _main.pause_menu.blocked, 900), "in the yard")
	assert_false(_main.character_menu.can_open())
	assert_false(_main.pause_menu.character_button.visible)
	assert_eq(_main.yard.player.combat.weapons.size(), Arsenal.ORDER.size())
	_main.pause_menu.valley_requested.emit()
	assert_true(await _wait_until(func() -> bool: return not _main.in_yard and not _main.pause_menu.blocked), "back")
	assert_eq(Game.state.player.items, before)
	assert_eq(_main.player.combat.weapon.id, &"wpn_bow", "drawn again")
	assert_eq(_spots().spots.size(), all - 2)
	assert_true(Saves.save_now())
	await _close()
	Game.new_game(99)
	await _open()
	assert_true(Arsenal.is_owned(&"wpn_bow") and Arsenal.is_owned(Arsenal.BUCKLER))
	assert_eq(_main.player.combat.weapon.id, &"wpn_bow")
	assert_true(_main.player.off_hand.owned.has(OffHand.Kind.SHIELD))
	assert_eq(_spots().spots.size(), all - 2)
	# the next run
	Game.end_run(Enums.RunEnd.DEATH)
	await _close()
	await _open()
	assert_eq(Game.state.valley.run_number, 2)
	assert_true(Arsenal.owned().is_empty())
	assert_eq(_spots().spots.size(), all)


func test_the_character_page() -> void:
	await _open()
	var menu: CharacterMenu = _main.character_menu
	var hud: CanvasLayer = _main.get_node("Hud") as CanvasLayer
	menu._unhandled_input(_press(InputActions.CHARACTER))
	assert_true(menu.is_open() and _tree.paused and not hud.visible)
	assert_eq(menu.blood_label.text, tr(&"UI_BLOOD_CLEAN"))
	assert_false(menu.blood_note.visible)
	assert_eq(menu.count_label.text, "Weapons  0 of 9")
	assert_true(menu.rows[&"wpn_knife"].disabled)
	assert_eq(menu.rows[&"wpn_knife"].text, tr(&"UI_NOT_FOUND"))
	menu._input(_press(InputActions.PAUSE))
	assert_false(menu.is_open() or _tree.paused or _main.pause_menu.is_open())
	assert_true(hud.visible)
	Game.add_item(&"wpn_knife", 1)                      # as the console's `give`
	Game.add_item(Arsenal.BUCKLER, 1)
	Game.set_blood(0.7)
	_main.pause_menu.open()
	menu.open()
	assert_false(menu.is_open(), "not over the pause menu")
	_main.pause_menu.character_button.pressed.emit()
	assert_true(menu.is_open() and _tree.paused and not _main.pause_menu.is_open())
	assert_eq(menu.blood_label.text, tr(&"UI_BLOOD_COVERED"))
	assert_true(menu.blood_note.visible)
	assert_eq(menu.count_label.text, "Weapons  2 of 9")
	var knife: Button = menu.rows[&"wpn_knife"]
	knife.pressed.emit()
	assert_eq(_main.player.combat.weapon.id, &"wpn_knife")
	assert_true(knife.text.begins_with("1") and knife.text.contains(tr(&"UI_IN_HAND")), knife.text)
	knife.pressed.emit()
	assert_null(_main.player.combat.weapon)
	var buckler: Button = menu.rows[Arsenal.BUCKLER]
	buckler.pressed.emit()
	assert_eq(_main.player.off_hand.kind, OffHand.Kind.SHIELD)
	assert_true(buckler.text.contains(tr(&"UI_ON_ARM")))
	buckler.pressed.emit()
	assert_eq(_main.player.off_hand.kind, OffHand.Kind.LANTERN)
	menu._input(_press(InputActions.CHARACTER))
	assert_false(menu.is_open() or _tree.paused)
	Game.set_blood(0.0)


func test_the_knife_of_the_inn_taken_and_used() -> void:
	await _open()
	Clock.set_hour(11.0)
	assert_true(await _take_by_hand("spot_knife"), "the knife at the inn can be looked at and taken")
	assert_true(Arsenal.is_owned(&"wpn_knife"))
	await _key(1)
	assert_eq(_main.player.combat.weapon.id, &"wpn_knife")
	var director: VillageDirector = VillageDirector.current()
	var p: Player = _main.player
	p.global_position = Vector3(5.0, _main.ground_y(5.0, 9.0) + 0.1, 9.0)      # the square
	await _frames(240)
	var victim: CombatActor = null
	for id: StringName in director.people():
		var body: CombatActor = director.body_of(id)
		if body != null and body.is_alive() and not body.is_child() and not director.is_asleep(id) and (victim == null \
				or body.global_position.distance_squared_to(p.global_position) < victim.global_position.distance_squared_to(p.global_position)):
			victim = body
	assert_not_null(victim, "somebody awake")
	if victim == null:
		return
	var who: StringName = victim.actor_id
	for i: int in range(60):
		if not victim.is_alive():
			break
		var front: Vector3 = victim.forward()
		p.global_position = victim.global_position + front * 0.7 + Vector3.UP * 0.05
		p.set_look(atan2(front.x, front.z), -0.2)
		p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
		await _frames(1)
		p.feed(PlayerCommand.new())
		await _frames(30)
		Game.state.player.wound_points = 0
	assert_false(victim.is_alive(), "%s is dead" % who)
	assert_eq(Game.state.run.deed_counts.get("deed_murder:" + String(who), 0), 1, str(Game.state.run.deed_counts))


## The rectory's sword hangs high on the wall: it is the taker who is seen, and two spots of a house are two thefts.
func test_taking_what_hangs_on_the_wall_is_theft_when_somebody_faces_the_taker() -> void:
	await _open()
	Clock.set_hour(11.0)
	await _frames(30)
	var witness: WitnessService = WitnessService.current()
	var watch: VillageWatch = witness.watch
	var sword: Interactable = _spots().spots["spot_sword"]
	var p: Player = _main.player
	var at: Vector3 = sword.global_position
	p.global_position = Vector3(at.x, at.y - 1.8, at.z) + sword.global_basis.z.normalized() * 1.0
	p.velocity = Vector3.ZERO
	await _frames(30)
	var other: CombatActor = null
	for person: VillageWatch.Person in watch.persons():
		var body: CombatActor = person.body
		if body != null and body.is_alive() and not body.is_child():
			other = body
			break
	assert_not_null(other)
	# the witness stands a step off, facing the taker (forward is -Z)
	for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT] as Array[Vector3]:
		for person: VillageWatch.Person in watch.persons():
			if person.body == other:
				other.global_position = p.global_position + way * 1.2
				other.look_at(Vector3(p.global_position.x, other.global_position.y, p.global_position.z))
				person.position = other.global_position
				person.asleep = false
		if witness.count(p.global_position, Enums.WitnessKind.SIGHT) > 0:
			break
	assert_true(witness.count(p.global_position, Enums.WitnessKind.SIGHT) > 0, "somebody sees the taker")
	sword.interacted.emit(p)
	assert_true(Arsenal.is_owned(&"wpn_sword"))
	assert_eq(Game.state.run.deed_counts.get("deed_theft:spot_sword", 0), 1, str(Game.state.run.deed_counts))
	# nobody there
	var lonely: Interactable = _spots().spots["spot_pitchfork"]
	p.global_position += Vector3.UP * 300.0                  # out of everybody's sight
	lonely.interacted.emit(p)
	assert_eq(Game.state.run.deed_counts.get("deed_theft:spot_pitchfork", 0), 0, "unseen")


func test_a_light_left_in_the_dream_is_carried_again_on_waking() -> void:
	await _open()
	var opening: OpeningDirector = _main.opening
	opening.stage = OpeningDirector.Stage.ARRIVAL
	opening.fade_out_s = 0.05
	opening.fade_in_s = 0.05
	var p: Player = _main.player
	var outside: DroppedLight = p.off_hand.lay(OffHand.Kind.TORCH, true, 100.0, p.global_position + Vector3(2.0, 0.5, 0.0))
	opening.begin_sleep()
	assert_true(await _wait_until(func() -> bool: return opening.dream_node is DreamWorld and (opening.dream_node as DreamWorld).inside))
	await _frames(30)
	p.combat.set_loadout([Content.weapon(&"wpn_pitchfork")] as Array[WeaponDef])     # both hands: the lantern falls
	assert_eq(p.off_hand.dropped.size(), 2)
	var written: Dictionary = {"player": {}, "world": {"dropped_lights": [
			{"position": JsonUtil.from_vec3(outside.global_position)}, {"position": JsonUtil.from_vec3(p.global_position)}]}}
	_main.saves.gather(written)
	var written_world: Dictionary = written["world"]
	var kept: Array = written_world["dropped_lights"]
	assert_eq(kept.size(), 1, "a save in the Dream holds only what is in the valley")
	(opening.dream_node as DreamWorld).skip()
	assert_true(await _wait_until(func() -> bool: return opening.stage == OpeningDirector.Stage.DONE))
	assert_eq(p.off_hand.dropped, [outside] as Array[DroppedLight])
	assert_true(p.off_hand.owned.has(OffHand.Kind.LANTERN))
	assert_eq(p.off_hand.kind, OffHand.Kind.NONE, "both hands still hold the pitchfork")
	p.combat.put_away()
	assert_eq(p.off_hand.kind, OffHand.Kind.LANTERN)


func test_the_buckler_row_says_it_needs_a_free_hand() -> void:
	await _open()
	var menu: CharacterMenu = _main.character_menu
	Game.add_item(&"wpn_pitchfork", 1)
	Game.add_item(Arsenal.BUCKLER, 1)
	menu.open()
	var row: Button = menu.rows[Arsenal.BUCKLER]
	assert_false(row.disabled)
	menu.rows[&"wpn_pitchfork"].pressed.emit()
	assert_true(row.disabled and row.text.contains(tr(&"UI_NEEDS_HAND")), row.text)
	menu.rows[&"wpn_pitchfork"].pressed.emit()
	assert_false(row.disabled)
	menu.close()


func test_a_body_laid_out_again_still_holds_its_weapon() -> void:
	await _open()
	Clock.set_hour(11.0)
	await _frames(30)
	var director: VillageDirector = VillageDirector.current()
	var who: StringName = &"amb_18"                        # on the watch in the square by day
	_main.player.global_position = Vector3(5.0, _main.ground_y(5.0, 9.0) + 0.1, 9.0)
	assert_true(await _wait_until(func() -> bool: return director.body_of(who) != null and director.body_of(who).weapon_node != null),
			"the watchman with his sword")
	var body: CombatActor = director.body_of(who)
	if body == null:
		return
	var info: HitInfo = HitInfo.new()
	info.damage = 500.0
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.attacker_id = &"player"
	info.part = Enums.BodyPart.TORSO
	body.die(info)
	await _frames(2)                                     # saved before a passer-by finds the body: one found is not laid out again
	assert_true(Saves.save_now())
	await _close()
	await _open()
	await _frames(30)
	var laid: CombatActor = VillageDirector.current().body_of(who)
	assert_true(laid != null and laid.is_dead() and laid.weapon_node != null)
	var use: Interactable = laid.weapon_node.get_node_or_null(^"Take") as Interactable
	assert_true(use != null and use.is_available(_main.player))
	if use == null:
		return
	use.trigger(_main.player)
	assert_true(Arsenal.is_owned(&"wpn_sword") and laid.disarmed and laid.weapon_node == null)
