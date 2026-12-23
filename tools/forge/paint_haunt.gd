extends Node
## Paints the small textures of the grey wolf's haunting (MOOD-14) once, offline: the mist drift and the paw prints.
##   python tools/gd.py tool res://tools/forge/paint_haunt.tscn
## Seeded noise only, so the same run gives the same files.

const OUT: String = "res://assets/forged/textures/haunt"
const MIST_SIZE: Vector2i = Vector2i(256, 64)
const MIST_N: int = 3
const PRINT_PX: int = 64
const PRINT_N: int = 4
const HOLLOW: Color = Color(0.004, 0.004, 0.004)
const RIM: Color = Color(0.275, 0.275, 0.275)                     # a little water at one edge takes the sky, without hue
const RIM_PX: int = 3


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i: int in range(MIST_N):
		_save(_mist(i), "mist_%d.png" % i)
	for i: int in range(PRINT_N):
		_save(_print(i), "print_%d.png" % i)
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
	var img: Image = Image.create(PRINT_PX, PRINT_PX, false, Image.FORMAT_RGBA8)
	for y: int in range(PRINT_PX):
		for x: int in range(PRINT_PX):
			var here: float = depth[y * PRINT_PX + x]
			# the rim: just past the shape's forward edge (up the picture) and nowhere else, broken by the noise
			var rim: float = maxf(depth[mini(y + RIM_PX, PRINT_PX - 1) * PRINT_PX + x] - here, 0.0)
			rim *= smoothstep(0.0, 0.25, noise.get_noise_2d(x * 2.5, y * 2.5))
			img.set_pixel(x, y, Color(HOLLOW.lerp(RIM, rim * (1.0 - here)), maxf(here, rim * 0.8)))
	return img
