class_name ActorLookFp
extends CaptureRunner
## M2-U proof from the player's eyes, in the combat arena with the real lantern: bodies at 3 m (measures the chest median value and
## saturation of the displayed image), every weapon in the right hand, the torch and the buckler in guard.
## `python tools/gd.py capture actor_look_fp --out C:\dev\sfsr-review\m2u\after --mode=vill3,weapons,torch,buckler`

const DT: float = 1.0 / 60.0
const BODY_IDS: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman"]
const LIB_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
var _arena: CombatArena
var _player: Player
var _measures: Array[Dictionary] = []


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _make_arena(h: float, back: float = 0.0) -> void:
	if _arena != null:
		_arena.queue_free()
		await get_tree().process_frame
	hour = h
	apply_hour(h)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = h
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
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 1.6 + back)
	_player.set_look(0.0, deg_to_rad(-3.0))
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.equip_slot(0)
	_player.off_hand.grant(OffHand.Kind.TORCH)
	_player.off_hand.grant(OffHand.Kind.SHIELD)
	_step(50)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)


func _settle() -> void:
	for i: int in range(4):
		await get_tree().process_frame
	_step(20)


func _pose(subject: Node3D, clip: StringName, at: float) -> void:
	var lib: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	if lib == null or not lib.has_animation(clip):
		return
	var ap: AnimationPlayer = AnimationPlayer.new()
	subject.add_child(ap)
	ap.root_node = ap.get_path_to(subject)
	ap.add_animation_library(&"", lib)
	ap.play(clip)
	ap.seek(at, true)
	ap.pause()


func _shot(shot_name: String) -> Image:
	var img: Image = await capture_image(shot_name, 3, true)
	return img


func _chest(img: Image, id: String, tag: String) -> void:
	var cam: Camera3D = _player.camera
	var chest: Vector3 = _player.global_position + Vector3(0.0, 0.0, -3.0) + Vector3(0.0, 1.22 - 0.05, 0.0)
	var c: Vector2 = cam.unproject_position(chest)
	var px_per_m: float = float(size.y) / (2.0 * 3.0 * tan(deg_to_rad(cam.fov) * 0.5))
	var half_x: float = 0.10 * px_per_m
	var half_y: float = half_x * 0.8
	var vals: Array[float] = []
	var sats: Array[float] = []
	for y: int in range(int(c.y - half_y), int(c.y + half_y)):
		for x: int in range(int(c.x - half_x), int(c.x + half_x)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var col: Color = img.get_pixel(x, y)
			vals.append(col.v)
			sats.append(col.s)
	if vals.is_empty():
		return
	vals.sort()
	sats.sort()
	var m: Dictionary = {"id": id, "tag": tag, "value": snappedf(vals[vals.size() / 2], 0.001), "sat": snappedf(sats[sats.size() / 2], 0.001)}
	_measures.append(m)
	print("[LOOK] %s %s value=%.3f sat=%.3f" % [id, tag, m["value"], m["sat"]])


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "vill3,weapons,torch,buckler").split(",")
	if "vill3" in modes:
		await _vill3()
	await _make_arena(23.0)
	if "weapons" in modes:
		await _weapons()
	if "torch" in modes:
		_player.off_hand.select(OffHand.Kind.TORCH)
		await _settle()
		await _shot("torch_fp")
	if "buckler" in modes:
		_player.off_hand.select(OffHand.Kind.SHIELD)
		await _settle()
		await _shot("buckler_carried_fp")
		var blk: Array[StringName] = [InputActions.BLOCK]
		_step(1, PlayerCommand.make(Vector2.ZERO, blk, blk))
		_step(24, PlayerCommand.make(Vector2.ZERO, blk))
		await _shot("buckler_guard_fp")
	extra_report["measures"] = _measures


func _vill3() -> void:
	var ids: Array[String] = BODY_IDS
	if arg("ids", "") != "":
		ids = []
		for s: String in arg("ids").split(","):
			ids.append(s)
	for h: float in [23.0, 18.6]:
		await _make_arena(h, 3.5)
		for id: String in ids:
			var path: String = "res://assets/forged/characters/%s/%s.glb" % [id, id]
			var s: Node3D = instance_subject(path)
			if s == null:
				continue
			s.global_position = _player.global_position + Vector3(0.0, -0.05, -3.0)
			_pose(s, &"Idle", 0.4)
			await _settle()
			var tag: String = "night" if h > 20.0 else "dusk"
			var img: Image = await _shot("vill3m_%s_%s" % [id, tag])
			_chest(img, id, tag)
			s.queue_free()
			await get_tree().process_frame


func _weapons() -> void:
	var n: int = _player.combat.weapons.size()
	for i: int in range(n):
		_player.off_hand.select(OffHand.Kind.LANTERN)
		_player.combat.equip_slot(i)
		_step(60)
		await _settle()
		var id: String = str(_player.combat.weapon.id) if _player.combat.weapon != null else "none"
		await _shot("weapon_%d_%s" % [i + 1, id])
