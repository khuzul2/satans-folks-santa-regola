extends TestCase
## P3-K, P3-U: the hand holds the grip, not the air beside it: for every held melee weapon the last joint of each of the four fingers (the authored fist
## closes them round the handle, their skin is about 1.3 cm thick) is within the grip's radius plus 3 cm of the grip axis (the frame the hand was aimed
## at). GRIP_RADIUS_M is the radius of the wound grip of each forged model (held_sculpt.py).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const SLACK_M: float = 0.030
const HANDLE_HALF_M: float = 0.06
const GRIP_RADIUS_M: Dictionary[StringName, float] = {
	&"wpn_knife": 0.0150, &"wpn_pitchfork": 0.0195, &"wpn_club": 0.0260, &"wpn_handaxe": 0.0165, &"wpn_sword": 0.0188,
}
const LANTERN_BAIL_RADIUS_M: float = 0.006
const TORCH_RADIUS_M: float = 0.022
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
## What the closed fist can take: the inner diameter of the curled fingers (a fraction of the hand length), see FpArms.
const FIST_INNER_M: float = 0.062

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


func _bone_world(side: StringName, bone_name: String) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("%s_%s" % [bone_name, String(side)])).origin


## Distance of a point from the axis through `origin` along `axis`, the axis taken for `HANDLE_HALF_M` either way (the fingers close on the handle).
func _off_axis(point: Vector3, origin: Vector3, axis: Vector3) -> float:
	var rel: Vector3 = point - origin
	var along: float = clampf(rel.dot(axis), -HANDLE_HALF_M, HANDLE_HALF_M)
	return (rel - axis * along).length()


func _tips(side: StringName, origin: Vector3, axis: Vector3) -> Dictionary:
	var out: Dictionary = {}
	for f: String in FINGERS:
		out[f] = _off_axis(_bone_world(side, f + "_03"), origin, axis)
	out["thumb"] = _off_axis(_bone_world(side, "thumb_03"), origin, axis)
	return out


func test_fingertips_close_on_the_grip_of_every_melee_weapon() -> void:
	for slot: int in range(5):
		await _setup(slot)
		var rig: FpRig = _p.combat.rig
		var id: StringName = _p.combat.weapon.id
		var radius: float = GRIP_RADIUS_M[id]
		var grip: Transform3D = rig.arms.skeleton.global_transform * rig.arms.sides[FpRig.DEFAULT_HAND].grip_skel
		var axis: Vector3 = grip.basis.y.normalized()
		var section: Dictionary = FpHandleProbe.at_hand(rig, FpRig.DEFAULT_HAND)     # P3-V: from the real handle at the place the hand holds
		var held: Transform3D = section["frame"]
		var found: bool = section["found"]
		assert_true(found, "%s: there is a handle where the fingers are" % id)
		axis = held.basis.y.normalized()
		var tips: Dictionary = _tips(FpRig.DEFAULT_HAND, held.origin, axis)
		var palm_gap: float = _off_axis(rig.arms.palm_world(FpRig.DEFAULT_HAND), held.origin, axis)
		print("[P3K] hold %s radius %.4f palm %.4f tips %s" % [id, radius, palm_gap, str(tips)])
		for f: String in FINGERS:
			var d: float = tips[f]
			assert_true(d <= radius + SLACK_M, "%s: the %s fingertip is %.4f m from the grip axis (limit %.4f)" % [id, f, d, radius + SLACK_M])
		after_each()
		await _tree.physics_frame
