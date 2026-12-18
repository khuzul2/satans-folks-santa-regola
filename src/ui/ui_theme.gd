class_name UiTheme
extends RefCounted
## The one UI theme (assets/ui/theme_main.tres): EB Garamond for reading, UnifrakturCook for titles only.

const PATH: String = "res://assets/ui/theme_main.tres"
const TITLE_VARIATION: StringName = &"TitleLabel"

static var _theme: Theme = null


static func get_theme() -> Theme:
	if _theme == null:
		_theme = load(PATH) as Theme
	return _theme


## Full-rectangle anchors with the theme applied; used by every screen-wide control.
static func fill(c: Control) -> void:
	c.theme = get_theme()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
