class_name BrewThings
extends Node3D
## The things of a bench (studio/craft/plan.md section 4): mortar, coals, pan, vial and pot from scenes/props/craft, what goes into the mortar, and what
## runs, steams, glows and crumbles there. BrewMotion says where each is; here is how it looks. A thing whose scene is not there is left out: nothing
## stands in for it.

const DIR: String = "res://scenes/props/craft/"
const STEAM_SHADER: String = "res://shaders/craft_steam.gdshader"
const DEAD_GLOW: float = 0.2                 # of the coals when nobody blows on them
const GRIST_FOOT: float = 0.041              # the bed of the mortar's bowl
const STEAM_LAYER: int = 1 << 4               # the coals a hand's breadth under it would make a flame of the steam (CorpseCandle leaves its tallow out so)
const EMBER_COLOUR: Color = Color(1.0, 0.40, 0.11)

var view: BrewViewTuning
var mortar: Node3D
var coals: Node3D
var pan: Node3D
var vial: Node3D
var pot: Node3D
var pestle: Node3D                           # in the mortar
var stream: PourStream

var _rest: Dictionary[Node3D, Transform3D] = {}
var _materials: Dictionary[Node, Array] = {}
var _steam: CPUParticles3D
var _steam_mat: ShaderMaterial
var _crumbs: CPUParticles3D
var _crumbs_mat: StandardMaterial3D
var _sparks: CPUParticles3D
var _ashes: CPUParticles3D
var _ember: OmniLight3D
var _glow: float = 0.0                       # as it is seen: behind the breath, and never still
var _time: float = 0.0
var _asleep: bool = false                    # left as it was; tidied once nobody looks


static func scene(thing: String) -> Node3D:
	var path: String = DIR + thing + ".tscn"
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


func setup(p_view: BrewViewTuning) -> void:
	view = p_view
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # moved in the frame, with the hands that hold them
	mortar = _add("mortar", view.mortar_at)
	coals = _add("coals_dish", view.coals_at)
	pan = _add("brew_pan", seat())
	vial = _add("vial", view.vial_at)
	pot = _add("paste_pot", view.pot_at)
	pestle = part(mortar, "Pestle")
	set_param(vial, "Liquid", &"value", view.vial_value)
	set_param(vial, "Liquid", &"hue_keep", view.vial_hue_keep)
	set_param(pan, "Liquid", &"value", view.pan_value)
	var broth: MeshInstance3D = part(pan, "Liquid") as MeshInstance3D
	if broth != null:
		broth.layers = STEAM_LAYER                       # the pan's iron is between it and the coals; tipped before them it would burn out
	set_param(pan, "Liquid", &"hue_keep", view.pan_hue_keep)
	reset()


func _add(thing: String, at: Vector3) -> Node3D:
	var node: Node3D = scene(thing)
	if node != null:
		node.name = thing
		node.position = at
		add_child(node)
		_rest[node] = node.transform
		for moved: String in ["Pestle", "Cork", "Lid", "Grist"]:
			var own: Node3D = part(node, moved)
			if own != null:
				_rest[own] = own.transform
	return node


static func part(thing: Node3D, part_name: String) -> Node3D:
	return thing.find_child(part_name, true, false) as Node3D if thing != null else null


## Where `node` lies when nobody brews, its parent's frame.
func rest_of(node: Node3D) -> Transform3D:
	return _rest.get(node, Transform3D.IDENTITY)


## The vessel the brew goes into: the pot for a paste, the vial for the rest; null while neither is there.
func vessel(output_id: StringName) -> Node3D:
	return pot if view.pot_outputs.has(output_id) else vial


func vessel_at(output_id: StringName) -> Vector3:
	return view.pot_at if view.pot_outputs.has(output_id) else view.vial_at


## Where the pan stands over the coals.
func seat() -> Vector3:
	var mark: Node3D = part(coals, "PanSeat")
	return in_bench(mark).origin if mark != null else view.coals_at + Vector3(0.0, view.seat_height, 0.0)


