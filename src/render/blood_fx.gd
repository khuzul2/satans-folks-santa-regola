class_name BloodFx
extends Node3D
## M2-11: blood. One node per world (add with BloodFx.ensure(parent), or let the static calls add it to the current scene).
##
##   BloodFx.spawn_hit(position, normal, severity, kind)   hit particles (spurt, mist, drip) and, a moment later, decals
##                                                          where the droplets land on the ground and walls
##   BloodFx.stain(target, amount)                          blood on skin, clothes and weapons (blood_amount, fresh)
##   BloodFx.stain_at(target, world_pos, amount)            a wound: blood gathers at that point (up to 4 splats per mesh) and runs down
##   BloodFx.spray(attach, local_pos, local_dir, seconds)   a stump spraying for `seconds` (Ire cuts: 3 s)
##   BloodFx.pool(position, radius)                         a pool under a body (one big decal on the ground below)
##   BloodFx.wash(target, amount)                           takes blood off a target (a bucket, a river)
##
## Decals are ONE MultiMesh of at most tuning.max_decals quads (a ring: the oldest is recycled), one draw call. They are wet red
## for tuning.wet_s, then dry to dark matte over tuning.dry_s. Rain erases the ones that are exposed to the sky: at spawn an
## upward ray (shelter_ray_m) marks a decal under a roof or an eave as sheltered, and sheltered decals never wash.
## Rain comes from the WeatherSystem's washing water (rain and storm, never drizzle); `rain_override` >= 0 replaces it
## (tests and captures).
## Children never spray or leave close-up decals: pass `child = true` and nothing happens.

enum Kind { SLASH, PIERCE, BLUNT, STUMP }

const TUNING_PATH: String = "res://content/light/blood_tuning.tres"
const DECAL_SHADER: String = "res://shaders/blood_decal.gdshader"
## The decal's w: 1 on walls, this on turf (the shader draws it over the day's turf cards), 0 on any other ground.
const TURF_DECAL: float = 0.25
const DROP_SHADER: String = "res://shaders/blood_drop.gdshader"
const HATCH_PATH: String = "res://assets/forged/textures/tex_hatch/hatch.webp"
const SPURT_NODE_AMOUNT: int = 64
const MIST_NODE_AMOUNT: int = 40
const DRIP_NODE_AMOUNT: int = 8
const JET_NODE_AMOUNT: int = 44
const PUMP_HZ: float = 1.6                 # a stump pumps like a pulse: spurts surge and slacken
const STAIN_UNIFORM_AMOUNT: StringName = &"blood_amount"
const STAIN_UNIFORM_DRY: StringName = &"blood_dry"
const WOUND_UNIFORMS: Array[StringName] = [&"wound_a", &"wound_b", &"wound_c", &"wound_d"]
const ZONE_UNIFORM: StringName = &"blood_zone"
const WORLD_BODY: String = "res://shaders/inc/master_world.gdshaderinc"     # a shader that includes it takes blood in a zone, as weapons do
const BLUNT_FLAG: float = 10.0                   # added to the zone's length: blood on wood too (master_world)
const WOUND_AGE_UNIFORM: StringName = &"wound_age"
const MAX_SPLATS: int = 4
const NEAR_M: float = 0.15                      # vertices skinned in full when a wound is bound to the skin
const ONTO_SKIN_M: float = 0.2                  # a wound this close to the skin is moved onto it (a hit zone's sphere stands off the drawn body)
const PULL_MOST_M: float = 0.6                  # no skin stands further than this from where its strongest bone alone would carry it
const CORNER_REACHES: float = 3.0               # a posed triangle lies within this many of its rest radii (and the slack) of its first corner
const CORNER_SLACK_M: float = 0.01
const ONTO_DETOUR_M: float = 0.08               # ... back along the blow, unless that goes this much further than the closest skin
const RNG_STREAM: StringName = &"blood_fx"
const GRAVITY: Vector3 = Vector3(0.0, -9.8, 0.0)

## A point of the drawn skin, its outward way, and the vertex of the triangle nearest to the blow.
class SkinHit:
	extends RefCounted
	var point: Vector3
	var normal: Vector3
	var vertex: int
	var triangle: int
	var shares: Vector3                    # of the triangle's corners

	func _init(p: Vector3, n: Vector3, v: int, t: int, s: Vector3) -> void:
		point = p
		normal = n
		vertex = v
		triangle = t
		shares = s


static var _instance: BloodFx = null

var tuning: BloodTuning
## >= 0 replaces the washing water read from the WeatherSystem (0..1).
var rain_override: float = -1.0

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _head: int = 0
var _filled: int = 0
var _pos: PackedVector3Array = PackedVector3Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _wash: PackedFloat32Array = PackedFloat32Array()
var _seed: PackedFloat32Array = PackedFloat32Array()
var _wall: PackedFloat32Array = PackedFloat32Array()
var _extent: PackedVector2Array = PackedVector2Array()    # width and length in metres (CPU copy: tests cannot read a MultiMesh back)
var _sheltered: PackedByteArray = PackedByteArray()
var _active: PackedByteArray = PackedByteArray()
var _tick_acc: float = 0.0
var _drop_mat: ShaderMaterial
var _jet_mat: ShaderMaterial
var _bursts: Array[Node3D] = []
var _burst_next: int = 0
var _pending: Array[Dictionary] = []     # droplets in flight: {t, pos, normal, size}
var _sprays: Array[Dictionary] = []
var _growing: Array[Dictionary] = []     # pools still spreading: {i, at, n, x, y, size, t}
var _pools: PackedVector4Array = PackedVector4Array()   # the last pools laid: middle, radius that is blood all over once spread
var _pool_slots: PackedInt32Array = PackedInt32Array()  # ... and their decals
var _burst: SkinHit = null               # where on the skin the last burst left, of which mesh instance and for a blow at which point:
var _burst_on: int = 0                   # the wound of the same blow lies there too and needs no search of its own
var _burst_at: Vector3 = Vector3.INF
var _stained: Dictionary = {}            # instance_id -> {node: MeshInstance3D, amount, age}
var _followed: Dictionary = {}           # skeleton instance_id -> {skel: Skeleton3D, meshes: Array[int]} with wounds to move
var _shader_ok: Dictionary = {}          # Shader instance_id -> bool: does it declare blood_amount
var _rng: RandomNumberGenerator
var _dice: RandomNumberGenerator                  # the one drawn from now: _rng, or _extra for what a gore level adds
var _extra: RandomNumberGenerator = RandomNumberGenerator.new()
var _built: GoreTuning = null                     # the gore set the bursts were made for
var _ring: int = 0                                # decals held at once


# ------------------------------------------------------------------------------------------------ static API
static func instance() -> BloodFx:
	if _instance != null and is_instance_valid(_instance):
		return _instance
	return null


## The BloodFx of this tree, created under `parent` if there is none.
static func ensure(parent: Node) -> BloodFx:
	var current: BloodFx = instance()
	if current != null:
		return current
	var fx: BloodFx = BloodFx.new()
	fx.name = "BloodFx"
	parent.add_child(fx)
	return fx


## The BloodFx of this tree, made under the current scene if there is none (null without a scene).
static func ensure_current() -> BloodFx:
	return _auto()


## A spot of blood left by something of a gore level (a piece of flesh): drawn with the extra dice.
static func spot(at: Vector3, normal: Vector3, size: float, flight: Vector3) -> void:
	var fx: BloodFx = instance()
	if fx != null:
		fx._dice = fx._extra
		fx.place_decal(at, normal, size, 0.0, flight)
		fx._dice = fx._rng


static func _auto() -> BloodFx:
	var current: BloodFx = instance()
	if current != null:
		return current
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	return ensure(tree.current_scene)


## Hit effect at `at` (world), `normal` = the way the blood leaves the wound (surface normal or the weapon's push).
## severity 0..1. child = true: nothing at all (game-design.md 8).
## `fly`: the way the drops that reach the ground are thrown, when not `normal`.
## `light`: a light blow that did not kill throws less (tuning.light_burst_severity_max).
static func spawn_hit(at: Vector3, normal: Vector3, severity: float = 0.5, kind: Kind = Kind.SLASH, child: bool = false,
		light: bool = false, fly: Vector3 = Vector3.ZERO) -> void:
	if child:
		return
	var fx: BloodFx = _auto()
	if fx != null:
		fx.hit(at, normal, minf(severity, fx.tuning.light_burst_severity_max) if light else severity, kind, fly)


## Where a blow at `world_pos` flying along `along` (world) throws its blood from: [a point on the drawn skin, the way out of it]; empty
## when `target` has no drawn skin there (a post, a mesh without a skeleton), and the blood then leaves the blow's own point.
static func burst_point(target: Node, world_pos: Vector3, along: Vector3) -> PackedVector3Array:
	var fx: BloodFx = _auto()
	return fx.skin_burst(target, world_pos, along) if fx != null and target != null else PackedVector3Array()


## A club's blow (trial "exact cuts"): short, coarse, slow drops and clots thrown out all round the hit, none along a line.
## severity 0..1 and above (a spot already broken). Nothing under reduced gore.
static func clots(at: Vector3, normal: Vector3, severity: float) -> void:
	var fx: BloodFx = _auto()
	if fx != null and not DismemberGuard.reduced_gore:
		fx.throw_clots(at, normal, severity)


func throw_clots(at: Vector3, normal: Vector3, severity: float) -> void:
	var n: Vector3 = normal.normalized() if normal.length() > 0.001 else Vector3.UP
	var sev: float = clampf(severity, 0.0, 1.0)
	_fire_burst(at, n, sev * 0.3, Vector3(0.5, 0.7, 1.0), Kind.BLUNT)
	var count: int = roundi(3.0 + 11.0 * severity)
	var gore: GoreTuning = GoreTuning.current()
	for i: int in range(roundi(float(count) * gore.drops)):
		_dice = _rng if i < count else _extra
		# all round the hit, mostly back off the body
		var dir: Vector3 = _cone(n, PI * 0.75)
		_clot(at + dir * 0.03, dir * _dice.randf_range(0.6, 2.2) * gore.drop_speed, sev)
	_dice = _rng


