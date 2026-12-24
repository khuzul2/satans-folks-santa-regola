class_name WolfSigns
extends Node3D
## What the grey wolf leaves (game-design.md 8.7): prints in the mud where it stood and along the way it took, a long hand
## with claw marks and a small three-clawed hind foot, turn about. Black presses with a rim of squeezed-up mud on one side and the claws as slits, no two alike: some smeared, a few too large and too far apart. Decals seen only from close by;
## they stay until the next sighting.

const PRINTS: int = 9
const STEP_M: float = 0.55
const SIDE_M: float = 0.12
const HAND: Vector3 = Vector3(0.18, 0.5, 0.36)                    # four fingers about 0.17 m wide, the claws well in front
const FOOT: Vector3 = Vector3(0.11, 0.5, 0.15)
const LARGE: float = 1.85                                         # the prints that are too large
const LARGE_EVERY: int = 4
const LONG_AT: int = 5                                            # the one stride that is far too long ...
const LONG_STEP: float = 3.0                                      # ... in ordinary strides
const SMEAR: float = 1.28
const FADE_FROM_M: float = 18.0
const FADE_M: float = 8.0

# black presses with a rim of squeezed-up mud on one side and the claws as slits, painted offline
# (tools/forge/paint_haunt.gd): two hands, then two hind feet, each with its roughness and its normal map
const PRINT_TEXTURES: Array[Texture2D] = [preload("res://assets/forged/textures/haunt/print_0.png"),
		preload("res://assets/forged/textures/haunt/print_1.png"), preload("res://assets/forged/textures/haunt/print_2.png"),
		preload("res://assets/forged/textures/haunt/print_3.png")]
const PRINT_ORM: Array[Texture2D] = [preload("res://assets/forged/textures/haunt/print_0_orm.png"),
		preload("res://assets/forged/textures/haunt/print_1_orm.png"), preload("res://assets/forged/textures/haunt/print_2_orm.png"),
		preload("res://assets/forged/textures/haunt/print_3_orm.png")]
const PRINT_NORMALS: Array[Texture2D] = [preload("res://assets/forged/textures/haunt/print_0_n.png"),
		preload("res://assets/forged/textures/haunt/print_1_n.png"), preload("res://assets/forged/textures/haunt/print_2_n.png"),
		preload("res://assets/forged/textures/haunt/print_3_n.png")]


static func make(stage: Node, ground: MicletGround, stood: Vector3, reached: Vector3, heading: Vector3) -> WolfSigns:
	var s: WolfSigns = WolfSigns.new()
	s.name = "WolfSigns"
	stage.add_child(s)
	var along: Vector3 = reached - stood
	along.y = 0.0
	var dir: Vector3 = along.normalized() if along.length() > 0.5 else heading
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([roundi(stood.x), roundi(stood.z), "prints"])
	var walked: float = -1.0
	for i: int in range(PRINTS):
		var large: bool = i % LARGE_EVERY == LARGE_EVERY - 1
		walked += STEP_M * (LONG_STEP if i == LONG_AT else rng.randf_range(0.75, 1.15))
		var at: Vector3 = stood + dir * walked + side * (SIDE_M * (1.0 if i % 2 == 0 else -1.0) + rng.randf_range(-0.05, 0.05))
		at.y = ground.ground_y(at.x, at.z)
		var hind: bool = i % 2 == 1
		var variant: int = (2 if hind else 0) + rng.randi_range(0, 1)
		var shape: Vector3 = FOOT if hind else HAND
		var d: Decal = Decal.new()
		d.size = shape * (LARGE if large else rng.randf_range(0.85, 1.1))
		d.size.y = shape.y
		if rng.randf() < 0.35:
			d.size.z *= SMEAR                  # a paw that slid
		d.texture_albedo = PRINT_TEXTURES[variant]
		d.texture_orm = PRINT_ORM[variant]
		d.texture_normal = PRINT_NORMALS[variant]
		d.distance_fade_enabled = true
		d.distance_fade_begin = FADE_FROM_M
		d.distance_fade_length = FADE_M
		d.upper_fade = 0.1
		d.lower_fade = 0.1
		s.add_child(d)
		d.global_position = at
		d.rotation.y = atan2(-dir.x, -dir.z) + rng.randf_range(-0.3, 0.3)
	return s
