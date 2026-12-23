extends Node
## Paints the small textures of the grey wolf's haunting (MOOD-14) once, offline: the mist drift and the prints.
##   python tools/gd.py tool res://tools/forge/paint_haunt.tscn
## print_0 and print_1 are the hand, print_2 and print_3 the hind foot.
## Seeded noise only, so the same run gives the same files.

const OUT: String = "res://assets/forged/textures/haunt"
const MIST_SIZE: Vector2i = Vector2i(256, 64)
const MIST_N: int = 3
const PRINT_PX: int = 64
const PRINT_N: int = 4
const HOLLOW: Color = Color(0.004, 0.004, 0.004)
const RIM: Color = Color(0.275, 0.275, 0.275)                     # a little water at one edge takes the sky, without hue
const RIM_PX: int = 3
const HAND_SIZE: Vector2i = Vector2i(64, 128)                    # the shape of WolfSigns.HAND and FOOT
const FOOT_SIZE: Vector2i = Vector2i(64, 88)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i: int in range(MIST_N):
		_save(_mist(i), "mist_%d.png" % i)
	for i: int in range(PRINT_N):
		_save(_hand(i) if i < 2 else _foot(i), "print_%d.png" % i)
	get_tree().quit()


func _save(img: Image, file: String) -> void:
	img.save_png(ProjectSettings.globalize_path("%s/%s" % [OUT, file]))
	print("[PAINT] %s" % file)


## A long low drift, white with the shape in its alpha: ragged above, below and at both ends, thicker here and there,
## thinning out sideways. No edge of it is a curve.
func _mist(variant: int) -> Image:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 31 + variant * 17
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	var img: Image = Image.create(MIST_SIZE.x, MIST_SIZE.y, false, Image.FORMAT_RGBA8)
	for y: int in range(MIST_SIZE.y):
		for x: int in range(MIST_SIZE.x):
			var u: float = absf((x + 0.5) / MIST_SIZE.x * 2.0 - 1.0)
			var v: float = (y + 0.5) / MIST_SIZE.y
			var rag: float = noise.get_noise_2d(x, y * 2.5)
			var fine: float = noise.get_noise_2d(x * 2.7 + 300.0, y * 4.0)
			var ends: float = (1.0 - smoothstep(0.25, 1.0, u + rag * 0.5 + fine * 0.2)) * (1.0 - smoothstep(0.8, 1.0, u))
			var top: float = smoothstep(0.1, 0.45, v + rag * 0.3 + fine * 0.15) * smoothstep(0.0, 0.12, v)
			var foot: float = (1.0 - smoothstep(0.7, 1.0, v + fine * 0.25)) * (1.0 - smoothstep(0.9, 1.0, v))
			var density: float = clampf(0.85 + noise.get_noise_2d(x * 1.4, y * 3.0 + 90.0) * 0.8, 0.25, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, ends * top * foot * density))
	return img


## A long hand pressed into mud: a narrow palm and four long fingers, and in front of each, apart from it, the cut of a
## claw. Coordinates are in shares of the width (about 0.17 m), so y runs to HAND_SIZE.y / HAND_SIZE.x.
func _hand(v: int) -> Image:
	# strokes from, to, with a radius: palm (two), four fingers, then the claws
	var from: Array[Vector2] = [Vector2(0.43, 1.82), Vector2(0.57, 1.82), Vector2(0.31, 1.50), Vector2(0.44, 1.42),
			Vector2(0.56, 1.42), Vector2(0.69, 1.50)]
	var to: Array[Vector2] = [Vector2(0.41, 1.45), Vector2(0.59, 1.45), Vector2(0.18, 0.94), Vector2(0.39, 0.76),
			Vector2(0.62, 0.77), Vector2(0.82, 0.98)]
	var radius: Array[float] = [0.17, 0.16, 0.07, 0.07, 0.07, 0.065]
	return _press(v, HAND_SIZE, from, to, radius, 2, 0.45)


## The small hind foot: a pad and three clawed toes.
func _foot(v: int) -> Image:
	var from: Array[Vector2] = [Vector2(0.50, 1.02), Vector2(0.36, 0.80), Vector2(0.50, 0.76), Vector2(0.64, 0.80)]
	var to: Array[Vector2] = [Vector2(0.50, 0.90), Vector2(0.20, 0.52), Vector2(0.50, 0.44), Vector2(0.80, 0.52)]
	var radius: Array[float] = [0.21, 0.09, 0.095, 0.09]
	return _press(v, FOOT_SIZE, from, to, radius, 1, 0.16)


## Presses strokes into the mud, the ones from `first_toe` on jittered and clawed: each claw a thin cut a little past the
## toe, `claw` long at most.
func _press(v: int, size: Vector2i, from: Array[Vector2], to: Array[Vector2], radius: Array[float], first_toe: int, claw: float) -> Image:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 107 + v
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 100 + v
	noise.frequency = 0.09
	for i: int in range(first_toe, to.size()):
		to[i] += Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.05, 0.05))
		var along: Vector2 = (to[i] - from[i]).normalized()
		var cut_from: Vector2 = to[i] + along * (radius[i] + 0.05)
		from.append(cut_from)
		to.append(cut_from + along * claw * rng.randf_range(0.7, 1.0))
		radius.append(0.022)
	var depth: PackedFloat32Array = PackedFloat32Array()
	depth.resize(size.x * size.y)
	for y: int in range(size.y):
		for x: int in range(size.x):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(size.x)
			p += Vector2(noise.get_noise_2d(x, y), noise.get_noise_2d(y + 100.0, x)) * 0.035
			var a: float = 0.0
			for i: int in range(from.size()):
				var d: float = Geometry2D.get_closest_point_to_segment(p, from[i], to[i]).distance_to(p) / radius[i]
				a = maxf(a, 1.0 - smoothstep(0.8, 1.2, d))
			depth[y * size.x + x] = a
	return _shade(depth, size, noise)


## A pressed shape as a decal: dark where it is deep, and just past its forward edge (up the picture), nowhere else, a thin
## line of light broken by the noise.
func _shade(depth: PackedFloat32Array, size: Vector2i, noise: FastNoiseLite) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in range(size.y):
		for x: int in range(size.x):
			var here: float = depth[y * size.x + x]
			var rim: float = maxf(depth[mini(y + RIM_PX, size.y - 1) * size.x + x] - here, 0.0)
			rim *= smoothstep(0.0, 0.25, noise.get_noise_2d(x * 2.5, y * 2.5))
			img.set_pixel(x, y, Color(HOLLOW.lerp(RIM, rim * (1.0 - here)), maxf(here, rim * 0.8)))
	return img
