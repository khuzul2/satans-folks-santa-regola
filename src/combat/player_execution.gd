class_name PlayerExecution
extends RefCounted
## Executions (game-design.md 4, 8.2, 8): during Ire, a staggered or downed adult enemy within reach can be executed. The
## player steps up, turns to the neck, raises the weapon and strikes; the receiver takes an EXECUTION hit (CombatRules kills)
## and its Dismemberment child is told how to cut by the weapon's class:
##   blade (slash)      -> decapitate
##   axe                -> dismember_limbs
##   club, hammer, fork -> crush: no sever, bone cue and a spray of blood
## Children are never a target (is_child() on the receiver, or an ActorDef with age_group CHILD), and nothing happens outside Ire.
##
## Receiver contract (what the AI actor offers, besides defender_state/apply_hit): is_staggered() and/or is_down() -> bool,
## optionally is_dead() -> bool and is_child() -> bool. The zones are HitZones on the hurtbox layer, as for blows.

signal started(target: Node, kind: StringName)
signal executed(target: Node, kind: StringName)

const ACTION: StringName = &"execute"
const PROMPT_KEY: StringName = &"PROMPT_EXECUTE"
const KIND_CRUSH: StringName = &"crush"
const DEED_EXECUTION_IRE: StringName = &"deed_execution_ire"

var player: Player
var wounds: PlayerWounds
var tuning: WoundTuning
var rules: CombatTuning
var candidate: Node
var target: Node
var kind: StringName = &""
var t: float = 0.0
var struck: bool = false
var count: int = 0
var prompt_on: bool = false
var _yaw0: float = 0.0
var _pitch0: float = 0.0
var _fwd: Vector3 = Vector3.FORWARD
var _idle: Transform3D = Transform3D.IDENTITY


func _init(owner_player: Player, w: PlayerWounds) -> void:
	player = owner_player
	wounds = w
	tuning = w.tuning
	rules = w.rules


# --- finding a target ------------------------------------------------------------------------------------------

## Whether a receiver may be executed now (Ire and weapon aside): adult, hurt enough, alive.
static func is_valid_victim(recv: Node) -> bool:
	if recv == null or not is_instance_valid(recv):
		return false
	if _is_child(recv):
		return false
	if recv.has_method(&"is_dead") and recv.call(&"is_dead") == true:
		return false
	var down: bool = recv.has_method(&"is_down") and recv.call(&"is_down") == true
	var staggered: bool = recv.has_method(&"is_staggered") and recv.call(&"is_staggered") == true
	return down or staggered


static func _is_child(recv: Node) -> bool:
	if recv.has_method(&"is_child") and recv.call(&"is_child") == true:
		return true
	var d: Dismemberment = recv.get_node_or_null("Dismemberment") as Dismemberment
	var def: ActorDef = null
	if d != null:
		def = d.actor_def
	if def == null:
		var raw: Object = recv.get(&"actor_def")
		def = raw as ActorDef
	return def != null and def.age_group == Enums.AgeGroup.CHILD


func can_execute() -> bool:
	return Soul.is_in_ire() and not wounds.dead and player.combat.drawn_weapon() != null


func scan() -> Node:
	if not can_execute():
		return null
	var cam: Camera3D = player.camera
	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = tuning.execute_reach_m
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 1.0)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var best: Node = null
	var best_d: float = INF
	var cos_limit: float = cos(deg_to_rad(tuning.execute_cone_deg))
	var seen: Dictionary[int, bool] = {}
	for hit_dict: Dictionary in player.get_world_3d().direct_space_state.intersect_shape(q, 24):
		var collider: Object = hit_dict["collider"]
		var zone: HitZone = collider as HitZone
		if zone == null:
			continue
		var recv: Node = zone.receiver()
		if recv == null or recv == player or seen.has(recv.get_instance_id()):
			continue
		seen[recv.get_instance_id()] = true
		var n3: Node3D = recv as Node3D
		if n3 == null or not is_valid_victim(recv):
			continue
		var to: Vector3 = n3.global_position - player.global_position
		to.y = 0.0
		var dist: float = to.length()
		if dist > tuning.execute_reach_m:
			continue
		if dist > 0.05 and fwd.dot(to / dist) < cos_limit:
			continue
		if not _clear_line(n3):
			continue
		if dist < best_d:
			best_d = dist
			best = recv
	return best


