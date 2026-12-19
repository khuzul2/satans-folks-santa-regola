extends CaptureRunner
## M2-O: contact sheet of the first-person view of every weapon (rows) at rest, walking, sprinting, guarding, mid light 1 to 3 and mid
## heavy (columns), through the real Player, rig and IK, at night with the lantern (the off hand per --offhand). Also audits the
## hands: the worst gap of each hand to its grip, over all the frames shot.
## `python tools/gd.py capture fp_sheet --out <dir> [--offhand=lantern|torch|ward|shield] [--tile=480] [--weapons=0,1,2]`

const DT: float = 1.0 / 60.0
const COLUMNS: Array[String] = ["rest", "walk", "sprint", "block", "light_1", "light_2", "light_3", "heavy"]
var _arena: CombatArena
var _player: Player
var _none: Array[StringName] = []
var _gaps: Dictionary = {}      # "weapon/state" -> worst gap, metres


func _ready() -> void:
	size = Vector2i(960, 540)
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
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 2.2)
	_home = _player.global_position
	_player.set_look(0.0, deg_to_rad(-6.0))
	for i: int in range(3):
		await get_tree().physics_frame
	var kinds: Dictionary = {"lantern": OffHand.Kind.LANTERN, "torch": OffHand.Kind.TORCH, "ward": OffHand.Kind.WARD, "shield": OffHand.Kind.SHIELD}
	var off: String = arg("offhand", "lantern")
	_player.off_hand.grant(OffHand.Kind.TORCH)
	_player.off_hand.grant(OffHand.Kind.WARD)
	_player.off_hand.grant(OffHand.Kind.SHIELD)
	var pick: OffHand.Kind = kinds.get(off, OffHand.Kind.LANTERN)
	_player.off_hand.select(pick)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)
		_audit()


func _audit() -> void:
	var rig: FpRig = _player.combat.rig
	if rig == null or rig.weapon == null:
		return
	var key: String = "%s/%s" % [rig.weapon.id, _state]
	var arms: FpArms = rig.arms
	var scale_m: float = arms.feel.arms_scale
	var right: float = arms.sides[FpRig.DEFAULT_HAND].grip_gap * scale_m
	_gaps[key + "/R"] = maxf(_gap_of(key + "/R"), right)
	if rig.weapon.hands >= 2 or rig.lantern != null or rig.off_item != null:
		var left: float = arms.sides[FpRig.OFF_HAND].grip_gap * scale_m
		_gaps[key + "/L"] = maxf(_gap_of(key + "/L"), left)


func _gap_of(k: String) -> float:
	if _gaps.has(k):
		var g: float = _gaps[k]
		return g
	return 0.0


var _home: Vector3 = Vector3.ZERO
var _state: String = "rest"


func _shoot(shot_name: String) -> Image:
	var img: Image = await capture_image(shot_name, 2, false)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _until_phase(p: PlayerCombat.Phase, limit: int, cmd: PlayerCommand = null) -> bool:
	for i: int in range(limit):
		_step(1, cmd)
		if _player.combat.phase == p:
			return true
	return false


func _run_shots() -> void:
	var weapons: PackedStringArray = arg("weapons", "0,1,2,3,4,5,6,7").split(",", false)
	var tile_w: int = arg("tile", "480").to_int()
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var sheet: Image = Image.create(tile_w * COLUMNS.size(), tile_h * weapons.size(), false, Image.FORMAT_RGBA8)
	var atk: Array[StringName] = [InputActions.ATTACK]
	var blk: Array[StringName] = [InputActions.BLOCK]
	var fwd_run: Array[StringName] = [InputActions.SPRINT]
	for row: int in range(weapons.size()):
		var slot: int = weapons[row].to_int()
		_player.combat.equip_slot(slot)
		_player.set_look(0.0, deg_to_rad(-6.0))
		_step(60)
		var wid: String = String(_player.combat.weapon.id)
		var melee: bool = slot < 5
		for col: int in range(COLUMNS.size()):
			_state = COLUMNS[col]
			_player.global_position = _home + Vector3(0.0, 0.0, 2.2 if _state in ["walk", "sprint"] else 0.0)
			_player.velocity = Vector3.ZERO
			_step(8)
			var took: bool = true
			match _state:
				"rest":
					_step(20)
				"walk":
					_step(40, PlayerCommand.make(Vector2(0, 1)))
				"sprint":
					_step(40, PlayerCommand.make(Vector2(0, 1), fwd_run))
				"block":
					_step(1, PlayerCommand.make(Vector2.ZERO, blk, blk))
					_step(20, PlayerCommand.make(Vector2.ZERO, blk))
				"light_1":
					_step(1, PlayerCommand.make(Vector2.ZERO, atk, atk))
					took = _until_phase(PlayerCombat.Phase.ACTIVE, 60)
					_step(2)
				"light_2", "light_3":
					took = melee
					if melee:
						var again: Array[StringName] = [InputActions.ATTACK]
						_until_phase(PlayerCombat.Phase.RECOVER, 90)
						_step(1, PlayerCommand.make(Vector2.ZERO, again, again))
						took = _until_phase(PlayerCombat.Phase.ACTIVE, 90)
						_step(2)
				"heavy":
					took = melee
					if melee:
						_step(70)
						_step(1, PlayerCommand.make(Vector2.ZERO, atk, atk))
						_step(22, PlayerCommand.make(Vector2.ZERO, atk))
						took = _until_phase(PlayerCombat.Phase.ACTIVE, 90, PlayerCommand.make(Vector2.ZERO, atk))
						_step(3, PlayerCommand.make(Vector2.ZERO, atk))
			var img: Image = await _shoot("%s_%s" % [wid, _state])
			img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
			if took:
				sheet.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i(col * tile_w, row * tile_h))
			if _state == "block" or _state.begins_with("light") or _state == "heavy":
				_step(80)
	var path: String = out_dir.path_join("fp_sheet.png")
	if sheet.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append("fp_sheet.png")
	var worst: float = 0.0
	for k: String in _gaps.keys():
		var g: float = _gaps[k]
		worst = maxf(worst, g)
		if g > 0.03:
			print("[AUDIT] %s gap %.3f m" % [k, g])
	print("[AUDIT] worst grip gap %.4f m over %d weapon/state/hand keys" % [worst, _gaps.size()])
