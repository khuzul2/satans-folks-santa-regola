extends CaptureRunner
## M2-F proof stills in the combat arena at night, through the real Player, rig and IK: sword in the right hand and the
## lantern in the left, a two-handed pitchfork after dropping the lantern (lit on the ground), the guard, the parry flash,
## the buckler, a torch and the ward. `python tools/gd.py capture defence_shots --out <dir>`

const DT: float = 1.0 / 60.0
var _arena: CombatArena
var _player: Player
var _none: Array[StringName] = []


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.set_physics_process(false)
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 1.6)
	_player.set_look(0.0, deg_to_rad(-6.0))
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.equip_slot(4)
	_player.off_hand.grant(OffHand.Kind.TORCH)
	_player.off_hand.grant(OffHand.Kind.WARD)
	_player.off_hand.grant(OffHand.Kind.SHIELD)
	_step(50)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)


func _hold_block(n: int, first: bool = true) -> void:
	var held: Array[StringName] = [InputActions.BLOCK]
	if first:
		_step(1, PlayerCommand.make(Vector2.ZERO, held, held))
		n -= 1
	_step(n, PlayerCommand.make(Vector2.ZERO, held))


func _shot(shot_name: String) -> void:
	var img: Image = await capture_image(shot_name, 2, false)
	var path: String = out_dir.path_join(shot_name + ".png")
	if img.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append(shot_name + ".png")


func _blow() -> HitResult:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"shots"
	info.severity = 1
	info.point = _player.camera.global_position + _player.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = CombatRules.resolve(info, _player.defender_state(), _player.combat.rules)
	_player.apply_hit(info, result)
	return result


func _run_shots() -> void:
	await _shot("m2f_01_sword_right_lantern_left")
	# guard with the sword
	_hold_block(24)
	await _shot("m2f_02_block")
	_step(30)
	# parry: a fresh press, the blow 3 frames later, shot two frames after the flash
	_step(10)
	_hold_block(4)
	var r: HitResult = _blow()
	print("[SHOTS] parry outcome %s" % Enums.HitOutcome.keys()[r.outcome])
	_step(2, PlayerCommand.make(Vector2.ZERO, [InputActions.BLOCK] as Array[StringName]))
	await _shot("m2f_03_parry_flash")
	_step(40)
	# buckler: carried, then raised
	_player.off_hand.select(OffHand.Kind.SHIELD)
	_step(30)
	await _shot("m2f_04_buckler_carried")
	_hold_block(24)
	await _shot("m2f_05_buckler_guard")
	_step(20)
	# torch
	_player.off_hand.select(OffHand.Kind.TORCH)
	_step(40)
	await _shot("m2f_06_torch")
	_player.off_hand.select(OffHand.Kind.WARD)
	_step(40)
	await _shot("m2f_07_ward")
	# two-handed pitchfork: the lantern drops and burns on the ground
	_player.off_hand.select(OffHand.Kind.LANTERN)
	_step(20)
	_player.combat.equip_slot(1)
	_player.set_look(0.0, deg_to_rad(-22.0))
	_step(80)
	await _shot("m2f_08_pitchfork_lantern_on_ground")
	print("[SHOTS] dropped=%d lit=%s" % [_player.off_hand.dropped.size(), str(_player.off_hand.dropped[0].lit) if _player.off_hand.dropped.size() > 0 else "-"])
