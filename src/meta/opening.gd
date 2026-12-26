class_name OpeningDirector
extends Node
## The opening of game-design.md 16, beats 1-3, as a small state machine:
## ARRIVAL (walk from 18:30) -> FALLING_ASLEEP (a bed was used: fade out) -> DREAM (clock held; the real
## scenes/world/poi/dream.tscn if it exists, else a placeholder) -> WAKING (day 1, 05:00, at the inn) -> DONE.
## Contract for the real Dream scene (M1-12): a Node with a signal `finished`; the director adds it to `host`,
## fades in over it, and frees it after `finished`.

signal stage_changed(stage: Stage)

enum Stage { ARRIVAL, FALLING_ASLEEP, DREAM, WAKING, DONE }

const GROUP: StringName = &"opening_director"
const DREAM_SCENE_PATH: String = "res://scenes/world/poi/dream.tscn"
const DREAM_PLACEHOLDER_PATH: String = "res://scenes/ui/dream_placeholder.tscn"
const HOLD_REASON: StringName = &"dream"

@export var fade_out_s: float = 1.6
@export var fade_in_s: float = 2.4

var stage: Stage = Stage.ARRIVAL
var fade: FadeOverlay
var player: Player
var host: Node
## Where the player wakes (x, z) and which way they look; y comes from `ground_y`.
var wake_xz: Vector2 = Vector2(16.0, 88.0)
var wake_yaw: float = 0.0
var ground_y: Callable = Callable()
var dream_node: Node = null          # the Dream scene or the placeholder while it is up
var used_placeholder: bool = false
var halted: bool = false             # the run has ended: nothing more of the opening happens
## Which Dream scene to try first; tests point it at a missing path to exercise the placeholder.
var dream_scene_path: String = DREAM_SCENE_PATH


func _enter_tree() -> void:
	add_to_group(GROUP)


## Called by the bed (SleepSpot.slept). Ignored outside ARRIVAL: beds are the only way to sleep, and the
## opening happens once.
func begin_sleep() -> void:
	if stage != Stage.ARRIVAL or halted:
		return
	_run()


func _run() -> void:
	_set_stage(Stage.FALLING_ASLEEP)
	player.feed(PlayerCommand.new())                  # no walking while the screen goes dark
	await fade.fade_to(1.0, fade_out_s)
	if halted:
		return
	Clock.hold(HOLD_REASON, true)
	_set_stage(Stage.DREAM)
	var lights: Array[DroppedLight] = player.off_hand.dropped.duplicate()
	await _play_dream()
	if halted:
		return
	Clock.hold(HOLD_REASON, false)
	Clock.wake_to_dawn()
	_place_player()
	player.off_hand.take_back(lights)                 # one dropped in the Dream would stay there
	_set_stage(Stage.WAKING)
	await fade.fade_to(0.0, fade_in_s)
	if halted:
		return
	player.scripted = false
	_set_stage(Stage.DONE)


func _play_dream() -> void:
	var real: bool = ResourceLoader.exists(dream_scene_path)
	var path: String = dream_scene_path if real else DREAM_PLACEHOLDER_PATH
	var node: Node = (load(path) as PackedScene).instantiate()
	if real and not node.has_signal(&"finished"):
		Log.error(&"meta", &"dream_scene_without_finished", {"path": path})
		node.free()
		real = false
		node = (load(DREAM_PLACEHOLDER_PATH) as PackedScene).instantiate()
	used_placeholder = not real
	dream_node = node
	host.add_child(node)
	if real:
		if node.has_method(&"enter"):
			node.call(&"enter", player)      # the Dream moves the player in and gives them the controls
		await fade.fade_to(0.0, fade_in_s)
	await Signal(node, &"finished")
	if real:
		player.feed(PlayerCommand.new())     # no walking while the screen goes dark again
		await fade.fade_to(1.0, fade_out_s)
	dream_node = null
	node.queue_free()


func _place_player() -> void:
	var y: float = 0.0
	if ground_y.is_valid():
		var v: Variant = ground_y.call(wake_xz.x, wake_xz.y)
		if v is float:
			y = v
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(wake_xz.x, y + 0.05, wake_xz.y)
	player.set_look(wake_yaw, 0.0)
	Game.state.player.position = player.global_position


func _set_stage(s: Stage) -> void:
	stage = s
	Log.info(&"meta", &"opening_stage", {"stage": int(s)})
	stage_changed.emit(s)