## One clot flies (seen: a short coarse drop) and leaves its spot where it lands.
func _clot(from: Vector3, velocity: Vector3, sev: float) -> void:
	var drop: MeshInstance3D = MeshInstance3D.new()
	drop.name = "Clot"
	drop.mesh = _clot_mesh()
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.scale = Vector3.ONE * _dice.randf_range(0.6, 1.5)
	add_child(drop)
	drop.global_position = from
	var flight: float = _dice.randf_range(0.25, 0.45)
	var tween: Tween = drop.create_tween()
	tween.tween_method(func(t: float) -> void:
		drop.global_position = from + velocity * t + 0.5 * GRAVITY * t * t, 0.0, flight, flight)
	tween.tween_callback(drop.queue_free)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var p: Vector3 = from
	var v: Vector3 = velocity
	var t: float = 0.0
	for i: int in range(tuning.trace_steps):
		var dt: float = tuning.trace_dt
		var next: Vector3 = p + v * dt + 0.5 * GRAVITY * dt * dt
		var res: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p, next, tuning.world_mask))
		if not res.is_empty():
			var hit_pos: Vector3 = res["position"]
			var hit_n: Vector3 = res["normal"]
			_pending.append({"t": t + dt * 0.5, "pos": hit_pos, "normal": hit_n,
					"size": lerpf(tuning.decal_size_min_m, tuning.decal_size_max_m, sev * _dice.randf() * 0.5) * GoreTuning.current().decal_size,
					"vel": v, "extra": _dice == _extra})
			return
		v += GRAVITY * dt
		p = next
		t += dt


static var _clot_shape: SphereMesh = null


static func _clot_mesh() -> SphereMesh:
	if _clot_shape == null:
		_clot_shape = SphereMesh.new()
		_clot_shape.radius = 0.0055
		_clot_shape.height = 0.009
		_clot_shape.radial_segments = 5
		_clot_shape.rings = 2
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		# the sky's sheen on a dark ball read as a grey pebble in the graded picture: a red that stays red, and no sheen
		mat.albedo_color = Color(0.36, 0.008, 0.035)
		mat.roughness = 0.8
		mat.metallic_specular = 0.05
		_clot_shape.material = mat
	return _clot_shape


const HAIR_FLAG: float = 10.0                    # added once more: hair clings to it as well (a blow to the head)

static var _held: WeakRef = null                  # the weapon in the player's hands that last took blood
static var smear_pending: int = 0                 # 0 none, 1 blood on the wood, 2 and hair: waits for a held stain


## A club crushed flesh (exact-cuts trial): the wooden head of the weapon that struck is smeared too (master_world's
## blood_blunt), where an edge would only bloody metal; off a head it carries hair as well. The blow is worked out a few
## ticks after the weapon was stained, so the weapon stained last takes it now; with none yet, the next one does.
static func smear_held(hair: bool) -> void:
	var level: int = 2 if hair else 1
	var target: Node = null
	if _held != null and _held.get_ref() != null:
		target = _held.get_ref()
	var fx: BloodFx = _auto()
	if fx != null and target != null:
		fx._smear(target, level)
	else:
		smear_pending = maxi(smear_pending, level)


## Adds `amount` (0..1) of fresh blood to every mesh under `target` whose material has the blood uniforms (master_skin,
## master_world). Fresh blood dries over time like the decals.
static func stain(target: Node, amount: float) -> void:
	var fx: BloodFx = _auto()
	if fx != null:
		fx.stain_target(target, amount)


## A wound at `world_pos`: adds `amount` of fresh blood like stain(), and a splat there that runs down and spatters around
## (master_skin only; other shaders just take the amount). Without stain_at a body only freckles, however much stain() adds.
static func stain_at(target: Node, world_pos: Vector3, amount: float, along: Vector3 = Vector3.ZERO, heavy: bool = false) -> void:
	var fx: BloodFx = _auto()
	if fx != null:
		fx.stain_target_at(target, world_pos, amount, along, heavy)


## Takes `amount` of blood off every mesh under `target` (1.0 = all).
static func wash(target: Node, amount: float = 1.0) -> void:
	var fx: BloodFx = instance()
	if fx != null:
		fx.wash_target(target, amount)


## A pool of blood under a body: one big decal where a ray from `at` straight down meets the ground. radius in metres.
static func pool(at: Vector3, radius: float = 0.6, child: bool = false) -> void:
	if child:
		return
	var fx: BloodFx = _auto()
	if fx != null:
		fx.place_pool(at, radius)


## One drop falls from `at`: seen on the way down, and a small spot where it lands. Nothing under reduced gore.
## `extra`: one that a gore level adds, drawn with its own dice.
static func drip(at: Vector3, extra: bool = false) -> void:
	var fx: BloodFx = _auto()
	if fx != null and not DismemberGuard.reduced_gore:
		fx._dice = fx._extra if extra else fx._rng
		fx.fall_drop(at)
		fx._dice = fx._rng


## A pool that goes on growing for `grow_s` under something that keeps bleeding; on sloped ground it creeps downhill.
## Nothing under reduced gore. One decal of the same ring as every other.
static func feed_pool(at: Vector3, radius: float, grow_s: float) -> void:
	var fx: BloodFx = _auto()
	if fx != null and not DismemberGuard.reduced_gore:
		fx.place_feed_pool(at, radius, grow_s)


## A stump (or any wound) that sprays for `seconds`. local_pos and local_dir are in `attach`'s frame.
static func spray(attach: Node3D, local_pos: Vector3, local_dir: Vector3, seconds: float = 3.0, child: bool = false) -> void:
	if child:
		return
	var fx: BloodFx = _auto()
	if fx != null:
		fx.start_spray(attach, local_pos, local_dir, seconds)


## The gore preset (BloodTuning.Preset) read from the project setting `sfsr/gore/blood_preset` (default STANDARD).
static func preset() -> BloodTuning.Preset:
	var raw: Variant = ProjectSettings.get_setting(BloodTuning.PRESET_SETTING, BloodTuning.Preset.STANDARD)
	var v: int = raw
	return clampi(v, 0, 2) as BloodTuning.Preset


## Sets the preset and rebuilds the live BloodFx's tuning from the base .tres (new bursts use it at once).
static func set_preset(p: BloodTuning.Preset) -> void:
	ProjectSettings.set_setting(BloodTuning.PRESET_SETTING, int(p))
	var fx: BloodFx = instance()
	if fx == null:
		return
	var base: BloodTuning = load(TUNING_PATH) as BloodTuning
	if base == null:
		base = BloodTuning.new()
	fx.tuning = BloodTuning.with_preset(base, p)
	fx._rebuild_bursts()


func _rebuild_bursts() -> void:
	for b: Node3D in _bursts:
		b.queue_free()
	_bursts.clear()
	_burst_next = 0
	_build_bursts()


# ------------------------------------------------------------------------------------------------ setup
func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if tuning == null:
		var base: BloodTuning = load(TUNING_PATH) as BloodTuning
		if base == null:
			base = BloodTuning.new()
		tuning = BloodTuning.with_preset(base, preset())
	_rng = Rng.stream(RNG_STREAM)
	_dice = _rng
	_extra.seed = 5501
	_build_decals()
	_build_bursts()
	_grow_ring()
	_ready_pieces()


## A level that throws flesh: its pieces are made and drawn once on a speck now, not at the first blow.
func _ready_pieces() -> void:
	if GoreTuning.current().pieces_kill.y > 0:
		FleshPieces.prepare(self)


func _build_decals() -> void:
	var n: int = tuning.max_decals
	_ring = n
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(DECAL_SHADER) as Shader
	mat.render_priority = -1
	quad.material = mat
	_mm.mesh = quad
	_mm.instance_count = n
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "Decals"
	_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # transforms are set from _process
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-2000.0, -300.0, -2000.0), Vector3(4000.0, 700.0, 4000.0))
	add_child(_mmi)
	_pos.resize(n)
	_age.resize(n)
	_wash.resize(n)
	_seed.resize(n)
	_wall.resize(n)
	_extent.resize(n)
	_sheltered.resize(n)
	_active.resize(n)


## A gore level that holds more decals: the ring grows and keeps what lies (it never shrinks).
func _grow_ring() -> void:
	var n: int = roundi(float(tuning.max_decals) * GoreTuning.current().decal_ring)
	if n <= _ring:
		return
	var placed: Array[Transform3D] = []
	for i: int in range(_filled):
		placed.append(_mm.get_instance_transform(i))
	_mm.instance_count = n
	_mm.visible_instance_count = _filled
	_pos.resize(n)
	_age.resize(n)
	_wash.resize(n)
	_seed.resize(n)
	_wall.resize(n)
	_extent.resize(n)
	_sheltered.resize(n)
	_active.resize(n)
	for i: int in range(_filled):
		_mm.set_instance_transform(i, placed[i])
		_push_custom(i)
	if _filled == _ring:
		_head = _ring
	_ring = n


