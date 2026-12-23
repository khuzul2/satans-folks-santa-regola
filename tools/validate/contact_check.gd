class_name ContactCheck
extends RefCounted
## P3-V: what the player sees of a blow that lands. A still villager stands dead ahead; for every move and direction of a melee weapon the blow is
## struck from the first of three distances that reaches him (half way, 0.75 m, the weapon's reach), and on the tick of contact or within TICKS
## ticks of it the DRAWN weapon (through the first-person projection) must lie over his hit zones on the screen. Pure geometry: it runs headless.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const TICKS: int = 2                     # how far from the tick of contact the drawn weapon may first (or last) be over the body
const HEALTH: float = 9999.0
const AIM_DROP_M: float = 0.45
const ASPECT: float = 16.0 / 9.0
const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const AXES: Dictionary[String, Vector2] = {"forward": Vector2(0.0, 0.0), "right": Vector2(1.0, 0.0), "left": Vector2(-1.0, 0.0), "back": Vector2(0.0, -1.0)}


class Contact:
	var id: String = ""                  # <move>:<direction>
	var dist: float = -1.0               # -1: no contact dead ahead
	var tick: int = -1                   # ticks since the blow started
	var t_move: float = 0.0
	var over: String = ""                # per tick from contact - TICKS to contact + TICKS: y the drawn weapon is over the body
	var zones: String = ""               # the hit zones on screen at contact, % of the screen from its left and top

	func passes() -> bool:
		return tick < 0 or over.contains("y")

	func line() -> String:
		if tick < 0:
			return "%-28s no contact dead ahead" % id
		return "%-28s %s  dist %.2f  contact tick %2d (t_move %.3f)  drawn over body around it %s  zones %s" % [id, "ok  " if passes() else "fail", dist, tick, t_move, over, zones]


var _root: Node
var _player: Player
var _tree: SceneTree


func _world() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	free_world()
	Game.new_game(91)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_player = arena.spawn()
	_player.global_position = Vector3(0.0, 0.05, 0.0)
	_player.set_look(0.0, 0.0)
	_player.feed(PlayerCommand.new())
	_player.set_lantern_lit(false)
	AttackCoordinator.of(_player).reset()
	await _frames(5)


func free_world() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	var coord: Node = _tree.get_first_node_in_group(AttackCoordinator.GROUP) if _tree != null else null
	if coord != null:
		coord.remove_from_group(AttackCoordinator.GROUP)
		coord.queue_free()


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _step(n: int) -> void:
	for i: int in range(n):
		_player.feed(PlayerCommand.new())
		_player._physics_process(DT)


## The camera-space direction through which the eye sees a camera-space point of the first-person weapon (shaders/inc/viewmodel.gdshaderinc).
func _seen(v: Vector3) -> Vector3:
	var vm: Vector4 = _player.combat.rig.viewmodel_params
	if vm.x <= 0.0:
		return v
	var f: float = maxf(tan(deg_to_rad(_player.camera.fov) * 0.5) / tan(deg_to_rad(vm.x) * 0.5), 1.0)
	return Vector3(v.x * f * vm.w, v.y * f * vm.w, v.z - vm.y * (f - 1.0))


## Screen place (0..1 from the left and top) of a camera-space point; off the screen or behind the eye: outside 0..1.
func _screen(v: Vector3) -> Vector2:
	if v.z > -_player.camera.near:
		return Vector2(-1.0, -1.0)
	var half: float = tan(deg_to_rad(_player.camera.fov) * 0.5)
	return Vector2(0.5 + v.x / (-v.z * half * ASPECT) * 0.5, 0.5 - v.y / (-v.z * half) * 0.5)


func _over_body(v: Vector3) -> bool:
	var at: Vector2 = _screen(v)
	if at.x < 0.0 or at.y < 0.0 or at.x > 1.0 or at.y > 1.0:
		return false
	var eye: Transform3D = _player.camera.global_transform
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye.origin, eye * (v.normalized() * 6.0), Layers.HURTBOX)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.hit_from_inside = true
	return not _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _weapon_over_body() -> bool:
	var rig: FpRig = _player.combat.rig
	var frame: Transform3D = _player.camera.global_transform.affine_inverse() * rig.weapon_frame()
	for p: Vector3 in rig.weapon_points():
		if _over_body(_seen(frame * p)):
			return true
	return false


