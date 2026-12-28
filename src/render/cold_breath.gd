class_name ColdBreath
extends Node3D
## The breath seen in the cold air of late autumn: of the living bodies near the camera and of the player, outdoors, thick in the
## night and thin at noon. All puffs are one MultiMesh, hidden while none is alive. The dead, shades, straw and demons breathe
## none (ArchetypeDef.breathes), which a careful player can notice. Looks only; nothing in the game reads it.

const NODE_NAME: StringName = &"ColdBreath"
const SHADER_PATH: String = "res://shaders/cold_breath.gdshader"
const ACTOR_GROUP: StringName = &"combat_actor"
const PREWARM_FRAMES: int = 2
const GOLDEN: float = 0.618034                    # spreads the phases of bodies made one after the other
## By Enums.Weather: the share of rain in each.
const RAIN_BY_WEATHER: Array[float] = [0.0, 0.0, 1.0, 1.0, 1.0]

enum Kind { PERSON, CHILD, WOLF }

class Puff:
	var at: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var age: float = INF
	var strength: float = 0.0
	var seed_value: float = 0.0

## One who breathes: where they are in their breath.
class Breather:
	var actor: CombatActor                # null for the player; may be freed
	var kind: int = Kind.PERSON
	var head: int = -1
	var phase: float = 0.0                # 0..1 through one breath; breathing out from 0
	var jitter: float = 1.0               # this breath's length
	var count: int = 0                    # puffs of this breath...
	var sent: int = 0                     # ...and how many have gone

static var _shader: Shader                # held, or the shader and what was compiled for it go with the prewarm's material

var tuning: ColdBreathTuning
## The running world's controller: the hour, the rain and how far indoors the camera is. Without one, the three below hold.
var controller: WorldEnvironmentController
var hour_now: float = 0.0
var inside: float = 0.0
var rain: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()      # its own: looks never draw from the game's streams
var _puffs: Array[Puff] = []
var _next: int = 0                        # the slot of the next puff, which is the oldest
var _alive: int = 0
var _breathers: Dictionary[int, Breather] = {}       # by instance id
var _own: Breather = Breather.new()
var _look_t: float = 0.0
var _mesh: MultiMesh
var _draw: MultiMeshInstance3D
var _weather_shares: PackedFloat32Array = PackedFloat32Array(RAIN_BY_WEATHER)


func _init() -> void:
	name = NODE_NAME
	top_level = true                       # puffs are written in the world's frame
	_rng.randomize()
	tuning = load(ColdBreathTuning.PATH) as ColdBreathTuning
	for i: int in range(tuning.pool):
		_puffs.append(Puff.new())
	_mesh = _make_mesh(tuning.pool)
	_draw = _make_draw(_mesh, tuning)
	add_child(_draw)
	_new_breath(_own)
	visible = false


static func _shader_held() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


static func _make_mesh(count: int) -> MultiMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)          # an instance's scale is its radius
	var mesh: MultiMesh = MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = quad
	mesh.instance_count = count
	mesh.visible_instance_count = 0
	return mesh


static func _make_draw(mesh: MultiMesh, t: ColdBreathTuning) -> MultiMeshInstance3D:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _shader_held()
	material.set_shader_parameter(&"breath_color", t.color)
	material.set_shader_parameter(&"light_base", t.light_base)
	material.set_shader_parameter(&"light_through", t.light_through)
	material.set_shader_parameter(&"noise_cells", t.noise_cells)
	material.set_shader_parameter(&"noise_drift", t.noise_drift)
	material.set_shader_parameter(&"soft_depth_m", t.soft_depth_m)
	material.set_shader_parameter(&"near_from_m", t.near_from_m)
	material.set_shader_parameter(&"near_full_m", t.near_full_m)
	var draw: MultiMeshInstance3D = MultiMeshInstance3D.new()
	draw.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # the puffs are written from _process
	draw.multimesh = mesh
	draw.material_override = material
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return draw