func _build_bursts() -> void:
	_built = GoreTuning.current()
	# a droplet is a camera-facing teardrop that stretches along its velocity (shaders/blood_drop.gdshader): soft round alpha,
	# dark maroon core, wet glint from the lights, never emissive
	var drop_mesh: QuadMesh = QuadMesh.new()
	drop_mesh.size = Vector2.ONE
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = load(DROP_SHADER) as Shader
	_drop_mat.set_shader_parameter(&"streak", tuning.droplet_streak)
	_drop_mat.set_shader_parameter(&"size_skew", tuning.spurt_size_skew)
	_drop_mat.set_shader_parameter(&"glint", tuning.spurt_glint)
	drop_mesh.material = _drop_mat
	# the jet: thin and long, a continuous stream that breaks into beads as it slows
	var jet_mesh: QuadMesh = QuadMesh.new()
	jet_mesh.size = Vector2.ONE
	_jet_mat = ShaderMaterial.new()
	_jet_mat.shader = _drop_mat.shader
	_jet_mat.set_shader_parameter(&"streak", tuning.jet_streak)
	_jet_mat.set_shader_parameter(&"speed_decay", 1.4)
	_jet_mat.set_shader_parameter(&"size_skew", 1.5)
	jet_mesh.material = _jet_mat
	var mist_mesh: QuadMesh = QuadMesh.new()
	mist_mesh.size = Vector2.ONE
	var mist_mat: StandardMaterial3D = StandardMaterial3D.new()
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist_mat.particles_anim_h_frames = 1
	mist_mat.particles_anim_v_frames = 1
	mist_mat.vertex_color_use_as_albedo = true
	mist_mat.albedo_color = Color(0.07, 0.004, 0.007, 0.4)   # a soft maroon puff, thin enough to see through
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_mat.roughness = 1.0
	mist_mat.albedo_texture = _soft_dot()
	mist_mesh.material = mist_mat
	var spurt_proc: ParticleProcessMaterial = _spurt_process()
	var mist_proc: ParticleProcessMaterial = _mist_process()
	var drip_proc: ParticleProcessMaterial = _drip_process()
	var jet_proc: ParticleProcessMaterial = _jet_process()
	for i: int in range(tuning.burst_pool):
		var root: Node3D = Node3D.new()
		root.name = "Burst%d" % i
		add_child(root)
		# (a gore level makes each of them hold more: amount_ratio stays a share of Normal's numbers)
		root.add_child(_particles("Spurt", roundi(SPURT_NODE_AMOUNT * _built.drops), tuning.spurt_life_s, spurt_proc, drop_mesh))
		root.add_child(_particles("Mist", roundi(MIST_NODE_AMOUNT * _built.mist), tuning.mist_life_s, mist_proc, mist_mesh))
		root.add_child(_particles("Drip", roundi(DRIP_NODE_AMOUNT * _built.drops), tuning.drip_life_s, drip_proc, drop_mesh))
		root.add_child(_particles("Jet", roundi(JET_NODE_AMOUNT * _built.drops), tuning.jet_life_s * _built.jet, jet_proc, jet_mesh))
		_bursts.append(root)


func _particles(node_name: String, amount: int, life: float, proc: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95 if (node_name == "Spurt" or node_name == "Mist") else 0.0
	p.emitting = false
	p.local_coords = false
	p.process_material = proc
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(Vector3(-4.0, -4.0, -4.0), Vector3(8.0, 8.0, 8.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _spurt_process() -> ParticleProcessMaterial:
	var m: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = tuning.spurt_spread_deg
	m.initial_velocity_min = tuning.spurt_speed_min
	m.initial_velocity_max = tuning.spurt_speed_max
	m.gravity = Vector3(0.0, -tuning.particle_gravity, 0.0)
	m.particle_flag_align_y = true
	m.scale_min = tuning.spurt_scale_min * _built.drop_size
	m.scale_max = tuning.spurt_scale_max * _built.drop_size
	return m


func _mist_process() -> ParticleProcessMaterial:
	var m: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 55.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 2.0
	m.gravity = Vector3(0.0, -0.8, 0.0)
	m.damping_min = 1.5
	m.damping_max = 3.0
	m.scale_min = 0.08
	m.scale_max = 0.26
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.4))
	var grow_tex: CurveTexture = CurveTexture.new()
	grow_tex.curve = grow
	m.scale_curve = grow_tex
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.15, Color(1.0, 1.0, 1.0, 0.6))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var ramp_tex: GradientTexture1D = GradientTexture1D.new()
	ramp_tex.gradient = ramp
	m.color_ramp = ramp_tex
	return m


func _drip_process() -> ParticleProcessMaterial:
	var m: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 0.05
	m.initial_velocity_max = 0.35
	m.gravity = Vector3(0.0, -tuning.particle_gravity, 0.0)
	m.particle_flag_align_y = true
	m.scale_min = 0.012
	m.scale_max = 0.022
	return m


## An arterial jet: a narrow, fast stream of small droplets that arcs and falls (a ribbon of beads, not a fan).
func _jet_process() -> ParticleProcessMaterial:
	var m: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = tuning.jet_spread_deg * _built.drops     # (four times the drops in one line read as a red rod)
	m.initial_velocity_min = tuning.jet_speed_min * _built.jet
	m.initial_velocity_max = tuning.jet_speed_max * _built.jet
	m.gravity = Vector3(0.0, -tuning.particle_gravity * 0.7, 0.0)
	m.particle_flag_align_y = true
	m.scale_min = tuning.jet_scale_min * _built.drop_size
	m.scale_max = tuning.jet_scale_max * _built.drop_size
	return m


func _soft_dot() -> Texture2D:
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	g.add_point(0.45, Color(1.0, 1.0, 1.0, 0.55))
	g.add_point(0.75, Color(1.0, 1.0, 1.0, 0.12))
	g.set_color(g.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	var t: GradientTexture2D = GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


# ------------------------------------------------------------------------------------------------ hits
func hit(at: Vector3, normal: Vector3, severity: float, kind: Kind, fly: Vector3 = Vector3.ZERO) -> void:
	var reduced: bool = DismemberGuard.reduced_gore
	var sev: float = clampf(severity, 0.0, 1.0)
	if reduced:
		sev *= tuning.reduced_gore_scale
	var n: Vector3 = normal.normalized() if normal.length() > 0.001 else Vector3.UP
	var mult: Vector3 = tuning.kind_mult[int(kind)]
	_fire_burst(at, n, sev, mult, kind, reduced)
	# a blow on a body (`fly` given) is the only call for it, and throws what reaches the ground for both of the calls it used to get
	var share: float = tuning.body_drop_rays_mult if fly != Vector3.ZERO else 1.0
	var rays: int = roundi(lerpf(float(tuning.droplet_rays_min), float(tuning.droplet_rays_max), sev) * mult.z * share)
	var way: Vector3 = fly.normalized() if fly.length() > 0.001 else n
	for i: int in range(rays):
		_throw_droplet(at, way, sev)
	var gore: GoreTuning = GoreTuning.current()
	_dice = _extra                                    # what the level adds draws nothing from the game's stream
	for i: int in range(roundi(float(rays) * (gore.drops - 1.0) * (STUMP_EXTRA if kind == Kind.STUMP else 1.0))):
		_throw_droplet(at, way, sev)
	_dice = _rng


func _fire_burst(at: Vector3, n: Vector3, sev: float, mult: Vector3, kind: Kind = Kind.SLASH, reduced: bool = false) -> void:
	if _built != GoreTuning.current():                # the level was changed in play
		_rebuild_bursts()
		_grow_ring()
	if _bursts.is_empty():
		return
	var root: Node3D = _bursts[_burst_next]
	_burst_next = (_burst_next + 1) % _bursts.size()
	var up: Vector3 = n
	var side: Vector3 = up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd: Vector3 = side.cross(up).normalized()
	root.global_transform = Transform3D(Basis(side, up, -fwd), at + n * 0.02)
	_drop_mat.set_shader_parameter(&"dark", 1.0 if reduced else 0.0)
	_jet_mat.set_shader_parameter(&"dark", 1.0 if reduced else 0.0)
	_drop_mat.set_shader_parameter(&"matte", ExactCuts.enabled)
	_jet_mat.set_shader_parameter(&"matte", ExactCuts.enabled)
	var spurt: GPUParticles3D = root.get_node("Spurt") as GPUParticles3D
	var mist: GPUParticles3D = root.get_node("Mist") as GPUParticles3D
	var drip: GPUParticles3D = root.get_node("Drip") as GPUParticles3D
	var jet: GPUParticles3D = root.get_node("Jet") as GPUParticles3D
	spurt.amount_ratio = clampf(lerpf(float(tuning.spurt_count_min), float(tuning.spurt_count_max), sev) * mult.x / float(SPURT_NODE_AMOUNT), 0.02, 1.0)
	mist.amount_ratio = clampf(lerpf(float(tuning.mist_count_min), float(tuning.mist_count_max), sev) * mult.y / float(MIST_NODE_AMOUNT), 0.02, 1.0)
	drip.amount_ratio = clampf(lerpf(float(tuning.drip_count_min), float(tuning.drip_count_max), sev) / float(DRIP_NODE_AMOUNT), 0.02, 1.0)
	spurt.restart()
	mist.restart()
	drip.restart()
	# arterial jet: only a severed stump, never under reduced gore
	if kind == Kind.STUMP and not reduced and tuning.jet_enabled:
		jet.amount_ratio = clampf(lerpf(0.3, 1.0, sev), 0.05, 1.0)
		jet.restart()
	else:
		jet.emitting = false


## One droplet leaves the wound on a random ballistic path; where it lands (ground, wall, table) a decal appears
## after its flight time.
func _throw_droplet(at: Vector3, n: Vector3, sev: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var spread: float = deg_to_rad(tuning.spurt_spread_deg * 1.8)
	var dir: Vector3 = _cone(n, spread)
	var speed: float = _dice.randf_range(tuning.spurt_speed_min, tuning.spurt_speed_max) * lerpf(0.55, 1.0, sev) * GoreTuning.current().drop_speed
	var v: Vector3 = dir * speed
	var p: Vector3 = at + n * 0.04
	var t: float = 0.0
	for i: int in range(tuning.trace_steps):
		var dt: float = tuning.trace_dt
		var next_p: Vector3 = p + v * dt + 0.5 * GRAVITY * dt * dt
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p, next_p, tuning.world_mask)
		var res: Dictionary = space.intersect_ray(query)
		if not res.is_empty():
			var hit_pos: Vector3 = res["position"]
			var hit_n: Vector3 = res["normal"]
			var size: float = lerpf(tuning.decal_size_min_m, tuning.decal_size_max_m, clampf(sev * pow(_dice.randf(), 2.5), 0.0, 1.0)) \
					* GoreTuning.current().decal_size
			_pending.append({"t": t + dt * 0.5, "pos": hit_pos, "normal": hit_n, "size": size, "vel": v, "extra": _dice == _extra})
			return
		v += GRAVITY * dt
		p = next_p
		t += dt


func _cone(axis: Vector3, angle: float) -> Vector3:
	var ref: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(ref).normalized()
	var w: Vector3 = axis.cross(u).normalized()
	var a: float = _dice.randf() * TAU
	var tilt: float = angle * sqrt(_dice.randf())
	return (axis * cos(tilt) + (u * cos(a) + w * sin(a)) * sin(tilt)).normalized()


# ------------------------------------------------------------------------------------------------ decals
## Puts one decal on a surface point. Returns its pool index. age_s: pretend it is already this old (tests).
func place_decal(at: Vector3, normal: Vector3, size: float, age_s: float = 0.0, flight: Vector3 = Vector3.ZERO, variant: float = -1.0) -> int:
	var n: Vector3 = normal.normalized()
	var i: int = _head
	if _filled == _ring and GoreTuning.current().decal_ring > 1.0:
		while _pool_slots.has(i):                         # the many drops of a gore level never wipe out the last pools
			i = (i + 1) % _ring
	_head = (i + 1) % _ring
	_filled = mini(_filled + 1, _ring)
	_mm.visible_instance_count = _filled
	for g: int in range(_growing.size() - 1, -1, -1):    # a pool that was still spreading here is gone: its slot is reused
		if ExactCuts.enabled and _growing[g]["i"] == i:
			_growing.remove_at(g)
	var wall: bool = absf(n.y) < 0.5
	var y_axis: Vector3
	var x_axis: Vector3
	var elong: float = 1.0
	var along: Vector3 = flight - n * flight.dot(n)       # the way the blood was flying, along the surface
	if wall:
		y_axis = (Vector3.UP - n * n.dot(Vector3.UP)).normalized()
		x_axis = y_axis.cross(n).normalized()
	else:
		if along.length() > 0.05:
			# a slanted hit smears out along the flight: the more grazing, the longer the splash
			x_axis = along.normalized()
			var grazing: float = clampf(1.0 - absf(flight.normalized().dot(n)), 0.0, 1.0)
			elong = lerpf(1.0, tuning.splash_elong_max, grazing * grazing)
		else:
			var a: float = _dice.randf() * TAU
			var ref: Vector3 = Vector3.FORWARD if absf(n.y) > 0.9 else Vector3.UP
			var u: Vector3 = n.cross(ref).normalized()
			var w: Vector3 = n.cross(u).normalized()
			x_axis = u * cos(a) + w * sin(a)
		y_axis = n.cross(x_axis).normalized()
	var basis: Basis = Basis(x_axis * size * sqrt(elong), y_axis * size / sqrt(elong), n)
	var origin: Vector3 = at + n * tuning.decal_lift_m
	_mm.set_instance_transform(i, Transform3D(basis, origin))
	_extent[i] = Vector2(size * sqrt(elong), size / sqrt(elong))
	_pos[i] = at
	_age[i] = age_s
	_wash[i] = 0.0
	_seed[i] = _dice.randf() if variant < 0.0 else variant
	var turf: GrassField = GrassField.current()
	_wall[i] = 1.0 if wall else (TURF_DECAL if turf != null and turf.on_turf(at) else 0.0)
	_sheltered[i] = 1 if _is_sheltered(at + n * 0.1) else 0
	_active[i] = 1
	_push_custom(i)
	return i


func place_pool(at: Vector3, radius: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 3.0, tuning.world_mask)
	var res: Dictionary = space.intersect_ray(query)
	if res.is_empty():
		return
	var hit_pos: Vector3 = res["position"]
	var hit_n: Vector3 = res["normal"]
	var full: float = pool_full_size(radius)
	# one pool, round clot shape (variant 1), growing from a spot to full size
	var i: int = place_decal(hit_pos, hit_n, full * 0.12, 0.0, Vector3.ZERO, 0.27 + _rng.randf() * 0.2)
	var transform_now: Transform3D = _mm.get_instance_transform(i)
	var bx: Vector3 = transform_now.basis.x.normalized()
	var by: Vector3 = transform_now.basis.y.normalized()
	var nrm: Vector3 = hit_n.normalized()
	var lift: float = tuning.decal_lift_m + _pool_bump_lift(space, hit_pos, nrm, bx, by, full * 0.5 * tuning.pool_rim_probe)
	_note_pool(hit_pos, full, i)
	_growing.append({"i": i, "at": hit_pos, "n": nrm, "x": bx, "y": by, "size": full, "t": 0.0, "lift": lift})
	_float_pieces(hit_pos, full * 0.5, lift)


## Full diameter of a pool asked for with `radius`: never smaller than pool_size_min_m, never larger than the max radius.
func pool_full_size(radius: float) -> float:
	var k: float = GoreTuning.current().pool
	return maxf(minf(radius, tuning.pool_radius_max_m) * k * 2.0, tuning.pool_size_min_m * k)


## A flat pool on the tangent plane is cut by any ground that rises above that plane at its rim (a bump, a kerb, a slope): that is
## the hard straight edge. Probes the ground at four rim points and lifts the whole pool over the highest. Probes that land far
## above the plane hit a body or a crate and are left alone (the pool really does go under those).
func _pool_bump_lift(space: PhysicsDirectSpaceState3D, centre: Vector3, nrm: Vector3, bx: Vector3, by: Vector3, reach: float) -> float:
	var lift: float = 0.0
	var dirs: Array[Vector3] = [bx, -bx, by, -by]
	for d: Vector3 in dirs:
		var p: Vector3 = centre + d * reach
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + nrm * 0.4, p - nrm * 0.4, tuning.world_mask)
		var r: Dictionary = space.intersect_ray(q)
		if r.is_empty():
			continue
		var rp: Vector3 = r["position"]
		var above: float = (rp - centre).dot(nrm)
		if above > 0.0 and above <= tuning.pool_rim_slack_m:
			lift = maxf(lift, above)
	return minf(lift, tuning.pool_lift_max_m)


