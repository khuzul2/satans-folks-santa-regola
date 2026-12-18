class_name FadeOverlay
extends CanvasLayer
## Full-screen black. `fade_to(alpha, seconds)` can be awaited. Above every other layer; keeps running while paused.

## Emitted when a fade ends, finished or superseded by another fade or set_alpha (a killed Tween never emits `finished`).
signal fade_done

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
	_kill_tween()
	rect.modulate.a = clampf(a, 0.0, 1.0)


func _kill_tween() -> void:
	if _tween != null:
		var running: bool = _tween.is_valid()
		_tween.kill()
		_tween = null
		if running:
			fade_done.emit()


## Fades to `target_alpha` over `seconds`; the returned coroutine completes when done (or superseded).
func fade_to(target_alpha: float, seconds: float) -> void:
	_kill_tween()
	if seconds <= 0.0:
		rect.modulate.a = target_alpha
		return
	var tw: Tween = create_tween()
	_tween = tw
	tw.tween_property(rect, "modulate:a", target_alpha, seconds)
	tw.finished.connect(_on_tween_finished.bind(tw))
	await fade_done


func _on_tween_finished(tw: Tween) -> void:
	if tw == _tween:
		_tween = null
	fade_done.emit()
