extends CaptureRunner
## M2-O: the hands of the first-person rig up close, from the camera and from the left and above (a side camera), at night with
## the lantern. Shots: the lantern in the left hand, the buckler, the torch, the ward, the two-handed pitchfork.
## `python tools/gd.py capture fp_hands --out <dir> [--only=lantern,pitchfork,...]`

const DT: float = 1.0 / 60.0
var _arena: CombatArena
var _player: Player
var _side: Camera3D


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
	_side = Camera3D.new()
	_side.fov = 55.0
	_side.near = 0.03
	world_root.add_child(_side)
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.equip_slot(4)
	_player.off_hand.grant(OffHand.Kind.TORCH)
	_player.off_hand.grant(OffHand.Kind.WARD)
	_player.off_hand.grant(OffHand.Kind.SHIELD)
	_step(50)
	if arg("vm", "0") == "0":     # P3-G: the close-ups are shot by a side camera: the viewmodel projection belongs to the player's own view only
		_player.combat.rig.viewmodel_params = Vector4.ZERO
		_player.combat.rig.mark_viewmodel(_player.camera)
	if arg("curl0", "") != "":
		_player.combat.rig.feel.finger_curl_rad = 0.0
		_player.combat.rig.feel.thumb_curl_rad = 0.0
		_step(2)
	if arg("noskin", "") != "":
		_player.combat.rig.arms.mesh.visible = false
	if arg("nosleeve", "") != "":
		for side: StringName in FpArms.SIDES:
			var parts: Array = _player.combat.rig.arms.sleeves[side]
			for part: Node3D in parts:
				part.visible = false


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)


func _views(shot_name: String) -> void:
	var pcam: Camera3D = _player.camera
	var basis: Basis = pcam.global_transform.basis
	var specs: Dictionary = {
		"fp": [Vector3.ZERO, Vector3.ZERO],
		"left": [Vector3(-0.95, -0.1, -0.2), Vector3(-0.3, -0.3, -0.55)],
		"top": [Vector3(-0.25, 0.55, -0.35), Vector3(-0.2, -0.3, -0.55)],
		"right": [Vector3(0.95, -0.1, -0.2), Vector3(0.1, -0.3, -0.55)],
		"front": [Vector3(-0.15, -0.05, -1.05), Vector3(-0.34, -0.2, -0.62)],
		"frontlow": [Vector3(-0.1, -0.45, -1.0), Vector3(-0.34, -0.2, -0.62)],
	}
	for v: String in arg("views", "fp,left,top").split(",", false):
		var spec: Array = specs[v]
		if v == "fp":
			pcam.make_current()
		else:
			var from: Vector3 = spec[0]
			var to: Vector3 = spec[1]
			_side.global_position = pcam.global_position + basis * from
			_side.look_at(pcam.global_position + basis * to, Vector3.UP)
			_side.make_current()
		var img: Image = await capture_image("%s_%s" % [shot_name, v], arg("warm", "2").to_int(), false)
		pcam.make_current()
		if img.save_png(out_dir.path_join("%s_%s.png" % [shot_name, v])) != OK:
			fail("could not save " + shot_name)
		else:
			outputs.append("%s_%s.png" % [shot_name, v])


## A held light moves in _process (render frames): let some pass, then tick the rig again.
func _settle_hands() -> void:
	for i: int in range(4):
		await get_tree().process_frame
	_step(20)


func _wanted(k: String) -> bool:
	var only: String = arg("only", "")
	return only == "" or k in only.split(",", false)


func _run_shots() -> void:
	if arg("rest", "") != "":
		var rig: FpRig = _player.combat.rig
		rig.arms.skeleton.reset_bone_poses()
		rig.set_process(false)
		rig.layers_on = false
		rig.arms.position = Vector3(0.0, -0.1, -0.9)
		rig.arms.scale = Vector3.ONE
		rig.anchor.visible = false
		for side: StringName in FpArms.SIDES:
			var plist: Array = rig.arms.sleeves[side]
			for part: Node3D in plist:
				part.visible = false
		_player.combat.rig.arms.rotation = Vector3(0.0, PI, 0.0)
	if _wanted("lantern"):
		await _views("h_lantern")
	if _wanted("walk"):
		_step(40, PlayerCommand.make(Vector2(0, 1)))
		await _views("h_walk")
		_step(40)
	if _wanted("torch"):
		_player.off_hand.select(OffHand.Kind.TORCH)
		await _settle_hands()
		await _views("h_torch")
	if _wanted("ward"):
		_player.off_hand.select(OffHand.Kind.WARD)
		await _settle_hands()
		await _views("h_ward")
	if _wanted("buckler"):
		_player.off_hand.select(OffHand.Kind.SHIELD)
		await _settle_hands()
		await _views("h_buckler")
		var blk: Array[StringName] = [InputActions.BLOCK]
		_step(1, PlayerCommand.make(Vector2.ZERO, blk, blk))
		_step(24, PlayerCommand.make(Vector2.ZERO, blk))
		await _views("h_buckler_guard")
		_step(40)
	if _wanted("pitchfork"):
		_player.off_hand.select(OffHand.Kind.LANTERN)
		_step(20)
		_player.combat.equip_slot(1)
		_step(60)
		await _views("h_pitchfork")