## Draws one puff in a tiny off-screen viewport while the game loads, so that the first breath seen compiles nothing.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var root: Viewport = host.get_tree().root
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 1.5)
	port.add_child(cam)
	cam.current = true
	port.add_child(DirectionalLight3D.new())
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.5, 0.5, 0.5)
	port.add_child(lamp)
	var t: ColdBreathTuning = load(ColdBreathTuning.PATH) as ColdBreathTuning
	var mesh: MultiMesh = _make_mesh(1)
	mesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * t.radius_end_m), Vector3.ZERO))
	mesh.set_instance_custom_data(0, Color(0.5, 0.0, 1.0, 1.0))
	mesh.visible_instance_count = 1
	port.add_child(_make_draw(mesh, t))
	for i: int in range(PREWARM_FRAMES):
		await host.get_tree().process_frame
	port.queue_free()


# --- the rules (pure) ----------------------------------------------------------------------------

## How cold the hour is, 0..1: full through the night, `day_share` in the middle of the day.
static func cold_share(hour: float, t: ColdBreathTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	var day: float = smoothstep(t.night_until_h, t.day_from_h, h) * (1.0 - smoothstep(t.day_until_h, t.night_from_h, h))
	return lerpf(1.0, t.day_share, day)


## How strongly breath shows: none indoors, less by day and in rain. `inside_weight` and `rain_share` are 0..1.
static func strength(hour: float, inside_weight: float, rain_share: float, t: ColdBreathTuning) -> float:
	if inside_weight > t.indoors_above:
		return 0.0
	return cold_share(hour, t) * (1.0 - clampf(inside_weight, 0.0, 1.0)) * lerpf(1.0, t.rain_factor, clampf(rain_share, 0.0, 1.0))


## Seconds of one breath; `exertion` 0 at rest, 1 fighting or running.
static func breath_period(kind: Kind, exertion: float, t: ColdBreathTuning) -> float:
	var rest: float = t.period_rest_s
	if kind == Kind.CHILD:
		rest = t.period_child_s
	elif kind == Kind.WOLF:
		rest = t.period_wolf_s
	return lerpf(rest, minf(rest, t.period_hard_s), clampf(exertion, 0.0, 1.0))


static func radius_at(age: float, t: ColdBreathTuning) -> float:
	var x: float = clampf(age / t.life_s, 0.0, 1.0)
	return lerpf(t.radius_start_m, t.radius_end_m, x * (2.0 - x))       # quick at first, as warm breath opens


## Up in the first `rise_in` of its life, then smoothly to 0.
static func opacity_at(age: float, t: ColdBreathTuning) -> float:
	var x: float = age / t.life_s
	if x <= 0.0 or x >= 1.0:
		return 0.0
	return smoothstep(0.0, t.rise_in, x) if x < t.rise_in else 1.0 - smoothstep(t.rise_in, 1.0, x)


## Whether this body shows breath now: a living one of a kind that breathes, up, seen, with its head.
static func can_breathe(a: CombatActor) -> bool:
	if a == null or a.archetype == null or not a.archetype.breathes or a.dormant:
		return false
	if not a.is_alive() or a.is_down() or a.body == CombatActor.Body.DOWNED:
		return false
	return a.is_visible_in_tree() and not a.is_beheaded()


# --- the pool ------------------------------------------------------------------------------------

func alive_count() -> int:
	return _alive


## The last puff let go of (the dummy renderer keeps no MultiMesh to read it back from).
func newest_puff() -> Puff:
	return _puffs[(_next + _puffs.size() - 1) % _puffs.size()]


## A new puff at `at`, leaving at `velocity`; `puff_strength` is its opacity at its fullest.
func emit_puff(at: Vector3, velocity: Vector3, puff_strength: float) -> void:
	if puff_strength <= 0.0:
		return
	var p: Puff = _puffs[_next]
	_next = (_next + 1) % _puffs.size()
	p.at = at
	p.velocity = velocity
	p.age = 0.0
	p.strength = puff_strength
	p.seed_value = _rng.randf()


func _process(delta: float) -> void:
	advance(delta)


## The breath `delta` seconds on: who breathes, what they let go of, and every puff moved and written.
func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_step_puffs(delta)
	_read_world()
	var share: float = strength(hour_now, inside, rain, tuning)
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		_look_t -= delta
		if _look_t <= 0.0:
			_look_t = tuning.look_s
			_look(camera)
		for id: int in _breathers:
			_breathe_actor(_breathers[id], delta, share)
		_breathe_player(camera, delta, share)
	_write()


func _read_world() -> void:
	if controller == null:
		return
	hour_now = controller.hour()
	inside = controller.inside_weight if controller.override_depth() == 0 else 1.0      # none in the Dream: nobody there has a body
	rain = controller.weather_mix(_weather_shares)


## The nearest bodies before the camera that breathe; those already breathing keep their rhythm.
func _look(camera: Camera3D) -> void:
	var eye: Vector3 = camera.global_position
	var ahead: Vector3 = -camera.global_basis.z
	var near: Array[CombatActor] = []
	var distance: Dictionary[CombatActor, float] = {}
	for node: Node in get_tree().get_nodes_in_group(ACTOR_GROUP):
		var a: CombatActor = node as CombatActor
		if not can_breathe(a) or _indoors(a.global_position):
			continue
		var to: Vector3 = a.global_position + Vector3.UP * a.archetype.eye_height - eye
		var d: float = to.length()
		if d > tuning.reach_m or (d > 0.001 and ahead.dot(to / d) <= tuning.behind_dot):
			continue
		near.append(a)
		distance[a] = d
	near.sort_custom(func(a: CombatActor, b: CombatActor) -> bool: return distance[a] < distance[b])
	var kept: Dictionary[int, Breather] = {}
	for a: CombatActor in near.slice(0, tuning.people_max):
		var id: int = a.get_instance_id()
		kept[id] = _breathers[id] if _breathers.has(id) else _new_breather(a)
	_breathers = kept


## Whether a body stands within a building's walls, where the fire keeps the air warm.
func _indoors(at: Vector3) -> bool:
	for node: Node in get_tree().get_nodes_in_group(InsideVolume.GROUP):
		var room: InsideVolume = node as InsideVolume
		if room != null and room.depth(at + Vector3.UP) > 0.0:
			return true
	return false


func _new_breather(a: CombatActor) -> Breather:
	var b: Breather = Breather.new()
	b.actor = a
	if a.archetype.brain == ArchetypeDef.BrainKind.WOLF:
		b.kind = Kind.WOLF
	elif a.is_child():
		b.kind = Kind.CHILD
	b.head = a.skeleton.find_bone(CombatActor.HEAD_BONE) if a.skeleton != null else -1
	_start(b, fposmod(float(a.get_instance_id()) * GOLDEN, 1.0))
	return b


## Puts a breather at `phase`: what this breath would have let go of before it is not made up for.
func _start(b: Breather, phase: float) -> void:
	b.phase = phase
	_new_breath(b)
	while b.sent < b.count and b.phase >= _puff_phase(b, b.sent):
		b.sent += 1


func _new_breath(b: Breather) -> void:
	b.jitter = 1.0 + _rng.randf_range(-tuning.period_jitter, tuning.period_jitter)
	b.count = _rng.randi_range(tuning.puffs_least, tuning.puffs_most)
	b.sent = 0


func _puff_phase(b: Breather, index: int) -> float:
	return tuning.out_share * float(index) / float(b.count)


## Moves the rhythm on; how many puffs are let go of now.
func _step_breath(b: Breather, period: float, delta: float) -> int:
	b.phase += delta / (period * b.jitter)
	if b.phase >= 1.0:
		b.phase = fposmod(b.phase, 1.0)
		_new_breath(b)
	var due: int = 0
	while b.sent < b.count and b.phase >= _puff_phase(b, b.sent):
		b.sent += 1
		due += 1
	return due


func _breathe_actor(b: Breather, delta: float, share: float) -> void:
	if not is_instance_valid(b.actor) or not b.actor.is_inside_tree():
		return
	var a: CombatActor = b.actor
	var speed: float = Vector2(a.velocity.x, a.velocity.z).length()
	var exertion: float = 1.0 if a.is_fighting() else clampf(speed / maxf(a.archetype.run_speed, 0.001), 0.0, 1.0)
	var due: int = _step_breath(b, breath_period(b.kind as Kind, exertion, tuning), delta)
	if due == 0 or share <= 0.0 or not can_breathe(a):
		return
	var mouth: Vector3
	var way: Vector3 = a.forward()
	if b.head >= 0 and is_instance_valid(a.skeleton):
		var head: Transform3D = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(b.head)
		mouth = head * (tuning.mouth_wolf if b.kind == Kind.WOLF else tuning.mouth_person)
		way = (head.basis.y if b.kind == Kind.WOLF else head.basis.z).normalized()
	else:
		mouth = a.global_position + Vector3.UP * a.archetype.eye_height + way * tuning.mouth_person.z
	var carried: Vector3 = a.velocity.limit_length(a.archetype.run_speed) * tuning.carry
	for i: int in range(due):
		emit_puff(mouth, _out(way) + carried, tuning.opacity * share)


## The player's own, from just below and before the eye: faint at rest, stronger and quicker with spent stamina and at a sprint.
func _breathe_player(camera: Camera3D, delta: float, share: float) -> void:
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if player == null or player.camera != camera or player.stamina == null or (player.wounds != null and player.wounds.dead):
		return
	var exertion: float = 1.0 if player.is_sprinting() else clampf(1.0 - player.stamina.ratio(), 0.0, 1.0)
	var due: int = _step_breath(_own, breath_period(Kind.PERSON, exertion, tuning), delta)
	if due == 0 or share <= 0.0:
		return
	var way: Vector3 = -camera.global_basis.z
	var mouth: Vector3 = camera.global_position + way * tuning.player_ahead_m - camera.global_basis.y * tuning.player_down_m
	var carried: Vector3 = player.velocity * tuning.player_carry
	var opacity: float = lerpf(tuning.player_rest_opacity, tuning.player_hard_opacity, exertion) * share
	for i: int in range(due):
		emit_puff(mouth, _out(way) + carried, opacity)


func _out(way: Vector3) -> Vector3:
	var scatter: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	return (way + scatter * tuning.spread) * tuning.speed_mps


func _step_puffs(delta: float) -> void:
	var slow: float = exp(-tuning.drag_per_s * delta)
	var turn: float = tuning.wobble_hz * TAU
	for p: Puff in _puffs:
		if p.age >= tuning.life_s:
			continue
		p.age += delta
		p.velocity *= slow
		var phase: float = p.seed_value * TAU
		var wobble: Vector3 = Vector3(sin(phase + p.age * turn), 0.0, cos(phase * 3.0 + p.age * turn * 1.3)) * tuning.wobble_mps
		p.at += (p.velocity + wobble + Vector3.UP * tuning.rise_mps) * delta


## The live puffs into the MultiMesh, oldest first, with the bounds round them.
func _write() -> void:
	var n: int = 0
	var bounds: AABB = AABB()
	var size: int = _puffs.size()
	for i: int in range(size):
		var p: Puff = _puffs[(_next + i) % size]
		if p.age >= tuning.life_s:
			continue
		var radius: float = radius_at(p.age, tuning)
		_mesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(radius, radius, radius)), p.at))
		_mesh.set_instance_custom_data(n, Color(p.seed_value, p.age, opacity_at(p.age, tuning), p.strength))
		var box: AABB = AABB(p.at, Vector3.ZERO).grow(radius * 1.5)
		bounds = box if n == 0 else bounds.merge(box)
		n += 1
	_alive = n
	_mesh.visible_instance_count = n
	if n > 0:
		_draw.custom_aabb = bounds
	visible = n > 0
