class_name StateRitual
extends PlayerStateBase
## At the circle (studio/craft/plan.md 1): choosing the house, then the chant. The hands are busy and the feet stay; the eyes
## are free, and turning from the candle too long breaks the circle. A blow that lands spoils the chant; temptation waits.
## RiteRun judges, RiteCircle shows it.

var run_toggle: bool = false            # the chant goes on until the key is pressed again
var _singing: bool = false
var _hit: bool = false
var _age_s: float = 0.0
var _yaw_from: float = 0.0
var _pitch_from: float = 0.0


func can_enter() -> bool:
	var circle: RiteCircle = RiteCircle.current()
	return circle != null and circle.busy()


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.attack_wanted = false
	player.input.buffer.clear()
	if player.combat.weapon != null:
		player.combat.put_away()
	_hit = false
	_age_s = 0.0
	_singing = true
	run_toggle = chant_toggles()
	_yaw_from = player.rotation.y
	_pitch_from = player.head.rotation.x
	Soul.set_check_blocked(RiteSite.CHECK, true)
	if not player.struck.is_connected(_on_struck):
		player.struck.connect(_on_struck)


func exit(_to_id: int) -> void:
	player.input.buffer.clear()
	if player.struck.is_connected(_on_struck):
		player.struck.disconnect(_on_struck)
	var circle: RiteCircle = RiteCircle.current()
	if circle != null:
		if circle.chanting:                     # thrown down: the blow has spoiled it
			circle.run.struck()
			circle.finish_chant()
		circle.menu.close()
	Soul.set_check_blocked(RiteSite.CHECK, false)


## The game's "hold or toggle" setting, once it has one.
static func chant_toggles() -> bool:
	var v: Variant = Settings.get(&"hold_toggle")
	return v == true


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	_hit = true


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	player.idle_motion(delta)
	player.attack_wanted = false
	player.input.buffer.clear()
	if player.combat.weapon != null:            # a weapon key pressed at the rite: the hands are not free for it
		player.combat.put_away()
	var circle: RiteCircle = RiteCircle.current()
	if circle == null or not circle.busy():
		return PlayerFsm.Id.FREE
	if circle.choosing:
		if _hit or cmd.is_pressed(InputActions.BLOCK):
			circle.menu.close()
			return PlayerFsm.Id.FREE
		return PlayerFsm.NO_CHANGE
	_age_s += delta
	if run_toggle:
		if cmd.is_pressed(InputActions.INTERACT):
			_singing = not _singing
	else:
		_singing = cmd.is_held(InputActions.INTERACT)
	if _hit:
		circle.run.struck()
	var event: RiteRun.Event = circle.run.tick(delta, _singing, cmd.is_pressed(InputActions.BLOCK), _turned_deg(circle))
	circle.show_chant(delta, _singing, event)
	if circle.run.outcome != RiteRun.Outcome.GOING:
		circle.finish_chant()
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


## How far the chanter looks from the candle; as the chant begins they are turned to it, and nothing counts.
func _turned_deg(circle: RiteCircle) -> float:
	var t: RiteTuning = Rites.tuning()
	var to: Vector3 = circle.candle_position() - player.global_position
	to.y = 0.0
	if _age_s <= t.turn_in_s:
		var k: float = smoothstep(0.0, 1.0, _age_s / maxf(t.turn_in_s, 0.01))
		var yaw: float = atan2(-to.x, -to.z) if to.length() > 0.2 else _yaw_from
		player.set_look(lerp_angle(_yaw_from, yaw, k), lerpf(_pitch_from, deg_to_rad(t.turn_in_pitch_deg), k))
		return 0.0
	if to.length() < 0.2:
		return 0.0
	var view: Vector3 = -player.global_transform.basis.z
	view.y = 0.0
	return rad_to_deg(view.angle_to(to))
