class_name StateBrew
extends PlayerStateBase
## At the bench (game-design.md 9.1): the player stands, the world goes on. BrewSession does the list, the hands, the eye and the
## brew; this state feeds it and ends it. A step back, the use key on the list, a blow, a fall, death or a talk leave it, and
## `exit` gives everything back whatever the way out.

var session: BrewSession
var _wounds: int = 0
var _hit: bool = false
var _bench: BrewBench


func can_enter() -> bool:
	if BrewBench.pending == null:
		return false
	var p: Player = player
	if p.wounds.dead or p.dreaming or p.boxed or p.is_mantling() or p.wounds.bandaging or Soul.is_in_ire():
		return false
	if p.combat.phase != PlayerCombat.Phase.NONE or p.combat.scripted_pose_on or (p.ranged != null and p.ranged.locks_switch()):
		return false
	return true


func enter(_from_id: int) -> void:
	player.set_sprinting(false)
	player.bandage_wanted = false
	player.attack_wanted = false
	player.input.buffer.clear()
	_wounds = Game.state.player.wound_points
	_hit = false
	if not player.struck.is_connected(_on_struck):
		player.struck.connect(_on_struck)
		player.blocked.connect(_on_struck)
	_bench = BrewBench.pending
	session = _bench.begin(player)


func exit(to_id: int) -> void:
	player.input.buffer.clear()
	if player.struck.is_connected(_on_struck):
		player.struck.disconnect(_on_struck)
		player.blocked.disconnect(_on_struck)
	if is_instance_valid(session):
		session.end(HandsAside.at_once(player, to_id))
	if is_instance_valid(_bench):
		_bench.left()


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	_hit = true


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	player.idle_motion(delta)
	player.attack_wanted = false
	player.input.buffer.clear()                  # nothing pressed over the bench is owed afterwards
	if not is_instance_valid(session) or _hit or Game.state.player.wound_points > _wounds \
			or player.time_since_grounded > Journal.tuning().read_fall_s \
			or player.global_position.distance_to(_bench.global_position) > session.view.far_m:
		return PlayerFsm.Id.FREE
	_wounds = Game.state.player.wound_points
	if not session.step(delta, cmd):
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE
