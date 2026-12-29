class_name VillageSlice
extends Node3D
## The real village as the game builds it (game_main.gd), without the opening, the menus and saving: the streamed slice world with its
## places, dressing and vegetation, the player, the VillageDirector and the VillageWatch. For tools/playtest/village_day, the film tool
## and the integration test of the village day.

const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const LAND_FRAMES: int = 10

var world: Node3D
var player: Player
var director: VillageDirector


## `hour` is set before anybody is made. `at` is the player's place on the ground, `yaw` its heading (0 = north).
static func build(parent: Node, hour: float, at: Vector2, yaw: float = 0.0) -> VillageSlice:
	var s: VillageSlice = VillageSlice.new()
	s.name = "VillageSlice"
	parent.add_child(s)
	Clock.set_hour(hour)
	s.world = (load(TerrainConsts.SLICE_WORLD_PATH) as PackedScene).instantiate() as Node3D
	s.world.name = "World"
	s.add_child(s.world)
	s.player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	s.player.name = "Player"
	s.player.process_mode = Node.PROCESS_MODE_DISABLED
	s.add_child(s.player)
	s.player.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.y) + 0.05, at.y)
	s.player.rotation.y = yaw
	Game.state.player.position = s.player.global_position
	var streamer: WorldStreamer = WorldStreamer.current()
	streamer.set_target(s.player)
	s.director = VillageDirector.make(s.world, s.player)
	VillageWatch.make(s.world)
	return s


## Waits for the ground.
func settle() -> void:
	var streamer: WorldStreamer = WorldStreamer.current()
	if streamer != null and not streamer.is_settled():
		await streamer.settled
	player.process_mode = Node.PROCESS_MODE_INHERIT
	for i: int in range(LAND_FRAMES):
		await get_tree().physics_frame


## How much longer than on a quiet machine a fixed piece of work takes now, never under 1: `RAYS` rays into the ground of the
## square, the kind of work that the village's animals do. A tick's limit times this is fair where tests share the machine.
class Pace:
	const RAYS: int = 60
	const QUIET_USEC: float = 300.0            # the middle one of many where the birds take 0.2 ms a tick (cloud, 2026-12-29)
	var _spent: PackedInt32Array = []


	func measure(space: PhysicsDirectSpaceState3D) -> void:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
		var y: float = HeightField.shared().height_at(0.0, 0.0)
		var t0: int = Time.get_ticks_usec()
		for i: int in range(RAYS):
			var x: float = float(i % 10) * 3.0 - 15.0
			var z: float = float(i / 10) * 5.0 - 15.0
			query.from = Vector3(x, y + 3.0, z)
			query.to = Vector3(x, y - 3.0, z)
			space.intersect_ray(query)
		_spent.append(Time.get_ticks_usec() - t0)


	func factor() -> float:
		var sorted: PackedInt32Array = _spent.duplicate()
		sorted.sort()
		return maxf(float(sorted[sorted.size() / 2]) / QUIET_USEC, 1.0)


func put_player(at: Vector2, yaw: float) -> void:
	player.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.y) + 0.05, at.y)
	player.rotation.y = yaw
