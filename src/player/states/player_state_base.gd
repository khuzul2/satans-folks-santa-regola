class_name PlayerStateBase
extends RefCounted
## One state of the player machine. Subclasses override the hooks; the table is in PlayerFsm.

var player: Player


func _init(owner_player: Player) -> void:
	player = owner_player


## False refuses the transition even when the table allows it (stamina, floor...).
func can_enter() -> bool:
	return true


func enter(_from_id: int) -> void:
	pass


func exit(_to_id: int) -> void:
	pass


## Returns PlayerFsm.NO_CHANGE or the id of the next state. Called once per physics frame.
func physics_update(_delta: float, _cmd: PlayerCommand) -> int:
	return PlayerFsm.NO_CHANGE
