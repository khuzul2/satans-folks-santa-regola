class_name PlayerInteractor
extends Node
## Player-side component: a ray from the camera on layer 4 (walls and doors block it), the focus
## prompt on Bus.focus_changed, and press-versus-hold. Add it as a child of the Player node; it
## reads Player.last_command, so nothing here touches `Input`. Letting go, looking away, a hit
## (Bus.player_wounded) or interrupt() cancel a hold; the hold then starts over on a new press.

@export var player: Player
@export var tuning: InteractTuning

var _focus: Interactable = null
var _held: Interactable = null
var _elapsed: float = 0.0
var _last_prompt: StringName = &""
var _talked: bool = false     # a talk was on: the press that ended it opens nothing


func _ready() -> void:
	if player == null:
		player = get_parent() as Player
	if tuning == null:
		tuning = load("res://content/rules/interact_tuning.tres") as InteractTuning
	Bus.player_wounded.connect(_on_wounded)


func _exit_tree() -> void:
	if Bus.player_wounded.is_connected(_on_wounded):
		Bus.player_wounded.disconnect(_on_wounded)
	interrupt()


func focused() -> Interactable:
	return _focus


func is_holding() -> bool:
	return _held != null


## The thing being held on, or null; and for how long it has been held.
func held() -> Interactable:
	return _held if is_instance_valid(_held) else null


func held_s() -> float:
	return _elapsed


## Cancels a hold in progress (called on a hit).
func interrupt() -> void:
	if _held != null:
		var h: Interactable = _held
		_held = null
		_elapsed = 0.0
		if is_instance_valid(h):
			h.cancel_hold()


func _on_wounded(_points: int, _tier: Enums.WoundTier) -> void:
	interrupt()


func _physics_process(delta: float) -> void:
	if player == null or player.camera == null:
		return
	if player.state_id == PlayerFsm.Id.DIALOGUE or player.state_id == PlayerFsm.Id.CONFESS \
			or player.state_id == PlayerFsm.Id.READ:      # in the box the use key leaves, over the journal it turns a page
		_talked = true
		interrupt()
		_set_focus(null)
		return
	var cmd: PlayerCommand = player.last_command
	var target: Interactable = _look_target()
	_set_focus(target)
	if _held != null:
		var still: bool = is_instance_valid(_held) and target == _held and cmd.is_held(InputActions.INTERACT) \
				and _held.is_available(player)
		if not still:
			interrupt()
			return
		_elapsed += delta
		_held.tick_hold(_elapsed)
		if _elapsed + 0.0001 >= _held.hold_time:
			var done: Interactable = _held
			_held = null
			_elapsed = 0.0
			done.complete_hold(player)
			_set_focus(_look_target())   # the prompt may have changed (open -> close)
		return
	if _talked:
		_talked = false
		return
	if cmd.is_pressed(InputActions.INTERACT) and target != null and target.is_available(player):
		if target.hold_time <= 0.0:
			target.trigger(player)
			_talked = player.state_id == PlayerFsm.Id.DIALOGUE
			_set_focus(_look_target())
		else:
			_held = target
			_elapsed = 0.0
			target.begin_hold(player)


func _look_target() -> Interactable:
	var from: Vector3 = player.camera.global_position
	var to: Vector3 = from - player.camera.global_basis.z * tuning.reach_m
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, to, Layers.INTERACT | Layers.WORLD | Layers.DOOR, [player.get_rid()])
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var collider: Object = hit["collider"]
	return collider as Interactable


func _set_focus(target: Interactable) -> void:
	_focus = target
	var prompt: StringName = &""
	if target != null and target.is_available(player):
		prompt = target.prompt_key
	if prompt != _last_prompt:
		_last_prompt = prompt
		Bus.focus_changed.emit(prompt)
