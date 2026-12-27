class_name DreamCandle
extends Node3D
## The tallow candle held in the left hand in the dream village (game-design.md 12.5): a holder (grip at the origin, up +Y),
## wax that shortens with the time left, its drips and the puddle in the holder, the flame with its light on the wick, and the
## thread of smoke when it is spent. `set_share` is the only clock: DreamVisit owns the time.

const HOLDER_PATH: String = "res://assets/forged/held/dream_candle_holder.glb"
const SEAT_NODE: String = "WaxSeat"
const WAX_SHADER: String = "res://shaders/held_candle_wax.gdshader"
const FLAME_SHADER: String = "res://shaders/held_candle_flame.gdshader"
const SMOKE_SHADER: String = "res://shaders/held_candle_smoke.gdshader"
const PHASE: float = 37.0
## Drips: [angle round the candle (rad), share left when it starts, share of the visit it takes to run down, thickness]
const DRIPS: Array[Vector4] = [
	Vector4(0.35, 0.985, 0.10, 1.0), Vector4(-1.0, 0.90, 0.16, 0.8), Vector4(1.5, 0.74, 0.14, 0.9),
	Vector4(-0.25, 0.55, 0.12, 0.7), Vector4(2.6, 0.40, 0.10, 0.8),
]
const PUDDLE_MIN_M: float = 0.016
const PUDDLE_MAX_M: float = 0.031
const SEGMENTS: int = 28
const WICK_M: float = 0.008
const BEND_PER_SPEED: float = 0.22
const BEND_MAX: float = 1.0
const BEND_FOLLOW: float = 7.0

var share: float = 1.0
var out: bool = false
var tuning: VisitTuning
var flame_light: OmniLight3D
var fill_light: OmniLight3D
var seat: Vector3 = Vector3(0.0, 0.066, 0.0)
var bend: Vector3 = Vector3.ZERO          # camera space, shares of the flame's height
var using_stand_in: bool = false

var _player: Player
var _body: MeshInstance3D
var _cap: Node3D
var _drips: Array[MeshInstance3D] = []
var _puddle: MeshInstance3D
var _flame: MeshInstance3D
var _halo: MeshInstance3D
var _smoke: MeshInstance3D
var _ember: MeshInstance3D
var _wax_mats: Array[ShaderMaterial] = []
var _body_mat: ShaderMaterial
var _cap_mat: ShaderMaterial
var _flame_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _smoke_mat: ShaderMaterial
var _sample: FlameMotion.Sample = FlameMotion.Sample.new()
var _time: float = 0.0
var _smoke_age: float = 0.0


func setup(player: Player, p_tuning: VisitTuning) -> void:
	_player = player
	tuning = p_tuning
	_build_holder()
	_build_wax()
	_build_flame()
	set_share(1.0)
	reset_physics_interpolation()              # its parts are drawn at their size from the first picture on


## The length of the wax that stands on the seat now.
func wax_length() -> float:
	return lerpf(tuning.wax_stub_m, tuning.wax_full_m, share)


## Top of the wick, in this node's space: where the flame stands.
func wick_top() -> Vector3:
	return seat + Vector3(0.0, wax_length() + WICK_M * 0.6, 0.0)


func set_share(value: float) -> void:
	share = clampf(value, 0.0, 1.0)
	if _body == null:
		return
	var length: float = wax_length()
	_body.scale = Vector3(1.0, length, 1.0)
	_body_mat.set_shader_parameter(&"unit_m", length)
	_cap.position = seat + Vector3(0.0, length, 0.0)
	for i: int in range(DRIPS.size()):
		_place_drip(i, length)
	var spread: float = lerpf(PUDDLE_MIN_M, PUDDLE_MAX_M, smoothstep(0.0, 1.0, 1.0 - share))
	var rise: float = lerpf(0.5, 1.8, 1.0 - share)
	_puddle.scale = Vector3(spread / PUDDLE_MAX_M, rise, spread / PUDDLE_MAX_M)
	_wax_mats[_wax_mats.size() - 1].set_shader_parameter(&"depth_m", length)
	_flame.position = wick_top()
	_halo.position = wick_top() + Vector3(0.0, tuning.flame_size_m.y * 0.4, 0.0)


