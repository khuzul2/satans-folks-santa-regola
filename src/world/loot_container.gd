class_name LootContainer
extends StaticBody3D
## A chest or cabinet. Contents live in Game.state.world.containers[container_id] ({item id: count});
## taking them calls Game.add_item. An optional lock works like a door's (key at once, or picking);
## once opened it stays unlocked through the run flag `container_unlocked_<id>`.
## One of the player's own (ChestRules.OWN) opens the two-sided page (ChestMenu) instead, holds only what was put in, and
## can always be opened.

@export var container_id: StringName = &""
## Items it holds the first time it is seen: {item id (String): count}.
@export var contents: Dictionary[String, int] = {}
@export var locked: bool = false
@export var key_id: StringName = &""
@export var strength: LockRules.Strength = LockRules.Strength.SIMPLE
@export var size: Vector3 = Vector3(0.9, 1.8, 0.6)
@export var tuning: InteractTuning
@export var interactable: Interactable
@export var body_shape: CollisionShape3D
@export var reach_shape: CollisionShape3D
@export var mesh: MeshInstance3D


func _ready() -> void:
	if tuning == null:
		tuning = load("res://content/rules/interact_tuning.tres") as InteractTuning
	collision_layer = Layers.WORLD
	collision_mask = 0
	_apply_size()
	if not is_own() and not Game.state.world.containers.has(container_id):
		var seeded: Dictionary = {}
		for k: String in contents:
			seeded[k] = contents[k]
		Game.state.world.containers[container_id] = seeded
	interactable.interacted.connect(_on_interacted)
	Bus.item_changed.connect(_on_item_changed)
	Soul.effect_started.connect(_on_effect)
	Soul.effect_ended.connect(_on_effect)
	_refresh()


func _exit_tree() -> void:
	if Bus.item_changed.is_connected(_on_item_changed):
		Bus.item_changed.disconnect(_on_item_changed)
	if Soul.effect_started.is_connected(_on_effect):
		Soul.effect_started.disconnect(_on_effect)
		Soul.effect_ended.disconnect(_on_effect)


func is_locked() -> bool:
	return locked and not Game.flag(_unlocked_flag())


func is_own() -> bool:
	return ChestRules.is_own(container_id)


func is_empty() -> bool:
	var things: Dictionary = Game.state.world.containers.get(container_id, {})
	return things.is_empty()


func _unlocked_flag() -> StringName:
	return StringName("container_unlocked_" + String(container_id))


func _apply_size() -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	body_shape.shape = box
	body_shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	var reach: BoxShape3D = BoxShape3D.new()
	reach.size = size + Vector3(0.3, 0.1, 0.3)
	reach_shape.shape = reach
	reach_shape.position = body_shape.position
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	var old: BoxMesh = mesh.mesh as BoxMesh
	if old != null:
		bm.material = old.material
	mesh.mesh = bm
	mesh.position = body_shape.position


func _on_interacted(_actor: Node) -> void:
	if is_locked():
		Game.set_flag(_unlocked_flag())   # key or finished pick; the contents come out right away
	if is_own():
		get_tree().call_group(ChestMenu.GROUP, &"open", container_id)
		_refresh()
		return
	var held: Dictionary = Game.state.world.containers[container_id]
	for k: String in held:
		var n: int = held[k]
		Game.add_item(StringName(k), n)
	Game.state.world.containers[container_id] = {}
	_refresh()


func _on_effect(effect_id: StringName) -> void:
	if effect_id == CedeRules.AVARICE_SURGE:
		_refresh()


func _on_item_changed(_id: StringName, _count: int) -> void:
	_refresh()


func _refresh() -> void:
	if is_own():
		LockSupport.configure(interactable, is_locked(), key_id, strength, tuning, &"PROMPT_OPEN_CHEST")
		return
	if is_empty():
		interactable.enabled = false
		return
	LockSupport.configure(interactable, is_locked(), key_id, strength, tuning, &"PROMPT_TAKE")
