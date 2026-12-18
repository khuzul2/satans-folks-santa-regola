class_name StaminaIndicator
extends Control
## A thin bar, only while stamina is below full (game-design.md 14). Listens to Bus.stamina_changed.

const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const BAR_W: float = 360.0
const BAR_H: float = 5.0
const BOTTOM_GAP: float = 96.0
const FILL: Color = Color(0.84, 0.79, 0.66, 1.0)
const WINDED: Color = Color(0.5, 0.46, 0.4, 1.0)
const FRAME: Color = Color(0.02, 0.018, 0.015, 0.85)

var ratio: float = 1.0
var winded: bool = false
var _tween: Tween = null
var _want: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	Bus.stamina_changed.connect(_on_stamina)


func _exit_tree() -> void:
	if Bus.stamina_changed.is_connected(_on_stamina):
		Bus.stamina_changed.disconnect(_on_stamina)


func is_showing() -> bool:
	return modulate.a > 0.01


func _on_stamina(new_ratio: float, is_winded: bool) -> void:
	ratio = clampf(new_ratio, 0.0, 1.0)
	winded = is_winded
	var want: float = 1.0 if ratio < 0.999 else 0.0
	if not is_equal_approx(want, _want):
		_want = want
		if _tween != null:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", want, FADE_IN_S if want > 0.0 else FADE_OUT_S)
	queue_redraw()


func _draw() -> void:
	var x: float = (size.x - BAR_W) * 0.5
	var y: float = size.y - BOTTOM_GAP
	draw_rect(Rect2(x - 2.0, y - 2.0, BAR_W + 4.0, BAR_H + 4.0), FRAME)
	draw_rect(Rect2(x, y, BAR_W * ratio, BAR_H), WINDED if winded else FILL)