func _is_sheltered(from: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * tuning.shelter_ray_m, tuning.world_mask)
	return not space.intersect_ray(query).is_empty()


func _dry_of(age_s: float) -> float:
	return clampf((age_s - tuning.wet_s) / maxf(tuning.dry_s, 0.001), 0.0, 1.0)


func _push_custom(i: int) -> void:
	_mm.set_instance_custom_data(i, Color(_dry_of(_age[i]), _wash[i], _seed[i], _wall[i]))


func decal_count() -> int:
	var n: int = 0
	for i: int in range(_filled):
		if _active[i] == 1 and _wash[i] < 0.999:
			n += 1
	return n


func decal_info(i: int) -> Dictionary:
	return {"pos": _pos[i], "age": _age[i], "dry": _dry_of(_age[i]), "wash": _wash[i], "sheltered": _sheltered[i] == 1, "wall": _wall[i] > 0.5}


## Width and length of decal i in metres.
func decal_extent(i: int) -> Vector2:
	return _extent[i]


func pool_filled() -> int:
	return _filled


## Strength of the rain right now, 0..1 (gated: damp is not rain). The weather system's washing water, which a drizzle
## never raises (MOOD-6); without one (a test room) the surfaces' wetness.
func rain_level() -> float:
	var wet: float = rain_override
	if wet < 0.0:
		var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem if is_inside_tree() else null
		if weather != null:
			wet = weather.washing_water()
		else:
			var env: WorldEnvironmentController = WorldEnvironmentController.current()
			wet = env.wetness() if env != null else 0.0
	return smoothstep(tuning.rain_gate_low, tuning.rain_gate_high, wet)


# ------------------------------------------------------------------------------------------------ drips and fed pools
const POOLS_KEPT: int = 16
const POOL_SOLID: float = 0.26             # x a pool's full size: blood all over within this of its middle
const SPLASHES_LOOKED_AT: int = 48
const STUMP_EXTRA: float = 0.25            # a stump sprays again and again over the same ground: a quarter of what a level adds
const DRIPPERS: int = 6                    # falling drops in the air at once
const DROP_SIZE_M: float = 0.05
const SLOPE_STRETCH: float = 2.4           # a fed pool on a slope is this much longer per unit of sine
const SLOPE_MIN: float = 0.03              # flatter ground than this: a round pool

var drops_fallen: int = 0                  # tests
var _drippers: Array[GPUParticles3D] = []
var _dripper_next: int = 0


func fall_drop(at: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var res: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 4.0, tuning.world_mask))
	if res.is_empty():
		return
	var hit_pos: Vector3 = res["position"]
	var hit_n: Vector3 = res["normal"]
	if _drippers.size() < DRIPPERS:
		var mesh: QuadMesh = QuadMesh.new()
		mesh.size = Vector2.ONE
		mesh.material = _drop_mat
		var made: GPUParticles3D = _particles("Dripper", 1, tuning.drip_life_s, _drip_process(), mesh)
		made.explosiveness = 1.0
		add_child(made)
		_drippers.append(made)
	var node: GPUParticles3D = _drippers[_dripper_next % _drippers.size()]
	_dripper_next += 1
	node.global_position = at
	node.restart()
	drops_fallen += 1
	var fall_s: float = sqrt(2.0 * maxf(at.y - hit_pos.y, 0.0) / absf(GRAVITY.y))
	_pending.append({"t": fall_s, "pos": hit_pos, "normal": hit_n, "size": DROP_SIZE_M * _dice.randf_range(0.7, 1.3),
			"vel": Vector3.ZERO, "extra": _dice == _extra})


func place_feed_pool(at: Vector3, radius: float, grow_s: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var res: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 3.0,
			tuning.world_mask))
	if res.is_empty():
		return
	var hit_pos: Vector3 = res["position"]
	var hit_n: Vector3 = res["normal"]
	var nrm: Vector3 = hit_n.normalized()
	var full: float = pool_full_size(radius)
	var i: int = place_decal(hit_pos, nrm, full * 0.12, 0.0, Vector3.ZERO, 0.27 + _rng.randf() * 0.2)
	var now: Transform3D = _mm.get_instance_transform(i)
	var bx: Vector3 = now.basis.x.normalized()
	var downhill: Vector3 = Vector3.DOWN - nrm * Vector3.DOWN.dot(nrm)
	var slope: float = downhill.length()
	var stretch: float = 1.0
	if slope > SLOPE_MIN:
		bx = downhill / slope
		stretch = 1.0 + slope * SLOPE_STRETCH
	var by: Vector3 = nrm.cross(bx).normalized()
	var lift: float = tuning.decal_lift_m + _pool_bump_lift(space, hit_pos, nrm, bx, by, full * 0.5 * tuning.pool_rim_probe)
	_note_pool(hit_pos, full, i)
	_growing.append({"i": i, "at": hit_pos, "n": nrm, "x": bx, "y": by, "size": full, "t": 0.0, "lift": lift,
			"grow_s": grow_s / GoreTuning.current().pool_speed, "stretch": stretch})
	_float_pieces(hit_pos, full * 0.5 * stretch, lift)


