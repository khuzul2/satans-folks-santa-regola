class_name UiTheme
extends RefCounted
## The one UI theme (assets/ui/theme_main.tres): EB Garamond for reading, UnifrakturCook for titles only.

const PATH: String = "res://assets/ui/theme_main.tres"
const TITLE_VARIATION: StringName = &"TitleLabel"

## Player setting (accessibility: text and symbol size). 1.0 is the art direction's 64 px glyph at 1080p.
static var user_scale: float = 1.0
static var _theme: Theme = null


## Pixels per design pixel for a viewport of this height (design is 1080p), times the player's size setting.
static func pixel_scale(viewport_height: float) -> float:
	return maxf(viewport_height, 1.0) / 1080.0 * clampf(user_scale, 0.75, 2.0)


static func get_theme() -> Theme:
	if _theme == null:
		_theme = load(PATH) as Theme
	return _theme


## Full-rectangle anchors with the theme applied; used by every screen-wide control.
static func fill(c: Control) -> void:
	c.theme = get_theme()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
