class_name WolfBrain
extends Brain
## The wolf (game-design.md 8.6): packs of 3 to 4 flank on a ring around the player, one at a time lunges and bites
## (the AttackCoordinator lets two), then backs off. Hunting is +50% eager once the player bleeds. A lit torch or
## lantern holds them at 5 m for 6 s.

static var _ring_clock: float = 0.0
static var _ring_frame: int = -1
static var _last_lunge_end_s: float = -100.0      # Clock-free: physics time of the last lunge of any wolf

var _torch_armed: bool = false
var _torch_left_s: float = -1.0
var _torch_off_s: float = 0.0


## Nobody in sight: a wolf follows the player's blood trail (game-design.md 8.6) toward the freshest drop it can smell.
func _tick_idle(delta: float) -> void:
	super._tick_idle(delta)
	if state != S.IDLE or arch.trail_follow_m <= 0.0:
		return
	var trail: BloodTrail = actor.get_tree().get_first_node_in_group(&"blood_trail") as BloodTrail
	if trail == null:
		return
	var next: Vector3 = trail.newest_near(actor.global_position, arch.trail_follow_m)
	if next == BloodTrail.NONE:
		return
	actor.go_to(next, arch.walk_speed * 1.6)
	actor.turn_toward(next, delta, 1.0)
	if actor.global_position.distance_to(next) < 1.5:
		actor.perception.alert_to(next)         # it found the one who bled


func _tick_approach(delta: float) -> void:
	if _torch_hold(delta):
		return
	var t: Node3D = _target()
	if t == null:
		_enter(S.IDLE)
		return
	# A wolf with a token runs straight in, crouches at lunge distance and springs.
	if has_token:
		if attack == null:
			attack = _choose_attack(_dist())
		var d: float = _dist()
		actor.turn_toward(t.global_position, delta, 1.4)
		if d <= arch.lunge_from_m and actor.facing_error_deg(t.global_position) < 30.0:
			var cap: int = _lunge_cap(t)
			var since_s: float = float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second) - _last_lunge_end_s
			if (cap > 0 and _others_lunging() >= cap) or since_s < arch.lunge_gap_s:
				_wait_for_the_pack(delta, t)          # one lunge at a time: this one stalks until the other is over
				return
			_enter(S.WINDUP)
			return
		actor.go_to(t.global_position, arch.run_speed)
		actor.play_locomotion()
		return
	super._tick_approach(delta)


func _enter(next: S) -> void:
	super._enter(next)
	if next == S.RECOVER:
		_last_lunge_end_s = float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


## How many of the pack may lunge together: fewer while the player carries a light (0 = the tokens decide).
func _lunge_cap(t: Node3D) -> int:
	var lit: bool = t is Player and (t as Player).carries_lit_light()
	return arch.lit_lunge_max_at_once if lit and arch.lit_lunge_max_at_once > 0 else arch.lunge_max_at_once


## Packmates in a crouch or a lunge now.
func _others_lunging() -> int:
	var n: int = 0
	for o: CombatActor in _pack():
		if o != actor and o.brain != null and (o.brain.state == S.WINDUP or o.brain.state == S.ACTIVE):
			n += 1
	return n


## Holds on the lunge ring, facing the player, until the pack's lunge is over.
func _wait_for_the_pack(delta: float, t: Node3D) -> void:
	var to: Vector3 = actor.global_position - t.global_position
	to.y = 0.0
	var d: float = maxf(to.length(), 0.01)
	var radial: Vector3 = to / d
	var tangent: Vector3 = Vector3(-radial.z, 0.0, radial.x) * circle_dir
	actor.wish(tangent + radial * clampf((arch.lunge_from_m + 0.6 - d), -1.0, 1.0), arch.circle_speed)
	actor.turn_toward(t.global_position, delta, 1.0)
	actor.play_locomotion()


