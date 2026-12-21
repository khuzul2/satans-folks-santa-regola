class_name MotionPlayerRig
extends RefCounted
## AN-3: drives the real Player of the combat arena by hand, one physics tick per step (no frame is awaited, so no other
## process or render frame runs between two steps), and samples the weapon tip, both hand bones, the camera and the
## off-hand lantern after every tick into a MotionPopDetector. Same stepping as tools/capture/move_strip.gd.
## Sampled at the physics tick (60 Hz): the render-frame interpolation of the rig is not part of this.

const DT: float = 1.0 / 60.0
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const DODGE: Array[StringName] = [InputActions.DODGE]
const NONE: Array[StringName] = []

var player: Player
var det: MotionPopDetector
var frames: int = 0
var tip_local: Vector3 = Vector3.ZERO
var sampling: bool = true
## Optional hook after each step, before sampling (the seeded pop of the end-to-end test).
var after_step: Callable = Callable()
var steps_done: int = 0


func _init(p: Player, detector: MotionPopDetector) -> void:
	player = p
	det = detector
	player.set_physics_process(false)        # stepped by hand
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if player.combat.rig != null:
		player.combat.rig.interpolate_bones = false


func equip(weapon_index: int) -> void:
	player.combat.equip_slot(weapon_index)
	player.combat.rig.interpolate_bones = false
	var rig: FpRig = player.combat.rig
	var bb: AABB = rig._mesh_bounds(rig.model)
	tip_local = bb.position + bb.size


## The tip as a transform in world space (basis of the weapon frame).
func tip_transform() -> Transform3D:
	var anchor: Node3D = player.combat.rig.anchor
	var gt: Transform3D = anchor.global_transform
	return Transform3D(gt.basis, gt * tip_local)


func cmd(held: Array[StringName] = NONE, pressed: Array[StringName] = NONE, move: Vector2 = Vector2.ZERO) -> PlayerCommand:
	return PlayerCommand.make(move, held, pressed)


func step(c: PlayerCommand = null) -> void:
	player.feed(c if c != null else PlayerCommand.new())
	player._physics_process(DT)
	if player.lantern != null and player.lantern.flame != null:
		player.lantern._process(DT)
	steps_done += 1
	if after_step.is_valid():
		after_step.call(steps_done)
	if sampling:
		sample()


func steps(n: int, c: PlayerCommand = null) -> void:
	for i: int in range(n):
		step(c)


## Steps with `c` until `cond` is true, at most `max_steps`; the steps taken, or -1.
func until(cond: Callable, max_steps: int, c: PlayerCommand = null) -> int:
	for i: int in range(max_steps):
		if cond.call():
			return i
		step(c)
	return -1


func sample() -> void:
	var rig: FpRig = player.combat.rig
	frames += 1
	det.sample("camera", player.camera.global_transform)
	if rig == null or rig.weapon == null:
		return
	det.sample("tip", tip_transform())
	sample_hands()
	if player.lantern != null and player.lantern.is_inside_tree():
		det.sample("lantern", player.lantern.global_transform)


## Both hands and both forearm and upper-arm bones, world space.
func sample_hands() -> void:
	var rig: FpRig = player.combat.rig
	var sk: Skeleton3D = rig.arms.skeleton
	for side: StringName in [FpRig.DEFAULT_HAND, FpRig.OFF_HAND]:
		var a: FpArms.ArmSide = rig.arms.sides[side]
		det.sample("hand_" + String(side), sk.global_transform * sk.get_bone_global_pose(a.hand))
		det.sample("arm_%s_lower" % String(side), sk.global_transform * sk.get_bone_global_pose(a.lower))
		det.sample("arm_%s_upper" % String(side), sk.global_transform * sk.get_bone_global_pose(a.upper))


## Moves a hand bone by `world_offset` for the rest of this tick (the arms put it back on the next one): the seeded pop.
func nudge_hand(side: StringName, world_offset: Vector3) -> void:
	var sk: Skeleton3D = player.combat.rig.arms.skeleton
	var hand: int = player.combat.rig.arms.sides[side].hand
	var pose: Transform3D = sk.get_bone_global_pose(hand)
	pose.origin += sk.global_transform.basis.inverse() * world_offset
	sk.set_bone_global_pose(hand, pose)


## Back to the carried pose and still: the guard comes up and the chain memory resets.
func settle(n: int = 45) -> void:
	steps(n)


func refill_stamina() -> void:
	player.stamina.value = 100.0
	player.stamina.winded_left = 0.0