## The frame of a node of these things in the bench's.
func in_bench(node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var at: Node3D = node
	while at != null and at != self:
		xf = at.transform * xf
		at = at.get_parent() as Node3D
	return xf


## Puts a part (pestle, cork, lid) where it is wanted in the bench's frame, whatever its thing does.
func put_part(own: Node3D, want: Transform3D) -> void:
	if own != null:
		own.transform = in_bench(own.get_parent() as Node3D).affine_inverse() * want


## Everything back where it lies when nobody brews.
func reset() -> void:
	for node: Node3D in _rest:
		node.transform = _rest[node]
	if pot != null:
		part(pot, "Lid").position = view.lid_at
	set_param(mortar, "Grist", &"fineness", 0.0)
	grist(0.0)
	set_param(coals, "Coals", &"glow", DEAD_GLOW)
	set_param(pan, "Liquid", &"fill", view.pan_base_fill)
	set_param(pan, "Liquid", &"tint", view.pan_base_tint)
	set_param(pan, "Liquid", &"simmer", 0.0)
	set_param(vial, "Liquid", &"fill", 0.0)
	set_param(pot, "Fill", &"fill", 0.0)
	close(pot, false)
	for thing: Node3D in [vial, pot]:
		if thing != null:
			thing.visible = true
	_glow = 0.0
	if stream != null:
		stream.visible = false
	for p: CPUParticles3D in [_steam, _crumbs, _sparks, _ashes]:
		if p != null:
			p.emitting = false
	if _ember != null:
		_ember.visible = false
	_asleep = false


## Somebody brews here: what lay about since the last time is in its place.
func wake() -> void:
	if _asleep:
		reset()


## Nobody does any more. All of it stays as he left it, and the coals sink, until nobody looks: then it is tidied.
func sleep() -> void:
	_asleep = true


## The filled vessel is in the brewer's pocket.
func take_away(thing: Node3D) -> void:
	if thing != null:
		thing.visible = false


func _process(delta: float) -> void:
	if not _asleep:
		return
	coals_glow(delta, 0.0, false)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or not camera.is_position_in_frustum(global_position):
		reset()


func tint(colour: Color) -> void:
	set_param(mortar, "Grist", &"tint", colour)
	set_param(vial, "Liquid", &"tint", colour)
	set_param(pot, "Fill", &"tint", colour)
	if _crumbs_mat != null:
		_crumbs_mat.albedo_color = colour.darkened(0.45)


## How much lies in the mortar, 0..1: it spreads as it is dropped in.
func grist(much: float) -> void:
	var bed: Node3D = part(mortar, "Grist")
	if bed == null:
		return
	bed.visible = much > 0.01
	var wide: float = lerpf(0.3, 1.0, sqrt(clampf(much, 0.0, 1.0)))
	var size: Transform3D = Transform3D(Basis.from_scale(Vector3(wide, 0.35 + 0.65 * much, wide)), Vector3.ZERO)
	var foot: Vector3 = Vector3(0.0, GRIST_FOOT, 0.0)
	bed.transform = rest_of(bed) * Transform3D(size.basis, foot - size.basis * foot)


## The cork in the mouth, the lid tied on: the vial's cork is moved there by hand, the pot has a lid that is on.
func close(thing: Node3D, on: bool) -> void:
	var lid: Node3D = part(thing, "Lid")
	var lid_on: Node3D = part(thing, "LidOn")
	if lid != null and lid_on != null:
		lid.visible = not on
		lid_on.visible = on


## The coals as hard as they are blown on, 0..1: they answer the breath late and are never quite still; at the breath ash flies and a few sparks.
func coals_glow(delta: float, blown: float, breath: bool) -> void:
	_time += delta
	_glow = lerpf(_glow, blown, 1.0 - exp(-delta / maxf(view.glow_late_s if blown > _glow else view.glow_sink_s, 0.01)))
	var flutter: float = 0.55 * sin(_time * 11.3 + 1.7 * sin(_time * 4.1)) + 0.45 * sin(_time * 23.0 + sin(_time * 7.7))
	var seen: float = clampf(_glow * (1.0 + 0.10 * flutter * _glow), 0.0, 1.0)
	set_param(coals, "Coals", &"glow", lerpf(DEAD_GLOW, 1.0, seen))
	if coals == null:
		return
	if _ember == null:
		_make_fire()
	_ember.visible = true
	_ember.light_energy = view.coals_light_energy * (0.10 + 0.90 * seen * seen)
	_sparks.emitting = breath and _glow > 0.45
	_ashes.emitting = breath


## Steam over the pan, `strength` 0..1.
func steam(strength: float, at: Vector3) -> void:
	if pan == null:
		return
	if _steam == null:
		if strength <= 0.03:
			return
		_make_steam()
	_steam.position = at
	_steam.emitting = strength > 0.03
	_steam_mat.set_shader_parameter(&"strength", view.steam_strength * clampf(strength, 0.0, 1.0))


## The ground herb runs over the mortar's rim at `at`, falling where it is tipped.
func crumbs(on: bool, at: Vector3, colour: Color) -> void:
	if _crumbs == null:
		if not on:
			return
		_make_crumbs()
	_crumbs_mat.albedo_color = colour
	_crumbs.position = at
	_crumbs.emitting = on


## What is poured, from the lip to where it lands.
func pour(delta: float, on: bool, from: Vector3, to: Vector3) -> void:
	if stream == null:
		if not on:
			return
		stream = PourStream.new()
		add_child(stream)
	stream.run(delta, on, from, to)


## A named node's shader value, on materials of its own (the scene's are shared).
func set_param(thing: Node3D, part_name: String, param: StringName, value: Variant) -> void:
	var own: Node = part(thing, part_name)
	if own == null:
		return
	if not _materials.has(own):
		var list: Array[ShaderMaterial] = []
		_own_materials(own, list)
		_materials[own] = list
	for m: ShaderMaterial in _materials[own]:
		m.set_shader_parameter(param, value)


func _own_materials(node: Node, out: Array[ShaderMaterial]) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var over: ShaderMaterial = mi.material_override as ShaderMaterial
		if over != null:
			mi.material_override = over.duplicate() as ShaderMaterial
			out.append(mi.material_override as ShaderMaterial)
		else:
			for s: int in range(mi.mesh.get_surface_count()):
				var m: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
				if m != null:
					var own: ShaderMaterial = m.duplicate() as ShaderMaterial
					mi.set_surface_override_material(s, own)
					out.append(own)
	for c: Node in node.get_children():
		_own_materials(c, out)


func _particles(of_name: String, shape: Mesh, count: int, life: float) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = of_name
	p.mesh = shape
	p.amount = count
	p.lifetime = life
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _make_steam() -> void:
	_steam_mat = ShaderMaterial.new()
	_steam_mat.shader = load(STEAM_SHADER) as Shader
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _steam_mat
	_steam = _particles("Steam", quad, 16, 2.4)
	_steam.layers = STEAM_LAYER
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.030
	_steam.direction = Vector3.UP
	_steam.spread = 9.0
	_steam.gravity = Vector3(0.004, 0.012, 0.0)
	_steam.initial_velocity_min = 0.055
	_steam.initial_velocity_max = 0.10
	_steam.scale_amount_min = 0.040
	_steam.scale_amount_max = 0.068
	_steam.angle_min = 0.0
	_steam.angle_max = 360.0


## The coals' own light, the ash that lifts off them and the sparks.
func _make_fire() -> void:
	var at: Vector3 = view.coals_at
	var lumps: VisualInstance3D = part(coals, "Coals") as VisualInstance3D
	if lumps != null:
		lumps.layers = STEAM_LAYER                      # they burn by themselves: their own light would only make them pale
	_ember = OmniLight3D.new()
	_ember.name = "Ember"
	_ember.light_color = EMBER_COLOUR
	_ember.omni_range = view.coals_light_range
	_ember.omni_attenuation = 1.2
	_ember.light_size = 0.06
	_ember.light_specular = 0.18                    # the coals are no lamp to be mirrored in the pan
	_ember.shadow_enabled = true
	_ember.light_cull_mask = 0xFFFFF & ~STEAM_LAYER
	_ember.shadow_bias = 0.02
	_ember.position = at + view.coals_light_at
	add_child(_ember)
	var hot: StandardMaterial3D = StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(4.5, 1.5, 0.35)
	var spark: SphereMesh = SphereMesh.new()
	spark.radius = 0.0006
	spark.height = 0.0022
	spark.radial_segments = 5
	spark.rings = 3
	spark.material = hot
	_sparks = _particles("Sparks", spark, 7, 0.7)
	_sparks.initial_velocity_min = 0.16
	_sparks.initial_velocity_max = 0.42
	_sparks.gravity = Vector3(0.0, 0.10, 0.0)
	var grey: StandardMaterial3D = StandardMaterial3D.new()
	grey.albedo_color = Color(0.34, 0.33, 0.31)
	grey.roughness = 1.0
	grey.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flake: QuadMesh = QuadMesh.new()
	flake.size = Vector2(0.0022, 0.0015)
	flake.material = grey
	_ashes = _particles("Ashes", flake, 22, 1.5)
	_ashes.initial_velocity_min = 0.08
	_ashes.initial_velocity_max = 0.26
	_ashes.gravity = Vector3(0.0, -0.05, 0.0)
	_ashes.angle_max = 360.0
	_ashes.particle_flag_rotate_y = true
	for p: CPUParticles3D in [_sparks, _ashes]:
		p.position = at + Vector3(0.0, 0.075, 0.0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_height = 0.004
		p.emission_ring_radius = 0.085
		p.emission_ring_inner_radius = 0.05
		p.direction = Vector3(0.0, 1.0, -0.9)          # away from him who blows
		p.spread = 32.0
		p.damping_min = 0.15
		p.damping_max = 0.35
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.3


func _make_crumbs() -> void:
	_crumbs_mat = StandardMaterial3D.new()
	_crumbs_mat.roughness = 0.95
	var crumb: SphereMesh = SphereMesh.new()
	crumb.radius = 0.0013
	crumb.height = 0.0019
	crumb.radial_segments = 5
	crumb.rings = 2
	crumb.material = _crumbs_mat
	_crumbs = _particles("Crumbs", crumb, 130, 0.17)
	_crumbs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_crumbs.emission_sphere_radius = 0.013
	_crumbs.direction = Vector3.DOWN
	_crumbs.spread = 22.0
	_crumbs.initial_velocity_min = 0.08
	_crumbs.initial_velocity_max = 0.35
	_crumbs.gravity = Vector3(0.0, -9.8, 0.0)
	_crumbs.angle_max = 360.0
	_crumbs.scale_amount_min = 0.35
	_crumbs.scale_amount_max = 1.4
