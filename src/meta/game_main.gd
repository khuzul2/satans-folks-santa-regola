class_name GameMain
extends Node3D
## The game (scenes/main.tscn): a new game, the streamed slice world, the player on the south road at
## 18:30 facing north, the HUD, the pause menu and the opening director. The Clock is held with the
## reason `loading` until the ground around the player exists, so no time passes while it streams in.
## `Systems` is the slot for services that arrive later (weather, ...).

signal ready_to_play

const DEFAULT_SEED: int = 1
const SEED_ARG: String = "--seed="
const LOADING: StringName = &"loading"
const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const ENVIRONMENT_SCENE: String = "res://scenes/world/environment.tscn"
const SLEEP_SPOT_SCENE: String = "res://scenes/ui/sleep_spot.tscn"
## The arrival point on the south road (game-design.md 3, poi_arrival) and the inn.
const ARRIVAL_XZ: Vector2 = Vector2(0.0, 470.0)
const INN_XZ: Vector2 = Vector2(18.0, 92.0)
const LAND_FRAMES: int = 10
const REFERENCE_SIZE: Vector2i = Vector2i(1920, 1080)

@export var opening: OpeningDirector
@export var fade: FadeOverlay
@export var pause_menu: PauseMenu
@export var systems: Node

var world: Node3D
var streamer: WorldStreamer
var player: Player
var sleep_spot: SleepSpot
var _wake_marker: Marker3D
var is_ready_to_play: bool = false
var _field: HeightField


func _ready() -> void:
	_configure_window()
	Game.new_game(_seed_from_args())
	Settings.load_settings()
	PauseMenu.apply_volume()
	Clock.hold(LOADING, true)
	_field = HeightField.shared()
	_build_world()
	_build_player()
	_build_sleep_spot()
	_wire_opening()
	_begin.call_deferred()


## Ground height at (x, z); the streamed terrain follows the same height field.
func ground_y(x: float, z: float) -> float:
	return _field.height_at(x, z) if _field != null else 0.0


func _begin() -> void:
	if not streamer.is_settled():
		await streamer.settled
	player.process_mode = Node.PROCESS_MODE_INHERIT
	for i: int in range(LAND_FRAMES):
		await get_tree().physics_frame             # let the body land on the terrain
	await DreamWorld.prewarm(self)                 # the Dream's meshes and shaders, before the first minute is played
	Clock.hold(LOADING, false)
	player.input.capture_mouse(true)
	is_ready_to_play = true
	ready_to_play.emit()


func _build_world() -> void:
	var packed: PackedScene = load(TerrainConsts.SLICE_WORLD_PATH) as PackedScene
	world = packed.instantiate() as Node3D
	world.name = "World"
	add_child(world)
	streamer = _find_streamer()
	# One WorldEnvironment in the tree: if the slice brings none of the real controller, replace its plain one.
	if WorldEnvironmentController.current() == null:
		for child_name: String in ["WorldEnvironment", "Sun"]:
			var old: Node = world.get_node_or_null(child_name)
			if old != null:
				world.remove_child(old)
				old.free()
		var env: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
		env.name = "Environment"
		world.add_child(env)


func _find_streamer() -> WorldStreamer:
	var found: WorldStreamer = WorldStreamer.current()
	if found != null:
		return found
	return world.get_node("Streamer") as WorldStreamer


func _build_player() -> void:
	player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_DISABLED     # until the ground is there
	add_child(player)
	player.global_position = Vector3(ARRIVAL_XZ.x, ground_y(ARRIVAL_XZ.x, ARRIVAL_XZ.y) + 0.05, ARRIVAL_XZ.y)
	player.rotation.y = 0.0                              # -Z is north
	Game.state.player.position = player.global_position
	streamer.set_target(player)
	PauseMenu.apply_fov(get_tree())


## The bed of the inn (poi_inn, M1-09) is the opening bed; the temporary spot near the inn is the
## fallback for a world without that place.
func _build_sleep_spot() -> void:
	var inn: Node3D = _inn_place()
	if inn != null:
		var found: Array[Node] = inn.find_children("*", "SleepSpot", true, false)
		if not found.is_empty():
			sleep_spot = found[0] as SleepSpot
			_wake_marker = inn.get_node_or_null("WakePoint") as Marker3D
			return
	sleep_spot = (load(SLEEP_SPOT_SCENE) as PackedScene).instantiate() as SleepSpot
	sleep_spot.name = "SleepSpot"
	add_child(sleep_spot)
	sleep_spot.global_position = Vector3(INN_XZ.x, ground_y(INN_XZ.x, INN_XZ.y) + 1.0, INN_XZ.y)


func _inn_place() -> Node3D:
	var loader: PlaceLoader = PlaceLoader.current(get_tree())
	return loader.place(&"poi_inn") if loader != null else null


func _wire_opening() -> void:
	opening.player = player
	opening.fade = fade
	opening.host = self
	opening.wake_xz = INN_XZ + Vector2(-2.0, -4.0)
	opening.ground_y = ground_y
	if _wake_marker != null:
		var at: Vector3 = _wake_marker.global_position
		opening.wake_xz = Vector2(at.x, at.z)
		opening.wake_yaw = _wake_marker.global_rotation.y
		var terrain: Callable = ground_y
		var wake: Vector2 = opening.wake_xz
		opening.ground_y = func(x: float, z: float) -> float:
			return at.y if Vector2(x, z).is_equal_approx(wake) else terrain.call(x, z)
	var hud: CanvasLayer = get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		pause_menu.opened.connect(func() -> void: hud.visible = false)
		pause_menu.closed.connect(func() -> void: hud.visible = true)
	sleep_spot.slept.connect(_on_slept)
	opening.stage_changed.connect(_on_stage)


func _on_slept(_actor: Node) -> void:
	opening.begin_sleep()


func _on_stage(stage: OpeningDirector.Stage) -> void:
	if stage == OpeningDirector.Stage.DONE:
		sleep_spot.set_enabled(false)    # beds are furniture; the opening bed has done its work


func _seed_from_args() -> int:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(SEED_ARG) and a.substr(SEED_ARG.length()).is_valid_int():
			return a.substr(SEED_ARG.length()).to_int()
	return DEFAULT_SEED


func _configure_window() -> void:
	var w: Window = get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	w.content_scale_size = REFERENCE_SIZE
