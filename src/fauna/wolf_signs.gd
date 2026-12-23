class_name WolfSigns
extends Node3D
## What the grey wolf leaves (game-design.md 8.7): paw prints in the mud where it stood and along the way it took. Dark
## hollows with a faint rim, no two alike: some smeared, a few too large and too far apart. Decals seen only from close by;
## they stay until the next sighting.

const PRINTS: int = 9
const STEP_M: float = 0.55
const SIDE_M: float = 0.12
const SIZE: Vector3 = Vector3(0.17, 0.5, 0.2)
const LARGE: float = 1.5                                          # the prints that are too large ...
const LARGE_EVERY: int = 4
const LONG_STEP: float = 2.1                                      # ... and the stride before one, too long
const SMEAR: float = 1.7
const VARIANTS: int = 4
const TEXTURE_PX: int = 64
const FADE_FROM_M: float = 18.0
const FADE_M: float = 8.0
const HOLLOW: Color = Color(0.004, 0.004, 0.004)
const RIM: Color = Color(0.5, 0.51, 0.53)                           # the water standing at the edge takes the sky
const WET_ROUGHNESS: float = 0.16
const PRESS: float = 6.0                                          # how steep the walls of a print are

static var _albedo: Array[ImageTexture] = []
static var _normal: Array[ImageTexture] = []
static var _wet: ImageTexture


static func make(stage: Node3D, ground: MicletGround, stood: Vector3, reached: Vector3, heading: Vector3) -> WolfSigns:
	var s: WolfSigns = WolfSigns.new()
	s.name = "WolfSigns"
	stage.add_child(s)
	_draw_prints()
	var along: Vector3 = reached - stood
	along.y = 0.0
	var dir: Vector3 = along.normalized() if along.length() > 0.5 else heading
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([roundi(stood.x), roundi(stood.z), "prints"])
	var walked: float = -1.0
	for i: int in range(PRINTS):
		var large: bool = i % LARGE_EVERY == LARGE_EVERY - 1
		walked += STEP_M * (LONG_STEP if large else rng.randf_range(0.75, 1.15))
		var at: Vector3 = stood + dir * walked + side * (SIDE_M * (1.0 if i % 2 == 0 else -1.0) + rng.randf_range(-0.05, 0.05))
		at.y = ground.ground_y(at.x, at.z)
		var variant: int = rng.randi_range(0, VARIANTS - 1)
		var d: Decal = Decal.new()
		d.size = SIZE * (LARGE if large else rng.randf_range(0.85, 1.1))
		d.size.y = SIZE.y
		if rng.randf() < 0.35:
			d.size.z *= SMEAR                  # a paw that slid
		d.texture_albedo = _albedo[variant]
		d.texture_normal = _normal[variant]
		d.texture_orm = _wet
		d.albedo_mix = rng.randf_range(0.75, 1.0)
		d.distance_fade_enabled = true
		d.distance_fade_begin = FADE_FROM_M
		d.distance_fade_length = FADE_M
		d.upper_fade = 0.1
		d.lower_fade = 0.1
		s.add_child(d)
		d.global_position = at
		d.rotation.y = atan2(-dir.x, -dir.z) + rng.randf_range(-0.3, 0.3)
	return s


## A pad and toes pressed into mud, drawn once in a few uneven versions: the hollow, its rim on the far side, its walls.
static func _draw_prints() -> void:
	if not _albedo.is_empty():
		return
	for v: int in range(VARIANTS):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 7 + v
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = v
		noise.frequency = 0.09
		var blobs: Array[Vector4] = [Vector4(0.5, 0.66, 0.24, 0.19), Vector4(0.21, 0.45, 0.09, 0.14),
				Vector4(0.38, 0.27, 0.10, 0.15), Vector4(0.62, 0.27, 0.10, 0.15), Vector4(0.79, 0.45, 0.09, 0.14),
				Vector4(0.37, 0.09, 0.025, 0.07), Vector4(0.63, 0.09, 0.025, 0.07)]      # the last two: claws
		for i: int in range(blobs.size()):
			blobs[i] += Vector4(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.035, 0.035), 0.0, 0.0)
		var depth: PackedFloat32Array = PackedFloat32Array()
		depth.resize(TEXTURE_PX * TEXTURE_PX)
		for y: int in range(TEXTURE_PX):
			for x: int in range(TEXTURE_PX):
				var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(TEXTURE_PX)
				p += Vector2(noise.get_noise_2d(x, y), noise.get_noise_2d(y + 100.0, x)) * 0.09
				var a: float = 0.0
				for b: Vector4 in blobs:
					var d: float = Vector2((p.x - b.x) / b.z, (p.y - b.y) / b.w).length()
					a = maxf(a, 1.0 - smoothstep(0.55, 1.3, d))
				depth[y * TEXTURE_PX + x] = a
		var img: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGBA8)
		var normal: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGBA8)
		for y: int in range(TEXTURE_PX):
			for x: int in range(TEXTURE_PX):
				var row: int = y * TEXTURE_PX
				var here: float = depth[row + x]
				var dx: float = depth[row + mini(x + 1, TEXTURE_PX - 1)] - depth[row + maxi(x - 1, 0)]
				var dy: float = depth[mini(y + 1, TEXTURE_PX - 1) * TEXTURE_PX + x] - depth[maxi(y - 1, 0) * TEXTURE_PX + x]
				# the rim: ground pushed up just past the hollow's forward wall, broken by the noise
				var rim: float = clampf((depth[mini(y + 5, TEXTURE_PX - 1) * TEXTURE_PX + x] - here) * 2.4, 0.0, 1.0)
				rim *= clampf(0.7 + noise.get_noise_2d(x * 3.0, y * 3.0), 0.0, 1.0)
				var tone: Color = HOLLOW.lerp(RIM, rim)
				img.set_pixel(x, y, Color(tone, maxf(here * 0.95, rim * 0.85)))
				var n: Vector3 = Vector3(dx * PRESS, -dy * PRESS, 1.0).normalized()
				normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
		img.generate_mipmaps()
		normal.generate_mipmaps()
		_albedo.append(ImageTexture.create_from_image(img))
		_normal.append(ImageTexture.create_from_image(normal))
	var wet: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	wet.fill(Color(1.0, WET_ROUGHNESS, 0.0, 1.0))
	_wet = ImageTexture.create_from_image(wet)
