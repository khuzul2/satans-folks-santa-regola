class_name WolfSigns
extends Node3D
## What the grey wolf leaves (game-design.md 8.7): a few paw prints in the ground where it stood and along the way it took.
## Pressed, wet decals: dark at night, their rims and water catch the lantern. Seen only from close by; they stay until
## the next sighting.

const PRINTS: int = 9
const STEP_M: float = 0.55
const SIDE_M: float = 0.11
const SIZE: Vector3 = Vector3(0.16, 0.5, 0.19)
const TEXTURE_PX: int = 64
const FADE_FROM_M: float = 18.0
const FADE_M: float = 8.0
const MUD: Color = Color(0.22, 0.23, 0.25, 0.9)                 # the water in them takes the pale sky; on black mud a dark print is lost
const WET_ROUGHNESS: float = 0.16
const PRESS: float = 5.0                                          # how steep the walls of a print are

static var _texture: ImageTexture
static var _normal: ImageTexture
static var _wet: ImageTexture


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
		d.texture_normal = _normal
		d.texture_orm = _wet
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


## A pad, four toes and their claws, drawn once, with the walls of the hollow and the water standing in it.
static func _print_texture() -> ImageTexture:
	if _texture != null:
		return _texture
	var blobs: Array[Vector4] = [Vector4(0.5, 0.68, 0.23, 0.18), Vector4(0.20, 0.45, 0.09, 0.13),
			Vector4(0.38, 0.26, 0.10, 0.14), Vector4(0.62, 0.26, 0.10, 0.14), Vector4(0.80, 0.45, 0.09, 0.13),
			Vector4(0.16, 0.27, 0.022, 0.05), Vector4(0.37, 0.07, 0.022, 0.05), Vector4(0.63, 0.07, 0.022, 0.05),
			Vector4(0.84, 0.27, 0.022, 0.05)]                      # the last four: claws
	var img: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGBA8)
	var depth: PackedFloat32Array = PackedFloat32Array()
	depth.resize(TEXTURE_PX * TEXTURE_PX)
	for y: int in range(TEXTURE_PX):
		for x: int in range(TEXTURE_PX):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(TEXTURE_PX)
			p += Vector2(sin(p.y * 41.0), sin(p.x * 37.0)) * 0.012       # a ragged edge: soft mud, not a stamp
			var a: float = 0.0
			for b: Vector4 in blobs:
				var d: float = Vector2((p.x - b.x) / b.z, (p.y - b.y) / b.w).length()
				a = maxf(a, 1.0 - smoothstep(0.6, 1.2, d))
			depth[y * TEXTURE_PX + x] = a
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var normal: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGBA8)
	for y: int in range(TEXTURE_PX):
		for x: int in range(TEXTURE_PX):
			var row: int = y * TEXTURE_PX
			var dx: float = depth[row + mini(x + 1, TEXTURE_PX - 1)] - depth[row + maxi(x - 1, 0)]
			var dy: float = depth[mini(y + 1, TEXTURE_PX - 1) * TEXTURE_PX + x] - depth[maxi(y - 1, 0) * TEXTURE_PX + x]
			var n: Vector3 = Vector3(dx * PRESS, -dy * PRESS, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	var wet: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	wet.fill(Color(1.0, WET_ROUGHNESS, 0.0, 1.0))
	img.generate_mipmaps()
	normal.generate_mipmaps()
	_texture = ImageTexture.create_from_image(img)
	_normal = ImageTexture.create_from_image(normal)
	_wet = ImageTexture.create_from_image(wet)
	return _texture
