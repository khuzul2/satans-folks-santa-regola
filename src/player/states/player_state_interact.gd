class_name StateInteract
extends PlayerStateBase
## Both hands on a thing of one's own, in the world (game-design.md 9.1): the use of a potion, chosen on the character page.
## The weapon is out of sight for CraftTuning.use_s, walking is slow, and a blow stops it: then nothing is used up. With nothing
## to use it leaves for FREE on the first frame. What the hands do with it is UseGesture's.

var item: StringName = &""          # set by Player.begin_use
var elapsed_s: float = 0.0
var _struck: bool = false
var _gesture: UseGesture


func enter(_from_id: int) -> void:
	elapsed_s = 0.0
	_struck = false
	if item == &"":
		return
	player.set_sprinting(false)
	player.struck.connect(_on_struck)
	_gesture = UseGesture.begin(player, item, Craft.tuning().use_s)          # both hands are taken, as by the journal


func exit(to_id: int) -> void:
	if player.struck.is_connected(_on_struck):
		player.struck.disconnect(_on_struck)
	if is_instance_valid(_gesture):
		_gesture.end(HandsAside.at_once(player, to_id))
	_gesture = null
	item = &""


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	_struck = true


func physics_update(delta: float, cmd: PlayerCommand) -> int:
	if item == &"" or _struck or Soul.is_in_ire():
		player.idle_motion(delta)
		return PlayerFsm.Id.FREE
	var wish: Vector3 = player.global_transform.basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	wish.y = 0.0
	player.accelerate_to(wish.limit_length(1.0) * player.wounds.rules.bandage_walk_speed, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	elapsed_s += delta
	if elapsed_s >= Craft.tuning().use_s:
		Craft.use(item)
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE
