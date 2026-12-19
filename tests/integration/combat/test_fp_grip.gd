extends TestCase
## M2-W: the hand closes round the handle at every frame of every melee move (light, heavy, guard, parry, riposte, shove) of the
## five melee weapons: the fingertips of the weapon hand (and of the off hand on the two-handed pitchfork) stay within 3 cm of
## the handle axis.

const DT: float = 1.0 / 60.0
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MAX_TIP_M: float = 0.03
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]

const NONE: Array[StringName] = []

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _worst: float = 0.0
var _worst_where: String = ""


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.85)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	await _frames(45)
	_worst = 0.0


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## Furthest fingertip (index to pinky) of arm `s` from the handle axis through `grip` along `axis`, in world metres.
func _tip_gap(s: StringName, grip: Vector3, axis: Vector3) -> float:
	var arms: FpArms = _p.combat.rig.arms
	var a: FpArms.ArmSide = arms.sides[s]
	var sk: Skeleton3D = arms.skeleton
	var worst: float = 0.0
	for ci: int in range(a.thumb_chain):
		var chain: PackedInt32Array = a.chains[ci]
		var pose3: Transform3D = sk.get_bone_global_pose(chain[2])
		var rest3: Transform3D = sk.get_bone_global_rest(chain[2])
		var rest_dir: Vector3 = rest3.origin - sk.get_bone_global_rest(chain[1]).origin
		var along: Vector3 = (pose3.basis * rest3.basis.inverse()) * rest_dir.normalized()
		var tip: Vector3 = sk.global_transform * (pose3.origin + along * rest_dir.length() * 0.7)
		var rel: Vector3 = tip - grip
		var g: float = (rel - axis * rel.dot(axis)).length()
		worst = maxf(worst, g)
	return worst


func _sample(tag: String) -> void:
	var rig: FpRig = _p.combat.rig
	var axis: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	var gap: float = _tip_gap(FpRig.DEFAULT_HAND, rig.anchor.global_position, axis)
	if _p.combat.weapon.hands >= 2 and rig.grip_off != null:
		gap = maxf(gap, _tip_gap(FpRig.OFF_HAND, rig.anchor.global_transform * rig.off_grip_local(), axis))
	if gap > _worst:
		_worst = gap
		_worst_where = tag


func _run(frames: int, tag: String, held: Array[StringName]) -> void:
	for i: int in range(frames):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held if i < 2 else NONE))
		await _frames(1)
		_sample("%s@%d" % [tag, i])


func _strike_player() -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"grip_test"
	info.severity = 1
	info.point = _p.camera.global_position + _p.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)


func _check(id: StringName) -> void:
	assert_true(_worst < MAX_TIP_M, "%s: fingertips %.3f m from the handle at %s" % [id, _worst, _worst_where])


func test_every_move_holds_the_handle() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var blk: Array[StringName] = [InputActions.BLOCK]
	var shv: Array[StringName] = [InputActions.SHOVE]
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		_sample("idle")
		await _run(40, "light", atk)
		await _frames(30)
		await _run(70, "heavy", atk)
		await _run(1, "release", NONE)
		await _frames(60)
		await _run(40, "guard", blk)
		await _frames(40)
		_p.feed(PlayerCommand.make(Vector2.ZERO, blk, blk))
		await _frames(2)
		_strike_player()
		await _run(30, "parry", blk)
		await _run(40, "riposte", atk)
		await _frames(50)
		await _run(30, "shove", shv)
		_check(id)
		after_each()
		await _frames(2)