## A lit light makes the pack wary: longer waits between lunges.
func _aggression() -> float:
	var t: Node3D = _target()
	var lit: bool = t is Player and (t as Player).carries_lit_light()
	var alone: float = arch.lone_aggression if _pack().size() <= 1 else 0.0
	return (super._aggression() + alone) / (arch.lit_cooldown_mult if lit else 1.0)


func _tick_circle(delta: float) -> void:
	if _torch_hold(delta):
		return
	super._tick_circle(delta)


## The ring: every wolf of the pack has a slot; the whole ring turns slowly, so the pack closes round the player.
func _circle_move(delta: float, t: Node3D) -> void:
	var frame: int = Engine.get_physics_frames()
	if frame != _ring_frame:
		_ring_frame = frame
		_ring_clock += delta
	var pack: Array[CombatActor] = _pack()
	var idx: int = pack.find(actor)
	var slots: int = maxi(pack.size(), 1)
	var phase: float = TAU * float(maxi(idx, 0)) / float(slots)
	var angle: float = phase + _ring_clock * (arch.circle_speed / maxf(arch.circle_radius, 1.0))
	var lit: bool = t is Player and (t as Player).carries_lit_light()
	var radius: float = arch.circle_radius + (arch.lit_ring_bonus_m if lit else 0.0)
	var ring: Vector3 = t.global_position + Vector3(cos(angle), 0.0, sin(angle)) * radius
	var to_slot: Vector3 = ring - actor.global_position
	to_slot.y = 0.0
	var speed: float = arch.run_speed if to_slot.length() > 2.5 else arch.circle_speed * 1.2
	actor.go_to(ring, speed)
	if actor.horizontal_speed() > 0.6:
		actor.turn_toward(actor.global_position + Vector3(actor.velocity.x, 0.0, actor.velocity.z), delta, 1.0)
	else:
		actor.turn_toward(t.global_position, delta, 1.0)
	actor.play_locomotion()


func _pack() -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for n: Node in actor.get_tree().get_nodes_in_group(&"combat_actor"):
		var o: CombatActor = n as CombatActor
		if o != null and o.is_alive() and o.archetype.brain == ArchetypeDef.BrainKind.WOLF:
			out.append(o)
	out.sort_custom(func(a: CombatActor, b: CombatActor) -> bool: return a.get_instance_id() < b.get_instance_id())
	return out


func _on_struck() -> void:
	pass


func _after_recover() -> void:
	_enter(S.RETREAT)


func _tick_recover(delta: float) -> void:
	# After the lunge the wolf slides on, then breaks off.
	super._tick_recover(delta)


## True while a torch holds this wolf back (it stays out of reach and takes no token).
func _torch_hold(delta: float) -> bool:
	if arch.torch_hold_m <= 0.0:
		return false
	var t: Node3D = _target()
	var lit: bool = t is Player and (t as Player).carries_lit_light()
	if not lit:
		_torch_off_s += delta
		if _torch_off_s > 3.0:
			_torch_left_s = -1.0
			_torch_armed = false
		return false
	_torch_off_s = 0.0
	if not _torch_armed:
		if _dist() > arch.torch_hold_m + 2.0:
			return false
		_torch_left_s = arch.torch_hold_s
		_torch_armed = true
	if _torch_left_s <= 0.0:
		return false       # the hold is spent: the wolf attacks (it is re-armed only after 3 s without light)
	_torch_left_s = maxf(_torch_left_s - delta, 0.0)
	var to: Vector3 = actor.global_position - t.global_position
	to.y = 0.0
	var d: float = to.length()
	var away: Vector3 = to.normalized() if d > 0.01 else Vector3.BACK
	var tangent: Vector3 = Vector3(-away.z, 0.0, away.x) * circle_dir
	if d < arch.torch_hold_m:
		actor.wish(away + tangent * 0.3, arch.run_speed)
	else:
		actor.wish(tangent * 0.8 + away * clampf((arch.torch_hold_m + 0.8 - d), -0.5, 0.5), arch.circle_speed)
	actor.turn_toward(t.global_position, delta, 1.0)
	actor.play_locomotion()
	if has_token:
		_release_token()
	return true
