class_name Door
extends AnimatableBody3D
## A hinged door (origin at the hinge, the panel runs along local +X). Blocks movement and sight on
## layer 6, swings away from whoever opens it, and keeps its state in Game.state.world.doors under
## `door_id` (architecture.md 9). Locked doors open at once with the key or are picked (LockRules).
## Navigation: the door's navigation link and lock state are deferred to M3-06 (needs the navmesh
## of a finished building); until then NPC pathing treats a door like any wall opening.

@export var door_id: StringName = &""
## A door that starts locked (ignored once the id is in the saved state).
@export var locked: bool = false
@export var key_id: StringName = &""
@export var strength: LockRules.Strength = LockRules.Strength.SIMPLE
## A leaf that strikes against its frame: it swings to local -Z only, whoever opens it.
@export var one_way: bool = false
@export var tuning: InteractTuning
@export var interactable: Interactable

var open_deg: float = 0.0          # 0: the tuning's angle. Set wider where a leaf at right angles would stand across a way (M3-09)
var _angle: float = 0.0
var _target: float = 0.0
var _base_yaw: float = 0.0
var _blocked: bool = false
const BLOCKED_CUE: StringName = &"cue_door_heavy"
const BLOCK_MARGIN_M: float = 0.0
const GROUP: StringName = &"doors"


func _ready() -> void:
	add_to_group(GROUP)
	if tuning == null:
		tuning = load("res://content/rules/interact_tuning.tres") as InteractTuning
	collision_layer = Layers.DOOR
	collision_mask = 0
	sync_to_physics = true
	# Imported leaf models can carry their own static colliders; those would be teleported with the leaf
	# and shove a body standing in the swing. The door's own panel shape is the only collider.
	for n: Node in find_children("*", "CollisionObject3D", true, false):
		if n != interactable and not interactable.is_ancestor_of(n):
			(n as CollisionObject3D).collision_layer = 0
			(n as CollisionObject3D).collision_mask = 0
	_base_yaw = rotation.y
	if not String(door_id).begins_with("door_"):
		Log.error(&"world", &"bad_door_id", {"id": String(door_id)})
	if not Game.state.world.doors.has(door_id):
		Game.state.world.doors[door_id] = Enums.DoorState.LOCKED if locked else Enums.DoorState.CLOSED
	interactable.interacted.connect(_on_interacted)
	Bus.item_changed.connect(_on_item_changed)
	Settings.test_doors_changed.connect(_refresh)
	Soul.effect_started.connect(_on_effect)
	Soul.effect_ended.connect(_on_effect)
	Bus.ritual_finished.connect(_on_rite)
	Bus.day_started.connect(_on_day)
	_angle = _open_sign_angle() if state() == Enums.DoorState.OPEN else 0.0
	_target = _angle
	rotation.y = _base_yaw + _angle
	_refresh()


func _exit_tree() -> void:
	if Bus.item_changed.is_connected(_on_item_changed):
		Bus.item_changed.disconnect(_on_item_changed)
	if Settings.test_doors_changed.is_connected(_refresh):
		Settings.test_doors_changed.disconnect(_refresh)
	if Soul.effect_started.is_connected(_on_effect):
		Soul.effect_started.disconnect(_on_effect)
		Soul.effect_ended.disconnect(_on_effect)
	if Bus.ritual_finished.is_connected(_on_rite):
		Bus.ritual_finished.disconnect(_on_rite)
		Bus.day_started.disconnect(_on_day)


func state() -> Enums.DoorState:
	var v: int = Game.state.world.doors.get(door_id, Enums.DoorState.CLOSED)
	return v as Enums.DoorState


func is_open() -> bool:
	return state() == Enums.DoorState.OPEN


## True once the panel has stopped moving.
func is_settled() -> bool:
	return is_equal_approx(_angle, _target)


## Saves state and shows it at once (also used by tests to force a state).
func set_state(s: Enums.DoorState) -> void:
	Game.state.world.doors[door_id] = s
	if s == Enums.DoorState.OPEN:
		_target = _open_sign_angle()
	else:
		_target = 0.0
	_refresh()


