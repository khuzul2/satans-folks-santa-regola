class_name RunCurtain
extends Node
## A run has ended (GameMain): the player sees the fall, the picture goes black, the world is put to rest and the quiet
## screen offers the next evening. Driven frame by frame, so that it wins over any other fade still under way.

const FALL_S: float = 3.5
const FADE_S: float = 1.5
const HOLD_REASON: StringName = &"run_over"

var main: GameMain                       # set before it enters the tree
var screen: NextEveningScreen            # null until the picture is black
var _age_s: float = 0.0
var _from: float = -1.0


func _process(delta: float) -> void:
	if screen != null:
		return
	_age_s += delta
	if _age_s < FALL_S:
		return
	if _from < 0.0:
		_from = main.fade.alpha()
	var share: float = clampf((_age_s - FALL_S) / FADE_S, 0.0, 1.0)
	main.fade.set_alpha(lerpf(_from, 1.0, share))
	if share >= 1.0:
		_show_screen()


func _show_screen() -> void:
	Clock.hold(HOLD_REASON, true)        # the next evening follows the day of the end, however long the screen stands
	if main.world != null:
		main.world.process_mode = Node.PROCESS_MODE_DISABLED
	if main.player != null:
		main.player.process_mode = Node.PROCESS_MODE_DISABLED
	var hud: CanvasLayer = main.get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	screen = NextEveningScreen.new()
	screen.name = "NextEveningScreen"
	screen.next_chosen.connect(main.next_evening)
	screen.quit_chosen.connect(_quit)
	add_child(screen)


func _quit() -> void:
	Settings.save_settings()
	Saves.save_leaving()
	get_tree().quit()
