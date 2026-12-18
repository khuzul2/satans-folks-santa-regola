extends TestCase
## PM1-R2-D: the player walks in and out through every Door of the PM1 slice in the real world (terrain,
## building pads, thresholds, dressing). Regression for "trapped inside the house": the way out through
## the open door must always be walkable, and the open leaf must not sit in the walkable gap.

const MAIN: String = "res://scenes/main.tscn"
const SPEED_FRAMES: int = 900
const STALL_FRAMES: int = 90
const STALL_M: float = 0.15

var _tree: SceneTree
var _main: GameMain
var _port: SubViewport
var _p: Player
var _report: Array[String] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(3000):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	_p = _main.player


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		_p = null
		for i: int in range(3):
			await _tree.physics_frame


func _doors() -> Array[Door]:
	var out: Array[Door] = []
	for n: Node in _tree.root.find_children("*", "Door", true, false):
		if n is Door and _main.is_ancestor_of(n):
			out.append(n as Door)
	return out


func _centre(door: Door) -> Vector3:
	for c: Node in door.interactable.get_children():
		var cs: CollisionShape3D = c as CollisionShape3D
		if cs != null:
			return cs.global_position
	return door.global_position + Vector3(0.0, 1.1, 0.0)


## Y of the walkable floor at (x, z) at or below `from_y`.
func _floor_y(x: float, z: float, from_y: float) -> float:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(x, from_y, z), Vector3(x, from_y - 6.0, z), Layers.WORLD, [_p.get_rid()])
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return from_y - 1.0
	var at: Vector3 = hit["position"]
	return at.y


## Walks toward (x, z) in the XZ plane. True on arrival; false when progress stalls.
func _walk(x: float, z: float, tol: float) -> bool:
	var best: float = INF
	var since: int = 0
	for f: int in range(SPEED_FRAMES):
		var dx: float = x - _p.global_position.x
		var dz: float = z - _p.global_position.z
		var d: float = Vector2(dx, dz).length()
		if d < tol:
			_p.feed(PlayerCommand.new())
			return true
		if d < best - STALL_M:
			best = d
			since = 0
		else:
			since += 1
			if since > STALL_FRAMES:
				break
		_p.rotation.y = atan2(-dx, -dz)
		_p.head.rotation.x = 0.0
		_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	_p.feed(PlayerCommand.new())
	return false


func _press_interact() -> void:
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))
	await _tree.physics_frame
	_p.feed(PlayerCommand.new())
	for i: int in range(80):
		await _tree.physics_frame


func _aim(at: Vector3) -> void:
	var d: Vector3 = at - _p.camera.global_position
	_p.rotation.y = atan2(-d.x, -d.z)
	_p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i: int in range(3):
		await _tree.physics_frame


func _diag(n: Vector3) -> String:
	var out: String = ""
	for h: float in [0.0, 0.05, 0.1, 0.2, 0.35]:
		var k: KinematicCollision3D = KinematicCollision3D.new()
		var xf: Transform3D = _p.global_transform.translated(Vector3(0.0, h, 0.0))
		var hit: bool = _p.test_move(xf, n * 0.3, k)
		out += "\n  up %.2f: %s" % [h, "free" if not hit else "hit %s normal %s depth %.3f at %s" % [str(k.get_collider()), str(k.get_normal()), k.get_travel().length(), str(k.get_position())]]
	var xf0: Transform3D = _p.global_transform
	var up: Vector3 = Vector3.UP * 0.37
	var raised: Transform3D = xf0.translated(up)
	var ahead: Vector3 = n * 0.35
	out += "\n  floor=%s vel=%s" % [str(_p.is_on_floor()), str(_p.velocity)]
	out += "\n  up_free=%s ahead_free=%s" % [str(not _p.test_move(xf0, up)), str(not _p.test_move(raised, ahead))]
	var dk: KinematicCollision3D = KinematicCollision3D.new()
	var dh: bool = _p.test_move(raised.translated(ahead), -up, dk)
	out += "\n  down hit=%s normal=%s travel=%s collider=%s" % [str(dh), str(dk.get_normal()), str(dk.get_travel()), str(dk.get_collider())]
	var prof: String = ""
	for i: int in range(-4, 16):
		var pt: Vector3 = _p.global_position + n * (0.1 * float(i))
		var g: float = _floor_y(pt.x, pt.z, _p.global_position.y + 1.0)
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(pt.x, _p.global_position.y + 0.5, pt.z), Vector3(pt.x, _p.global_position.y + 4.0, pt.z), Layers.WORLD, [_p.get_rid()])
		var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
		var ceil_y: float = 99.0
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			ceil_y = hp.y - _p.global_position.y
		prof += " [%.1f:g%+.2f c%.2f]" % [0.1 * float(i), g - _p.global_position.y, ceil_y]
	return out + "\n  profile" + prof + "\n  n=" + str(n)


func _walk_door(door: Door) -> String:
	var c: Vector3 = _centre(door)
	var n: Vector3 = door.global_basis.z
	n.y = 0.0
	n = n.normalized()
	var parent3: Node3D = door.get_parent_node_3d()
	var owner3: Node3D = parent3.get_parent_node_3d() if parent3 != null else null
	if owner3 != null and n.dot(owner3.global_position - c) > 0.0:
		n = -n
	var tag: String = String(door.door_id)
	var from_y: float = c.y
	var out_pt: Vector3 = c + n * 2.0
	var out_y: float = maxf(_floor_y(out_pt.x, out_pt.z, from_y), c.y - 1.1)   # an upstairs door: its own floor
	_p.velocity = Vector3.ZERO
	_p.global_position = Vector3(out_pt.x, out_y + 0.05, out_pt.z)
	for i: int in range(30):
		await _tree.physics_frame
	var near: Vector3 = c + n * 1.5
	if not await _walk(near.x, near.z, 0.4):
		return "%s: cannot reach the door from outside at %s" % [tag, str(_p.global_position)]
	await _aim(c)
	if door.state() == Enums.DoorState.LOCKED:
		door.set_state(Enums.DoorState.CLOSED)   # picking is the lock tests' business
	if door.state() == Enums.DoorState.CLOSED:
		await _press_interact()
	if door.state() != Enums.DoorState.OPEN:
		return "%s: interact from outside does not open the door (state %d)" % [tag, int(door.state())]
	for i: int in range(60):
		await _tree.physics_frame
	var inside: Vector3 = c - n * 1.8
	if not await _walk(inside.x, inside.z, 0.4):
		return "%s: cannot walk in at %s" % [tag, str(_p.global_position)]
	var mid: Vector3 = c - n * 0.5
	if not await _walk(mid.x, mid.z, 0.3):
		return "%s: cannot walk back to the doorway at %s" % [tag, str(_p.global_position)]
	if not await _walk(near.x, near.z, 0.4):
		print("[DOORDIAG] ", tag, " ", _diag(n))
		return "%s: TRAPPED, cannot walk back out at %s (door at %s, floor %.2f)" % [tag, str(_p.global_position), str(c), _p.global_position.y]
	# From inside, interact on the leaf closes it, and it opens again: the way is never lost.
	return ""


func test_every_door_can_be_walked_in_and_out() -> void:
	var doors: Array[Door] = _doors()
	assert_true(doors.size() >= 20, "all PM1 doors found: %d" % doors.size())
	var bad: Array[String] = []
	for door: Door in doors:
		var why: String = await _walk_door(door)
		if why != "":
			bad.append(why)
			print("[DOORWALK] ", why)
	assert_true(bad.is_empty(), "doors that trap or block the player:\n" + "\n".join(bad))
