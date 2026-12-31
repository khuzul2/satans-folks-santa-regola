class_name BrewThings
extends Node3D
## The things of a bench (studio/craft/plan.md section 4): mortar, coals, pan, vial and pot from scenes/props/craft, and how they
## move while something is brewed: the pestle with its weight, the pan to the coals and over the vessel, steam. A thing whose
## scene is not there is left out: nothing stands in for it.

const DIR: String = "res://scenes/props/craft/"
const PESTLE_FOLLOW: float = 7.0

var view: BrewViewTuning
var mortar: Node3D
var coals: Node3D
var pan: Node3D
var vial: Node3D
var pot: Node3D
var pestle_top: Vector3 = Vector3.ZERO      # where the fist is on the pestle, bench frame
var pestle_axis: Vector3 = Vector3.UP       # from its foot to the fist

var _rest: Dictionary[Node3D, Transform3D] = {}
var _materials: Dictionary[Node, Array] = {}
var _steam: CPUParticles3D
var _ember: OmniLight3D
var _turn: float = 0.0                       # the pestle's way round, eased towards the circles asked for
var _turn_want: float = 0.0


static func scene(thing: String) -> Node3D:
	var path: String = DIR + thing + ".tscn"
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


func setup(p_view: BrewViewTuning) -> void:
	view = p_view
	mortar = _add("mortar", view.mortar_at)
	coals = _add("coals_dish", view.coals_at)
	pan = _add("brew_pan", seat())
	if pan != null:
		pan.rotation.y = deg_to_rad(view.pan_yaw_deg)
		_keep(pan)
	vial = _add("vial", view.vial_at)
	pot = _add("paste_pot", view.pot_at)
	reset()


func _add(thing: String, at: Vector3) -> Node3D:
	var node: Node3D = scene(thing)
	if node != null:
		node.name = thing
		node.position = at
		add_child(node)
		_keep(node)
		for part: String in ["Pestle", "Cork"]:
			var moved: Node3D = node.find_child(part, true, false) as Node3D
			if moved != null:
				_keep(moved)
	return node


func _keep(node: Node3D) -> void:
	_rest[node] = node.transform


## The vessel the brew goes into: the pot for a paste, the vial for the rest; null while neither is there.
func vessel(output_id: StringName) -> Node3D:
	return pot if view.pot_outputs.has(output_id) else vial


func vessel_at(output_id: StringName) -> Vector3:
	return view.pot_at if view.pot_outputs.has(output_id) else view.vial_at


## Where the pan stands over the coals.
func seat() -> Vector3:
	var mark: Node3D = coals.find_child("PanSeat", true, false) as Node3D if coals != null else null
	return _in_bench(mark) if mark != null else view.coals_at + Vector3(0.0, view.seat_height, 0.0)


## A named node of `thing` in the bench's frame, or `else_at` from the thing's place.
func point(thing: Node3D, mark_name: String, at: Vector3, else_at: Vector3) -> Vector3:
	var mark: Node3D = thing.find_child(mark_name, true, false) as Node3D if thing != null else null
	return _in_bench(mark) if mark != null else at + else_at


func _in_bench(node: Node3D) -> Vector3:
	var xf: Transform3D = Transform3D.IDENTITY
	var at: Node3D = node
	while at != null and at != self:
		xf = at.transform * xf
		at = at.get_parent() as Node3D
	return xf.origin


## Everything back where it lies when nobody brews.
func reset() -> void:
	for node: Node3D in _rest:
		node.transform = _rest[node]
	_turn = 0.0
	_turn_want = 0.0
	pestle_top = point(mortar, "Grip", view.mortar_at, view.pestle_grip_at)
	pestle_axis = (pestle_top - view.mortar_at - Vector3(0.0, 0.04, 0.0)).normalized()
	set_param(mortar, "Grist", &"fineness", 0.0)
	set_param(coals, "Coals", &"glow", 0.25)
	for node: Node3D in [pan, vial]:
		set_param(node, "Liquid", &"fill", 0.0)
	set_param(pot, "Fill", &"fill", 0.0)
	set_param(pan, "Liquid", &"simmer", 0.0)
	if _steam != null:
		_steam.emitting = false
	if _ember != null:
		_ember.visible = false


func tint(colour: Color) -> void:
	set_param(mortar, "Grist", &"tint", colour)
	set_param(pan, "Liquid", &"tint", colour)
	set_param(vial, "Liquid", &"tint", colour)
	set_param(pot, "Fill", &"tint", colour)


