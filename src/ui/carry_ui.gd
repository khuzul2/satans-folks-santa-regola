class_name CarryUi
extends RefCounted
## What the character page and the chest share: the drawings (tools/forge/ui/item_icons.py), names, text that grows with the
## player's text size, the page that fills the screen, and the gamepad's two face buttons, which the engine's ui_ actions lack.

const ICONS: String = "res://assets/ui/icons/%s.png"
const BODY: int = 30
const SMALL: int = 24
const ICON_SIZE: float = 64.0
const BASE_META: StringName = &"carry_base_size"
const ICON_META: StringName = &"carry_icon_size"
const MAX_SIZE: Vector2 = Vector2(1760.0, 1040.0)
const SCREEN_MARGIN: Vector2 = Vector2(48.0, 32.0)


static func icon(id: StringName) -> Texture2D:
	var path: String = ICONS % id
	return (load(path) as Texture2D) if ResourceLoader.exists(path) else null


static func name_key(id: StringName) -> StringName:
	if id == ChestRules.PENNIES:
		return &"UI_PENNIES"
	return Content.weapon(id).name_key if Arsenal.is_gear(id) else Content.item(id).name_key


## From this text size on the pages drop what only repeats itself, so that the columns keep their room.
static func is_large() -> bool:
	return UiTheme.user_scale >= 1.5


static func scaled(base: float) -> int:
	return roundi(base * clampf(UiTheme.user_scale, 0.75, 2.0))


## A full screen layer's root with its dimmed ground and the panel; returns the column the page goes in.
static func page(layer: CanvasLayer) -> VBoxContainer:
	var root: Control = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	layer.add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)
	panel.add_child(box)
	return box


static func fit(box: VBoxContainer) -> void:
	var panel: PanelContainer = box.get_parent() as PanelContainer
	var screen: Vector2 = panel.get_viewport_rect().size
	panel.custom_minimum_size = MAX_SIZE.min(screen - SCREEN_MARGIN * 2.0)


static func label(parent: Control, text: String, base: int = BODY, centred: bool = true) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if centred:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_meta(BASE_META, base)
	parent.add_child(l)
	return l


static func button(parent: Control, action: Callable, base: int = BODY) -> Button:
	var b: Button = Button.new()
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta(BASE_META, base)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func picture(b: Button, id: StringName) -> void:
	b.icon = icon(id)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.set_meta(ICON_META, ICON_SIZE)


## A scrolling column that follows the focus; returns the box inside.
static func column(parent: Control) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


## Puts the player's text size on everything made here.
static func rescale(node: Node) -> void:
	var c: Control = node as Control
	if c != null:
		if c.has_meta(BASE_META):
			var base: int = c.get_meta(BASE_META)
			c.add_theme_font_size_override(&"font_size", scaled(base))
		if c.has_meta(ICON_META):
			var side: float = c.get_meta(ICON_META)
			c.add_theme_constant_override(&"icon_max_width", scaled(side))
	for child: Node in node.get_children():
		rescale(child)


## Up and down through `buttons` and then `last`, round at the ends.
static func chain(buttons: Array[Button], last: Button) -> void:
	var list: Array[Button] = buttons.duplicate()
	list.append(last)
	for i: int in range(list.size()):
		var up: Button = list[posmod(i - 1, list.size())]
		var down: Button = list[(i + 1) % list.size()]
		list[i].focus_neighbor_top = list[i].get_path_to(up)
		list[i].focus_neighbor_bottom = list[i].get_path_to(down)
		list[i].focus_previous = list[i].get_path_to(up)
		list[i].focus_next = list[i].get_path_to(down)


static func side(from: Button, to: Button, right: bool) -> void:
	var path: NodePath = from.get_path_to(to) if to != null else NodePath()
	if right:
		from.focus_neighbor_right = path
	else:
		from.focus_neighbor_left = path


## The gamepad: A presses what has the focus, B asks to close (true: the caller closes).
static func pad(event: InputEvent, page_of: CanvasLayer) -> bool:
	var press: InputEventJoypadButton = event as InputEventJoypadButton
	if press == null or not press.pressed:
		return false
	if press.button_index == JOY_BUTTON_B:
		page_of.get_viewport().set_input_as_handled()
		return true
	if press.button_index == JOY_BUTTON_A and not event.is_action_pressed(&"ui_accept"):
		var b: Button = page_of.get_viewport().gui_get_focus_owner() as Button
		if b != null and not b.disabled and page_of.is_ancestor_of(b):
			page_of.get_viewport().set_input_as_handled()
			b.pressed.emit()
	return false
