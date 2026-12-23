extends Node
## Paints the small textures of the grey wolf's haunting (MOOD-14) once, offline: the mist drift and the paw prints.
##   python tools/gd.py tool res://tools/forge/paint_haunt.tscn [--hands]
## --hands also paints hand_0..3.png, the long clawed hand prints for the Baron's new body: not used by the game yet, and
## to be listed in the asset manifest only when they are.
## Seeded noise only, so the same run gives the same files.

const OUT: String = "res://assets/forged/textures/haunt"
const MIST_SIZE: Vector2i = Vector2i(256, 64)
const MIST_N: int = 3
const PRINT_PX: int = 64
const PRINT_N: int = 4
const HOLLOW: Color = Color(0.004, 0.004, 0.004)
const RIM: Color = Color(0.275, 0.275, 0.275)                     # a little water at one edge takes the sky, without hue
const RIM_PX: int = 3
const HAND_SIZE: Vector2i = Vector2i(64, 96)                     # longer than it is wide
const HAND_N: int = 4


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i: int in range(MIST_N):
		_save(_mist(i), "mist_%d.png" % i)
	for i: int in range(PRINT_N):
		_save(_print(i), "print_%d.png" % i)
	if OS.get_cmdline_user_args().has("--hands"):
		for i: int in range(HAND_N):
			_save(_hand(i), "hand_%d.png" % i)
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


## A pad and four toes pressed into mud: one dark solid shape, and along its far side only a thin broken line of light.
func _print(v: int) -> Image:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7 + v
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = v
	noise.frequency = 0.09
	var blobs: Array[Vector4] = [Vector4(0.5, 0.68, 0.26, 0.21), Vector4(0.2, 0.46, 0.10, 0.15),
			Vector4(0.38, 0.27, 0.11, 0.16), Vector4(0.62, 0.27, 0.11, 0.16), Vector4(0.8, 0.46, 0.10, 0.15),
			Vector4(0.37, 0.09, 0.028, 0.07), Vector4(0.63, 0.09, 0.028, 0.07)]      # the last two: claws
	for i: int in range(blobs.size()):
		blobs[i] += Vector4(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03), 0.0, 0.0)
	var depth: PackedFloat32Array = PackedFloat32Array()
	depth.resize(PRINT_PX * PRINT_PX)
	for y: int in range(PRINT_PX):
		for x: int in range(PRINT_PX):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(PRINT_PX)
			p += Vector2(noise.get_noise_2d(x, y), noise.get_noise_2d(y + 100.0, x)) * 0.06
			var a: float = 0.0
			for b: Vector4 in blobs:
				var d: float = Vector2((p.x - b.x) / b.z, (p.y - b.y) / b.w).length()
				a = maxf(a, 1.0 - smoothstep(0.85, 1.15, d))
			depth[y * PRINT_PX + x] = a
	return _shade(depth, Vector2i(PRINT_PX, PRINT_PX), noise)


## A long hand pressed into mud: a narrow palm, four long fingers and a thumb set low to one side, each ending in the
## cut of a claw a little apart from it. Coordinates are in shares of the width, so y runs to HAND_SIZE.y / HAND_SIZE.x.
func _hand(v: int) -> Image:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 107 + v
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 100 + v
	noise.frequency = 0.09
	# strokes from, to, with a radius: palm (two), thumb, four fingers, then the claws
	var from: Array[Vector2] = [Vector2(0.44, 1.30), Vector2(0.58, 1.30), Vector2(0.36, 1.18),
			Vector2(0.33, 0.92), Vector2(0.45, 0.86), Vector2(0.57, 0.86), Vector2(0.68, 0.94)]
	var to: Array[Vector2] = [Vector2(0.42, 0.98), Vector2(0.62, 0.98), Vector2(0.11, 0.90),
			Vector2(0.20, 0.44), Vector2(0.41, 0.28), Vector2(0.62, 0.30), Vector2(0.82, 0.50)]
	var radius: Array[float] = [0.14, 0.13, 0.065, 0.055, 0.055, 0.055, 0.05]
	for i: int in range(2, to.size()):
		to[i] += Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.05, 0.05))
		var along: Vector2 = (to[i] - from[i]).normalized()
		var claw: Vector2 = to[i] + along * (radius[i] + 0.04)
		from.append(claw)
		to.append(claw + along * rng.randf_range(0.07, 0.11))
		radius.append(0.018)
	var depth: PackedFloat32Array = PackedFloat32Array()
	depth.resize(HAND_SIZE.x * HAND_SIZE.y)
	for y: int in range(HAND_SIZE.y):
		for x: int in range(HAND_SIZE.x):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(HAND_SIZE.x)
			p += Vector2(noise.get_noise_2d(x, y), noise.get_noise_2d(y + 100.0, x)) * 0.035
			var a: float = 0.0
			for i: int in range(from.size()):
				var d: float = Geometry2D.get_closest_point_to_segment(p, from[i], to[i]).distance_to(p) / radius[i]
				a = maxf(a, 1.0 - smoothstep(0.8, 1.2, d))
			depth[y * HAND_SIZE.x + x] = a
	return _shade(depth, HAND_SIZE, noise)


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
