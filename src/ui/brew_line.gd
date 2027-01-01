class_name BrewLine
extends CanvasLayer
## One short line of woodcut text near the bottom of the screen: what to do at the bench, and what was made there.

const FADE_S: float = 0.35

var label: Label
var _plate: PanelContainer
var _left: float = 0.0


func _ready() -> void:
	var root: Control = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_plate = PanelContainer.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = InteractPrompt.PLATE_COLOR
	box.border_color = InteractPrompt.PLATE_EDGE
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 8.0
	_plate.add_theme_stylebox_override(&"panel", box)
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	_plate.add_child(label)
	_plate.modulate.a = 0.0
	root.add_child(_plate)


func say(text: String, seconds: float) -> void:
	var h: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	label.text = text
	label.add_theme_font_size_override(&"font_size", maxi(roundi(h * InteractPrompt.FONT_PER_HEIGHT * UiTheme.user_scale), InteractPrompt.FONT_MIN))
	_plate.reset_size()
	_plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_plate.offset_left = 0.0
	_plate.offset_right = 0.0
	_plate.offset_top = -h * InteractPrompt.BOTTOM_PER_HEIGHT
	_plate.offset_bottom = _plate.offset_top
	_left = seconds


func hush() -> void:
	_left = 0.0


func is_showing() -> bool:
	return _left > 0.0 or _plate.modulate.a > 0.01


func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	_plate.modulate.a = move_toward(_plate.modulate.a, 1.0 if _left > 0.0 else 0.0, delta / FADE_S)