## A drip leaves the lip when its share comes, runs down the side and stops where the wax lands; the candle burns down past it.
func _place_drip(i: int, length: float) -> void:
	var d: Vector4 = DRIPS[i]
	var mi: MeshInstance3D = _drips[i]
	var run: float = clampf((d.y - share) / maxf(d.z, 0.001), 0.0, 1.0)
	var starts: bool = run > 0.0 and not mi.visible
	mi.visible = run > 0.0
	if not mi.visible:
		return
	# it starts at the lip as it was then, so its head stays there until the lip has sunk below it
	var head: float = minf(lerpf(tuning.wax_stub_m, tuning.wax_full_m, d.y), length + 0.001)
	var reach: float = smoothstep(0.0, 1.0, run) * (0.035 + 0.02 * float(i % 3)) + maxf(0.0, d.y - d.z - share) * 0.03
	var foot: float = maxf(head - reach, 0.0)
	var tall: float = maxf(head - foot, 0.004)
	mi.position = seat + Vector3(sin(d.x), 0.0, cos(d.x)) * (tuning.wax_radius_m * 0.96) + Vector3(0.0, head - tall, 0.0)
	mi.scale = Vector3(d.w * 0.0036, tall, d.w * 0.0032)
	if starts:
		mi.reset_physics_interpolation()       # else the first picture draws it on the way from the mesh's own size, a metre wide
	var mat: ShaderMaterial = mi.material_override as ShaderMaterial
	mat.set_shader_parameter(&"unit_m", tall)
	mat.set_shader_parameter(&"depth_m", maxf(length - head, 0.0))


## The candle is spent: the flame goes and a thread of smoke stands up from the wick.
func snuff() -> void:
	if out:
		return
	out = true
	_smoke_age = 0.0
	show_smoke()
	_flame.visible = false
	_halo.visible = false
	flame_light.visible = false
	fill_light.visible = false
	_set_wax_lit(0.0)


## The thread of smoke and the ember, also beside the living flame (the prewarm, so that their shaders compile).
func show_smoke() -> void:
	_smoke.position = wick_top() - Vector3(0.0, 0.002, 0.0)
	_smoke.visible = true
	_ember.visible = true
	_smoke.reset_physics_interpolation()


## 0 calm .. 1 at the very end of the candle.
func gutter() -> float:
	var left: float = share * tuning.length_s
	return clampf(1.0 - left / maxf(tuning.gutter_s, 0.001), 0.0, 1.0)


func _set_wax_lit(value: float) -> void:
	for m: ShaderMaterial in _wax_mats:
		m.set_shader_parameter(&"lit", value)


func _process(delta: float) -> void:
	if _flame == null:
		return
	_time += delta
	if out:
		_smoke_age += delta
		_smoke.position = wick_top() - Vector3(0.0, 0.002, 0.0)
		_smoke_mat.set_shader_parameter(&"age", _smoke_age)
		_ember.visible = _smoke_age < 0.9
		return
	FlameMotion.sample(_time, PHASE, FlameMotion.Kind.CANDLE, _sample)
	_tick_bend(delta)
	var g: float = gutter()
	# guttering: the flame sinks and jumps, more and more often low
	var low: float = 1.0
	if g > 0.0:
		var fast: float = 0.5 + 0.3 * sin(_time * 23.0) * sin(_time * 7.3 + 1.0) + 0.2 * sin(_time * 41.0 + 2.0)
		low = lerpf(1.0, 0.18 + 0.62 * clampf(fast, 0.0, 1.0), smoothstep(0.0, 0.4, g)) * (1.0 - 0.45 * g)
	var speed_bend: float = Vector2(bend.x, bend.z).length()
	var tall: float = tuning.flame_size_m.y * _sample.height * lerpf(1.0, 0.45, g) * lerpf(0.75, 1.0, low)
	_flame.scale = Vector3(tuning.flame_size_m.x * lerpf(1.0, 0.8, g), tall, 1.0)
	var push: Vector3 = bend + Vector3(_sample.lean.x, 0.0, _sample.lean.y) * 0.6
	_flame_mat.set_shader_parameter(&"bend", push)
	_flame_mat.set_shader_parameter(&"flare", maxf(g, clampf(speed_bend * 0.6 + _sample.draught * 0.4, 0.0, 1.0)))
	_flame_mat.set_shader_parameter(&"strength", clampf(0.45 + low, 0.0, 1.0))
	var power: float = _sample.energy * low
	_halo_mat.set_shader_parameter(&"strength", 0.55 * power)
	flame_light.light_energy = tuning.light_energy * power
	flame_light.omni_range = tuning.light_range_m * lerpf(1.0, 0.45, g) * lerpf(0.85, 1.0, low)
	flame_light.position = wick_top() + Vector3(0.0, tall * 0.55, 0.0) + _sample.offset + push * tall * 0.5
	fill_light.position = flame_light.position + Vector3(0.05, 0.02, 0.07)
	fill_light.light_energy = tuning.fill_energy * power
	_set_wax_lit(clampf(power, 0.0, 1.2))


