class_name HeadReach
extends RefCounted
## A swing aimed at a head reaches for it (P3-74). When the view is on a head and the move's hit path, as written, does not touch it, the
## swing is turned up about the shoulders (and for the knife a little across) by the smallest of HeadReachTuning.turns with which it does.
## The turn grows through the windup, holds through the blow and is gone in the recovery; the drawn weapon and the hit path take the same
## one, and the arms' reach clamp stays after it, so no arm stretches. Aimed elsewhere, or out of reach, the swing is as written.

var tuning: HeadReachTuning
var turn: Vector3 = Vector3.ZERO          # applied now (yaw deg, pitch deg, lift m)
var target: Vector3 = Vector3.ZERO        # ... and on its way to this
var _combat: PlayerCombat
var _move: MoveDef = null                 # the move and the part of it that were solved for
var _active: bool = false
var _view: Vector3 = Vector3.ZERO         # where the view looked when it was solved
var _from: Vector3 = Vector3.ZERO         # the turn when the recovery began
var _body_met: bool = false               # the last _meets() touched the body somewhere


func _init(combat: PlayerCombat) -> void:
	_combat = combat
	tuning = load(HeadReachTuning.PATH) as HeadReachTuning


func reset() -> void:
	turn = Vector3.ZERO
	target = Vector3.ZERO
	_move = null
	_active = false


## Once a tick of a swing, before the pose is applied. Solved when the move begins (or becomes the heavy), and again as the blow starts when
## the view has moved while the weapon was held back.
func tick(delta: float) -> void:
	var move: MoveDef = _combat.move
	if move == null or _combat.late_head.waiting():      # a waiting blow was foreseen with the turn as it is
		return
	var phase: PlayerCombat.Phase = _combat.phase
	if phase == PlayerCombat.Phase.RECOVER:
		var back: float = clampf((_combat.t_move - move.windup_s - move.active_s) / maxf(move.recover_s * tuning.return_recover_frac, 0.001), 0.0, 1.0)
		turn = _from.lerp(Vector3.ZERO, smoothstep(0.0, 1.0, back))
		return
	var active: bool = phase == PlayerCombat.Phase.ACTIVE
	var view: Vector3 = -_combat.player.head.global_basis.z
	if move != _move or (active and not _active and view.angle_to(_view) > deg_to_rad(tuning.view_moved_deg)):
		_move = move
		_view = view
		target = _solve()
	_active = active
	turn = turn.lerp(target, _share(move, _combat.t_move - delta, _combat.t_move))
	_from = turn


## `tf` (a swing's pose, camera space) turned by `turn`, about `pivot`; `view_pitch` keeps the lift level with the ground.
func apply(tf: Transform3D, pivot: Vector3, view_pitch: float) -> Transform3D:
	if turn == Vector3.ZERO:
		return tf
	var rot: Basis = _rot()
	var out: Transform3D = Transform3D(rot, pivot - rot * pivot) * tf
	out.origin += Basis(Vector3.RIGHT, -view_pitch) * Vector3(0.0, turn.z, 0.0)
	return out


## Where the elbow points, turned with the weapon: the arm goes round with it and its joints stay as they were.
func turned(v: Vector3) -> Vector3:
	return v if turn == Vector3.ZERO else _rot() * v


## The same for the drawn shoulder's offset from its rest place `rest` (camera space): the shoulder goes round `pivot` with the rest.
func turned_shoulder(offset: Vector3, rest: Vector3, pivot: Vector3) -> Vector3:
	return offset if turn == Vector3.ZERO else pivot + _rot() * (rest + offset - pivot) - rest


func _rot() -> Basis:
	return Basis(Vector3.UP, deg_to_rad(turn.x)) * Basis(Vector3.RIGHT, deg_to_rad(turn.y))


## The first turn (none first) with which the blade meets the head the view is on; none when there is no such head or no turn gets there.
func _solve() -> Vector3:
	var turns: PackedVector3Array = tuning.turns.get(_combat.weapon.id, PackedVector3Array())
	if turns.is_empty() or not _combat.feel.head_aim_on:
		return Vector3.ZERO
	var player: Player = _combat.player
	var eye: Vector3 = player.camera.global_position
	var sight: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye - player.head.global_basis.z * tuning.sight_m,
			Layers.HURTBOX | Layers.WORLD | Layers.DOOR, [player.get_rid()])
	sight.collide_with_areas = true
	var seen: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(sight)
	var met: Object = seen.get("collider", null)
	var zone: HitZone = met as HitZone
	if zone == null or zone.receiver() == null:
		return Vector3.ZERO
	var heads: Array[HitZone] = _combat._heads_looked_at(zone.receiver())
	if heads.is_empty():
		return Vector3.ZERO
	if _meets(zone.receiver(), heads, Vector3.ZERO):
		return Vector3.ZERO
	var lands: bool = _body_met           # as written the blow lands on this body: a turn must not trade that for a graze that may miss
	for candidate: Vector3 in turns:
		var slack: float = tuning.slack_m.get(_combat.weapon.id, 0.0) if lands else 0.0
		if _meets(zone.receiver(), heads, candidate) and (slack <= 0.0 or _meets(zone.receiver(), heads, candidate, slack)):
			# a little further when that still meets it: the first turn that does may only graze, and the body's bob can take a graze away
			var surer: Vector3 = candidate + Vector3(0.0, tuning.margin_deg, 0.0)
			return surer if _meets(zone.receiver(), heads, surer) else candidate
	return Vector3.ZERO


