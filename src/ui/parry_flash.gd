class_name ParryFlash
extends Control
## A brief woodcut burst of crossed blade lines at the centre of the view when a parry lands
## (Bus.parry_landed). In at once, out in 0.2 s, never above 55% opacity: a mark, not an effect.

const FLASH_IN_S: float = 0.03
const FLASH_OUT_S: float = 0.2
const PEAK_ALPHA: float = 0.55           # a mark, never a white-out
const RADIUS: float = 80.0
const RAYS: int = 8
const RAY_COLOR: Color = Color(1.0, 0.72, 0.32, 1.0)   # warm amber, not bone-white

var _tween: Tween = null


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	Bus.parry_landed.connect(_on_parry)


func _exit_tree() -> void:
	if Bus.parry_landed.is_connected(_on_parry):
		Bus.parry_landed.disconnect(_on_parry)


func is_showing() -> bool:
	return modulate.a > 0.01


func _on_parry(_position: Vector3) -> void:
	if _tween != null:
		_tween.kill()
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", PEAK_ALPHA, FLASH_IN_S)
	_tween.tween_property(self, "modulate:a", 0.0, FLASH_OUT_S)
	queue_redraw()


func _draw() -> void:
	var s: float = UiTheme.pixel_scale(size.y)
	var c: Vector2 = size * Vector2(0.5, 0.52)
	var r: float = RADIUS * s
	for i: int in range(RAYS):
		var a: float = TAU * float(i) / float(RAYS) + 0.2
		var d: Vector2 = Vector2(sin(a), -cos(a))
		var long_ray: bool = i % 2 == 0
		WoodcutDraw.gash(self, c + d * r * 0.35, c + d * r * (1.0 if long_ray else 0.7), maxf(5.0 * s, 3.0), RAY_COLOR)
	# the two crossing blades
	WoodcutDraw.gash(self, c + Vector2(-1.0, -1.0) * r * 0.5, c + Vector2(1.0, 1.0) * r * 0.5, maxf(4.0 * s, 3.0), WoodcutDraw.INK)
	WoodcutDraw.gash(self, c + Vector2(1.0, -1.0) * r * 0.5, c + Vector2(-1.0, 1.0) * r * 0.5, maxf(4.0 * s, 3.0), WoodcutDraw.INK)
