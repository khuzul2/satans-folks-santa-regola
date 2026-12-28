class_name DreamVillage
extends Node3D
## The real village, upside down above the Dream (PM1-D1): the baked building meshes of
## scenes/world/buildings hung from a dark underside of ground, at varied distances, fading into the haze. Each
## building type is one MultiMesh (so one draw per surface per type); a subset gets its window-glow mesh, lit, so
## only a few windows burn, irregularly. The church (the bell tower) is among them. It is on its own render layer,
## which the moon does not light: the houses stay dark against the haze.

const DIR: String = "res://scenes/world/buildings/%s"
const TYPES: Array[String] = ["poi_house_1", "poi_house_2", "poi_house_3", "poi_house_4", "poi_house_5",
		"poi_house_6", "poi_house_7", "poi_house_8", "poi_rectory", "poi_priest_house", "poi_smith"]
const CHURCH: String = "poi_church"
const SEED: int = 4242
const GROUND_Y: float = 46.0
const GROUND_RADIUS: float = 330.0
const COUNT: int = 28
const LIT_FRACTION: float = 0.3
## The cold tone laid over the underside of the ground.
const GROUND_TONE: Color = Color(0.72, 0.92, 1.12)


## Another place (DreamTown) hangs its own sky: higher or lower, and clear round something of its own.
var ground_y: float = GROUND_Y
var count: int = COUNT
var clear_at: Vector2 = Vector2.ZERO
var clear_m: float = 0.0
var reach_m: Vector2 = Vector2(26.0, 150.0)
var ground_tone: Color = GROUND_TONE
var lit_fraction: float = LIT_FRACTION
var size_range: Vector2 = Vector2(1.5, 2.1)
var sag: float = 1.0                        # how far a house may hang above or below the underside
var lane_at: Vector2 = Vector2.ZERO         # a round way left free of houses (they hang beyond it) (DreamSkyWolf): its middle...
var lane_m: float = 0.0                     # ...radius...
var lane_half_m: float = 0.0                # ...and half width; 0: none


class Item extends RefCounted:
	var xf: Transform3D
	var lit: bool


func build() -> void:
	name = "InvertedVillage"
	_build_ground()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var per_type: Dictionary[String, Array] = {}
	for i: int in range(count):
		var type_name: String = TYPES[rng.randi_range(0, TYPES.size() - 1)]
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(reach_m.x, reach_m.y)
		if i == 0:                                # the church, with its tower, ahead and to the right
			type_name = CHURCH
			ang = -1.15
			dist = 85.0
		elif i == 1:                              # a second one far off to the left
			type_name = CHURCH
			ang = -2.5
			dist = 130.0
		var at: Vector3 = Vector3(cos(ang) * dist, ground_y + rng.randf_range(-1.0, 1.0) * sag, -20.0 + sin(ang) * dist)
		var basis: Basis = Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		basis = basis.scaled(Vector3.ONE * rng.randf_range(size_range.x, size_range.y))
		var item: Item = Item.new()
		item.xf = Transform3D(basis, at)
		item.lit = rng.randf() < lit_fraction
		if clear_m > 0.0 and Vector2(at.x, at.z).distance_to(clear_at) < clear_m:
			continue
		if lane_half_m > 0.0:
			item.xf.origin = _off_lane(at)
		if not per_type.has(type_name):
			per_type[type_name] = []
		per_type[type_name].append(item)
	for type_name: String in per_type:
		_add_type(type_name, per_type[type_name])


## A house that would hang in the way goes out beyond it, where it hides nothing that walks there; the sky stays full.
func _off_lane(at: Vector3) -> Vector3:
	var out: Vector2 = Vector2(at.x, at.z) - lane_at
	var far: float = out.length()
	var inner: float = lane_m - lane_half_m
	if far <= inner or far >= lane_m + lane_half_m:
		return at
	var to: Vector2 = lane_at + out.normalized() * (lane_m + lane_half_m + (far - inner) * 0.5)
	return Vector3(to.x, at.y, to.y)


func _add_type(type_name: String, items: Array) -> void:
	var mesh: ArrayMesh = load(DIR % (type_name + "_mesh.res")) as ArrayMesh
	if mesh == null:
		return
	var xfs: Array[Transform3D] = []
	var lit_xfs: Array[Transform3D] = []
	for item: Item in items:
		xfs.append(item.xf)
		if item.lit:
			lit_xfs.append(item.xf)
	_multi(type_name, mesh, xfs, false)
	var glow_path: String = DIR % (type_name + "_glow.res")
	if not lit_xfs.is_empty() and ResourceLoader.exists(glow_path):
		_multi(type_name + "_glow", load(glow_path) as ArrayMesh, lit_xfs, true)


func _multi(node_name: String, mesh: Mesh, xfs: Array[Transform3D], glow: bool) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.layers = DreamWorld.VILLAGE_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-400.0, ground_y - 40.0, -420.0), Vector3(800.0, 60.0, 800.0))
	if glow:
		node.set_instance_shader_parameter(&"night_level", 1.0)
	add_child(node)


## The underside of the village's ground: a dark disc the buildings hang from.
func _build_ground() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(GROUND_RADIUS * 2.0, GROUND_RADIUS * 2.0)
	plane.orientation = PlaneMesh.FACE_Y
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = ground_tone
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var tex: NoiseTexture2D = NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	tex.color_ramp = _ramp()
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(8.0, 8.0, 1.0)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Underside"
	node.mesh = plane
	node.material_override = mat
	node.layers = DreamWorld.VILLAGE_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(0.0, ground_y, -20.0)
	add_child(node)


func _ramp() -> Gradient:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(0.14, 0.09, 0.06), Color(0.30, 0.20, 0.135), Color(0.46, 0.32, 0.22)])
	return g
