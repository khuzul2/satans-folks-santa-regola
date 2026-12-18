class_name DreamDressing
extends Node3D
## What fills the Dream besides the church (PM1-D1), per look:
##   both    candle flames on the altar, drifting motes (MIRROR: pale, sparse; SMOKE: embers and ash)
##   SMOKE   church fragments floating at different heights, slowly turning; amber glows far off in the smoke
## Fragment meshes are baked once (one ArrayMesh per piece) and shared.

const PROP: String = "res://assets/library/%s/models/props/%s/lowpoly_prop_%s_%s_unrigged.glb"
const KIT: String = "res://assets/library/quaternius-modular-ruins/models/structures/quaternius-modular-ruins/lowpoly_structure_quaternius-modular-ruins_%s_unrigged.glb"
const FLAME_SHADER: String = "res://shaders/dream_flame.gdshader"
const GLOW_SHADER: String = "res://shaders/dream_glow.gdshader"
const MAT_PLANKS: String = "res://assets/forged/materials/mat_planks.tres"
## Cosmetic placement only: a fixed seed per builder, never the game's saved random streams.
const SEED: int = 1347

static var _pieces: Dictionary[String, ArrayMesh] = {}

class Fragment extends RefCounted:
	var node: Node3D
	var base: Vector3
	var phase: float
	var spin: float
	var tilt: float


class Spec extends RefCounted:
	var mesh: String
	var scale: float
	var n: int

	func _init(p_mesh: String, p_scale: float, p_n: int) -> void:
		mesh = p_mesh
		scale = p_scale
		n = p_n


var fragments: Array[Fragment] = []
var kind: DreamLook.Kind = DreamLook.Kind.MIRROR
var _t: float = 0.0
var _calm: float = 1.0


func build(p_kind: DreamLook.Kind, altar: Vector3) -> void:
	kind = p_kind
	name = "Dressing"
	_build_flames(altar)
	_build_motes()
	if kind == DreamLook.Kind.SMOKE:
		_build_fragments()
		_build_far_candles()


func _process(delta: float) -> void:
	_t += delta
	for f: Fragment in fragments:
		f.node.rotation.y += delta * f.spin * _calm
		f.node.rotation.x = sin(_t * 0.11 + f.phase) * f.tilt
		f.node.rotation.z = cos(_t * 0.09 + f.phase * 1.3) * f.tilt * 0.7
		f.node.position = f.base + Vector3(0.0, sin(_t * 0.23 + f.phase) * 0.35 * _calm, 0.0)


## Fewer, slower movements when the player asked for reduced motion.
func set_calm(v: float) -> void:
	_calm = v


static func _rng(salt: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED + salt
	return rng


# --- flames --------------------------------------------------------------------------------------------

func _build_flames(altar: Vector3) -> void:
	var shader: Shader = load(FLAME_SHADER) as Shader
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.16, 0.30)
	var rng: RandomNumberGenerator = _rng(1)
	var spots: Array[Vector3] = []
	for sx: float in [-0.6, 0.6]:
		spots.append(altar + Vector3(sx, 1.07 + 0.30, 0.0))
		spots.append(altar + Vector3(sx + 0.13, 1.07 + 0.22, 0.06))
		spots.append(altar + Vector3(sx - 0.1, 1.07 + 0.20, -0.07))
	for at: Vector3 in spots:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter(&"intensity", 2.6)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Flame"
		mi.mesh = quad
		mi.material_override = mat
		mi.layers = DreamWorld.RENDER_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at
		mi.set_instance_shader_parameter(&"flame_phase", rng.randf())
		add_child(mi)


# --- motes / embers ------------------------------------------------------------------------------------

func _build_motes() -> void:
	var smoke: bool = kind == DreamLook.Kind.SMOKE
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = "Embers" if smoke else "Motes"
	p.amount = 260 if smoke else 170
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.visibility_aabb = AABB(Vector3(-34.0, -1.0, -62.0), Vector3(68.0, 26.0, 80.0))
	p.layers = DreamWorld.RENDER_LAYER
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0.0, 0.2, -22.0)
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 0.2, 38.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 14.0
	pm.initial_velocity_min = 0.35 if smoke else 0.15
	pm.initial_velocity_max = 0.9 if smoke else 0.45
	pm.gravity = Vector3(0.0, 0.0, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.9 if smoke else 0.5
	pm.turbulence_noise_scale = 3.5
	pm.turbulence_influence_min = 0.04
	pm.turbulence_influence_max = 0.12
	pm.scale_min = 0.5
	pm.scale_max = 1.6 if smoke else 1.2
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.05, 0.05) if smoke else Vector2(0.035, 0.035)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(3.2, 1.2, 0.35) if smoke else Color(0.9, 0.75, 0.55)
	mat.disable_fog = true
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)


# --- fragments -----------------------------------------------------------------------------------------

