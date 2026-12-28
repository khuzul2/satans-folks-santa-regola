class_name Perception
extends RefCounted
## What one actor knows about the player (game-design.md 7, architecture.md 7). Sight is a cone with a range that
## depends on the light the player is in; hearing comes from Bus.noise_made. Both feed a suspicion value 0..100 through
## the pure DetectionRules (gain per second, decay, noise lift). Beasts smell the player within 18 m. Evaluated at
## 10 Hz by its actor. Nothing here reads the rendered image: the light level is asked from `light_sampler`.

const EVAL_DT: float = 0.1

## Replaceable: returns the 0..1 light level at a world position. The LightProbeSampler (M3-05) plugs in here.
static var light_sampler: Callable = Callable()

# M3-05, people who are not hostile only; all unset for enemies, which see as they always did.
var light_source: Callable = Callable()   # (position: Vector3) -> float, this observer's own light reading
var guilt_source: Callable = Callable()   # (target: Node3D) -> Vector3(guilt, zeal, cone in degrees); unset: guilt_high, 1, cone_deg
var quiet_noise_m: float = 0.0            # with no guilt, noises that carry less than this say nothing (footsteps, blows on wood)

var suspicion: float = 0.0
var last_known: Vector3 = Vector3.ZERO
var has_last_known: bool = false
var sees_target: bool = false
var distance: float = INF
var heard_at: Vector3 = Vector3.ZERO
var heard_recently_s: float = 999.0
var cone_deg: float = 110.0
var beast: bool = false

var _actor: Node3D
var _rules: DetectionTuning
var _acc: float = 0.0
var _noise: Array[Vector4] = []        # x,y,z of a noise and its radius, pending
var _eye: float = 1.6


func _init(actor: Node3D, rules: DetectionTuning, is_beast: bool, cone: float, eye_height: float) -> void:
	_actor = actor
	_rules = rules
	beast = is_beast
	cone_deg = cone
	_eye = eye_height
	Bus.noise_made.connect(_on_noise)


func detach() -> void:
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)


func _on_noise(position: Vector3, radius: float, source_id: StringName) -> void:
	if _actor == null or not is_instance_valid(_actor) or source_id == _actor.name:
		return
	if source_id != &"player":
		return
	_noise.append(Vector4(position.x, position.y, position.z, radius))


## Forces knowledge of the target (it hit me, an ally cried out).
func alert_to(position: Vector3) -> void:
	suspicion = _rules.suspicion_alerted
	last_known = position
	has_last_known = true


func is_alerted() -> bool:
	return suspicion >= _rules.suspicion_alerted


func state() -> Enums.Alert:
	return DetectionRules.alert_state(suspicion, _rules)


func tick(delta: float, target: Node3D) -> void:
	heard_recently_s += delta
	_acc += delta
	if _acc < EVAL_DT:
		return
	var dt: float = _acc
	_acc = 0.0
	_evaluate(dt, target)


func _evaluate(dt: float, target: Node3D) -> void:
	sees_target = false
	if target == null or not is_instance_valid(target):
		suspicion = DetectionRules.suspicion_after_decay(suspicion, dt, false, _rules)
		return
	var to: Vector3 = target.global_position - _actor.global_position
	distance = to.length()
	var stimulus: bool = false
	var night: bool = Clock.phase() == Enums.Phase.NIGHT or Clock.phase() == Enums.Phase.DUSK
	var carries: bool = target is Player and (target as Player).carries_lit_light()
	var light: float = DetectionRules.player_light(_sample_light(target), carries, _rules)
	var sight: float = DetectionRules.sight_range(night, light, carries, _rules)
	if beast:
		sight = maxf(sight, _rules.beast_smell_m)
	var guilt: float = _rules.guilt_high          # hostile or a beast
	var zeal: float = 1.0
	var cone: float = cone_deg
	if guilt_source.is_valid():
		var judged: Vector3 = guilt_source.call(target)
		guilt = judged.x
		zeal = judged.y
		cone = judged.z
	var flat: Vector3 = Vector3(to.x, 0.0, to.z)
	var in_cone: bool = false
	if flat.length() < 0.8:
		in_cone = true
	elif distance < sight:
		var fwd: Vector3 = -_actor.global_transform.basis.z
		in_cone = fwd.dot(flat.normalized()) >= cos(deg_to_rad(cone * 0.5))
	if beast and distance <= _rules.beast_smell_m:
		in_cone = true                                    # smell has no cone
	if in_cone and distance < sight and not (target is Player and (target as Player).boxed) and _line_clear(target):
		sees_target = true
		var stance: DetectionRules.Stance = DetectionRules.Stance.STAND
		if target is Player:
			var p: Player = target as Player
			if p.crouched:
				stance = DetectionRules.Stance.CROUCH
			elif p.sprinting:
				stance = DetectionRules.Stance.SPRINT
		var eff: float = DetectionRules.effective_light(light, distance, beast, _rules)
		var gain: float = DetectionRules.gain_per_s(distance, sight, eff, DetectionRules.stance_factor(stance, _rules), guilt, zeal, _rules)
		if gain > 0.0:
			suspicion = DetectionRules.suspicion_after_gain(suspicion, gain, dt, guilt, _rules)
			stimulus = true
		last_known = target.global_position
		has_last_known = true
	var pending: Array[Vector4] = _noise
	_noise = []
	for n: Vector4 in pending:
		if not DetectionRules.footsteps_alert(guilt, _rules) and n.w < quiet_noise_m:
			continue
		var at: Vector3 = Vector3(n.x, n.y, n.z)
		var d: float = at.distance_to(_actor.global_position)
		var walled: bool = not _line_clear_point(at)
		if DetectionRules.is_heard(d, n.w, walled, _rules):
			suspicion = DetectionRules.suspicion_after_noise(suspicion, _rules)
			heard_at = at
			heard_recently_s = 0.0
			last_known = at
			has_last_known = true
			stimulus = true
	if not stimulus:
		suspicion = DetectionRules.suspicion_after_decay(suspicion, dt, false, _rules)


func _sample_light(target: Node3D) -> float:
	if light_source.is_valid():
		var own: float = light_source.call(target.global_position)
		return own
	if light_sampler.is_valid():
		var v: float = light_sampler.call(target.global_position)
		return v
	# No sampler yet: the night is dark, moon and lamps are the sampler's business (M3-05).
	return 0.3 if (Clock.phase() == Enums.Phase.NIGHT) else 1.0


func _line_clear(target: Node3D) -> bool:
	return _line_clear_point(target.global_position + Vector3.UP * 1.1)


func _line_clear_point(point: Vector3) -> bool:
	var from: Vector3 = _actor.global_position + Vector3.UP * _eye
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, point + Vector3.UP * 0.0, Layers.WORLD | Layers.DOOR | Layers.SIGHT)
	var hit: Dictionary = _actor.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()
