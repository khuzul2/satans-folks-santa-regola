extends TestCase
## PM1-T1 bug repro: closing the inn room door from just inside the room. The swinging leaf (an
## AnimatableBody3D) sweeps the player through the doorway into the corridor, so the player ends up
## locked out of the room they just entered (captures/pm1-t1, run 2/3: moved 1.0 m, side flipped).
## Expected: the player stays on their side (game-design.md 3, "Doors open"; a door never moves the
## player through a wall). This test FAILS until the door stops at or slides along the player.

const WORLD: String = "res://scenes/world/slice_world_static.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const FLOOR_GROUND: float = 0.06
const FLOOR_UPPER: float = 3.0

var _tree: SceneTree
var _port: SubViewport
var _world: Node3D
var _inn: Node3D
var _p: Player


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_world = (load(WORLD) as PackedScene).instantiate() as Node3D
	_port.add_child(_world)
	await _frames(3)
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	if loader != null:
		_inn = loader.place(&"poi_inn")


func after_each() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_p = null
		_inn = null
		await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _spawn(local: Vector3) -> void:
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(_p)
	var has_interactor: bool = false
	for c: Node in _p.get_children():
		has_interactor = has_interactor or c is PlayerInteractor
	if not has_interactor:
		_p.add_child(PlayerInteractor.new())
	_p.global_position = _inn.to_global(local)
	_p.feed(PlayerCommand.new())
	await _frames(20)


func _walk_to_local(x: float, z: float, tol: float = 0.25) -> void:
	var target: Vector3 = _inn.to_global(Vector3(x, 0.0, z))
	_p.head.rotation.x = 0.0
	for i: int in range(1200):
		var dx: float = target.x - _p.global_position.x
		var dz: float = target.z - _p.global_position.z
		if Vector2(dx, dz).length() < tol:
			break
		_p.rotation.y = atan2(-dx, -dz)
		_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	_p.feed(PlayerCommand.new())
	await _frames(10)


func _aim_at_local(local: Vector3) -> void:
	var d: Vector3 = _inn.to_global(local) - _p.camera.global_position
	_p.rotation.y = atan2(-d.x, -d.z)
	_p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _open(door: Door, local_center: Vector3) -> void:
	_aim_at_local(local_center)
	await _frames(3)
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))
	await _frames(2)
	_p.feed(PlayerCommand.new())
	await _frames(50)
	assert_eq(door.state(), Enums.DoorState.OPEN, "%s opened" % door.name)


func test_closing_the_room_door_from_inside_keeps_the_player_in_the_room() -> void:
	await _spawn(Vector3(1.0, FLOOR_UPPER + 0.1, -7.0))
	var room: Door = _inn.get_node("Doors/RoomDoor") as Door
	await _walk_to_local(1.0, -6.8)
	await _open(room, Vector3(1.0, FLOOR_UPPER + 1.1, -6.0))
	await _walk_to_local(1.0, -5.2)
	var inside: Vector3 = _inn.to_local(_p.global_position)
	assert_true(inside.z > -6.0, "inside the room before closing %s" % inside)
	# Aim at the open leaf itself (its Interactable swings with it), as a player would.
	var leaf: Vector3 = room.global_position
	for c: Node in room.interactable.get_children():
		if c is CollisionShape3D:
			leaf = (c as CollisionShape3D).global_position
	_aim_at_local(_inn.to_local(leaf))
	await _frames(3)
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))
	await _frames(2)
	_p.feed(PlayerCommand.new())
	await _frames(90)
	assert_eq(room.state(), Enums.DoorState.CLOSED, "room door closed")
	var after: Vector3 = _inn.to_local(_p.global_position)
	assert_true(after.z > -6.0, "still inside the room after closing the door: before %s after %s" % [inside, after])