## The flame leans back from the walk and bends over in a run: the air it moves through, in the camera's frame.
func _tick_bend(delta: float) -> void:
	var want: Vector3 = Vector3.ZERO
	if _player != null and _player.camera != null:
		var v: Vector3 = _player.camera.global_basis.inverse() * _player.velocity
		want = Vector3(-v.x, 0.0, -v.z)
		# walking straight ahead the tip comes back at the eye, which the picture hardly shows: a part of it goes outward
		want.x -= maxf(-v.z, 0.0) * 0.55
		want = (want * BEND_PER_SPEED).limit_length(BEND_MAX)
	bend = bend.lerp(want, clampf(BEND_FOLLOW * delta, 0.0, 1.0))


# --- building ----------------------------------------------------------------------------------------------------------

func _build_holder() -> void:
	if ResourceLoader.exists(HOLDER_PATH):
		var model: Node3D = (load(HOLDER_PATH) as PackedScene).instantiate() as Node3D
		model.name = "Holder"
		add_child(model)
		var mark: Node3D = model.find_child(SEAT_NODE, true, false) as Node3D
		if mark != null:
			seat = Vector3.ZERO
			var at: Node3D = mark
			var to_holder: Transform3D = Transform3D.IDENTITY
			while at != self:
				to_holder = at.transform * to_holder
				at = at.get_parent() as Node3D
			seat = to_holder.origin
		_dress(model)
		return
	using_stand_in = true
	var holder: Node3D = Node3D.new()
	holder.name = "HolderStandIn"
	add_child(holder)
	var wood: Material = FpRig.make_kit("mat_timber.tres", 1.0)
	var iron: Material = FpRig.make_kit("held/mat_held_forged.tres", 0.25)
	_part(holder, _lathe(PackedVector2Array([Vector2(0.0, -0.062), Vector2(0.016, -0.06), Vector2(0.0145, -0.03), Vector2(0.0155, 0.02),
			Vector2(0.013, 0.05), Vector2(0.017, 0.056)])), wood, Vector3.ZERO)
	_part(holder, _lathe(PackedVector2Array([Vector2(0.012, 0.054), Vector2(0.038, 0.058), Vector2(0.044, 0.070), Vector2(0.041, 0.072),
			Vector2(0.035, 0.0645), Vector2(0.0, 0.0645)])), iron, Vector3.ZERO)


func _build_wax() -> void:
	var r: float = tuning.wax_radius_m
	_body_mat = _wax_material(1.0, tuning.wax_full_m, 0.0)
	# a unit height, scaled to the length left: a little wider at the foot and never quite round
	_body = _part(self, _lathe(PackedVector2Array([Vector2(r * 1.12, 0.0), Vector2(r * 1.05, 0.12), Vector2(r, 0.5), Vector2(r * 1.01, 1.0)]), 0.05),
			_body_mat, seat)
	_cap = Node3D.new()
	_cap.name = "Cap"
	add_child(_cap)
	_cap_mat = _wax_material(0.004, 1.0, 0.0)
	_part(_cap, _lathe(PackedVector2Array([Vector2(r * 1.01, -0.0015), Vector2(r * 1.06, 0.0015), Vector2(r * 0.86, 0.0034), Vector2(r * 0.6, 0.0008),
			Vector2(0.0, -0.0006)]), 0.16), _cap_mat, Vector3.ZERO)
	var char_mat: StandardMaterial3D = StandardMaterial3D.new()
	char_mat.albedo_color = Color(0.02, 0.015, 0.012)
	var wick: MeshInstance3D = _part(_cap, _lathe(PackedVector2Array([Vector2(0.0011, -0.001), Vector2(0.0009, WICK_M), Vector2(0.0, WICK_M + 0.001)])),
			FpRig._cord(char_mat.albedo_color), Vector3.ZERO)
	wick.rotation.z = 0.12
	var drop: ArrayMesh = _lathe(PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.8, 0.04), Vector2(1.0, 0.13), Vector2(0.62, 0.34),
			Vector2(0.5, 0.8), Vector2(0.75, 0.96), Vector2(0.0, 1.02)]))
	for i: int in range(DRIPS.size()):
		var mi: MeshInstance3D = _part(self, drop, _wax_material(1.0, 0.04, 0.0), seat)
		mi.name = "Drip%d" % i
		_drips.append(mi)
	_puddle = _part(self, _lathe(PackedVector2Array([Vector2(PUDDLE_MAX_M, 0.0), Vector2(PUDDLE_MAX_M * 0.92, 0.0022), Vector2(PUDDLE_MAX_M * 0.55, 0.003),
			Vector2(tuning.wax_radius_m * 1.25, 0.0042), Vector2(tuning.wax_radius_m, 0.0065)]), 0.14), _wax_material(0.0, 1.0, tuning.wax_full_m), seat)
	_puddle.name = "Puddle"


