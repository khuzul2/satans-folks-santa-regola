class_name AmbushStageRunner
extends RefCounted
## Runs a list of AmbushStage one after the other (P3-B). It knows nothing of what a stage does: for each stage it calls the
## handler registered for the stage's kind (`enter(stage)`, then `tick(stage, delta, progress)` every physics frame with progress
## 0..1, then `exit(stage)`). The WaveDirector owns two runners, one for the stages before the fight and one for those after it.

class Handler:
	extends RefCounted
	var enter: Callable
	var tick: Callable
	var exit: Callable

var stages: Array[AmbushStage] = []
var durations_s: Array[float] = []
var index: int = -1
var elapsed_s: float = 0.0
var finished: bool = true
var log_kinds: Array[StringName] = []          # kinds entered, in order (tests)

var _handlers: Dictionary[StringName, Handler]


func _init(p_handlers: Dictionary[StringName, Handler]) -> void:
	_handlers = p_handlers


## Starts `list` with the given real durations (one per stage).
func start(list: Array[AmbushStage], real_durations_s: Array[float]) -> void:
	stages = list
	durations_s = real_durations_s
	index = -1
	finished = stages.is_empty()
	log_kinds.clear()
	_advance()


func current() -> AmbushStage:
	return stages[index] if index >= 0 and index < stages.size() else null


func progress() -> float:
	if index < 0 or index >= stages.size():
		return 1.0
	return clampf(elapsed_s / maxf(durations_s[index], 0.001), 0.0, 1.0)


## The running stage ends at the next tick (a handler may call this from `enter` or `tick`).
func end_current() -> void:
	if index >= 0 and index < durations_s.size():
		elapsed_s = maxf(elapsed_s, durations_s[index])


## Advances by `delta`; true while a stage is still running.
func tick(delta: float) -> bool:
	if finished:
		return false
	elapsed_s += delta
	var s: AmbushStage = current()
	var h: Handler = _handler(s.kind)
	if h != null and h.tick.is_valid():
		h.tick.call(s, delta, progress())
	if elapsed_s >= durations_s[index]:
		_leave()
		_advance()
	return not finished


func _handler(kind: StringName) -> Handler:
	if _handlers.has(kind):
		return _handlers[kind]
	return null


func _leave() -> void:
	var s: AmbushStage = current()
	var h: Handler = _handler(s.kind)
	if h != null and h.exit.is_valid():
		h.exit.call(s)


func _advance() -> void:
	index += 1
	elapsed_s = 0.0
	if index >= stages.size():
		finished = true
		return
	var s: AmbushStage = stages[index]
	log_kinds.append(s.kind)
	var h: Handler = _handler(s.kind)
	if h != null and h.enter.is_valid():
		h.enter.call(s)
