class_name StaminaIndicator
extends Control
## A thin bar, only while stamina is below full (game-design.md 14). Listens to Bus.stamina_changed.

const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const BAR_W: float = 360.0
const BAR_H: float = 5.0
const BOTTOM_GAP: float = 96.0
const NOTCHES: int = 10
const FILL: Color = Color(0.84, 0.79, 0.66, 1.0)
const WINDED: Color = Color(0.78, 0.72, 0.6, 1.0)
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


func _process(_delta: float) -> void:
	if winded and is_showing():
		queue_redraw()


## An engraved bar: an ink frame, the fill cut into notches. Winded: the fill is hatched and breathes,
## an empty-looking bar that is told by pattern, not colour.
func _draw() -> void:
	var s: float = UiTheme.pixel_scale(size.y)
	var bw: float = BAR_W * s
	var bh: float = maxf(BAR_H * s, 4.0)
	var x: float = (size.x - bw) * 0.5
	var y: float = size.y - BOTTOM_GAP * s
	draw_rect(Rect2(x - 3.0 * s, y - 3.0 * s, bw + 6.0 * s, bh + 6.0 * s), WoodcutDraw.INK)
	var fill_w: float = bw * ratio
	var col: Color = WINDED if winded else FILL
	if winded:
		col.a = 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) * 0.009)
	draw_rect(Rect2(x, y, fill_w, bh), col)
	var notch: float = bw / float(NOTCHES)
	for i: int in range(1, NOTCHES):
		draw_line(Vector2(x + notch * float(i), y), Vector2(x + notch * float(i), y + bh), WoodcutDraw.INK, maxf(1.5 * s, 1.0))
	if winded:
		var step: float = 7.0 * s
		var hx: float = x
		while hx < x + fill_w:
			var x2: float = minf(hx + bh, x + fill_w)
			draw_line(Vector2(hx, y + bh), Vector2(x2, y + bh - (x2 - hx)), WoodcutDraw.INK, maxf(1.5 * s, 1.0))
			hx += step
	draw_rect(Rect2(x, y, bw, bh), WoodcutDraw.BONE, false, maxf(1.5 * s, 1.0))
