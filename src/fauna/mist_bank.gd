class_name MistBank
extends Node3D
## The low pale bank that hangs behind the grey wolf while it is there (game-design.md 8.7): a few soft cards between the
## trees, without hue, unlit and out of the world's fog, so no global night value is touched. It grows in, and fades out by
## itself after release(). Nothing of it exists between sightings.

const TEXTURE_PX: int = 96

static var _textures: Array[ImageTexture] = []

var tuning: MicletTuning
var strength: float = 0.0               # 0 nothing .. 1 full

var _materials: Array[StandardMaterial3D] = []
var _released: bool = false


## A bank behind `feet` as seen from `eye`; `ground` gives the height under each card.
static func make(stage: Node3D, ground: MicletGround, feet: Vector3, eye: Vector3, p_tuning: MicletTuning) -> MistBank:
	var b: MistBank = MistBank.new()
	b.name = "MistBank"
	b.tuning = p_tuning
	stage.add_child(b)
	b._build(ground, feet, eye)
	b.set_strength(0.0)
	return b


func _build(ground: MicletGround, feet: Vector3, eye: Vector3) -> void:
	var away: Vector3 = Vector3(feet.x - eye.x, 0.0, feet.z - eye.z).normalized()
	var across: Vector3 = Vector3(-away.z, 0.0, away.x)
	for i: int in range(tuning.mist_behind_m.size()):
		var at: Vector3 = feet + away * tuning.mist_behind_m[i] + across * tuning.mist_side_m[i]
		# the card's foot follows the ground, never far under the wolf's: a dip must not swallow the bank
		at.y = maxf(ground.ground_y(at.x, at.z), feet.y - 0.3) + tuning.mist_centre_m
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.disable_fog = true
		material.disable_receive_shadows = true
		material.proximity_fade_enabled = true          # no hard line where it cuts the ground or a trunk
		material.proximity_fade_distance = tuning.mist_soft_m
		material.albedo_texture = _noise_texture(i)
		material.albedo_color = Color(tuning.mist_color, 0.0)
		var quad: QuadMesh = QuadMesh.new()
		quad.size = tuning.mist_size_m
		quad.material = material
		var card: MeshInstance3D = MeshInstance3D.new()
		card.mesh = quad
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(card)
		card.global_position = at
		card.rotation.y = atan2(-away.x, -away.z)
		_materials.append(material)


func set_strength(s: float) -> void:
	strength = clampf(s, 0.0, 1.0)
	for m: StandardMaterial3D in _materials:
		m.albedo_color = Color(tuning.mist_color, tuning.mist_alpha * strength)
	visible = strength > 0.0


## The wolf is gone: the bank thins away and frees itself.
func release() -> void:
	_released = true


func _physics_process(delta: float) -> void:
	if not _released:
		return
	set_strength(strength - delta / maxf(tuning.mist_out_s, 0.01))
	if strength <= 0.0:
		queue_free()


## A soft oval broken up by noise, white with the shape in its alpha.
static func _noise_texture(variant: int) -> ImageTexture:
	while _textures.size() <= variant:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = 31 + _textures.size() * 17
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.045
		var img: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGBA8)
		for y: int in range(TEXTURE_PX):
			for x: int in range(TEXTURE_PX):
				var p: Vector2 = Vector2(x + 0.5, y + 0.5) / float(TEXTURE_PX) * 2.0 - Vector2.ONE
				var oval: float = 1.0 - smoothstep(0.25, 1.0, p.length())
				var body: float = clampf(0.85 + noise.get_noise_2d(x, y * 2.2) * 0.6, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, oval * body))
		img.generate_mipmaps()
		_textures.append(ImageTexture.create_from_image(img))
	return _textures[variant]
