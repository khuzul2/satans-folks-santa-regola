class_name IreVignette
extends Control
## The Ire surge as it shows in play: the edges of the view close in with dark ink and hatching.
## Driven by Soul.effect_started/effect_ended for the ire_surge window; nothing while Ire is quiet.
## Art direction keeps red for the Cede prompt, so this is ink with only a warm trace, not a red wash.

const FADE_IN_S: float = 0.3
const FADE_OUT_S: float = 1.5
const MAX_ALPHA: float = 0.8
const BANDS: int = 48
const HATCH_STEP: float = 26.0
const TRACE: Color = Color(0.2, 0.03, 0.025, 1.0)

var active: bool = false
var _tween: Tween = null


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	Soul.effect_started.connect(_on_started)
	Soul.effect_ended.connect(_on_ended)
	if Soul.is_in_ire():
		_set_active(true)


func _exit_tree() -> void:
	if Soul.effect_started.is_connected(_on_started):
		Soul.effect_started.disconnect(_on_started)
	if Soul.effect_ended.is_connected(_on_ended):
		Soul.effect_ended.disconnect(_on_ended)


func is_showing() -> bool:
	return modulate.a > 0.01


func _on_started(effect_id: StringName) -> void:
	if effect_id == CedeRules.IRE_SURGE:
		_set_active(true)


func _on_ended(effect_id: StringName) -> void:
	if effect_id == CedeRules.IRE_SURGE:
		_set_active(false)


func _set_active(on: bool) -> void:
	active = on
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", MAX_ALPHA if on else 0.0, FADE_IN_S if on else FADE_OUT_S)
	queue_redraw()


func _draw() -> void:
	var s: float = UiTheme.pixel_scale(size.y)
	var depth: float = size.y * 0.22
	var band: float = depth / float(BANDS)
	for i: int in range(BANDS):
		var t: float = 1.0 - float(i) / float(BANDS)
		var col: Color = TRACE.lerp(WoodcutDraw.INK, 0.6)
		col.a = t * t * t * 0.5
		var inset: float = band * float(i)
		var w: float = size.x - inset * 2.0
		var h: float = size.y - inset * 2.0
		draw_rect(Rect2(inset, inset, w, band), col)                       # top strip
		draw_rect(Rect2(inset, size.y - inset - band, w, band), col)       # bottom strip
		draw_rect(Rect2(inset, inset + band, band, h - band * 2.0), col)   # left strip
		draw_rect(Rect2(size.x - inset - band, inset + band, band, h - band * 2.0), col)
	# charcoal hatching in the corners
	var step: float = HATCH_STEP * s
	var corner: float = size.y * 0.3
	for i: int in range(int(corner / step)):
		var d: float = step * float(i)
		var a: float = 0.5 * (1.0 - d / corner)
		var hc: Color = WoodcutDraw.INK
		hc.a = a
		draw_line(Vector2(0.0, d), Vector2(d, 0.0), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(size.x, d), Vector2(size.x - d, 0.0), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(0.0, size.y - d), Vector2(d, size.y), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(size.x, size.y - d), Vector2(size.x - d, size.y), hc, maxf(2.0 * s, 1.5))
