class_name CedePrompt
extends Control
## The Cede prompt (game-design.md 4, 5; art-direction.md 12: the only red element in the interface).
## Shows the sin and the Cede key while Soul offers a Cede (Bus.cede_offered), hides on Bus.cede_withdrawn.
## At the Brink the line says so. A solid dark red plate, the strongest thing on screen, plus the words, so it reads without colour too.
## Also holds the Ire state: a dark ink vignette with hatched edge while Soul.is_in_ire() (Soul.effect_started/ended).

const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const FONT_PER_HEIGHT: float = 0.03
const FONT_MIN: int = 24
const PLATE_RED: Color = Color(0.5, 0.025, 0.02, 1.0)      # solid: the plate itself, by day and by night
const EDGE_RED: Color = Color(0.82, 0.09, 0.05, 1.0)       # its lit rim, so that the plate still stands out of a night scene
const TEXT_OUTLINE: int = 4
const TOP_PER_HEIGHT: float = 0.62
const SIN_KEYS: Dictionary[int, StringName] = {
	Enums.Sin.IRE: &"CEDE_SIN_IRE",
	Enums.Sin.LUST: &"CEDE_SIN_LUST",
	Enums.Sin.AVARICE: &"CEDE_SIN_AVARICE",
	Enums.Sin.PRIDE: &"CEDE_SIN_PRIDE",
}

var plate: PanelContainer
var label: Label
var sin_id: Enums.Sin = Enums.Sin.IRE
var at_brink: bool = false
var offered: bool = false
var fill: ProgressBar                      # the hold: fills while the Cede key is down (player_ire.gd hold_fraction)
var _tween: Tween = null


func _ready() -> void:
	UiTheme.fill(self)
	plate = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PLATE_RED
	box.border_color = EDGE_RED
	box.set_border_width_all(4)
	box.set_corner_radius_all(2)
	box.content_margin_left = 30.0
	box.content_margin_right = 30.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 12.0
	plate.add_theme_stylebox_override(&"panel", box)
	plate.modulate.a = 0.0
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", TEXT_OUTLINE)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 4)
	column.add_child(label)
	fill = ProgressBar.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.show_percentage = false
	fill.min_value = 0.0
	fill.max_value = 1.0
	fill.step = 0.001
	fill.custom_minimum_size = Vector2(0.0, 6.0)
	var bar_back: StyleBoxFlat = StyleBoxFlat.new()
	bar_back.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = WoodcutDraw.BONE
	fill.add_theme_stylebox_override(&"background", bar_back)
	fill.add_theme_stylebox_override(&"fill", bar_fill)
	column.add_child(fill)
	plate.add_child(column)
	add_child(plate)
	_layout()
	resized.connect(_layout)
	Bus.cede_offered.connect(_on_offered)
	Bus.cede_withdrawn.connect(_on_withdrawn)


func _exit_tree() -> void:
	if Bus.cede_offered.is_connected(_on_offered):
		Bus.cede_offered.disconnect(_on_offered)
	if Bus.cede_withdrawn.is_connected(_on_withdrawn):
		Bus.cede_withdrawn.disconnect(_on_withdrawn)


func _layout() -> void:
	var h: float = maxf(get_viewport_rect().size.y, 1.0)
	label.add_theme_font_size_override(&"font_size", maxi(roundi(h * FONT_PER_HEIGHT * UiTheme.user_scale), FONT_MIN))
	plate.set_anchors_preset(Control.PRESET_CENTER_TOP)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.offset_top = h * TOP_PER_HEIGHT
	plate.offset_bottom = h * TOP_PER_HEIGHT
	plate.offset_left = 0.0
	plate.offset_right = 0.0


func _process(_delta: float) -> void:
	if not offered:
		fill.value = 0.0
		return
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	fill.value = player.ire.hold_fraction() if player != null and player.ire != null else 0.0


func is_showing() -> bool:
	return offered and plate.modulate.a > 0.01


func _on_offered(new_sin: Enums.Sin, brink: bool) -> void:
	sin_id = new_sin
	at_brink = brink
	offered = true
	var line: String = "[%s]  %s" % [InteractPrompt.key_for(InputActions.CEDE), tr(SIN_KEYS[sin_id])]
	if at_brink:
		line += "  -  " + tr(&"CEDE_BRINK")
	label.text = line
	plate.reset_size()
	_fade(1.0, FADE_IN_S)


func _on_withdrawn() -> void:
	offered = false
	_fade(0.0, FADE_OUT_S)


func _fade(to: float, secs: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(plate, "modulate:a", to, secs)