func _float_pieces(at: Vector3, radius: float, lift: float) -> void:
	var pieces: FleshPieces = get_node_or_null(FleshPieces.NAME) as FleshPieces
	if pieces != null:
		pieces.float_on(at, radius, lift)


# ------------------------------------------------------------------------------------------------ time
func _process(delta: float) -> void:
	if _built != GoreTuning.current():                # the level was changed in play: ready before the first blow
		_rebuild_bursts()
		_grow_ring()
		_ready_pieces()
	if ExactCuts.enabled and DismemberGuard.reduced_gore:
		_stop_under_reduced_gore()
	_advance_flight(delta)
	_advance_pools(delta)
	_advance_sprays(delta)
	_tick_acc += delta
	if _tick_acc >= tuning.tick_s:
		var dt: float = _tick_acc
		_tick_acc = 0.0
		_step(dt)


## Runs `seconds` of drying and washing at once (tests and captures). Droplets in flight land first.
func simulate(seconds: float) -> void:
	for p: Dictionary in _pending:
		_land(p)
	_pending.clear()
	var left: float = seconds
	while left > 0.0:
		var dt: float = minf(left, tuning.tick_s * 4.0)
		_step(dt)
		left -= dt


## Reduced gore switched on in play: fed pools stop where they are and stump sprays end, at once.
func _stop_under_reduced_gore() -> void:
	_growing = _growing.filter(func(g: Dictionary) -> bool: return not g.has("grow_s"))     # "grow_s": a fed pool
	_sprays.clear()


func _advance_pools(delta: float) -> void:
	if _growing.is_empty():
		return
	var keep: Array[Dictionary] = []
	for g: Dictionary in _growing:
		var t0: float = g["t"]
		var t: float = t0 + delta
		g["t"] = t
		var grow_s: float = g.get("grow_s", tuning.pool_grow_s / GoreTuning.current().pool_speed)
		var k: float = clampf(t / maxf(grow_s, 0.1), 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - k, 2.0)      # fast at first, then slowing: blood spreading
		var full: float = g["size"]
		var size: float = full * lerpf(0.12, 1.0, eased)
		var i: int = g["i"]
		var nrm: Vector3 = g["n"]
		var bx: Vector3 = g["x"]
		var by: Vector3 = g["y"]
		var at: Vector3 = g["at"]
		var lift: float = g.get("lift", tuning.decal_lift_m)
		# a fed pool on a slope lengthens: its upper edge stays, the rest creeps down
		var stretch: float = g.get("stretch", 1.0)
		var long: float = size * lerpf(1.0, stretch, eased)
		_mm.set_instance_transform(i, Transform3D(Basis(bx * long, by * size, nrm), at + bx * (long - size) * 0.5 + nrm * lift))
		_extent[i] = Vector2(long, size)
		if stretch > 1.0:
			_pos[i] = at + bx * (long - size) * 0.5      # its middle went down with it
		if k < 1.0:
			keep.append(g)
	_growing = keep


func _advance_flight(delta: float) -> void:
	if _pending.is_empty():
		return
	var keep: Array[Dictionary] = []
	for p: Dictionary in _pending:
		var t: float = p["t"]
		t -= delta
		if t <= 0.0:
			_land(p)
		else:
			p["t"] = t
			keep.append(p)
	_pending = keep


func _land(p: Dictionary) -> void:
	var at: Vector3 = p["pos"]
	var n: Vector3 = p["normal"]
	var size: float = p["size"]
	var vel: Vector3 = p.get("vel", Vector3.ZERO)
	var extra: bool = p.get("extra", false)
	if GoreTuning.current().decal_ring > 1.0 and (_in_pool(at, size) or _on_splash(at, size)):
		return                                 # blood on blood: not seen, and each layer costs as much to draw
	_dice = _extra if extra else _rng
	place_decal(at, n, size, 0.0, vel)
	_dice = _rng


func _note_pool(at: Vector3, full: float, slot: int) -> void:
	_pool_slots.append(slot)
	_pools.append(Vector4(at.x, at.y, at.z, full * POOL_SOLID))
	if _pools.size() > POOLS_KEPT:
		_pools.remove_at(0)
		_pool_slots.remove_at(0)


## Whether a splash of `size` at `at` lies wholly in one of the last pools.
func _in_pool(at: Vector3, size: float) -> bool:
	for pool: Vector4 in _pools:
		if absf(at.y - pool.y) < 0.06 and Vector2(at.x - pool.x, at.z - pool.z).length() < pool.w - size * 0.3:
			return true
	return false


## Whether a splash of `size` at `at` lies on the middle of one of the last few that is as large.
func _on_splash(at: Vector3, size: float) -> bool:
	for back: int in range(1, mini(_filled, SPLASHES_LOOKED_AT) + 1):
		var i: int = posmod(_head - back, _ring)
		if _active[i] == 1 and _extent[i].y >= size and _pos[i].distance_squared_to(at) < _extent[i].y * _extent[i].y * 0.03:
			return true
	return false


func _step(dt: float) -> void:
	var rain: float = rain_level()
	var wash_rate: float = rain / maxf(tuning.wash_full_rain_s, 0.001)
	for i: int in range(_filled):
		if _active[i] == 0:
			continue
		var changed: bool = false
		var old_dry: float = _dry_of(_age[i])
		_age[i] += dt
		if _dry_of(_age[i]) != old_dry:
			changed = true
		if wash_rate > 0.0 and _sheltered[i] == 0 and _wash[i] < 1.0:
			_wash[i] = minf(_wash[i] + wash_rate * dt, 1.0)
			changed = true
		if changed:
			_push_custom(i)
	_step_stains(dt)


## Forgets every decal (new level, tests).
func clear_decals() -> void:
	for i: int in range(tuning.max_decals):
		_active[i] = 0
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_head = 0
	_filled = 0
	_mm.visible_instance_count = 0
	_pending.clear()
	_growing.clear()
	_pools.clear()
	_pool_slots.clear()


# ------------------------------------------------------------------------------------------------ sprays
func start_spray(attach: Node3D, local_pos: Vector3, local_dir: Vector3, seconds: float) -> void:
	seconds *= GoreTuning.current().spray_time
	_sprays.append({"node": attach, "pos": local_pos, "dir": local_dir.normalized(), "left": seconds, "total": seconds, "next": 0.0})


func _advance_sprays(delta: float) -> void:
	if _sprays.is_empty():
		return
	var keep: Array[Dictionary] = []
	for s: Dictionary in _sprays:
		var raw: Variant = s["node"]
		if not is_instance_valid(raw):
			continue
		var node: Node3D = raw
		if not node.is_inside_tree():
			continue
		var left: float = s["left"]
		var next: float = s["next"]
		left -= delta
		next -= delta
		if next <= 0.0:
			next = tuning.spray_interval_s
			var total: float = s["total"]
			var lp: Vector3 = s["pos"]
			var ld: Vector3 = s["dir"]
			var sev: float = clampf(0.25 + 0.75 * left / maxf(total, 0.01), 0.0, 1.0)
			hit(node.to_global(lp), (node.global_transform.basis * ld).normalized(), sev, Kind.STUMP)
		s["left"] = left
		s["next"] = next
		if left > 0.0:
			keep.append(s)
	_sprays = keep


# ------------------------------------------------------------------------------------------------ stains
func stain_target(target: Node, amount: float) -> void:
	for mi: MeshInstance3D in _bloody_meshes(target):
		_stain_mesh(mi, amount)
	if _is_held(target):
		_held = weakref(target)
		if smear_pending > 0:
			_smear(target, smear_pending)
			smear_pending = 0


## Flags the stained held pieces under `target` (their zone's length carries the flags; blood_zone_k takes it mod 10).
func _smear(target: Node, level: int) -> void:
	for mi: MeshInstance3D in _bloody_meshes(target):
		var zone: Variant = mi.get_instance_shader_parameter(ZONE_UNIFORM)
		if typeof(zone) != TYPE_VECTOR2:
			continue
		var at: Vector2 = zone
		if at.y <= 0.0:
			continue
		var length: float = fmod(at.y, BLUNT_FLAG)
		var had: int = floori(at.y / BLUNT_FLAG)
		var flags: float = BLUNT_FLAG + (HAIR_FLAG if level > 1 or had > 1 else 0.0)
		mi.set_instance_shader_parameter(ZONE_UNIFORM, Vector2(at.x, length + flags))


static func _is_held(target: Node) -> bool:
	var node: Node = target
	while node != null:
		if node is FpRig:
			return true
		node = node.get_parent()
	return false


func skin_burst(target: Node, world_pos: Vector3, along: Vector3) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var best_d: float = INF
	for mi: MeshInstance3D in _bloody_meshes(target):
		if mi.skin == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var local: Vector3 = mi.global_transform.affine_inverse() * world_pos
		if skel == null or _aabb_distance(mi.get_aabb(), local) > ONTO_SKIN_M:
			continue
		var map: SegmentMap = SegmentMap.for_mesh(mi.mesh, mi.skin)
		if map.weights.size() < map.vertex_count * map.stride:
			continue
		var met: SkinHit = _onto_skin(map, _posed(mi.skin, skel), local, mi.global_transform.basis.inverse() * along)
		if met == null or met.point.distance_to(local) >= best_d:
			continue
		best_d = met.point.distance_to(local)
		_burst = met
		_burst_on = mi.get_instance_id()
		_burst_at = world_pos
		# on along the swing, over the skin and lifted off it; never into the body, and not back into the striker's face
		var normal: Vector3 = (mi.global_transform.basis * met.normal).normalized()
		var swing: Vector3 = along.normalized()
		var way: Vector3 = (swing - normal * swing.dot(normal)) + normal * tuning.burst_out_frac + Vector3.UP * tuning.burst_up_frac
		out = PackedVector3Array([mi.global_transform * met.point, way.normalized()])
	return out


