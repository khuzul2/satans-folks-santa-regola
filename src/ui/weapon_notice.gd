class_name WeaponNotice
extends Control
## A quiet plate after a weapon or the buckler has been found in the valley: its name, the key that draws it and the key of the
## character page. The yard hands weapons out without items, so nothing shows there.

const SHOWN_S: float = 6.0
const FADE_S: float = 0.6
const FONT_PER_HEIGHT: float = 0.022
const FONT_MIN: int = 18
const BOTTOM_PER_HEIGHT: float = 0.22          # above the interact prompt

var plate: PanelContainer
var label: Label
var left_s: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)
	plate = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = WoodcutDraw.INK
	box.border_color = WoodcutDraw.BONE_DIM
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 8.0
	plate.add_theme_stylebox_override(&"panel", box)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	plate.add_child(label)
	plate.visible = false
	add_child(plate)
	resized.connect(_layout)
	Bus.item_changed.connect(_on_item_changed)


func _exit_tree() -> void:
	if Bus.item_changed.is_connected(_on_item_changed):
		Bus.item_changed.disconnect(_on_item_changed)


func is_showing() -> bool:
	return plate.visible


func _on_item_changed(id: StringName, count: int) -> void:
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if count != 1 or not Arsenal.is_gear(id) or player == null or player.combat.key_ids.is_empty():
		return
	var weapon_name: String = tr(Content.weapon(id).name_key)
	var character: String = InteractPrompt.key_for(InputActions.CHARACTER)
	if id == Arsenal.BUCKLER:
		label.text = tr(&"UI_FOUND_BUCKLER") % [weapon_name, InteractPrompt.key_for(OffHand.ACTION_CYCLE), character]
	else:
		label.text = tr(&"UI_FOUND_WEAPON") % [weapon_name, Arsenal.key_of(id), character]
	left_s = SHOWN_S
	plate.modulate.a = 0.0
	plate.visible = true
	_layout()


func _layout() -> void:
	var h: float = maxf(get_viewport_rect().size.y, 1.0)
	label.add_theme_font_size_override(&"font_size", maxi(roundi(h * FONT_PER_HEIGHT * UiTheme.user_scale), FONT_MIN))
	plate.reset_size()
	plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.offset_bottom = -h * BOTTOM_PER_HEIGHT
	plate.offset_top = plate.offset_bottom
	plate.offset_left = 0.0
	plate.offset_right = 0.0


func _process(delta: float) -> void:
	if not plate.visible:
		return
	left_s -= delta
	plate.modulate.a = clampf(minf(SHOWN_S - left_s, left_s) / FADE_S, 0.0, 1.0)
	plate.visible = left_s > 0.0
