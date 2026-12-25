class_name HoldPlate
extends PanelContainer
## The plate with a line of text and a thin bar under it: the Cede hold bar's look, once shared by the bandage hold, now the Ire timer
## (P2-C). Ink plate, red or bone edge, a 6 px bar. It only draws; whoever owns it sets the line and the ratio.

const FONT_PER_HEIGHT: float = 0.0245
const FONT_MIN: int = 24
const TOP_PER_HEIGHT: float = 0.62
const BAR_BACK: Color = Color(0.0, 0.0, 0.0, 0.55)

var label: Label
var fill: ProgressBar


## `edge`: the colour of the plate edge and the bar.
static func make(edge: Color) -> HoldPlate:
	var plate: HoldPlate = HoldPlate.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = WoodcutDraw.INK
	box.border_color = edge
	box.set_border_width_all(3)
	box.set_corner_radius_all(2)
	box.content_margin_left = 22.0
	box.content_margin_right = 22.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 8.0
	plate.add_theme_stylebox_override(&"panel", box)
	plate.label = Label.new()
	plate.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 4)
	column.add_child(plate.label)
	plate.fill = ProgressBar.new()
	plate.fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.fill.show_percentage = false
	plate.fill.min_value = 0.0
	plate.fill.max_value = 1.0
	plate.fill.step = 0.001
	plate.fill.custom_minimum_size = Vector2(0.0, 6.0)
	var bar_back: StyleBoxFlat = StyleBoxFlat.new()
	bar_back.bg_color = BAR_BACK
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = edge
	plate.fill.add_theme_stylebox_override(&"background", bar_back)
	plate.fill.add_theme_stylebox_override(&"fill", bar_fill)
	column.add_child(plate.fill)
	plate.add_child(column)
	return plate


func set_line(text: String) -> void:
	if label.text != text:
		label.text = text                     # no reset_size: with place()'s zero offsets the plate grows both ways by itself


func set_ratio(ratio: float) -> void:
	fill.value = clampf(ratio, 0.0, 1.0)


## Centres the plate on the screen, TOP_PER_HEIGHT of the way down, `extra` further down.
func place(screen_height: float, extra: float = 0.0) -> void:
	var h: float = maxf(screen_height, 1.0)
	label.add_theme_font_size_override(&"font_size", maxi(roundi(h * FONT_PER_HEIGHT * UiTheme.user_scale), FONT_MIN))
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = h * TOP_PER_HEIGHT + extra
	offset_bottom = offset_top
	offset_left = 0.0
	offset_right = 0.0
