class_name InputBuffer
extends RefCounted
## Remembers pressed actions for a short window so an early press still counts (game-design.md 8.1).

var window_s: float = 0.15
var _left: Dictionary[StringName, float] = {}


func _init(window: float = 0.15) -> void:
	window_s = window


func ingest(cmd: PlayerCommand, delta: float) -> void:
	for a: StringName in _left.keys():
		var t: float = _left[a] - delta
		if t <= 0.0:
			_left.erase(a)
		else:
			_left[a] = t
	for a: StringName in cmd.pressed:
		_left[a] = window_s


func has(action: StringName) -> bool:
	return _left.has(action)


## True once per press: takes the press out of the buffer.
func consume(action: StringName) -> bool:
	return _left.erase(action)


func clear() -> void:
	_left.clear()