func _open_sign_angle() -> float:
	return deg_to_rad(open_deg if open_deg > 0.0 else tuning.door_open_angle_deg)


func _physics_process(delta: float) -> void:
	if is_equal_approx(_angle, _target):
		return
	var next: float = move_toward(_angle, _target, deg_to_rad(tuning.door_swing_deg_per_s) * delta)
	# The leaf never carries or pushes a body: if the next pose would overlap one, it halts where it is
	# (and keeps trying every frame, so it finishes once the way is clear).
	if _swing_blocked(next - _angle):
		if not _blocked:
			_blocked = true
			Audio.play_at(BLOCKED_CUE, global_position)
		return
	_blocked = false
	_angle = next
	rotation.y = _base_yaw + _angle


## True when turning the leaf by `d_angle` about its hinge would overlap a body (player, NPC).
func _swing_blocked(d_angle: float) -> bool:
	if not is_inside_tree():
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var turned: Transform3D = global_transform
	turned.basis = global_transform.basis * Basis(Vector3.UP, d_angle)
	for c: Node in get_children():
		var cs: CollisionShape3D = c as CollisionShape3D
		if cs == null or cs.shape == null or cs.disabled:
			continue
		var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = turned * cs.transform
		q.collision_mask = Layers.BODY
		q.margin = BLOCK_MARGIN_M
		if not space.intersect_shape(q, 1).is_empty():
			return true
	return false


## Level direction from the hinge along the leaf, now or (`at_target`) where it is swinging to (M3-09: people keep out of its way).
func leaf_dir(at_target: bool = false) -> Vector3:
	var x: Vector3 = global_transform.basis.x.rotated(Vector3.UP, (_target - _angle) if at_target else 0.0)
	return Vector3(x.x, 0.0, x.z).normalized()


## True while the leaf is held by a body in its swing.
func is_blocked() -> bool:
	return _blocked


func _on_interacted(actor: Node) -> void:
	match state():
		Enums.DoorState.CLOSED:
			_open_away_from(actor)
		Enums.DoorState.OPEN:
			set_state(Enums.DoorState.CLOSED)
		Enums.DoorState.LOCKED:
			# Key or finished pick: unlocked for good, then opened.
			_open_away_from(actor)


func _open_away_from(actor: Node) -> void:
	var a: Node3D = actor as Node3D
	var side: float = 1.0
	if a != null and not one_way and to_local(a.global_position).z < 0.0:
		side = -1.0   # the actor is on the -Z side, so the panel swings toward +Z
	_target = side * _open_sign_angle()
	Game.state.world.doors[door_id] = Enums.DoorState.OPEN
	_refresh()


## Avarice starts or ends: what a lock asks of the hand changes with it.
func _on_effect(effect_id: StringName) -> void:
	if effect_id == CedeRules.AVARICE_SURGE:
		_refresh()


## The Candle of Small Hours makes the lock of its house a simple one until dawn.
func lock_strength() -> LockRules.Strength:
	return LockRules.Strength.SIMPLE if Rites.door_asleep(door_id) else strength


func _on_rite(_ritual_id: StringName, _success: bool) -> void:
	_refresh()


func _on_day(_day: int) -> void:
	_refresh()


func _on_item_changed(_id: StringName, _count: int) -> void:
	_refresh()


func _refresh() -> void:
	match state():
		Enums.DoorState.CLOSED:
			LockSupport.configure(interactable, false, key_id, lock_strength(), tuning, &"PROMPT_DOOR_OPEN")
		Enums.DoorState.OPEN:
			LockSupport.configure(interactable, false, key_id, lock_strength(), tuning, &"PROMPT_DOOR_CLOSE")
		Enums.DoorState.LOCKED:
			LockSupport.configure(interactable, not Settings.test_doors_unlocked, key_id, lock_strength(), tuning, &"PROMPT_DOOR_OPEN")
		Enums.DoorState.BROKEN:
			interactable.enabled = false