func _build_fragments() -> void:
	var rng: RandomNumberGenerator = _rng(2)
	var pack: String = "quaternius-fantasy-props-megakit"
	var village: String = "quaternius-medieval-village"
	var graves: String = "kenney-graveyard-kit"
	var list: Array[Spec] = [
		Spec.new("pew", 1.0, 5),
		Spec.new(PROP % [pack, pack, pack, "candle-stick-triple"], 3.0, 4),
		Spec.new(PROP % [pack, pack, pack, "candle-stick-stand"], 2.4, 3),
		Spec.new(PROP % [village, village, village, "bell"], 1.8, 2),
		Spec.new(KIT % "arch-gothic", 1.0, 4),
		Spec.new(KIT % "column-round-short", 1.0, 3),
		Spec.new(KIT % "wall-arch-gothic", 0.8, 2),
		Spec.new(KIT % "window-open-double", 0.9, 2),
		Spec.new(PROP % [graves, graves, graves, "gravestone-cross-large"], 1.6, 2),
	]
	_build_featured(village)
	for entry: Spec in list:
		var mesh: ArrayMesh = piece_mesh(entry.mesh)
		if mesh == null:
			continue
		for i: int in range(entry.n):
			# ring of heights and distances: some inside the nave, most out in the smoke
			var side: float = -1.0 if rng.randf() < 0.5 else 1.0
			var x: float = side * rng.randf_range(2.5, 20.0)
			var z: float = rng.randf_range(-52.0, 4.0)
			var y: float = rng.randf_range(1.6, 14.0)
			if absf(x) < 3.2 and z > -40.0:
				x = side * rng.randf_range(3.6, 8.0)         # keep the walking line clear
			var node: MeshInstance3D = MeshInstance3D.new()
			node.name = "Fragment"
			node.mesh = mesh
			node.layers = DreamWorld.RENDER_LAYER
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.scale = Vector3.ONE * entry.scale * rng.randf_range(0.85, 1.25)
			node.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, TAU), rng.randf_range(-0.4, 0.4))
			var f: Fragment = Fragment.new()
			f.node = node
			f.base = Vector3(x, y, z)
			f.phase = rng.randf_range(0.0, TAU)
			f.spin = rng.randf_range(-0.12, 0.12)
			f.tilt = rng.randf_range(0.04, 0.22)
			node.position = f.base
			add_child(node)
			fragments.append(f)


## Fragments placed on purpose, so the standard views have something drifting in them.
func _build_featured(village: String) -> void:
	var picks: Array[Spec] = [Spec.new("pew", 1.0, 1), Spec.new(PROP % [village, village, village, "bell"], 2.6, 1)]
	var spots: Array[Vector3] = [Vector3(-1.9, 2.0, -0.5), Vector3(0.9, 3.7, DreamWorld.TOWER_Z + 3.0)]
	for i: int in range(picks.size()):
		var mesh: ArrayMesh = piece_mesh(picks[i].mesh)
		if mesh == null:
			continue
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Featured"
		node.mesh = mesh
		node.layers = DreamWorld.RENDER_LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.scale = Vector3.ONE * picks[i].scale
		var f: Fragment = Fragment.new()
		f.node = node
		f.base = spots[i]
		f.phase = 1.0 + float(i) * 2.0
		f.spin = 0.28 if i == 1 else -0.18
		f.tilt = 0.08
		node.position = f.base
		add_child(node)
		fragments.append(f)


## A baked, cached mesh of a library model (or of the Dream's pew).
static func piece_mesh(path: String) -> ArrayMesh:
	if _pieces.has(path):
		return _pieces[path]
	var root: Node3D = Node3D.new()
	if path == "pew":
		_pew(root)
	else:
		if not ResourceLoader.exists(path):
			root.free()
			return null
		var inst: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(inst)
	var mesh: ArrayMesh = DreamWorld.bake(root)
	root.free()
	_pieces[path] = mesh
	return mesh


static func _pew(root: Node3D) -> void:
	var mat: Material = load(MAT_PLANKS) as Material
	var sizes: Array[Vector3] = [Vector3(2.2, 0.08, 0.5), Vector3(2.2, 0.55, 0.07), Vector3(0.08, 0.45, 0.5), Vector3(0.08, 0.45, 0.5)]
	var at: Array[Vector3] = [Vector3(0.0, 0.45, 0.0), Vector3(0.0, 0.8, 0.28), Vector3(-1.05, 0.22, 0.0), Vector3(1.05, 0.22, 0.0)]
	for i: int in range(sizes.size()):
		var box: BoxMesh = BoxMesh.new()
		box.size = sizes[i]
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = mat
		mi.position = at[i]
		root.add_child(mi)


# --- far candles ---------------------------------------------------------------------------------------

func _build_far_candles() -> void:
	var rng: RandomNumberGenerator = _rng(3)
	var count: int = 26
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = count
	for i: int in range(count):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(34.0, 120.0)
		var at: Vector3 = Vector3(cos(ang) * dist, rng.randf_range(1.0, 14.0), -20.0 + sin(ang) * dist)
		var size: float = rng.randf_range(1.2, 3.0) * (dist / 60.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.5, 1.0), 0.0, 0.0))
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(GLOW_SHADER) as Shader
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "FarCandles"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = DreamWorld.RENDER_LAYER
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-130.0, -2.0, -150.0), Vector3(260.0, 30.0, 260.0))
	add_child(mmi)