func _zones_on_screen(v: Node) -> String:
	var out: String = ""
	var eye: Transform3D = _player.camera.global_transform.affine_inverse()
	for found: Node in v.find_children("*", "CollisionShape3D", true, false):
		var shape: CollisionShape3D = found as CollisionShape3D
		var area: Area3D = shape.get_parent() as Area3D
		if area == null or area.collision_layer & Layers.HURTBOX == 0 or shape.shape == null:
			continue
		var box: AABB = shape.shape.get_debug_mesh().get_aabb()
		var lo: Vector2 = Vector2(9.0, 9.0)
		var hi: Vector2 = Vector2(-9.0, -9.0)
		for i: int in range(8):
			var p: Vector2 = _screen(eye * (shape.global_transform * box.get_endpoint(i)))
			if p != Vector2(-1.0, -1.0):
				lo = lo.min(p)
				hi = hi.max(p)
		if lo.x <= hi.x:
			var zone: HitZone = area as HitZone
			out += " [%s x %.0f..%.0f y %.0f..%.0f]" % [Enums.BodyPart.keys()[zone.part] if zone != null else area.name, lo.x * 100.0, hi.x * 100.0, lo.y * 100.0, hi.y * 100.0]
	return out


func _blow(index: int, axis: Vector2, dist: float, into: Contact) -> void:
	var v: CombatActor = EnemySpawner.spawn(_root.get_child(0) as CombatArena, &"en_villager", Vector3(0.0, 0.05, -3.0), false, _player.global_position)
	v.set_physics_process(false)
	v.health = HEALTH
	await _frames(3)
	var at: Vector3 = v.global_position
	_player.global_position = Vector3(at.x, 0.05, at.z + dist)
	_player.velocity = Vector3.ZERO
	_player.set_look(0.0, -atan2(_player.camera.global_position.y - (v.chest().y - AIM_DROP_M), maxf(dist, 0.5)))
	_player.combat.cancel()
	_step(45)
	_player.global_position = Vector3(at.x, 0.05, at.z + dist)
	_player.velocity = Vector3.ZERO
	_player.stamina.value = _player.tuning.stamina_max
	_player.stamina.winded_left = 0.0
	_player.request_state(PlayerFsm.Id.ATTACK)
	_player.combat._start_move(index, axis)
	var over: Array[bool] = []
	var tick: int = 0
	while _player.combat.is_busy() and tick < 300:
		_step(1)
		tick += 1
		over.append(_weapon_over_body())
		if into.tick < 0 and v.health < HEALTH:
			into.tick = tick
			into.dist = dist
			into.t_move = _player.combat.t_move
			into.zones = _zones_on_screen(v)
	if into.tick >= 0:
		for k: int in range(into.tick - TICKS, into.tick + TICKS + 1):
			into.over += "-" if k < 1 or k > over.size() else ("y" if over[k - 1] else "n")
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	await _frames(2)


## Every move and direction of weapon `name` (a key of WEAPONS).
func weapon(name: String) -> Array[Contact]:
	await _world()
	_player.combat.equip_slot(WEAPONS[name])
	await _frames(30)
	_player.set_physics_process(false)
	_player.combat.rig.interpolate_bones = false
	_step(45)
	var out: Array[Contact] = []
	var reach: float = _player.combat.strike_reach()
	var moves: Array[StringName] = _player.combat.weapon.move_ids
	for index: int in range(moves.size()):
		for direction: String in AXES:
			var got: Contact = Contact.new()
			got.id = "%s:%s" % [moves[index], direction]
			for dist: float in [(0.75 + reach) * 0.5, 0.75, reach]:
				await _blow(index, AXES[direction], dist, got)
				if got.tick >= 0:
					break
			out.append(got)
	free_world()
	return out