func _clear_line(n3: Node3D) -> bool:
	var from: Vector3 = player.camera.global_position
	var to: Vector3 = n3.global_position + Vector3.UP * tuning.execute_target_height_m * 0.8
	var rq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DOOR, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(rq).is_empty()


## Once per physics frame outside the execution: keeps `candidate` and the prompt (Bus.focus_changed with PROMPT_KEY).
func tick() -> void:
	var found: Node = null
	if player.state_id != PlayerFsm.Id.EXECUTE:
		found = scan()
	candidate = found
	var want: bool = found != null
	if want != prompt_on:
		prompt_on = want
		Bus.focus_changed.emit(PROMPT_KEY if want else &"")


## True when a press of the execute action may start one now.
func can_start() -> bool:
	return candidate != null and can_execute()


# --- the sequence ----------------------------------------------------------------------------------------------

## The cut for the weapon in hand.
func kind_for(w: WeaponDef) -> StringName:
	if w == null:
		return KIND_CRUSH
	if tuning.execute_axe_ids.has(w.id):
		return DismemberRules.EXECUTE_LIMBS
	if (w.tags & Enums.TAG_SLASH) != 0 and (w.tags & Enums.TAG_BLUNT) == 0:
		return DismemberRules.EXECUTE_DECAPITATE
	return KIND_CRUSH


## Called when the EXECUTE state is entered. With no valid target the state ends at once.
func begin() -> bool:
	target = null
	struck = false
	t = 0.0
	var pick: Node = candidate if candidate != null else scan()
	if pick == null or not can_execute():
		return false
	target = pick
	kind = kind_for(player.combat.weapon)
	_yaw0 = player.rotation.y
	_pitch0 = player.head.rotation.x
	_idle = player.combat.idle_pose(player.combat.weapon)
	player.combat.begin_scripted_pose()
	player.combat.cancel()
	player.set_sprinting(false)
	count += 1
	started.emit(target, kind)
	player.combat.kick.impulse(Vector3(2.5, 0.0, 0.0), 1.0)
	Audio.play_cue(CombatCues.swing(player.combat.weapon, true), player.global_position)
	return true


func _target_node() -> Node3D:
	return target as Node3D


## One physics tick of the sequence. Returns the next FSM state or NO_CHANGE.
func step(delta: float) -> int:
	var n3: Node3D = _target_node()
	if n3 == null or not is_instance_valid(n3):
		finish()
		return PlayerFsm.Id.FREE
	t += delta
	_move_and_look(n3, delta)
	_pose_weapon()
	if not struck and t >= tuning.execute_strike_s:
		struck = true
		_strike(n3)
	if t >= tuning.execute_total_s:
		finish()
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


func _move_and_look(n3: Node3D, delta: float) -> void:
	var head_point: Vector3 = n3.global_position + Vector3.UP * tuning.execute_target_height_m
	var from: Vector3 = player.global_position
	var flat: Vector3 = Vector3(head_point.x - from.x, 0.0, head_point.z - from.z)
	var dist: float = flat.length()
	var k: float = smoothstep(0.0, 1.0, clampf(t / tuning.execute_turn_s, 0.0, 1.0))
	if dist > 0.05:
		var want_yaw: float = atan2(-flat.x, -flat.z)
		var pitch: float = atan2(head_point.y - player.camera.global_position.y, maxf(dist, 0.3)) - deg_to_rad(8.0)
		player.set_look(lerp_angle(_yaw0, want_yaw, k), lerpf(_pitch0, pitch, k))
	var wish: Vector3 = Vector3.ZERO
	if dist > tuning.execute_stand_m + 0.04 and not struck:
		wish = flat.normalized() * minf(3.0, (dist - tuning.execute_stand_m) / maxf(delta, 0.001))
	player.accelerate_to(wish, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)