## Adds the wound to the meshes whose bounds are within splat_reach_m of the point (the nearest one if none is).
## `along` (world): the way the blow was going, so that the wound lands on the side it came from. `heavy`: a heavy or killing blow.
func stain_target_at(target: Node, world_pos: Vector3, amount: float, along: Vector3 = Vector3.ZERO, heavy: bool = false) -> void:
	var meshes: Array[MeshInstance3D] = _bloody_meshes(target)
	if meshes.is_empty():
		return
	var best: MeshInstance3D = null
	var best_d: float = INF
	var hits: int = 0
	for mi: MeshInstance3D in meshes:
		var local: Vector3 = mi.global_transform.affine_inverse() * world_pos
		var d: float = _aabb_distance(mi.get_aabb(), local)
		if d < best_d:
			best_d = d
			best = mi
		if d <= tuning.splat_reach_m:
			hits += 1
			_stain_mesh(mi, amount)
			_add_splat(mi, local, amount, mi.global_transform.basis.inverse() * along, heavy)
	if hits == 0 and best != null:
		_stain_mesh(best, amount)
		_add_splat(best, best.global_transform.affine_inverse() * world_pos, amount, best.global_transform.basis.inverse() * along, heavy)


func _aabb_distance(box: AABB, p: Vector3) -> float:
	var c: Vector3 = p.clamp(box.position, box.end)
	return c.distance_to(p)


func _add_splat(mi: MeshInstance3D, local: Vector3, amount: float, along: Vector3 = Vector3.ZERO, heavy: bool = false) -> void:
	var rec: Dictionary = _stained.get(mi.get_instance_id(), {})
	if rec.is_empty() or not _has_wound_uniform(mi):
		return
	var raw: Variant = rec.get("splats", [])
	var splats: Array = raw
	var radius: float = lerpf(tuning.splat_radius_min_m, tuning.splat_radius_max_m, clampf(amount, 0.0, 1.0))
	# a wound never covers a small mesh (head, hood, hand): at most 30% of its longest side
	var box: AABB = mi.get_aabb()
	var cap: float = maxf(box.get_longest_axis_size() * tuning.splat_mesh_frac, 0.02)
	# a whole actor is one mesh, so its head and hood are "small" only by where they sit: near the top of a tall mesh a wound
	# is a patch the size of a hand, never a soak of the whole head
	if box.size.y >= tuning.splat_tall_mesh_m and (local.y - box.position.y) / box.size.y >= tuning.splat_head_zone:
		cap = minf(cap, tuning.splat_head_heavy_radius_m if heavy else tuning.splat_head_radius_m)
	radius = minf(radius, cap)
	for entry: Variant in splats:
		var sp: Dictionary = entry
		var at: Vector3 = sp["pos"]
		if at.distance_to(local) <= tuning.splat_merge_m:
			var r0: float = sp["r"]
			sp["r"] = maxf(r0, minf(maxf(r0, radius) + radius * 0.25, minf(tuning.splat_radius_max_m * 1.4, cap)))
			sp["t"] = 0.0
			rec["splats"] = splats
			_push_splats(mi, rec)
			return
	var slot: int = -1
	if splats.size() >= MAX_SPLATS:
		var least: int = 0                                # the one that is missed least: the smallest, of equals the driest
		for i: int in range(1, splats.size()):
			var a: Dictionary = splats[i]
			var b: Dictionary = splats[least]
			var ra: float = a["r"]
			var rb: float = b["r"]
			var ta: float = a["t"]
			var tb: float = b["t"]
			if ra < rb or (ra == rb and ta > tb):
				least = i
		slot = least
	var wound: Dictionary = {"pos": local, "r": radius, "t": 0.0, "along": along}
	if _burst_on == mi.get_instance_id() and _burst_at.is_equal_approx(mi.global_transform * local):
		wound["met"] = _burst
		wound["met_mesh"] = mi.mesh
	_await_bind(mi, wound)
	if slot >= 0:
		splats[slot] = wound                            # in its place: the others keep their slot, and so their shape
	else:
		splats.append(wound)
	rec["splats"] = splats
	_push_splats(mi, rec)


# ------------------------------------------------------------------------------------------------ wounds that move
## The shader sees the skinned position, so a wound fixed in mesh space swam as the cloth moved through it. Each wound
## remembers the skin of the nearest vertex (up to 4 bones) and where it sat in their rest space, and is carried along.
## The binding waits for the next skeleton_updated: only there do the bone poses hold what the modifiers (the hit lean, a
## ragdoll) add, so what is on screen. A mesh without a skin (a weapon) keeps its wound where it was set.
func _await_bind(mi: MeshInstance3D, wound: Dictionary) -> void:
	if mi.skin == null or mi.mesh == null:
		return
	var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel == null:
		return
	wound["fresh"] = true
	_follow_start(skel, mi.get_instance_id())


## Binds `wound` to the skin as it stands now. The vertex arrays are SegmentMap's (read when the body was built).
func _bind_wound(mi: MeshInstance3D, skel: Skeleton3D, wound: Dictionary) -> void:
	var local: Vector3 = wound["pos"]
	var skin: Skin = mi.skin
	var map: SegmentMap = SegmentMap.for_mesh(mi.mesh, skin)
	var n: int = map.stride
	if map.weights.size() < map.vertex_count * n:
		return
	var bone_of: PackedInt32Array = PackedInt32Array()
	for k: int in range(skin.get_bind_count()):
		var bone: int = skin.get_bind_bone(k)
		bone_of.append(bone if bone >= 0 else skel.find_bone(skin.get_bind_name(k)))
	var posed: Array[Transform3D] = _posed(skin, skel)
	var along: Vector3 = wound.get("along", Vector3.ZERO)
	var best: int = -1
	var met: SkinHit = wound.get("met")
	var met_mesh: Mesh = wound.get("met_mesh")
	wound.erase("met")
	wound.erase("met_mesh")
	if met != null and met_mesh == mi.mesh:                                  # (else of a body that has been cut since)
		var placed: Dictionary[int, Vector3] = {}
		local = _placed(map, posed, placed, map.indices[met.triangle]) * met.shares.x \
				+ _placed(map, posed, placed, map.indices[met.triangle + 1]) * met.shares.y \
				+ _placed(map, posed, placed, map.indices[met.triangle + 2]) * met.shares.z
		wound["pos"] = local
		best = met.vertex
	else:
		var on_skin: SkinHit = _onto_skin(map, posed, local, along)
		if on_skin != null:
			local = on_skin.point
			wound["pos"] = local
			best = on_skin.vertex
		else:
			best = _nearest_vertex(map, posed, local)
	if best < 0:
		return
	var picks: Array[Vector2] = []                      # (weight, bind)
	for j: int in range(best * n, best * n + n):
		if map.weights[j] > 0.001 and bone_of[map.bones[j]] >= 0:
			picks.append(Vector2(map.weights[j], map.bones[j]))
	picks.sort()
	picks.reverse()
	picks.resize(mini(picks.size(), 4))
	var total: float = 0.0
	for p: Vector2 in picks:
		total += p.x
	if total <= 0.0:
		return
	var blend: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for p: Vector2 in picks:
		var x: Transform3D = posed[int(p.y)]
		var w: float = p.x / total
		blend.basis.x += x.basis.x * w
		blend.basis.y += x.basis.y * w
		blend.basis.z += x.basis.z * w
		blend.origin += x.origin * w
	if absf(blend.basis.determinant()) < 0.05:
		return
	var rest: Vector3 = blend.affine_inverse() * local
	var ids: PackedInt32Array = PackedInt32Array()
	var in_bone: PackedVector3Array = PackedVector3Array()
	var share: PackedFloat32Array = PackedFloat32Array()
	for p: Vector2 in picks:
		ids.append(bone_of[int(p.y)])
		in_bone.append(skin.get_bind_pose(int(p.y)) * rest)
		share.append(p.x / total)
	wound["bones"] = ids
	wound["at"] = in_bone
	wound["share"] = share


## The vertex nearest `local` when no skin is close enough to move onto: a walk over the whole mesh.
func _nearest_vertex(map: SegmentMap, posed: Array[Transform3D], local: Vector3) -> int:
	var n: int = map.stride
	var back: PackedVector3Array = PackedVector3Array()  # the hit seen from each bone's rest
	for x: Transform3D in posed:
		back.append(x.affine_inverse() * local)
	# Roughly first (the hit taken back through each vertex's strongest bone), then the near ones skinned in full: on a
	# skirt the strongest bone alone is centimetres off.
	var best: int = -1
	var best_d: float = INF
	var rough: int = -1
	var rough_d: float = INF
	for i: int in range(map.vertex_count):
		var top: int = i * n
		for j: int in range(i * n + 1, i * n + n):
			if map.weights[j] > map.weights[top]:
				top = j
		var d: float = map.vertices[i].distance_squared_to(back[map.bones[top]])
		if d < rough_d:
			rough_d = d
			rough = i
		if d > NEAR_M * NEAR_M:
			continue
		var v: Vector3 = map.vertices[i]
		var at: Vector3 = Vector3.ZERO
		var sum: float = 0.0
		for j: int in range(i * n, i * n + n):
			var w: float = map.weights[j]
			if w > 0.001:
				at += (posed[map.bones[j]] * v) * w
				sum += w
		var off: float = (at / maxf(sum, 0.001)).distance_squared_to(local)
		if off < best_d:
			best_d = off
			best = i
	return best if best >= 0 else rough


## Bind pose to mesh space, as the skin stands now.
func _posed(skin: Skin, skel: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for k: int in range(skin.get_bind_count()):
		var bone: int = skin.get_bind_bone(k)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(k))
		out.append(skel.get_bone_global_pose(bone) * skin.get_bind_pose(k) if bone >= 0 else Transform3D.IDENTITY)
	return out


