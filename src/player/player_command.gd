class_name PlayerCommand
extends RefCounted
## One physics frame of player intent. Produced by PlayerInput (real input) or built by tests.

var move: Vector2 = Vector2.ZERO          # x: right, y: forward; length <= 1
var look: Vector2 = Vector2.ZERO          # x: yaw delta (rad, positive turns left), y: pitch delta (rad, positive looks up)
var pressed: Dictionary[StringName, bool] = {}
var held: Dictionary[StringName, bool] = {}
var released: Dictionary[StringName, bool] = {}
var slot: int = 0                         # a number key pressed this frame (1-based), 0 = none
var cycle: int = 0                        # mouse wheel: +1 next weapon, -1 previous
var nav: int = 0                          # pad d-pad up (-1) or down (+1) this frame: moves through a list
var from_pad: bool = false                # a d-pad press this frame: its quick action is not a number key


func is_pressed(action: StringName) -> bool:
	return pressed.has(action)


func is_held(action: StringName) -> bool:
	return held.has(action)


func is_released(action: StringName) -> bool:
	return released.has(action)


## Convenience for tests: held actions persist, `pressed_now` fire once.
static func make(move_vec: Vector2 = Vector2.ZERO, held_actions: Array[StringName] = [], pressed_now: Array[StringName] = []) -> PlayerCommand:
	var c: PlayerCommand = PlayerCommand.new()
	c.move = move_vec
	for a: StringName in held_actions:
		c.held[a] = true
	for a: StringName in pressed_now:
		c.pressed[a] = true
		c.held[a] = true
	return c


## The command that continues this one on the next frame: holds stay, edges and look are gone.
func carried() -> PlayerCommand:
	var c: PlayerCommand = PlayerCommand.new()
	c.move = move
	c.held = held.duplicate()
	return c
