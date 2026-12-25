class_name LateHead
extends RefCounted
## A head blow that waits for the weapon (P3-83). The blow counts on the head although it first met another part of the body
## (PlayerCombat._aimed_contact); when the hit path reaches the head only later in the swing, it is dealt then, unless the drawn weapon would
## go deeper than CombatFeel.head_wait_depth_m into the body on the way. One blow can wait. It is never lost: the end or the cancel of the
## move, a wall and another body's contact deal it at once, on the head.

const SAMPLES: int = 21            # points along the weapon's middle line that are judged

var reached_at: float = 0.0        # seconds into the move at which PlayerCombat._head_ahead last found the head
var head: WeaponSweep.Contact = null
var recv: Node = null
var direction: Vector3 = Vector3.FORWARD
var _until: float = 0.0
var _combat: PlayerCombat


func _init(combat: PlayerCombat) -> void:
	_combat = combat


func waiting() -> bool:
	return head != null


## True when the blow on `head_contact`, met `reached_at` seconds into the move, may wait for the weapon; it is held if so.
func hold(head_contact: WeaponSweep.Contact, struck: Node, along: Vector3) -> bool:
	var limit: float = _combat.feel.head_wait_depth_m
	if limit <= 0.0 or depth_to(struck, reached_at) > limit:
		return false
	head = head_contact
	recv = struck
	direction = along
	_until = reached_at
	return true


## Once a tick after the sweep: the waited-for tick has passed (or the blow of the swing has) without the live sweep meeting the head.
func tick() -> void:
	if _combat.phase != PlayerCombat.Phase.ACTIVE or _combat.t_move >= _until - 0.5 / float(Engine.physics_ticks_per_second):
		land()


## Deals the waiting blow now: on `met`, the head as the live sweep found it, else as it was foreseen.
func land(met: WeaponSweep.Contact = null) -> void:
	var contact: WeaponSweep.Contact = met if met != null else head
	var struck: Node = recv
	head = null
	recv = null
	if contact == null or not is_instance_valid(struck) or not is_instance_valid(contact.zone):
		return
	contact.point = AimedPart.surface_point(contact.zone, contact.frame * _combat.rig.sweep.centre)
	contact.aimed = true               # exact cuts: the wound goes onto the head, wherever the drawn weapon is now
	_combat._hit(contact, direction)


## How deep the drawn weapon's middle line goes into `struck` from now to `at` seconds into the move (metres). Points inside the head are not
## counted: the top of the body's zone reaches into it, and that is where the blow is going.
func depth_to(struck: Node, at: float) -> float:
	var zones: Array[HitZone] = []
	var heads: Array[HitZone] = []
	for n: Node in struck.find_children("*", "Area3D", true, false):
		var zone: HitZone = n as HitZone
		if zone == null or zone.receiver() != struck or zone.collision_layer == 0:
			continue
		if zone.part == Enums.BodyPart.HEAD:
			heads.append(zone)
		else:
			zones.append(zone)
	var sweep: WeaponSweep = _combat.rig.sweep
	var step: float = 1.0 / float(Engine.physics_ticks_per_second)
	var deepest: float = 0.0
	var t: float = _combat.t_move
	while t < at + step * 0.5:
		var frame: Transform3D = _drawn_frame(t)
		for k: int in range(SAMPLES):
			var along: float = float(k) / float(SAMPLES - 1) - 0.5
			var p: Vector3 = frame * Vector3(0.0, sweep.centre.y + sweep.box.size.y * along, 0.0)
			var at_head: bool = false
			for zone: HitZone in heads:
				at_head = at_head or AimedPart.off_skin(zone, p) < 0.0
			if at_head:
				continue
			for zone: HitZone in zones:
				deepest = maxf(deepest, -AimedPart.off_skin(zone, p))
		t += step
	return deepest


## The weapon as it will be drawn `at` seconds into the move (world), as PlayerCombat._apply_pose draws it in the blow.
func _drawn_frame(at: float) -> Transform3D:
	var u: float = at / _combat.pose.duration()
	var track: SwingTrack = SwingTrack.find(_combat.move.id, SwingTrack.DIRECTIONS[_combat._direction_index()])
	var turned_track: bool = false
	if track == null and _combat.dir != PlayerCombat.Dir.FORWARD:
		track = SwingTrack.find(_combat.move.id, "forward")
		turned_track = track != null
	var local: Transform3D
	if track == null:
		local = _combat._level_attack(_combat._directed(_combat.pose.sample(u)))
	else:
		var key: Transform3D = track.sample(u).frame
		local = _combat._level_attack(_combat._directed(key) if turned_track else key)
	var rig: FpRig = _combat.rig
	return rig.global_transform * rig.fit_pose(rig._layer * rig._compose(local, 0.0))
