class_name WolfSigns
extends Node3D
## What the grey wolf leaves (game-design.md 8.7): a few paw prints in the ground where it stood and along the way it took.
## Plain decals, seen only from close by; they stay until the next sighting.

const PRINTS: int = 9
const STEP_M: float = 0.55
const SIDE_M: float = 0.11
const SIZE: Vector3 = Vector3(0.15, 0.5, 0.17)
const TEXTURE_PX: int = 64
const FADE_FROM_M: float = 18.0
const FADE_M: float = 8.0
const MUD: Color = Color(0.012, 0.011, 0.010, 0.85)

static var _texture: ImageTexture


static func make(stage: Node3D, ground: MicletGround, stood: Vector3, reached: Vector3, heading: Vector3) -> WolfSigns:
	var s: WolfSigns = WolfSigns.new()
	s.name = "WolfSigns"
	stage.add_child(s)
	var along: Vector3 = reached - stood
	along.y = 0.0
	var dir: Vector3 = along.normalized() if along.length() > 0.5 else heading
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	for i: int in range(PRINTS):
		var at: Vector3 = stood + dir * (STEP_M * float(i) - 1.0) + side * (SIDE_M if i % 2 == 0 else -SIDE_M)
		at.y = ground.ground_y(at.x, at.z)
		var d: Decal = Decal.new()
		d.size = SIZE
		d.texture_albedo = _print_texture()
		d.modulate = MUD
		d.distance_fade_enabled = true
		d.distance_fade_begin = FADE_FROM_M
		d.distance_fade_length = FADE_M
		d.upper_fade = 0.1
		d.lower_fade = 0.1
		s.add_child(d)
		d.global_position = at
		d.rotation.y = atan2(-dir.x, -dir.z)
	return s


## A pad and four toes, drawn once.
static func _print_texture() -> ImageTexture:
	if _texture != null:
		return _texture
	var img: Image = Image.create(TEXTURE_PX, TEXTURE_PX, true, Image.FORMAT_RGBA8)
	var blobs: Array[Vector4] = [Vector4(0.5, 0.66, 0.24, 0.20), Vector4(0.18, 0.42, 0.10, 0.13),
			Vector4(0.37, 0.22, 0.11, 0.14), Vector4(0.63, 0.22, 0.11, 0.14), Vector4(0.82, 0.42, 0.10, 0.13)]
	for y: int in range(TEXTURE_PX):
		for x: int in range(TEXTURE_PX):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(TEXTURE_PX)
			var a: float = 0.0
			for b: Vector4 in blobs:
				var d: float = Vector2((p.x - b.x) / b.z, (p.y - b.y) / b.w).length()
				a = maxf(a, 1.0 - smoothstep(0.75, 1.05, d))
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	_texture = ImageTexture.create_from_image(img)
	return _texture