## One tick of the pestle: it comes up slowly in the beat and falls fast, and goes round as the circles ask, a little behind them.
func grind(delta: float, stir: float, stroke_phase: float, fine: float, working: bool) -> void:
	_turn_want += stir
	var was: float = _turn
	_turn = lerpf(_turn, _turn_want, 1.0 - exp(-PESTLE_FOLLOW * delta))
	var turning: float = clampf(absf(_turn - was) / maxf(delta, 0.001) / 6.0, 0.0, 1.0)
	var lift: float = 0.0
	if working:
		# up over most of the beat (eased), then down under its own weight
		lift = smoothstep(0.0, 0.7, stroke_phase) if stroke_phase < 0.72 else 1.0 - pow((stroke_phase - 0.72) / 0.28, 2.0)
		lift = maxf(lift, 0.0) * view.pestle_lift_m * (1.0 - 0.7 * turning)
	var round_at: Vector3 = Vector3(cos(_turn), 0.0, sin(_turn)) * view.pestle_circle_m * (1.0 if working else 0.0)
	var lean: float = deg_to_rad(view.pestle_lean_deg) * (1.0 if working else 0.0)
	var tilt: Basis = Basis(Vector3(sin(_turn), 0.0, -cos(_turn)), lean)
	var pestle: Node3D = mortar.find_child("Pestle", true, false) as Node3D if mortar != null else null
	var foot: Vector3 = view.mortar_at + Vector3(0.0, 0.04, 0.0)
	var top: Vector3 = view.mortar_at + view.pestle_grip_at
	if pestle != null:
		var rest: Transform3D = _rest[pestle]
		pestle.transform = rest
		foot = _in_bench(pestle)
		var grip: Vector3 = point(mortar, "Grip", view.mortar_at, view.pestle_grip_at)
		pestle.transform = Transform3D(tilt * rest.basis, rest.origin + round_at + Vector3(0.0, lift, 0.0))
		top = foot + round_at + Vector3(0.0, lift, 0.0) + tilt * (grip - foot)
	else:
		top = foot + round_at + Vector3(0.0, lift, 0.0) + tilt * (top - foot)
	pestle_top = top
	pestle_axis = (top - foot - round_at - Vector3(0.0, lift, 0.0)).normalized()
	set_param(mortar, "Grist", &"fineness", fine)


func coals_glow(glow: float) -> void:
	set_param(coals, "Coals", &"glow", clampf(0.25 + 0.75 * glow, 0.0, 1.0))
	if coals != null:
		if _ember == null:
			_ember = OmniLight3D.new()
			_ember.name = "Ember"
			_ember.light_color = Color(1.0, 0.42, 0.12)
			_ember.omni_range = 0.7
			_ember.position = view.coals_at + Vector3(0.0, 0.05, 0.0)
			add_child(_ember)
		_ember.visible = true
		_ember.light_energy = view.coals_light_energy * (0.3 + 0.7 * glow)


## Steam over the pan, `strength` 0..1.
func steam(strength: float) -> void:
	if pan == null:
		return
	if _steam == null:
		_steam = _make_steam()
		add_child(_steam)
	_steam.position = point(pan, "Liquid", pan.position, Vector3(0.0, 0.04, 0.0))
	_steam.emitting = strength > 0.03
	_steam.color = Color(0.75, 0.73, 0.7, clampf(strength, 0.0, 1.0) * 0.3)


## A named node's shader value, on materials of its own (the scene's are shared).
func set_param(thing: Node3D, part_name: String, param: StringName, value: Variant) -> void:
	if thing == null:
		return
	var part: Node = thing.find_child(part_name, true, false)
	if part == null:
		return
	if not _materials.has(part):
		var list: Array[ShaderMaterial] = []
		_own_materials(part, list)
		_materials[part] = list
	for m: ShaderMaterial in _materials[part]:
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


func _make_steam() -> CPUParticles3D:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 0.8))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var soft: GradientTexture2D = GradientTexture2D.new()
	soft.gradient = gradient
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.width = 64
	soft.height = 64
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.05
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	quad.material = mat
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.0))
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Steam"
	p.mesh = quad
	p.amount = 18
	p.lifetime = 1.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.025
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0.0, 0.03, 0.0)
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.1
	p.scale_amount_curve = grow
	p.color_ramp = fade
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
