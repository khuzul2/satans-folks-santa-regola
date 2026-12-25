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


func put_player(at: Vector2, yaw: float) -> void:
	player.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.y) + 0.05, at.y)
	player.rotation.y = yaw