## The point of the drawn skin a wound at `at` (mesh space) belongs on: back along the blow (`along`, mesh space) from `at` to the skin, or
## the closest skin when there is none that way. Null when no skin is within ONTO_SKIN_M. Whole patches, then triangles, are ruled out by
## where one bone carries them and how far the other bones can pull them from there in this pose, then by their first corner; the few left
## are posed in full. The search starts from a triangle that is likely near: one of the patch that looks nearest.
func _onto_skin(map: SegmentMap, posed: Array[Transform3D], at: Vector3, along: Vector3) -> SkinHit:
	map.build_patches()
	var order: Array[Vector3] = []                            # (how near the patch can be, patch, how far the other bones can pull)
	var likely: int = -1
	var likely_d: float = INF
	for p: int in range(map.patch_bind.size()):
		var own: Transform3D = posed[map.patch_bind[p]]
		var centre: Vector3 = map.patch_centre[p]
		var there: Vector3 = own * centre
		var lower: float = there.distance_to(at) - map.patch_radius[p]
		if lower > ONTO_SKIN_M + PULL_MOST_M:
			continue
		if lower < likely_d:
			likely_d = lower
			likely = p
		var pull: float = 0.0
		for other: int in map.patch_others[p]:
			var with: Transform3D = posed[other]
			var turned: float = sqrt((with.basis.x - own.basis.x).length_squared() + (with.basis.y - own.basis.y).length_squared()
					+ (with.basis.z - own.basis.z).length_squared())
			pull = maxf(pull, (with * centre).distance_to(there) + turned * map.patch_radius[p])
		lower -= pull * map.patch_loose[p]
		if lower < ONTO_SKIN_M:
			order.append(Vector3(lower, p, pull))
	order.sort()
	var way: Vector3 = -along.normalized()
	var placed: Dictionary[int, Vector3] = {}                 # vertices posed so far
	var closest_t: int = -1
	var closest_q: Vector3 = Vector3.ZERO
	var closest_d: float = ONTO_SKIN_M
	var struck_t: int = -1
	var struck_q: Vector3 = Vector3.ZERO
	var struck_d: float = ONTO_SKIN_M
	var guess: int = _nearest_of(map, likely, posed[map.patch_bind[likely]].affine_inverse() * at) if likely >= 0 else -1
	if guess >= 0:
		closest_q = _closest_on_triangle(at, _placed(map, posed, placed, map.indices[guess]), _placed(map, posed, placed, map.indices[guess + 1]),
				_placed(map, posed, placed, map.indices[guess + 2]))
		closest_d = minf(at.distance_to(closest_q), ONTO_SKIN_M)
		closest_t = guess if closest_d < ONTO_SKIN_M else -1
	for entry: Vector3 in order:
		if entry.x > minf(closest_d + ONTO_DETOUR_M, ONTO_SKIN_M):
			break
		var p: int = int(entry.y)
		if entry.x > closest_d:                                 # nothing nearer in it: only what the blow went through counts
			var bound: float = map.patch_radius[p] + entry.z * map.patch_loose[p]
			var mid: Vector3 = posed[map.patch_bind[p]] * map.patch_centre[p] - at
			var on: float = mid.dot(way)
			if way == Vector3.ZERO or mid.length_squared() - on * on > bound * bound or on < -bound \
					or on > minf(struck_d, closest_d + ONTO_DETOUR_M) + bound:
				continue
		var home: Transform3D = posed[map.patch_bind[p]].affine_inverse()
		var from: Vector3 = home * at
		var back: Vector3 = (home.basis * way).normalized() if way != Vector3.ZERO else Vector3.ZERO
		var tris: PackedInt32Array = map.patch_tris[p]
		var mids: PackedVector3Array = map.patch_mid[p]
		var reaches: PackedFloat32Array = map.patch_reach[p]
		var shares: PackedFloat32Array = map.patch_share[p]
		for k: int in range(tris.size()):
			var r: float = reaches[k] + shares[k] * entry.z
			var off: Vector3 = mids[k] - from
			var far: float = off.length_squared()
			var ahead: float = off.dot(back)
			var may_be_closest: bool = far < (closest_d + r) * (closest_d + r)
			var may_be_struck: bool = back != Vector3.ZERO and far - ahead * ahead <= r * r and ahead > -r \
					and ahead < minf(struck_d, closest_d + ONTO_DETOUR_M) + r
			if not may_be_closest and not may_be_struck:
				continue
			var t: int = tris[k]
			var a: Vector3 = _placed(map, posed, placed, map.indices[t])
			var size: float = reaches[k] * CORNER_REACHES + CORNER_SLACK_M
			off = a - at
			far = off.length_squared()
			ahead = off.dot(way)
			may_be_closest = may_be_closest and far < (closest_d + size) * (closest_d + size)
			may_be_struck = may_be_struck and far - ahead * ahead <= size * size and ahead < minf(struck_d, closest_d + ONTO_DETOUR_M) + size
			if not may_be_closest and not may_be_struck:
				continue
			var b: Vector3 = _placed(map, posed, placed, map.indices[t + 1])
			var c: Vector3 = _placed(map, posed, placed, map.indices[t + 2])
			if may_be_closest:
				var q: Vector3 = _closest_on_triangle(at, a, b, c)
				var d: float = at.distance_to(q)
				if d < closest_d:
					closest_d = d
					closest_q = q
					closest_t = t
			if may_be_struck:
				var met: Variant = Geometry3D.ray_intersects_triangle(at, way, a, b, c)
				if met == null:
					met = Geometry3D.ray_intersects_triangle(at, way, a, c, b)
				if met != null:
					var point: Vector3 = met
					var dist: float = at.distance_to(point)
					if dist < struck_d:
						struck_d = dist
						struck_q = point
						struck_t = t
	if struck_t >= 0 and struck_d <= closest_d + ONTO_DETOUR_M:
		return _skin_hit(map, placed, struck_t, struck_q)
	return _skin_hit(map, placed, closest_t, closest_q) if closest_t >= 0 else null


## The triangle of patch `p` whose middle is nearest to `from` (in the rest space of the patch's strongest bone).
func _nearest_of(map: SegmentMap, p: int, from: Vector3) -> int:
	var mids: PackedVector3Array = map.patch_mid[p]
	var best: int = -1
	var best_d: float = INF
	for k: int in range(mids.size()):
		var d: float = mids[k].distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = k
	return map.patch_tris[p][best] if best >= 0 else -1


## Vertex `i` as the skin has it now (mesh space), kept in `placed`.
func _placed(map: SegmentMap, posed: Array[Transform3D], placed: Dictionary[int, Vector3], i: int) -> Vector3:
	if placed.has(i):
		return placed[i]
	var n: int = map.stride
	var v: Vector3 = map.vertices[i]
	var sum: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for j: int in range(i * n, i * n + n):
		var w: float = map.weights[j]
		if w > 0.001:
			sum += (posed[map.bones[j]] * v) * w
			total += w
	placed[i] = sum / maxf(total, 0.001)
	return placed[i]


## The point `q` of the posed triangle at `t`, with the triangle's outward way and its corner nearest to `q`.
func _skin_hit(map: SegmentMap, placed: Dictionary[int, Vector3], t: int, q: Vector3) -> SkinHit:
	var a: Vector3 = placed[map.indices[t]]
	var b: Vector3 = placed[map.indices[t + 1]]
	var c: Vector3 = placed[map.indices[t + 2]]
	var nearest: int = 0
	for k: int in range(1, 3):
		if placed[map.indices[t + k]].distance_squared_to(q) < placed[map.indices[t + nearest]].distance_squared_to(q):
			nearest = k
	var shares: Vector3 = Geometry3D.get_triangle_barycentric_coords(q, a, b, c)
	if absf(shares.x + shares.y + shares.z - 1.0) > 0.01:              # a triangle without an area
		shares = Vector3.ZERO
		shares[nearest] = 1.0
	return SkinHit.new(q, (c - a).cross(b - a), map.indices[t + nearest], t, shares)


func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() > 0.000000000001:
		normal = normal.normalized()
		var q: Vector3 = p - normal * normal.dot(p - a)
		if (b - a).cross(q - a).dot(normal) >= 0.0 and (c - b).cross(q - b).dot(normal) >= 0.0 and (a - c).cross(q - c).dot(normal) >= 0.0:
			return q
	var best: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b)
	for edge: Vector3 in [Geometry3D.get_closest_point_to_segment(p, b, c), Geometry3D.get_closest_point_to_segment(p, c, a)]:
		if p.distance_squared_to(edge) < p.distance_squared_to(best):
			best = edge
	return best


## skeleton_updated comes after the modifiers (the hit lean, a ragdoll) and only while the pose changes: a body at rest
## costs nothing.
func _follow_start(skel: Skeleton3D, mesh_id: int) -> void:
	var key: int = skel.get_instance_id()
	if not _followed.has(key):
		var meshes: Array[int] = []
		_followed[key] = {"skel": skel, "meshes": meshes}
		skel.skeleton_updated.connect(_follow.bind(key))
	var entry: Dictionary = _followed[key]
	var list: Array[int] = entry["meshes"]
	if not list.has(mesh_id):
		list.append(mesh_id)


func _follow(key: int) -> void:
	if not _followed.has(key):
		return
	var entry: Dictionary = _followed[key]
	var skel: Skeleton3D = entry["skel"]
	var list: Array[int] = entry["meshes"]
	for i: int in range(list.size() - 1, -1, -1):
		if not _stained.has(list[i]):
			list.remove_at(i)                           # washed off or forgotten
			continue
		var rec: Dictionary = _stained[list[i]]
		var raw: Variant = rec["node"]
		if not is_instance_valid(raw):
			list.remove_at(i)
			continue
		var mi: MeshInstance3D = raw
		if mi.is_visible_in_tree():
			_move_wounds(mi, rec, skel)
	if list.is_empty():
		skel.skeleton_updated.disconnect(_follow.bind(key))
		_followed.erase(key)


func _move_wounds(mi: MeshInstance3D, rec: Dictionary, skel: Skeleton3D) -> void:
	var splats: Array = rec["splats"]
	var moved: bool = false
	for entry: Variant in splats:
		var wound: Dictionary = entry
		if wound.erase("fresh"):
			_bind_wound(mi, skel, wound)                # at rest where it was hit: the first move keeps it there
			moved = true
		if not wound.has("bones"):
			continue
		var ids: PackedInt32Array = wound["bones"]
		var in_bone: PackedVector3Array = wound["at"]
		var share: PackedFloat32Array = wound["share"]
		var centre: Vector3 = Vector3.ZERO
		for j: int in range(ids.size()):
			centre += (skel.get_bone_global_pose(ids[j]) * in_bone[j]) * share[j]
		var was: Vector3 = wound["pos"]
		if centre.distance_squared_to(was) > 0.000001:
			wound["pos"] = centre
			moved = true
	if moved:
		_push_splats(mi, rec)


