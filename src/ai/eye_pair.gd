class_name EyePair
extends Node3D
## A pair of glowing eyes (the shades of Red Eyes in the Night, game-design.md 8.8): two small unshaded emissive spheres a hand apart.
## The same node is the tell (pairs standing out in the dark at 20 to 40 m) and the face of the shade that later comes out of it.

var glow: Color = Color(1.0, 0.08, 0.04, 1.0)
var open: bool = true
var _left: MeshInstance3D
var _right: MeshInstance3D
var _material: StandardMaterial3D


static func make(p_glow: Color, size_m: float) -> EyePair:
	var e: EyePair = EyePair.new()
	e.glow = p_glow
	e._build(size_m)
	return e


func _build(size_m: float) -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = glow
	_material.emission_enabled = true
	_material.emission = glow
	_material.emission_energy_multiplier = 3.0
	_material.disable_receive_shadows = true
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = size_m
	sphere.height = size_m * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = _material
	for side: float in [-1.0, 1.0]:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = sphere
		mi.position = Vector3(side * size_m * 2.6, 0.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if side < 0.0:
			_left = mi
		else:
			_right = mi


## Eyes shut or open (a blink, or the pair going out before it comes back elsewhere).
func set_open(value: bool) -> void:
	open = value
	_left.visible = value
	_right.visible = value


## Brightness 0..1 (the pairs of the tell fade up one by one).
func set_level(level: float) -> void:
	_material.emission_energy_multiplier = 3.0 * clampf(level, 0.0, 1.0)
	_material.albedo_color = Color(glow.r, glow.g, glow.b, 1.0) * clampf(level, 0.0, 1.0)
