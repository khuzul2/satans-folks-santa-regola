class_name RangedHud
extends Control
## The ranged weapons' HUD (woodcut style, art-direction.md 12): a small aim dot at the screen centre while a bow, crossbow or
## throwing knife is held up with the aim key; the rounds left near the bottom right while one is in hand; and the crank bar
## (the same plate and bar as the Cede prompt, in bone) while the crossbow winds. Nothing at all for melee weapons.
## Reads PlayerRanged each frame; owns no state of its own beyond what it shows.

const FONT_PER_HEIGHT: float = 0.026
const FONT_MIN: int = 22
const DOT_RADIUS: float = 4.0                 # design pixels at 1080p
const DOT_RING: float = 2.0
const AMMO_RIGHT_GAP: float = 64.0
const AMMO_BOTTOM_GAP: float = 70.0
const CRANK_TOP_PER_HEIGHT: float = 0.62
const AMMO_KEYS: Dictionary[int, StringName] = {
	PlayerRanged.Kind.BOW: &"AMMO_ARROWS",
	PlayerRanged.Kind.CROSSBOW: &"AMMO_BOLTS",
	PlayerRanged.Kind.KNIFE: &"AMMO_KNIVES",
}

var ammo_plate: PanelContainer
var ammo_label: Label
var crank_plate: PanelContainer
var crank_label: Label
var crank_fill: ProgressBar
var dot_on: bool = false
var ammo_on: bool = false
var crank_on: bool = false
var ammo_text: String = ""


func _ready() -> void:
	UiTheme.fill(self)
	ammo_plate = _plate(WoodcutDraw.BONE_DIM)
	ammo_label = _label_in(ammo_plate)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ammo_plate)
	crank_plate = _plate(WoodcutDraw.BONE)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 4)
	crank_label = Label.new()
	crank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crank_label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	column.add_child(crank_label)
	crank_fill = ProgressBar.new()
	crank_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crank_fill.show_percentage = false
	crank_fill.min_value = 0.0
	crank_fill.max_value = 1.0
	crank_fill.step = 0.001
	crank_fill.custom_minimum_size = Vector2(0.0, 6.0)
	var bar_back: StyleBoxFlat = StyleBoxFlat.new()
	bar_back.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = WoodcutDraw.BONE
	crank_fill.add_theme_stylebox_override(&"background", bar_back)
	crank_fill.add_theme_stylebox_override(&"fill", bar_fill)
	column.add_child(crank_fill)
	crank_plate.add_child(column)
	add_child(crank_plate)
	ammo_plate.visible = false
	crank_plate.visible = false
	_layout()
	resized.connect(_layout)


func _plate(edge: Color) -> PanelContainer:
	var plate: PanelContainer = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = WoodcutDraw.INK
	box.border_color = edge
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 6.0
	plate.add_theme_stylebox_override(&"panel", box)
	return plate


func _label_in(plate: PanelContainer) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	plate.add_child(label)
	return label


func _layout() -> void:
	var h: float = maxf(get_viewport_rect().size.y, 1.0)
	var fs: int = maxi(roundi(h * FONT_PER_HEIGHT * UiTheme.user_scale), FONT_MIN)
	ammo_label.add_theme_font_size_override(&"font_size", fs)
	crank_label.add_theme_font_size_override(&"font_size", fs)
	var s: float = UiTheme.pixel_scale(h)
	ammo_plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ammo_plate.offset_right = -AMMO_RIGHT_GAP * s
	ammo_plate.offset_bottom = -AMMO_BOTTOM_GAP * s
	ammo_plate.offset_left = ammo_plate.offset_right
	ammo_plate.offset_top = ammo_plate.offset_bottom
	crank_plate.set_anchors_preset(Control.PRESET_CENTER_TOP)
	crank_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crank_plate.offset_top = h * CRANK_TOP_PER_HEIGHT
	crank_plate.offset_bottom = h * CRANK_TOP_PER_HEIGHT
	crank_plate.offset_left = 0.0
	crank_plate.offset_right = 0.0


func _process(_delta: float) -> void:
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	var ranged: PlayerRanged = player.ranged if player != null else null
	var armed: bool = ranged != null and ranged.kind != PlayerRanged.Kind.NONE
	var want_dot: bool = armed and ranged.aim_dot_visible()
	if want_dot != dot_on:
		dot_on = want_dot
		queue_redraw()
	if ammo_on != armed:
		ammo_on = armed
		ammo_plate.visible = armed
	if armed:
		var line: String = "%s  %d" % [tr(AMMO_KEYS[ranged.kind]), ranged.ammo_shown()]
		if ranged.kind == PlayerRanged.Kind.CROSSBOW and ranged.loaded:
			line += "  (%s)" % tr(&"AMMO_LOADED")
		if line != ammo_text:
			ammo_text = line
			ammo_label.text = line
			ammo_plate.reset_size()
			_layout()
	var cranking: bool = armed and ranged.is_cranking()
	if cranking != crank_on:
		crank_on = cranking
		crank_plate.visible = cranking
		if cranking:
			crank_label.text = tr(&"CRANK_WINDING")
			crank_plate.reset_size()
	crank_fill.value = ranged.crank_progress() if cranking else 0.0


func is_dot_showing() -> bool:
	return dot_on


func is_ammo_showing() -> bool:
	return ammo_on and ammo_plate.visible


func is_crank_showing() -> bool:
	return crank_on and crank_plate.visible


## A bone dot in an ink ring: readable on dark ground and on a pale wall alike, small enough not to hide the target.
func _draw() -> void:
	if not dot_on:
		return
	var s: float = UiTheme.pixel_scale(size.y)
	var c: Vector2 = size * 0.5
	draw_circle(c, (DOT_RADIUS + DOT_RING) * s, WoodcutDraw.INK)
	draw_circle(c, DOT_RADIUS * s, WoodcutDraw.BONE)
