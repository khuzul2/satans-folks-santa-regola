class_name StrawBrain
extends FodderBrain
## A straw man of the wave of the Straw Men (game-design.md 8.8). It walks and strikes like the rest of the fodder, but only while nobody looks at it:
## inside the player's view (and in sight, and near) it stands still where it is, mid-step, and its animation stops. A held flame at a touch
## ends it (a straw man burns). Out of sight it rustles now and then, so that the player hears what they do not see.

var seen: bool = false
var frozen_total_s: float = 0.0      # for tests: how long it stood frozen
var burned_by_flame: bool = false
var _tuning: AmbushTuning
var _rustle_left_s: float = 0.0
var _was_frozen: bool = false

const FREEZE_STATES: Array[int] = [Brain.S.IDLE, Brain.S.ALERT, Brain.S.APPROACH, Brain.S.CIRCLE, Brain.S.WINDUP]


func setup(a: CombatActor) -> void:
	super.setup(a)
	_tuning = AmbushTuning.load_default()
	_rustle_left_s = _rng.randf() * _tuning.straw_rustle_every_s


func tick(delta: float) -> void:
	if state == S.DEAD:
		super.tick(delta)
		return
	if _touched_by_flame():
		burned_by_flame = true
		actor.apply_fire(9999.0, 1.0)
		return
	seen = _is_seen()
	if seen and FREEZE_STATES.has(int(state)):
		if state == S.WINDUP:
			_release_token()                 # a blow half drawn is dropped when the eye falls on it
			attack = null
			_enter(S.APPROACH)
		_freeze(delta)
		return
	if _was_frozen:
		_was_frozen = false
		actor.play_locomotion()
	if not seen and actor.horizontal_speed() > 0.3:
		_rustle_left_s -= delta
		if _rustle_left_s <= 0.0:
			_rustle_left_s = _tuning.straw_rustle_every_s * (0.7 + 0.6 * _rng.randf())
			Audio.play_cue(&"ambush_rustle", actor.global_position + Vector3.UP)
	super.tick(delta)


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
	return flame != Vector3.INF and flame.distance_to(actor.global_position + Vector3.UP * 1.0) <= arch.fire_touch_m + 0.5