func _build_flame() -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = load(FLAME_SHADER) as Shader
	_flame = _part(self, quad, _flame_mat, Vector3.ZERO)
	_flame.name = "Flame"
	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = load(FLAME_SHADER) as Shader
	_halo_mat.set_shader_parameter(&"halo", true)
	_halo_mat.set_shader_parameter(&"intensity", 0.34)
	_halo = _part(self, quad, _halo_mat, Vector3.ZERO)
	_halo.name = "Halo"
	_halo.scale = Vector3(0.11, 0.11, 1.0)
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = load(SMOKE_SHADER) as Shader
	_smoke = _part(self, quad, _smoke_mat, Vector3.ZERO)
	_smoke.name = "Smoke"
	_smoke.scale = Vector3(0.05, 0.2, 1.0)
	_smoke.visible = false
	var glow: ShaderMaterial = _flame_mat.duplicate() as ShaderMaterial
	glow.set_shader_parameter(&"halo", true)
	glow.set_shader_parameter(&"intensity", 1.6)
	_ember = _part(_cap, quad, glow, Vector3(0.0, WICK_M * 0.8, 0.0))
	_ember.scale = Vector3(0.006, 0.006, 1.0)
	_ember.visible = false
	flame_light = OmniLight3D.new()
	flame_light.name = "FlameLight"
	flame_light.light_color = tuning.light_color
	flame_light.omni_attenuation = tuning.light_attenuation
	flame_light.omni_range = tuning.light_range_m
	flame_light.shadow_enabled = true
	flame_light.light_cull_mask = 0xFFFFF & ~FpArms.LAYER_MASK
	add_child(flame_light)
	fill_light = OmniLight3D.new()
	fill_light.name = "HandFill"
	fill_light.light_color = tuning.light_color
	fill_light.omni_range = tuning.fill_range_m
	fill_light.omni_attenuation = 1.4
	fill_light.light_cull_mask = FpArms.LAYER_MASK
	add_child(fill_light)


## Held things are lit like the arms (by the fill, not by the flame a finger above them) and cast no shadow. The flame and the
## smoke are unshaded.
func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = FpArms.LAYER_MASK
	mi.position = at
	parent.add_child(mi)
	return mi


func _dress(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = FpArms.LAYER_MASK
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var key: String = src.resource_name if src != null else ""
				if PlayerLantern.MATERIALS.has(key):
					mi.set_surface_override_material(s, FpRig.make_kit(PlayerLantern.MATERIALS[key], 0.8))
	for c: Node in node.get_children():
		_dress(c)


func _wax_material(unit_m: float, top: float, depth_m: float) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(WAX_SHADER) as Shader
	m.set_shader_parameter(&"unit_m", unit_m)
	m.set_shader_parameter(&"top", top if unit_m > 0.0 else 0.0)
	m.set_shader_parameter(&"depth_m", depth_m)
	_wax_mats.append(m)
	return m


## A shape turned round the Y axis from (radius, height) points; `rough` makes the radius and the height uneven, the same every time.
static func _lathe(profile: PackedVector2Array, rough: float = 0.0) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings: Array[PackedVector3Array] = []
	for p: Vector2 in profile:
		var ring: PackedVector3Array = PackedVector3Array()
		for k: int in range(SEGMENTS):
			var a: float = TAU * float(k) / float(SEGMENTS)
			var wobble: float = 1.0 + rough * (0.6 * sin(a * 3.0 + 1.0) + 0.4 * sin(a * 7.0 + 2.6))
			ring.append(Vector3(sin(a) * p.x * wobble, p.y, cos(a) * p.x * wobble))
		rings.append(ring)
	for j: int in range(rings.size() - 1):
		for k: int in range(SEGMENTS):
			var n: int = (k + 1) % SEGMENTS
			for v: Vector3 in [rings[j][k], rings[j + 1][k], rings[j + 1][n], rings[j][k], rings[j + 1][n], rings[j][n]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()
