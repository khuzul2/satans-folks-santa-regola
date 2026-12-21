class_name StrawBrain
extends FodderBrain
## A straw man of the wave of the Straw Men (game-design.md 8.8). It walks and strikes like the rest of the fodder, but only while nobody looks at it:
## inside the player's view (and in sight, and near) it stands still where it is, mid-step, and its animation stops. A held flame at a touch
## sets it alight: it burns down in a few seconds and runs at the player while it does (P3-N). Out of sight it rustles now and then, so that the player hears what they do not see.

var seen: bool = false
var frozen_total_s: float = 0.0      # for tests: how long it stood frozen
var burned_by_flame: bool = false
var burning_left_s: float = 0.0          # P3-N: a flame at a touch sets it alight: it burns for straw_burn_s and runs at the holder meanwhile
var pounces: int = 0                  # P3-Q: times it sprang from stillness when the eye left it, for tests
var _tuning: AmbushTuning
var _rustle_left_s: float = 0.0
var _was_frozen: bool = false
var _held_run_s: float = 0.0          # how long it has been held without a break
var _pounce_left_s: float = 0.0
static var _last_pounce_s: float = -100.0   # physics time of the last pounce of any straw man
var _pounce_blow: bool = false       # the next blow is the one it sprang for: harder (the `pounce` attack)

const FREEZE_STATES: Array[int] = [Brain.S.IDLE, Brain.S.ALERT, Brain.S.APPROACH, Brain.S.CIRCLE, Brain.S.WINDUP]


func setup(a: CombatActor) -> void:
	super.setup(a)
	_tuning = AmbushTuning.load_default()
	_rustle_left_s = _rng.randf() * _tuning.straw_rustle_every_s


func tick(delta: float) -> void:
	if state == S.DEAD:
		super.tick(delta)
		return
	if burning_left_s <= 0.0 and not burned_by_flame and _touched_by_flame():
		burned_by_flame = true
		burning_left_s = _tuning.straw_burn_s                 # it does not drop: a burning body lashes out for a few seconds
		Audio.play_cue(&"ambush_rustle", actor.global_position + Vector3.UP)
	if burning_left_s > 0.0:
		burning_left_s -= delta
		actor.apply_fire(maxf(actor.actor_def.health, 1.0) / maxf(_tuning.straw_burn_s, 0.1) * 1.15, delta)
		if state == S.DEAD:
			return
	seen = _is_seen() and _dist() > _tuning.straw_free_m
	if burning_left_s > 0.0:
		seen = false                                         # the eye on it no longer holds it
	if seen and FREEZE_STATES.has(int(state)):
		if state == S.WINDUP:
			_release_token()                 # a blow half drawn is dropped when the eye falls on it
			attack = null
			_enter(S.APPROACH)
		_held_run_s += delta
		_freeze(delta)
		return
	if _was_frozen:
		_was_frozen = false
		actor.play_locomotion()
		var now_s: float = float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)
		if _held_run_s >= _tuning.straw_pounce_min_held_s and _dist() <= _tuning.straw_pounce_m and burning_left_s <= 0.0 \
				and (now_s - _last_pounce_s >= _tuning.straw_pounce_gap_s or now_s < _last_pounce_s):
			_last_pounce_s = now_s
			_pounce_left_s = _tuning.straw_pounce_s          # the eye left it: it springs from where it stood
			pounces += 1
			_pounce_blow = true
			if state == S.APPROACH:
				attack = null                              # chosen again: the pounce's own blow
			Audio.play_cue(&"ambush_rustle", actor.global_position + Vector3.UP)
	_held_run_s = 0.0
	if _pounce_left_s > 0.0:
		_pounce_left_s -= delta
		var t: Node3D = _target()
		if t != null and state != S.WINDUP and state != S.ACTIVE and state != S.RECOVER:
			actor.turn_toward(t.global_position, delta)
			if actor.distance_to_target() > actor.archetype.standoff_m:
				actor.lunge(actor.forward(), _tuning.straw_pounce_speed)
				if state == S.CIRCLE or state == S.IDLE or state == S.ALERT:
					_enter(S.APPROACH)
	if not seen and actor.horizontal_speed() > 0.3:
		_rustle_left_s -= delta
		if _rustle_left_s <= 0.0:
			_rustle_left_s = _tuning.straw_rustle_every_s * (0.7 + 0.6 * _rng.randf())
			Audio.play_cue(&"ambush_rustle", actor.global_position + Vector3.UP)
	super.tick(delta)


func _choose_attack(distance: float) -> AttackDef:
	if _pounce_blow:
		for a: AttackDef in arch.attacks:
			if a.id == &"pounce":
				return a
	return super._choose_attack(distance)


func _on_struck() -> void:
	if attack != null and attack.id == &"pounce":
		_pounce_blow = false


func _speed() -> float:
	if _pounce_left_s > 0.0:
		return _tuning.straw_pounce_speed
	return super._speed() * (_tuning.straw_burn_speed_mult if burning_left_s > 0.0 else 1.0)


func is_burning() -> bool:
	return burning_left_s > 0.0


func _freeze(delta: float) -> void:
	frozen_total_s += delta
	_was_frozen = true
	if actor.animator != null and actor.animator.speed != 0.0:
		var held: StringName = actor.animator.current
		if held == &"":
			held = actor.archetype.clips[&"idle"] if actor.archetype.clips.has(&"idle") else &"idle"     # P3-J: the logical "idle" is not a clip name since the own clip sets
		actor.animator.play(held, 0.0)


## Inside the view of the player (`straw_seen_half_deg` off the line of sight), in range, with no wall between.
func _is_seen() -> bool:
	var p: Player = _target() as Player
	if p == null or p.camera == null or not p.camera.is_inside_tree():
		return false
	var at: Vector3 = actor.global_position + Vector3.UP * 1.0
	var eye: Vector3 = p.camera.global_position
	var to: Vector3 = at - eye
	if to.length() > arch.seen_range_m or to.length() < 0.01:
		return to.length() < 0.01
	var fwd: Vector3 = -p.camera.global_transform.basis.z
	if rad_to_deg(fwd.angle_to(to.normalized())) > _tuning.straw_seen_half_deg:
		return false
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, at, Layers.WORLD | Layers.DOOR)
	return actor.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _touched_by_flame() -> bool:
	var flame: Vector3 = AmbushLight.flame_position(_target() as Player)
	return flame != Vector3.INF and flame.distance_to(actor.global_position + Vector3.UP * 1.0) <= arch.fire_touch_m + _tuning.straw_flame_margin_m
