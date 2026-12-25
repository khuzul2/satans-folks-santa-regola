extends CaptureRunner
## P3-98 proof: the charged blow through the player's own camera and real input: a short hold, then a full charge held a moment, with sword and club.
## Frames f_<number>.jpg at 30 per second of game time.
## `python tools/gd.py capture charge_clip --out <dir> --size=960x540 --fixed-fps=60 [--hour=12]`

const DT: float = 1.0 / 60.0
const HEALTH: float = 100.0            # more than a brigand has, so the clip can show how much each blow takes
const SLOTS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const REACH: Dictionary[String, float] = {"knife": 0.8, "pitchfork": 1.9, "club": 1.15, "handaxe": 1.1, "sword": 1.35}
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const NONE: Array[StringName] = []

var _arena: CombatArena
var _p: Player
var _foe: CombatActor
var _label: Label
var _foe_moves: bool = false
var _tick: int = 0
var _every: int = 2                    # a picture every so many ticks (--every=4)
var _frame: int = 0
var _tried: MeleeProfile               # held here, or the tried pose is dropped with the profile before the weapon is taken up


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	hour = arg("hour", "12").to_float()
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	var layer: CanvasLayer = CanvasLayer.new()
	viewport.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(0.0, float(size.y) * 0.9)
	_label.size = Vector2(float(size.x), float(size.y) * 0.08)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_label)


func _run_shots() -> void:
	_every = arg("every", "2").to_int()
	if arg("pose", "") != "":                         # --pose=x,y,z,pitch,yaw,roll: tries a held pose for the pitchfork
		_tried = MeleeProfile.for_weapon(&"wpn_pitchfork")
		_tried.charge_pose = PackedFloat32Array(Array(arg("pose").split_floats(",")))
	if arg("weapons", "") != "":                      # --weapons=pitchfork,knife [--held=40]: one hold and release with each
		if arg("jabs", "") != "":                     # --jabs=3: that many quick clicks first, with the first weapon named
			var first: String = arg("weapons").split(",")[0]
			await _jabs(first.capitalize(), SLOTS[first], arg("jabs").to_int(), REACH[first])
		for name: String in arg("weapons", "").split(","):
			await _blow(name.capitalize(), SLOTS[name], arg("held", "40").to_int(), REACH[name])
		print("[CAPTURE] charge_clip frames=%d" % _frame)
		return
	await _blow("Sword", 4, 18, 1.35)
	await _blow("Sword", 4, 66, 1.35)
	await _blow("Club", 2, 66, 1.15)
	print("[CAPTURE] charge_clip frames=%d" % _frame)


## The player, armed and rested, in front of a fresh foe who waits.
func _face(weapon: String, slot: int, distance: float) -> void:
	if _foe != null and is_instance_valid(_foe):
		_foe.free()
	_foe_moves = false
	var at: Vector3 = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = at
	_p.velocity = Vector3.ZERO
	_p.combat.cancel()                                # no weapon is changed in the middle of a swing
	_p.combat.equip_slot(slot)
	_foe = EnemySpawner.spawn(_arena, &"en_brigand", at + Vector3(0.0, 0.0, -distance), false, at)
	_foe.health = HEALTH
	_label.text = weapon
	await _ticks(20, PlayerCommand.new(), false)      # long enough to stand as he does in the game, then he waits for the blow
	_foe.set_physics_process(false)
	await _ticks(40, PlayerCommand.new(), false)
	var head: Vector3 = _foe.global_position + Vector3(0.0, 1.45, 0.0) - _p.camera.global_position
	_p.set_look(atan2(-head.x, -head.z), atan2(head.y, Vector2(head.x, head.z).length()))
	await _ticks(24, PlayerCommand.new(), true)
	_p.stamina.value = _p.tuning.stamina_max


## Quick clicks at a foe who takes them as he does in the game.
func _jabs(weapon: String, slot: int, count: int, distance: float) -> void:
	await _face(weapon, slot, distance)
	for n: int in range(count):
		var had: float = _foe.health
		var moved_to: Vector3 = _foe.global_position
		await _ticks(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK), true)
		for i: int in range(44):
			if not _foe_moves and _foe.health < had:
				_foe_moves = true
				_foe.set_physics_process(true)
			_label.text = "%s: quick jab %d%s" % [weapon, n + 1, ", damage %d" % roundi(had - _foe.health) if _foe.health < had else ""]
			await _ticks(1, PlayerCommand.new(), true)
		print("[CAPTURE] %s jab %d health %.0f to %.0f, foe moved %.2f m" % [weapon, n + 1, had, _foe.health, _foe.global_position.distance_to(moved_to)])


func _blow(weapon: String, slot: int, held: int, distance: float) -> void:
	await _face(weapon, slot, distance)
	await _ticks(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK), true)
	var charging: bool = false
	for i: int in range(held):
		await _ticks(1, PlayerCommand.make(Vector2.ZERO, ATTACK, NONE), true)
		charging = charging or _p.combat.charge < 1.0     # it reads 1 until the hold turns into a heavy blow
		_label.text = "%s: holding, charge %d%%" % [weapon, roundi(_p.combat.charge * 100.0) if charging else 0]
	var charge: float = _p.combat.charge
	_label.text = "%s: let go at %d%%" % [weapon, roundi(charge * 100.0)]
	var had: float = _foe.health
	for i: int in range(80):
		if not _foe_moves and _foe.health < had:
			_foe_moves = true
			_foe.set_physics_process(true)
			_label.text = "%s: let go at %d%%, damage %d" % [weapon, roundi(charge * 100.0), roundi(had - _foe.health)]
			print("[CAPTURE] %s held=%d charge=%.2f hit after %d ticks, health %.0f to %.0f" % [weapon, held, charge, i, had, _foe.health])
		await _ticks(1, PlayerCommand.new(), true)
	if not _foe_moves:
		print("[CAPTURE] %s held=%d missed" % [weapon, held])


func _ticks(n: int, cmd: PlayerCommand, film: bool) -> void:
	for i: int in range(n):
		_p.feed(cmd)
		_p._physics_process(DT)
		await get_tree().physics_frame
		_tick += 1
		RenderingServer.render_loop_enabled = film and _tick % _every == 0      # nothing is drawn that is not kept
		if film and _tick % _every == 0:
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_jpg(out_dir.path_join("f_%04d.jpg" % _frame), 0.92)
			_frame += 1