func _pose_weapon() -> void:
	var raise: Transform3D = Transform3D(
			Basis(Vector3.RIGHT, deg_to_rad(tuning.execute_raise_pitch_deg)) * Basis(Vector3.BACK, deg_to_rad(tuning.execute_raise_roll_deg)),
			Vector3(tuning.execute_raise_side_m, tuning.execute_raise_lift_m, 0.04))
	var strike: Transform3D = Transform3D(
			Basis(Vector3.RIGHT, deg_to_rad(tuning.execute_strike_pitch_deg)) * Basis(Vector3.BACK, deg_to_rad(tuning.execute_strike_roll_deg)),
			Vector3(tuning.execute_strike_side_m, -0.1, -0.22))
	var strike_end: float = tuning.execute_strike_s + 0.1
	var tf: Transform3D
	if t < tuning.execute_strike_s:
		var k: float = clampf(t / tuning.execute_strike_s, 0.0, 1.0)
		tf = _idle.interpolate_with(_idle * raise, smoothstep(0.0, 1.0, k))
		# the weapon dips back first, then rises: a cut is wound up, not lifted
		tf.origin += _idle.basis * Vector3(0.0, 0.0, tuning.execute_wind_back_m * sin(k * PI))
	elif t < strike_end:
		var d: float = clampf((t - tuning.execute_strike_s) / 0.1, 0.0, 1.0)
		tf = (_idle * raise).interpolate_with(_idle * strike, d * d)         # the cut accelerates into the blow
	else:
		var back: float = clampf((t - strike_end) / maxf(tuning.execute_total_s - strike_end, 0.05), 0.0, 1.0)
		tf = (_idle * strike).interpolate_with(_idle, smoothstep(0.0, 1.0, back))
	player.combat.set_scripted_pose(tf)


func _strike(n3: Node3D) -> void:
	var w: WeaponDef = player.combat.weapon
	var neck: Vector3 = n3.global_position + Vector3.UP * tuning.execute_target_height_m
	_fwd = (neck - player.camera.global_position)
	_fwd.y = 0.0
	_fwd = _fwd.normalized()
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.EXECUTION
	var in_ire: bool = Soul.is_in_ire()                 # Ire may have ended between the start and the strike
	info.is_ire = in_ire
	info.damage = w.damage_heavy * Soul.modifier(&"melee_damage") / maxf(Soul.soul_tuning.ire_melee_mult, 0.001)
	info.armour_pierce = 1.0
	info.stagger = 100.0
	info.tags = w.tags
	info.part = Enums.BodyPart.HEAD if kind == DismemberRules.EXECUTE_DECAPITATE else Enums.BodyPart.TORSO
	info.point = neck
	info.direction = _fwd
	if target.has_method(&"defender_state") and target.has_method(&"apply_hit"):
		var state: DefenderState = target.call(&"defender_state")
		var result: HitResult = CombatRules.resolve(info, state, rules)
		target.call(&"apply_hit", info, result)
	player.blood_on.struck(target, PlayerBlood.kind_of(w.tags), true)
	var dism: Dismemberment = target.get_node_or_null("Dismemberment") as Dismemberment
	var severed: bool = false
	if kind != KIND_CRUSH and dism != null and in_ire:
		severed = dism.execute(kind, _fwd)
	if not severed:
		BloodFx.spawn_hit(neck, _fwd, tuning.execute_blood_severity, BloodFx.Kind.BLUNT)
		BloodFx.pool(n3.global_position, 0.5)
	player.combat.kick.impulse(Vector3(-5.5, 0.0, 1.8), 1.0)
	if not severed:                                     # a sever plays its own crack at the stump
		Audio.play_cue(CombatCues.hit(&"bone", w.tags), neck)
	Audio.combat_ping()
	Bus.noise_made.emit(neck, player.combat.feel.hit_noise_radius, &"player")
	if in_ire:                                          # the one deed combat books itself (architecture.md 5.2)
		var subject: StringName = &""
		var raw_id: Variant = target.get(&"actor_id")
		if raw_id is StringName:
			subject = raw_id
		Soul.commit_deed(DEED_EXECUTION_IRE, n3.global_position, 0, subject)
	executed.emit(target, kind)
	player.executed.emit(target, kind)


func finish() -> void:
	player.combat.end_scripted_pose()
	target = null
	t = 0.0
