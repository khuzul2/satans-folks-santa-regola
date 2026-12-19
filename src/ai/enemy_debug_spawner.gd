class_name EnemyDebugSpawner
extends Node3D
## Debug spawn keys for the combat arena (scenes/arenas/combat_arena_enemies.tscn). Shift+F1 dummy, Shift+F2 villager, Shift+F3 watchman,
## Shift+F4 wolf pack of three, Shift+F5 six mixed enemies, Shift+F6 clears, Shift+F7 starts a night ambush (M2-18) (plain F1 is the debug console). Enemies appear 8 m in front of the player. Debug only:
## it reads the keyboard itself (the game's one input reader is PlayerInput).

@export var arena: CombatArena
@export var distance_m: float = 8.0

var spawned: Array[CombatActor] = []


func _unhandled_key_input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo or not k.shift_pressed:
		return
	match k.keycode:
		KEY_F1:
			spawn_ahead(&"en_dummy")
		KEY_F2:
			spawn_ahead(&"en_villager")
		KEY_F3:
			spawn_ahead(&"en_watchman")
		KEY_F4:
			spawn_wolves(3)
		KEY_F5:
			spawn_mixed()
		KEY_F6:
			clear()
		KEY_F7:
			ambush()


func _player() -> Player:
	return arena.player if arena != null else null


func spawn_ahead(actor_id: StringName, side: float = 0.0) -> CombatActor:
	var p: Player = _player()
	if p == null:
		return null
	var fwd: Vector3 = -p.global_transform.basis.z
	var right: Vector3 = p.global_transform.basis.x
	var where: Vector3 = p.global_position + fwd * distance_m + right * side
	var a: CombatActor = EnemySpawner.spawn(arena, actor_id, where, actor_id != &"en_dummy", p.global_position)
	if a != null:
		spawned.append(a)
	return a


func spawn_wolves(count: int) -> void:
	var p: Player = _player()
	if p == null:
		return
	spawned.append_array(EnemySpawner.spawn_pack(arena, p.global_position, count, distance_m + 2.0, true))


func spawn_mixed() -> void:
	for id: StringName in [&"en_wolf", &"en_wolf", &"en_watchman", &"en_villager", &"en_villager", &"en_wolf"]:
		spawn_ahead(id, float(spawned.size() % 3 - 1) * 4.0)


## Shift+F7: the prototype night ambush (tell, then a wave from the dark edges of the yard).
func ambush() -> WaveDirector:
	var p: Player = _player()
	if p == null:
		return null
	return WaveDirector.start(arena, p)


func clear() -> void:
	for director: Node in arena.get_tree().get_nodes_in_group(WaveDirector.GROUP):
		for a: CombatActor in (director as WaveDirector).actors:
			if is_instance_valid(a):
				a.queue_free()
		director.queue_free()
	for a: CombatActor in spawned:
		if is_instance_valid(a):
			a.queue_free()
	spawned.clear()
