class_name JournalNotice
extends Control
## Something new stands in the journal (M3-17): a small woodcut quill in the lower right corner for two seconds, at most once in
## ten, never in a fight and never while the book is open.

const SHOWN_S: float = 2.0
const REST_S: float = 10.0
const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const GLYPH_PX: float = 64.0                     # art-direction.md 12, at 1080p
const MARGIN_PX: float = 40.0
const VANE: Array[Vector2] = [Vector2(0.42, 0.62), Vector2(0.40, 0.40), Vector2(0.55, 0.20), Vector2(0.93, 0.04), Vector2(0.86, 0.30),
		Vector2(0.74, 0.40), Vector2(0.79, 0.42), Vector2(0.66, 0.55), Vector2(0.47, 0.64)]

var reader: JournalReader
var left_s: float = 0.0
var _rest_s: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0


func is_showing() -> bool:
	return left_s > 0.0


func something_new(_page: StringName) -> void:
	if _rest_s > 0.0 or left_s > 0.0 or _fighting() or (reader != null and reader.is_out()):
		return
	left_s = SHOWN_S
	_rest_s = REST_S
	queue_redraw()


func _fighting() -> bool:
	var player: Player = reader.player() if reader != null else null
	return player != null and (player.wounds.in_combat() or Soul.is_in_ire())


func _process(delta: float) -> void:
	_rest_s = maxf(_rest_s - delta, 0.0)
	if left_s <= 0.0:
		return
	left_s = 0.0 if _fighting() else left_s - delta
	modulate.a = clampf(minf((SHOWN_S - left_s) / FADE_IN_S, left_s / FADE_OUT_S), 0.0, 1.0)
	queue_redraw()


## A goose quill writing: the feather's vane cut in strokes, the shaft, the nib and the line it leaves. White on ink, one colour.
func _draw() -> void:
	if left_s <= 0.0:
		return
	var k: float = UiTheme.pixel_scale(size.y)
	var side: float = GLYPH_PX * k
	var from: Vector2 = size - Vector2(side + MARGIN_PX * k, side + MARGIN_PX * k)
	draw_circle(_at(from, side, 0.5, 0.5), side * 0.66, WoodcutDraw.INK)
	var vane: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in VANE:
		vane.append(from + point * side)
	draw_colored_polygon(vane, WoodcutDraw.BONE)
	var tip: Vector2 = _at(from, side, 0.90, 0.07)
	WoodcutDraw.gash(self, tip, _at(from, side, 0.22, 0.86), side * 0.055, WoodcutDraw.INK)
	for i: int in range(3):
		var on: Vector2 = tip.lerp(_at(from, side, 0.34, 0.72), 0.28 + 0.2 * float(i))
		WoodcutDraw.gash(self, on, on + Vector2(-0.19, -0.02) * side, side * 0.035, WoodcutDraw.INK)
		WoodcutDraw.gash(self, on, on + Vector2(0.06, 0.18) * side, side * 0.035, WoodcutDraw.INK)
	WoodcutDraw.gash(self, _at(from, side, 0.46, 0.58), _at(from, side, 0.17, 0.92), side * 0.075, WoodcutDraw.BONE)
	draw_polyline(PackedVector2Array([_at(from, side, 0.14, 0.93), _at(from, side, 0.30, 0.90), _at(from, side, 0.42, 0.95),
			_at(from, side, 0.62, 0.90)]), WoodcutDraw.BONE, side * 0.04, true)


static func _at(from: Vector2, side: float, x: float, y: float) -> Vector2:
	return from + Vector2(x, y) * side
