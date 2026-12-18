class_name Interactable
extends Area3D
## Component: makes its parent something the player can use (architecture.md 5.5: layer 4, group
## "interactable"). The PlayerInteractor decides press versus hold and drives these methods; the
## owner (door, container...) listens to `interacted` and keeps prompt_key / hold_time up to date.

signal started(actor: Node)
signal interacted(actor: Node)
signal progress(ratio: float)
signal cancelled()

## `tr` key shown while this is in focus.
@export var prompt_key: StringName = &""
## 0 = a press is enough; otherwise the button must be held this long (seconds).
@export var hold_time: float = 0.0
@export var enabled: bool = true

## Optional extra condition: func(actor: Node) -> bool. Kept deliberately simple.
var condition: Callable = Callable()
## While held, make this much noise every `hold_noise_interval` seconds (0 = silent).
var hold_noise_radius: float = 0.0
var hold_noise_interval: float = 1.0

var _holding: bool = false
var _next_noise: float = 0.0


func _init() -> void:
	collision_layer = Layers.INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true


func _ready() -> void:
	add_to_group(GroupNames.INTERACTABLE)


func is_available(actor: Node) -> bool:
	if not enabled:
		return false
	if condition.is_valid():
		var ok: Variant = condition.call(actor)
		return ok is bool and ok
	return true


func is_holding() -> bool:
	return _holding


## A press on something that needs no hold.
func trigger(actor: Node) -> void:
	interacted.emit(actor)


func begin_hold(actor: Node) -> void:
	_holding = true
	_next_noise = 0.0
	started.emit(actor)


## Called every physics frame while held; `elapsed` is seconds since begin_hold.
func tick_hold(elapsed: float) -> void:
	if hold_noise_radius > 0.0:
		while elapsed >= _next_noise:
			Bus.noise_made.emit(global_position, hold_noise_radius, &"player")
			_next_noise += maxf(hold_noise_interval, 0.1)
	if hold_time > 0.0:
		progress.emit(clampf(elapsed / hold_time, 0.0, 1.0))


func complete_hold(actor: Node) -> void:
	if not _holding:
		return
	_holding = false
	progress.emit(1.0)
	interacted.emit(actor)


## Letting go, looking away or a hit: the work starts over.
func cancel_hold() -> void:
	if not _holding:
		return
	_holding = false
	progress.emit(0.0)
	cancelled.emit()
