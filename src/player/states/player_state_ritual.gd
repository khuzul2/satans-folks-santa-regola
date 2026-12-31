class_name StateRitual
extends PlayerStateBase
## The hands are at the first rite (studio/craft/plan.md 1): digging, scratching, laying the things down, choosing the house, then the chant. RiteWork has the
## body and the hands meanwhile, HandsAside weapon and light. At the chant the feet stay and the eyes are free: turning from the candle too long breaks the
## circle, a blow that lands spoils it, temptation waits. RiteRun judges, RiteCircle shows it.

const MOVED: float = 0.3                # of the stick: he wants to go

var run_toggle: bool = false            # the chant goes on until the key is pressed again
var _singing: bool = false
var _released: bool = false             # hold or toggle: the press that began the chant has been let go
var _hit: bool = false
var _age_s: float = 0.0
var _aside: HandsAside = HandsAside.new()      # while the house is chosen


func can_enter() -> bool:
	var circle: RiteCircle = RiteCircle.current()
	return RiteWork.current() != null or (circle != null and circle.busy())


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.attack_wanted = false
	player.bandage_wanted = false
	player.input.buffer.clear()
	_hit = false
	_age_s = 0.0
	_singing = true
	_released = false
	run_toggle = Settings.hold_toggle
	var circle: RiteCircle = RiteCircle.current()
	if circle != null and circle.choosing:
		_aside.take(player, false)
	Soul.set_check_blocked(RiteSite.CHECK, true)
	if not player.struck.is_connected(_on_struck):
		player.struck.connect(_on_struck)


func exit(to_id: int) -> void:
	player.input.buffer.clear()
	if player.struck.is_connected(_on_struck):
		player.struck.disconnect(_on_struck)
	var circle: RiteCircle = RiteCircle.current()
	if circle != null:
		if circle.chanting:                     # thrown down: the blow has spoiled it
			circle.run.struck()
			circle.finish_chant()
		circle.menu.close()
	var interactor: PlayerInteractor = player.get_node_or_null(^"PlayerInteractor") as PlayerInteractor
	if interactor != null:
		interactor.interrupt()                  # what was held on to is let go
	_aside.give_back(not HandsAside.at_once(player, to_id))
	var work: RiteWork = RiteWork.current()
	if work != null:
		work.leave(HandsAside.at_once(player, to_id))
	Soul.set_check_blocked(RiteSite.CHECK, false)


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	_hit = true


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	player.attack_wanted = false
	player.input.buffer.clear()
	var circle: RiteCircle = RiteCircle.current()
	var work: RiteWork = RiteWork.current()
	if circle != null and circle.chanting:
		return _chant(delta, cmd, circle, work)
	if work != null and work.kind != RiteWork.Kind.CHANT:
		if _hit or work.over or work.is_far() or (work.may_leave() and _wants_out(cmd)):
			player.idle_motion(delta)
			return PlayerFsm.Id.FREE
		work.steer(delta)
		return PlayerFsm.NO_CHANGE
	player.idle_motion(delta)
	if circle == null or not circle.choosing:
		return PlayerFsm.Id.FREE
	if _hit or cmd.is_pressed(InputActions.BLOCK):
		circle.menu.close()
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


func _wants_out(cmd: PlayerCommand) -> bool:
	return cmd.move.length() > MOVED or cmd.is_pressed(InputActions.ATTACK) or cmd.is_pressed(InputActions.BLOCK) or cmd.is_pressed(InputActions.DODGE)


func _chant(delta: float, cmd: PlayerCommand, circle: RiteCircle, work: RiteWork) -> int:
	_age_s += delta
	if work != null:
		work.steer(delta, _age_s <= Rites.tuning().turn_in_s)       # turned to the candle as the chant begins, then his eyes are his own
	else:
		player.idle_motion(delta)
	if run_toggle:
		if not cmd.is_held(InputActions.INTERACT):
			_released = true
		if _released and cmd.is_pressed(InputActions.INTERACT):
			_singing = not _singing
	else:
		_singing = cmd.is_held(InputActions.INTERACT)
	if _hit:
		circle.run.struck()
	var event: RiteRun.Event = circle.run.tick(delta, _singing, cmd.is_pressed(InputActions.BLOCK), _turned_deg(circle))
	if work != null and cmd.is_pressed(InputActions.BLOCK):
		work.cup = true
	circle.show_chant(delta, _singing, event)
	if circle.run.outcome != RiteRun.Outcome.GOING:
		circle.finish_chant()
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


## How far the chanter looks from the candle; as the chant begins they are turned to it, and nothing counts.
func _turned_deg(circle: RiteCircle) -> float:
	var to: Vector3 = circle.candle_position() - player.global_position
	to.y = 0.0
	if _age_s <= Rites.tuning().turn_in_s or to.length() < 0.2:
		return 0.0
	var view: Vector3 = -player.global_transform.basis.z
	view.y = 0.0
	return rad_to_deg(view.angle_to(to))
