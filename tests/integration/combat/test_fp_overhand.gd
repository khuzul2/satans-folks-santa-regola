extends TestCase
## P3-U: melee weapons are held overhand (the references of the human's review): in the carried pose the BACK of the hand (the Z of the grip frame: the way out of the back of
## the hand, where the knuckle row is) faces the camera, the hand itself lies between the camera and the handle, and the fingertips are on the far side of the handle.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]
const MIN_FACING: float = 0.5

var _root: Node
var _tree: SceneTree
var _p: Player


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false
	for i: int in range(60):
		await _tree.physics_frame


func _facing(side: StringName) -> Array[float]:
	var arms: FpArms = _p.combat.rig.arms
	var a: FpArms.ArmSide = arms.sides[side]
	var grip: Transform3D = arms.skeleton.global_transform * a.grip_skel
	var back: Vector3 = grip.basis.z.normalized()                       # out of the back of the hand
	var hand: Vector3 = (arms.skeleton.global_transform * a.hand_tf).origin
	var to_cam: Vector3 = (_p.camera.global_position - grip.origin).normalized()
	var hand_side: float = (hand - grip.origin).normalized().dot(back)   # the hand lies on the back side of the handle's axis
	var fingers: float = 0.0
	for chain: String in FpArms.FINGERS:
		fingers += (arms.pad_world(side, chain) - grip.origin).normalized().dot(back)
	return [back.dot(to_cam), hand_side, fingers / 4.0]


func test_the_back_of_the_hand_faces_the_camera_in_the_carried_pose() -> void:
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		var sides: Array[StringName] = [FpRig.DEFAULT_HAND]
		if _p.combat.weapon.hands >= 2:
			sides.append(FpRig.OFF_HAND)
		for s: StringName in sides:
			var f: Array[float] = _facing(s)
			print("[P3U] overhand %s %s: back.cam %.2f hand_side %.2f fingers_side %.2f" % [id, s, f[0], f[1], f[2]])
			var grip: Transform3D = _p.combat.rig.arms.skeleton.global_transform * _p.combat.rig.arms.sides[s].grip_skel
			var head: Vector3 = _p.combat.rig.anchor.global_transform.basis.y.normalized()   # pommel to blade
			var thumb_h: float = (_p.combat.rig.arms.pad_world(s, "thumb") - grip.origin).dot(head)
			var little_h: float = (_p.combat.rig.arms.pad_world(s, "pinky") - grip.origin).dot(head)
			print("[P3U] thumb %s %s: thumb %.3f little %.3f" % [id, s, thumb_h, little_h])
			assert_true(thumb_h > little_h, "%s %s: the thumb is towards the head (%.3f vs %.3f)" % [id, s, thumb_h, little_h])
			assert_true(f[0] > MIN_FACING, "%s %s: the back of the hand faces the camera by %.2f (needs > %.2f)" % [id, s, f[0], MIN_FACING])
		after_each()
		await _tree.physics_frame