func _push_splats(mi: MeshInstance3D, rec: Dictionary) -> void:
	var raw: Variant = rec.get("splats", [])
	var splats: Array = raw
	var ages: Vector4 = Vector4.ZERO
	for i: int in range(MAX_SPLATS):
		var v: Vector4 = Vector4.ZERO
		if i < splats.size():
			var sp: Dictionary = splats[i]
			var at: Vector3 = sp["pos"]
			var r: float = sp["r"]
			var t: float = sp["t"]
			v = Vector4(at.x, at.y, at.z, r)
			ages[i] = minf(t, tuning.splat_run_s)
		mi.set_instance_shader_parameter(WOUND_UNIFORMS[i], v)
	mi.set_instance_shader_parameter(WOUND_AGE_UNIFORM, ages)


func _stain_mesh(mi: MeshInstance3D, amount: float) -> void:
	var id: int = mi.get_instance_id()
	var rec: Dictionary = {}
	if _stained.has(id):
		rec = _stained[id]
	else:
		if _stained.size() >= tuning.max_stained:
			_forget_oldest_stain()
		rec = {"node": mi, "amount": 0.0, "age": 0.0, "splats": [], "shelter_t": 0.0, "sheltered": false}
	var old: float = rec["amount"]
	var age_s: float = rec["age"]
	var total: float = clampf(old + amount, 0.0, tuning.stain_max_amount)
	# the new blood is fresh: the mix is as old as the weighted average of old and new
	rec["age"] = age_s * (old / maxf(total, 0.0001))
	rec["amount"] = total
	_stained[id] = rec
	mi.set_instance_shader_parameter(STAIN_UNIFORM_AMOUNT, total)
	if _has_zone_uniform(mi):
		var box: AABB = mi.get_aabb()
		var was: Variant = mi.get_instance_shader_parameter(ZONE_UNIFORM)
		var flagged: float = 0.0
		if typeof(was) == TYPE_VECTOR2:
			var at: Vector2 = was
			flagged = floorf(at.y / BLUNT_FLAG) * BLUNT_FLAG
		mi.set_instance_shader_parameter(ZONE_UNIFORM, Vector2(box.end.y, box.size.y + flagged))
		rec["zone"] = true
	var new_age: float = rec["age"]
	mi.set_instance_shader_parameter(STAIN_UNIFORM_DRY, _dry_of(new_age))


func wash_target(target: Node, amount: float) -> void:
	for mi: MeshInstance3D in _bloody_meshes(target):
		var id: int = mi.get_instance_id()
		if not _stained.has(id):
			continue
		var rec: Dictionary = _stained[id]
		var had: float = rec["amount"]
		var left: float = maxf(had - amount, 0.0)
		rec["amount"] = left
		mi.set_instance_shader_parameter(STAIN_UNIFORM_AMOUNT, left)
		if left <= 0.0:
			_clear_splats(mi, rec)
			_stained.erase(id)


## Current blood_amount we set on the first bloody mesh under target (tests, UI).
func stain_amount(target: Node) -> float:
	var best: float = 0.0
	for mi: MeshInstance3D in _bloody_meshes(target):
		var id: int = mi.get_instance_id()
		if _stained.has(id):
			var rec: Dictionary = _stained[id]
			var got: float = rec["amount"]
			best = maxf(best, got)
	return best


func _forget_oldest_stain() -> void:
	var oldest: int = -1
	var oldest_age: float = -1.0
	for id: Variant in _stained:
		var rec: Dictionary = _stained[id]
		var a: float = rec["age"]
		if a > oldest_age:
			oldest_age = a
			oldest = _id_of(id)
	if oldest != -1:
		var gone: Dictionary = _stained[oldest]
		var raw: Variant = gone["node"]
		if is_instance_valid(raw):                          # its stain goes too: unrecorded it would stay, and swim
			var mi: MeshInstance3D = raw
			mi.set_instance_shader_parameter(STAIN_UNIFORM_AMOUNT, 0.0)
			_clear_splats(mi, gone)
		_stained.erase(oldest)


func _id_of(key: Variant) -> int:
	var i: int = key
	return i


func _step_stains(dt: float) -> void:
	var dead: Array[int] = []
	var rain: float = rain_level()
	for id: Variant in _stained:
		var rec: Dictionary = _stained[id]
		var raw: Variant = rec["node"]
		if not is_instance_valid(raw):
			dead.append(_id_of(id))
			continue
		var mi: MeshInstance3D = raw
		var age_s: float = rec["age"]
		var before: float = _dry_of(age_s)
		age_s += dt
		rec["age"] = age_s
		var after: float = _dry_of(age_s)
		if after != before:
			mi.set_instance_shader_parameter(STAIN_UNIFORM_DRY, after)
		_age_splats(mi, rec, dt)
		if rec.get("zone", false) == true:
			# blood on a weapon wipes off by itself over weapon_fade_s
			var had: float = rec["amount"]
			var left: float = maxf(had - dt * tuning.stain_max_amount / maxf(tuning.weapon_fade_s, 1.0), 0.0)
			rec["amount"] = left
			mi.set_instance_shader_parameter(STAIN_UNIFORM_AMOUNT, left)
			if left <= 0.0:
				dead.append(_id_of(id))
				continue
		if rain > 0.0 and _rain_washes(mi, rec, rain, dt):
			dead.append(_id_of(id))
	for id: int in dead:
		_stained.erase(id)
	for key: int in _followed.keys():                   # a freed body takes its signal with it; drop its entry
		var entry: Dictionary = _followed[key]
		if not is_instance_valid(entry["skel"]):
			_followed.erase(key)


func _age_splats(mi: MeshInstance3D, rec: Dictionary, dt: float) -> void:
	var raw: Variant = rec.get("splats", [])
	var splats: Array = raw
	var grew: bool = false
	for entry: Variant in splats:
		var sp: Dictionary = entry
		var t: float = sp["t"]
		if t < tuning.splat_run_s:
			sp["t"] = t + dt
			grew = true
	if grew:
		_push_splats(mi, rec)


## Rain takes fresh blood off an actor that stands under the open sky (an upward ray every actor_shelter_check_s). Returns
## true when the stain is gone.
func _rain_washes(mi: MeshInstance3D, rec: Dictionary, rain: float, dt: float) -> bool:
	var t: float = rec["shelter_t"]
	t -= dt
	if t <= 0.0:
		t = tuning.actor_shelter_check_s
		rec["sheltered"] = _actor_sheltered(mi)
	rec["shelter_t"] = t
	var sheltered: bool = rec["sheltered"]
	if sheltered:
		return false
	var age_s: float = rec["age"]
	var k: float = lerpf(1.0, tuning.actor_wash_dried_k, _dry_of(age_s))
	var had: float = rec["amount"]
	var left: float = maxf(had - rain * k * dt / maxf(tuning.actor_wash_full_rain_s, 0.001), 0.0)
	rec["amount"] = left
	mi.set_instance_shader_parameter(STAIN_UNIFORM_AMOUNT, left)
	if left <= 0.0:
		_clear_splats(mi, rec)
		return true
	return false


func _actor_sheltered(mi: MeshInstance3D) -> bool:
	if not mi.is_inside_tree():
		return false
	var box: AABB = mi.global_transform * mi.get_aabb()
	var top: Vector3 = box.get_center() + Vector3.UP * (box.size.y * 0.5 + 0.05)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top, top + Vector3.UP * tuning.actor_shelter_ray_m, tuning.world_mask)
	return not space.intersect_ray(query).is_empty()


func _clear_splats(mi: MeshInstance3D, rec: Dictionary) -> void:
	rec["splats"] = []
	if is_instance_valid(mi) and _has_wound_uniform(mi):
		_push_splats(mi, rec)


## Splats on a mesh (tests).
func splat_count(target: Node) -> int:
	var n: int = 0
	for mi: MeshInstance3D in _bloody_meshes(target):
		var rec: Dictionary = _stained.get(mi.get_instance_id(), {})
		if not rec.is_empty():
			var raw: Variant = rec["splats"]
			var splats: Array = raw
			n += splats.size()
	return n


## A held piece (weapon): its blood is confined to the tip end (blood_zone) and fades away (tuning.weapon_fade_s).
func _has_zone_uniform(mi: MeshInstance3D) -> bool:
	var mats: Array[Material] = [mi.material_override]
	if mi.mesh != null:
		for s: int in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			mats.append(m)
	for m: Material in mats:
		var sm: ShaderMaterial = m as ShaderMaterial
		if sm != null and sm.shader != null and (sm.shader.code.contains("blood_zone_k(") or sm.shader.code.contains(WORLD_BODY)):
			return true
	return false


func _has_wound_uniform(mi: MeshInstance3D) -> bool:
	var mats: Array[Material] = [mi.material_override]
	if mi.mesh != null:
		for s: int in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			mats.append(m)
	for m: Material in mats:
		var sm: ShaderMaterial = m as ShaderMaterial
		if sm != null and sm.shader != null and sm.shader.code.contains("instance uniform vec4 wound_a"):
			return true
	return false


func _bloody_meshes(target: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var todo: Array[Node] = [target]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		for c: Node in n.get_children():
			todo.append(c)
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi != null and _has_blood_uniform(mi):
			out.append(mi)
	return out


func _has_blood_uniform(mi: MeshInstance3D) -> bool:
	var mats: Array[Material] = [mi.material_override]
	if mi.mesh != null:
		for s: int in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			mats.append(m)
	for m: Material in mats:
		var sm: ShaderMaterial = m as ShaderMaterial
		if sm == null or sm.shader == null:
			continue
		var sid: int = sm.shader.get_instance_id()
		if not _shader_ok.has(sid):
			_shader_ok[sid] = sm.shader.code.contains("blood_amount") or _includes_blood(sm.shader.code)
		if _shader_ok[sid]:
			return true
	return false


func _includes_blood(code: String) -> bool:
	return code.contains("blood.gdshaderinc") or code.contains(WORLD_BODY)
