class_name StateRead
extends PlayerStateBase
## The journal is open (game-design.md 14, M3-17): the world goes on. The player stands or walks slowly; no sprint, dodge or blow.
## The journal's or the map's key puts the book away, attack or block too and nothing else comes of that press. A blow, a fall or a
## talk drops it out of sight. JournalReader does the book and the hands.

var _wounds: int = 0
var _hit: bool = false


func can_enter() -> bool:
	var reader: JournalReader = JournalReader.current()
	return reader == null or reader.can_open()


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
	var reader: JournalReader = JournalReader.current()
	if reader != null:
		reader.open()


func exit(to_id: int) -> void:
	player.input.buffer.clear()
	if player.struck.is_connected(_on_struck):
		player.struck.disconnect(_on_struck)
		player.blocked.disconnect(_on_struck)
	var reader: JournalReader = JournalReader.current()
	if reader != null:
		reader.state_left(to_id)


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	_hit = true


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	var reader: JournalReader = JournalReader.current()
	if reader == null or not reader.is_out():
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	player.attack_wanted = false
	player.input.buffer.clear()                  # nothing pressed over the book is owed afterwards
	if cmd.is_pressed(InputActions.ATTACK) or cmd.is_pressed(InputActions.BLOCK):
		player.guard_spent = cmd.is_pressed(InputActions.BLOCK)
		reader.close()
	if _hit or Game.state.player.wound_points > _wounds or player.time_since_grounded > Journal.tuning().read_fall_s:
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE                 # exit() drops the book
	_wounds = Game.state.player.wound_points
	player.set_crouched(cmd.is_held(InputActions.CROUCH))
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	player.accelerate_to(wish.limit_length(1.0) * Journal.tuning().read_walk_mps, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	if cmd.is_pressed(InputActions.JOURNAL):
		reader.close()
	elif cmd.is_pressed(InputActions.MAP):
		reader.map_key()
	elif cmd.is_pressed(InputActions.JOURNAL_NEXT):
		reader.turn(1)
	elif cmd.is_pressed(InputActions.JOURNAL_PREV):
		reader.turn(-1)
	return PlayerFsm.NO_CHANGE
