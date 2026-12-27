class_name InteractPrompt
extends Control
## The interact prompt (game-design.md 14): small text near the bottom centre, only while something
## is in reach. Listens to Bus.focus_changed; the text is tr(prompt_key) with the interact key before it.
## Hidden while a conversation is open (TalkService).

const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const FONT_PER_HEIGHT: float = 0.0245          # 22 px at 900p, 26 px at 1080p
const FONT_MIN: int = 18
const PLATE_COLOR: Color = Color(0.055, 0.05, 0.045, 0.82)      # the UI theme's panel ink
const PLATE_EDGE: Color = Color(0.42, 0.37, 0.29, 0.9)
const BOTTOM_PER_HEIGHT: float = 0.145          # the plate's bottom edge above the screen bottom

var label: Label
var plate: PanelContainer
var _tween: Tween = null
var _held: bool = false                    # the action ring has the place
var _talking: bool = false                 # a conversation is open


func _ready() -> void:
	UiTheme.fill(self)
	plate = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PLATE_COLOR
	box.border_color = PLATE_EDGE
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 8.0
	plate.add_theme_stylebox_override(&"panel", box)
	plate.modulate.a = 0.0
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", Color(0.95, 0.91, 0.8))
	label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override(&"outline_size", 4)
	label.modulate.a = 0.0
	plate.add_child(label)
	add_child(plate)
	_layout()
	resized.connect(_layout)
	Bus.focus_changed.connect(_on_focus_changed)


## Font and position follow the viewport height, so the prompt is as readable at 1080p as at 900p.
func _layout() -> void:
	var h: float = maxf(get_viewport_rect().size.y, 1.0)
	label.add_theme_font_size_override(&"font_size", maxi(roundi(h * FONT_PER_HEIGHT), FONT_MIN))
	plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.offset_bottom = -h * BOTTOM_PER_HEIGHT
	plate.offset_top = plate.offset_bottom
	plate.offset_left = 0.0
	plate.offset_right = 0.0


func _exit_tree() -> void:
	if Bus.focus_changed.is_connected(_on_focus_changed):
		Bus.focus_changed.disconnect(_on_focus_changed)


func is_showing() -> bool:
	return plate.visible and label.modulate.a > 0.01 and not label.text.is_empty()


## The action ring takes the prompt's place while the key is held.
func hold_back(on: bool) -> void:
	_held = on
	plate.visible = not (_held or _talking)


func _process(_delta: float) -> void:
	var talks: TalkService = TalkService.current()
	var talking: bool = talks != null and talks.talk != null
	if talking != _talking:
		_talking = talking
		plate.visible = not (_held or _talking)


func _on_focus_changed(prompt_key: StringName) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if prompt_key == &"":
		_tween.tween_property(label, "modulate:a", 0.0, FADE_OUT_S)
		_tween.tween_property(plate, "modulate:a", 0.0, FADE_OUT_S)
		return
	var key: String = key_name()
	if prompt_key == &"PROMPT_EXECUTE":
		# Executions have their own key (M2-12); every other prompt is the interact key.
		var k: String = key_for(&"execute")
		key = k if not k.is_empty() else "R"
	label.text = "[%s]  %s" % [key, tr(prompt_key)]
	plate.reset_size()
	_tween.tween_property(label, "modulate:a", 1.0, FADE_IN_S)
	_tween.tween_property(plate, "modulate:a", 1.0, FADE_IN_S)


## The keyboard key bound to interact, as the player would read it on the keycap.
static func key_name() -> String:
	var k: String = key_for(InputActions.INTERACT)
	return k if not k.is_empty() else "E"


## The keyboard key bound to `action`, as the player would read it on the keycap.
static func key_for(action: StringName) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		var k: InputEventKey = ev as InputEventKey
		if k != null:
			var code: Key = k.physical_keycode
			if DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			return OS.get_keycode_string(code)
	return ""