## How much of the way left the turn goes from `since` to `at` (seconds into the move): evenly, from the ramp's start to its end.
func _share(move: MoveDef, since: float, at: float) -> float:
	var held_back: float = tuning.ramp_from_windup.get(_combat.weapon.id, 0.0)
	var begin: float = maxf(since, move.windup_s * held_back)
	var into: float = tuning.ramp_active_by.get(_combat.weapon.id, tuning.ramp_active_frac)
	var end: float = move.windup_s + move.active_s * into
	if at >= end:
		return 1.0
	return clampf((at - begin) / maxf(end - begin, 0.001), 0.0, 1.0)


## The blow as it would be swept from here on its way to `goal`, tick by tick: from the frame the sweep last stood at (the first sweep of a blow
## comes all the way from where the move began), the body going forward with its lunge until the blade first meets `recv`. `short_m`: as if the
## body stood that much farther.
func _meets(recv: Node, heads: Array[HitZone], goal: Vector3, short_m: float = 0.0) -> bool:
	var player: Player = _combat.player
	var move: MoveDef = _combat.move
	var rig: FpRig = _combat.rig
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	var step: float = 1.0 / float(Engine.physics_ticks_per_second)
	var ahead: Vector3 = -player.global_transform.basis.z
	var end: float = move.windup_s + move.active_s
	var at: float = maxf(_combat.t_move, move.windup_s)
	var from: Transform3D = _combat._prev_frame
	var first: bool = _combat.phase != PlayerCombat.Phase.ACTIVE or _combat._first_active_tick
	var gone: float = 0.0
	var lunging: bool = true
	# the lunge is stopped short by a body or a wall in the way
	var room: float = INF
	var reach_m: float = _combat.profile.lunge_for(_combat._move_idx)
	var bump: KinematicCollision3D = KinematicCollision3D.new()
	if reach_m > 0.0 and player.test_move(player.global_transform, ahead * reach_m, bump):
		room = bump.get_travel().length()
	var was: Vector3 = turn
	var since: float = _combat.t_move - step          # `turn` is what was applied a tick ago
	var found: bool = false
	var back: Vector3 = ahead * short_m
	from = from.translated(-back)
	_body_met = false
	while not found:
		if lunging:       # once the body is met, the head must be ahead as PlayerCombat looks for it: neither lunge nor turn goes further
			turn = was.lerp(goal, _share(move, since, at))
		var to: Transform3D = rig.hit_frame_for(_combat._hit_pose_at(minf(at, end))).translated(ahead * gone - back)
		var blocked: Array[Object] = []
		var wall: WeaponSweep.SolidContact = rig.sweep.cast_solid(space, from, to, exclude, Layers.WORLD | Layers.DOOR, first, blocked)
		for c: WeaponSweep.Contact in rig.sweep.cast(space, from, to, exclude, Layers.HURTBOX, first):
			if c.zone == null or (wall != null and c.t > wall.t + 0.0001):
				continue
			if heads.has(c.zone):
				found = true
			if c.zone.receiver() == recv:
				_body_met = true
				lunging = false                   # a blow that lands stops the body
		if wall != null or at + step * 0.5 >= end:
			break
		if lunging:
			gone = minf(gone + _lunge_speed(at) * step, room)       # the body moves before the sweep of the tick, at the speed of the tick before
		from = to
		first = false
		at += step
	turn = was
	return found


## PlayerCombat.lunge_speed as it will be at `at`, without its wall check.
func _lunge_speed(at: float) -> float:
	var move: MoveDef = _combat.move
	var length: float = _combat.profile.lunge_for(_combat._move_idx)
	var span: float = move.active_s + move.recover_s * PlayerCombat.LUNGE_RECOVER_FRAC
	var e: float = at - move.windup_s
	if length <= 0.0 or e < 0.0 or e >= span:
		return 0.0
	return 2.0 * length / span * (1.0 - e / span)
