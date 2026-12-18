class_name FadeOverlay
extends CanvasLayer
## Full-screen black. `fade_to(alpha, seconds)` can be awaited. Above every other layer; keeps running while paused.

const LAYER_TOP: int = 100

var rect: ColorRect
var _tween: Tween = null


func _ready() -> void:
	layer = LAYER_TOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.color = Color.BLACK
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = 0.0
	add_child(rect)


func alpha() -> float:
	return rect.modulate.a


func set_alpha(a: float) -> void:
	if _tween != null:
		_tween.kill()
	rect.modulate.a = clampf(a, 0.0, 1.0)


## Fades to `target_alpha` over `seconds`; the returned signal-less coroutine completes when done.
func fade_to(target_alpha: float, seconds: float) -> void:
	if _tween != null:
		_tween.kill()
	if seconds <= 0.0:
		rect.modulate.a = target_alpha
		return
	_tween = create_tween()
	_tween.tween_property(rect, "modulate:a", target_alpha, seconds)
	await _tween.finished
