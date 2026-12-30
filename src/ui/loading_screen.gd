class_name LoadingScreen
extends CanvasLayer
## Covers the valley while it is built (GameMain): the title, one line and a bar, then a fade into the game. The title stands
## where the boot splash has it (assets/ui/boot_splash.png), so the engine's own start and this screen read as one.

const LAYER_LOADING: int = 105            # above the fade (100), below the Dream (110) and the end of a run (115)
const BACKGROUND: Color = Color(0.043, 0.035, 0.031)
const INK: Color = Color(0.83, 0.77, 0.64)
const TITLE_KEY: StringName = &"UI_LOADING_TITLE"
const TITLE_SIZE: int = 120
const TITLE_Y: float = 380.0              # design pixels of a 1920 x 1080 picture
const LINE_Y: float = 580.0
const BAR_Y: float = 660.0
const BAR_SIZE: Vector2 = Vector2(520.0, 4.0)
const FIRST_KEY: StringName = &"UI_LOADING_FIRST"
const FIRST_Y: float = 720.0
## Frames the finished valley is drawn behind the screen before it shows: what appears first has settled by then.
const HOLD_FRAMES: int = 30
const FADE_S: float = 0.8

var root: Control
var line: Label
var bar: ProgressBar
var line_key: StringName = &""            # empty: the title and the bar alone
var day: int = 0                          # above 0: put into the line's "%d"
var first_start: bool = false             # FirstStart: one more line under the bar says why this takes so long
var first_line: Label
var finishing: bool = false


func _ready() -> void:
	layer = LAYER_LOADING
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var back: ColorRect = ColorRect.new()
	back.color = BACKGROUND
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var title: Label = _label(TITLE_Y, tr(TITLE_KEY))
	title.theme_type_variation = UiTheme.TITLE_VARIATION
	title.add_theme_font_size_override(&"font_size", TITLE_SIZE)
	title.add_theme_color_override(&"font_color", INK)
	var text: String = ""
	if line_key != &"":
		text = tr(line_key) % day if day > 0 else tr(line_key)
	line = _label(LINE_Y, text)
	line.add_theme_color_override(&"font_color", Color(INK, 0.75))
	if first_start:
		first_line = _label(FIRST_Y, tr(FIRST_KEY))
		first_line.add_theme_color_override(&"font_color", Color(INK, 0.75))
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.add_theme_stylebox_override(&"background", _flat(Color(INK, 0.15)))
	bar.add_theme_stylebox_override(&"fill", _flat(Color(INK, 0.8)))
	bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar.offset_left = -BAR_SIZE.x * 0.5
	bar.offset_right = BAR_SIZE.x * 0.5
	bar.offset_top = BAR_Y
	bar.offset_bottom = BAR_Y + BAR_SIZE.y
	root.add_child(bar)


## 0..1; never goes back.
func set_progress(share: float) -> void:
	bar.value = maxf(bar.value, clampf(share, 0.0, 1.0))


## The valley is ready: a short hold, a fade, and the screen is gone.
func finish() -> void:
	if finishing:
		return
	finishing = true
	set_progress(1.0)
	for i: int in range(HOLD_FRAMES):
		await get_tree().process_frame
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween: Tween = create_tween()
	tween.tween_property(root, "modulate:a", 0.0, FADE_S)
	await tween.finished
	queue_free()


func _label(y: float, text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = y
	root.add_child(l)
	return l


func _flat(color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	return box
