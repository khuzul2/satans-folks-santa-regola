class_name OnionDraw
extends RefCounted
## AN-4: pixel helpers of the tip onion-skin (anti-aliased discs and rings on an Image), shared by move_strip.gd and filmstrip.gd.
## Colours are the Okabe-Ito set, readable on a dark night arena: windup sky blue, active orange, recover reddish purple.

const WINDUP: Color = Color(0.34, 0.71, 0.91)
const ACTIVE: Color = Color(1.0, 0.62, 0.05)
const RECOVER: Color = Color(0.96, 0.62, 0.98)
const GUESS: Color = Color(0.62, 0.62, 0.62)    # a phase boundary that is a guess, not data
const HAND: Color = Color(0.82, 0.82, 0.82)
const OFF_HAND: Color = Color(0.1, 0.78, 0.66)


static func disc(img: Image, centre: Vector2, radius: float, colour: Color, alpha: float) -> void:
	if not is_finite(centre.x) or not is_finite(centre.y):
		return
	var x0: int = maxi(int(floorf(centre.x - radius - 1.0)), 0)
	var x1: int = mini(int(ceilf(centre.x + radius + 1.0)), img.get_width() - 1)
	var y0: int = maxi(int(floorf(centre.y - radius - 1.0)), 0)
	var y1: int = mini(int(ceilf(centre.y + radius + 1.0)), img.get_height() - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(centre)
			var cover: float = clampf(radius + 0.5 - d, 0.0, 1.0) * alpha
			if cover > 0.0:
				var under: Color = img.get_pixel(x, y)
				img.set_pixel(x, y, under.lerp(Color(colour.r, colour.g, colour.b, 1.0), cover))


static func ring(img: Image, centre: Vector2, radius: float, colour: Color, alpha: float) -> void:
	if not is_finite(centre.x) or not is_finite(centre.y):
		return
	var x0: int = maxi(int(floorf(centre.x - radius - 2.0)), 0)
	var x1: int = mini(int(ceilf(centre.x + radius + 2.0)), img.get_width() - 1)
	var y0: int = maxi(int(floorf(centre.y - radius - 2.0)), 0)
	var y1: int = mini(int(ceilf(centre.y + radius + 2.0)), img.get_height() - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(centre)
			var cover: float = clampf(1.0 - absf(d - radius), 0.0, 1.0) * alpha
			if cover > 0.0:
				var under: Color = img.get_pixel(x, y)
				img.set_pixel(x, y, under.lerp(colour, cover))


## One tip dot: black outline, coloured disc; `big` for the active phase; `tick` adds the white ring of the 100 ms marks.
static func dot(img: Image, pos: Vector2, colour: Color, big: bool, tick: bool, u: float) -> void:
	var r: float = (3.2 if big else 2.2) * u
	disc(img, pos, r + 1.2 * u, Color(0.0, 0.0, 0.0), 0.85)
	disc(img, pos, r, colour, 1.0)
	if tick:
		ring(img, pos, r + 3.2 * u, Color(1.0, 1.0, 1.0), 0.9)


static func faint(img: Image, pos: Vector2, colour: Color, u: float) -> void:
	disc(img, pos, 1.5 * u, colour, 0.45)
