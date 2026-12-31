class_name AmbushReveal
extends Node3D
## "The reveal" (LOOK-8): before an ambush strikes, a shaft of cold moonlight comes up through a local mist some way ahead of the player and
## one body of the wave stands in it, half turned away, lit from high behind and to one side. It holds, the shaft goes out, the fight begins.
## In a shipped ambush the director brings the darkness veil down round it and lifts it after (WaveDirector._try_reveal).
## This node owns the light, the mist, their fades and the figure's stillness (CombatActor.staged); it is a child of the WaveDirector,
## which drives it from the stage kind &"reveal", so it goes with the wave. The light is not in the lamp group: stealth, the shades' fear
## of lamps and the AI's sight do not know of it. Numbers: AmbushTuning, group "Reveal".
## When it plays (owner, 2026-12-23): the first time in a run that the player meets an ambush type, and the first time its leader appears if
## he has not been the figure yet; never for Red Eyes in the Night. What was met is kept in the run's story flags (RunState, saved with the game).

const GROUP: StringName = &"ambush_reveal"
const RIM_SHADER: String = "res://shaders/reveal_rim.gdshader"
const SIGHT_HEIGHTS_M: Array[float] = [0.9, 1.6]     # the player must see the figure's waist and head
const TRIAL_ID: StringName = &"reveal_trial"
const SEEN_FLAG: String = "ambush_reveal_"        # + the ambush type's id, or the leader's actor id
const RNG_STREAM: StringName = &"ambush_reveal"   # its own stream: a wave without a reveal draws from `ambush` as if there were none
const BACKDROP_GROUPS: Array[StringName] = [&"combat_actor", &"training_post"]    # no other shape may stand in the shaft with it

var tuning: AmbushTuning
var player: Player
var director: WaveDirector
var figure: CombatActor
var hold_s: float = 0.0
var level: float = 0.0                       # 0 dark .. 1 full
var light: SpotLight3D
var fog: FogVolume

var _material: FogMaterial
var _rim: ShaderMaterial
var _rimmed: Array[MeshInstance3D] = []
var _spot: Vector3
var _light_at: Vector3
var _fog_shift: Vector3                      # the mist stands this far behind the figure: it is dark against the glow, not in it
var _health0: float = 0.0
var _released: bool = false
var _torch_was_lit: bool = false             # the figure's own torch is out while he stands in the moonlight
var _dismissed: bool = false
var _fade_left_s: float = 0.0
var _fade_from: float = 0.0


## The trial's ambush type (not shipped): `base` cut down to one shade, with darkness, the reveal, then the mist.
static func trial_type(base: AmbushType) -> AmbushType:
	var t: AmbushType = base.duplicate() as AmbushType
	t.id = TRIAL_ID
	t.tell = AmbushType.Tell.MOAN
	t.fodder_actor = &"en_shade"
	t.elite_min = 0
	t.elite_max = 0
	t.bursts_min = 1
	t.bursts_max = 1
	t.burst_fodder_min = 1
	t.burst_fodder_max = 1
	var list: Array[AmbushStage] = [AmbushStage.make(AmbushStage.DARKNESS_IN, -1.0, &"SUB_DARKNESS_DEEPER"), AmbushStage.make(AmbushStage.REVEAL),
			AmbushStage.make(AmbushStage.MIST_IN, 7.0, &"SUB_RED_EYES_CLOSE")]
	t.pre_stages = list
	return t


## A `setup` callable of WaveDirector.start that plays the trial.
static func trial_setup(d: WaveDirector) -> void:
	d.type_override = trial_type(AmbushTuning.load_default().type_def(WaveDirector.TYPE_RED_EYES))


## True once the reveal of this ambush type (or of this leader) has played in the run.
static func seen(id: StringName) -> bool:
	return Game.flag(StringName(SEEN_FLAG + id))


static func mark_seen(id: StringName) -> void:
	Game.set_flag(StringName(SEEN_FLAG + id))


## Every shipped type and leader counts as met: for a test or a measure of the wave itself.
static func mark_all_seen() -> void:
	for t: AmbushType in AmbushTuning.load_default().types:
		mark_seen(t.id)
		mark_seen(t.elite_actor)


## Has this wave a leader of its own (a sister, a zealot...)? A straw man is only one of the straw men.
static func has_leader(d: WaveDirector) -> bool:
	return d.elites_planned > 0 and d.type.elite_actor != d.type.fodder_actor


## The actor this planned wave still owes a reveal to, or &"" for none: the leader when the wave has one, else one of the fodder.
static func due_actor(d: WaveDirector) -> StringName:
	if d.type.id == WaveDirector.TYPE_RED_EYES:
		return &""                  # its own staging says it all
	var leader: bool = has_leader(d)
	if seen(d.type.id) and (not leader or seen(d.type.elite_actor)):
		return &""
	return d.type.elite_actor if leader else d.type.fodder_actor


## The state of `search`.
class SpotSearch:
	var tries: int = 0
	var base: float = INF                    # where he looked when it began
	var spot: Vector3 = Vector3.INF


## A clear, walkable, unlit spot the player can see, `reveal_distance_*` away and within `reveal_half_angle_deg` of where he looks;
## Vector3.INF when there is none. Draws from the reveal's own random stream.
static func find_spot(d: WaveDirector) -> Vector3:
	var s: SpotSearch = SpotSearch.new()
	search(d, s, 0)
	return s.spot


## The search behind `find_spot`. With a `budget_usec` it stops after that long and goes on at the next call; false = not finished.
static func search(d: WaveDirector, s: SpotSearch, budget_usec: int) -> bool:
	var t: AmbushTuning = d.tuning
	var p: Player = d.player
	var space: PhysicsDirectSpaceState3D = d.arena.get_world_3d().direct_space_state
	var centre: Vector3 = p.global_position
	var eye: Vector3 = p.camera.global_position if p.camera != null else centre + Vector3.UP * 1.65
	if s.base == INF:
		var facing: Vector3 = -(p.camera.global_transform.basis.z if p.camera != null else p.global_transform.basis.z)
		s.base = atan2(facing.x, facing.z)
	var began: int = Time.get_ticks_usec()
	while s.tries < t.reveal_tries:
		if budget_usec > 0 and Time.get_ticks_usec() - began >= budget_usec:
			return false
		s.tries += 1
		var ang: float = s.base + Rng.stream(RNG_STREAM).randf_range(-1.0, 1.0) * deg_to_rad(t.reveal_half_angle_deg)
		var rad: float = Rng.stream(RNG_STREAM).randf_range(t.reveal_distance_min_m, t.reveal_distance_max_m)
		var at: Vector3 = centre + Vector3(sin(ang), 0.0, cos(ang)) * rad
		if not d.ground.holds(at):
			continue
		var ground: Vector3 = d.ground.ground_at(space, at)
		if ground == Vector3.INF or d._lit(ground) or not d._open_to(space, ground, centre) \
				or not d.ground.clear_round(space, ground, t.reveal_clearance_m):
			continue
		if _crowded(d, ground):
			continue
		var seen: bool = true
		for h: float in SIGHT_HEIGHTS_M:
			if not _clear_line(space, eye, ground + Vector3.UP * h):
				seen = false
		if seen:
			s.spot = ground
			return true
	return true


static func _crowded(d: WaveDirector, at: Vector3) -> bool:
	for group: StringName in BACKDROP_GROUPS:
		for node: Node in d.get_tree().get_nodes_in_group(group):
			var n: Node3D = node as Node3D
			if n != null and Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length() < d.tuning.reveal_apart_m:
				return true
	return false


static func _clear_line(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.SIGHT)).is_empty()


## The overlay of the shaft's rim, dark until its `level` is set.
static func rim_material(t: AmbushTuning) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(RIM_SHADER) as Shader
	m.set_shader_parameter(&"rim_color", t.reveal_light_color)
	m.set_shader_parameter(&"strength", t.reveal_rim_strength)
	m.set_shader_parameter(&"rim_power", t.reveal_rim_power)
	m.set_shader_parameter(&"level", 0.0)
	return m


## Lays `rim` over the meshes of `body` that wear no overlay but a pale detail (which comes back by itself); returns those that wear it.
static func overlay_rim(body: Node, rim: ShaderMaterial) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi != null and (mi.material_overlay == null or mi.material_overlay == rim or PaleDetail.is_pale(mi.material_overlay)):
			mi.material_overlay = rim
			out.append(mi)
	return out


## Takes hold of `p_figure` (already at its spot) and hangs the light and the mist round it, both still dark. `p_rim`: the rim overlay when the
## figure wears it already (built ahead, LOOK-11).
static func make(d: WaveDirector, p_figure: CombatActor, p_hold_s: float, p_rim: ShaderMaterial = null) -> AmbushReveal:
	var r: AmbushReveal = AmbushReveal.new()
	r.name = "AmbushReveal"
	r.director = d
	r.tuning = d.tuning
	r.player = d.player
	r.figure = p_figure
	r.hold_s = p_hold_s
	r._rim = p_rim
	r._spot = p_figure.global_position
	d.add_child(r)
	r._build()
	return r


func _enter_tree() -> void:
	add_to_group(GROUP)


func total_s() -> float:
	return tuning.reveal_fade_in_s + hold_s + tuning.reveal_fade_out_s


func _build() -> void:
	var away: Vector3 = _spot - player.global_position
	away.y = 0.0
	away = away.normalized()
	var side: Vector3 = away.cross(Vector3.UP) * (1.0 if Rng.stream(RNG_STREAM).randf() < 0.5 else -1.0)
	# half turned away: the back and one shoulder toward the player, the face off into the dark on the light's far side
	figure.rotation.y = atan2(away.x, away.z) - deg_to_rad(tuning.reveal_turn_deg) * signf(side.dot(away.cross(Vector3.UP)))     # turned from the light
	figure.staged = true
	figure.velocity = Vector3.ZERO
	figure.set_eyes_open(false)                    # the face stays dark; they open when it turns on him
	figure.play(&"idle")
	_health0 = figure.health
	if is_instance_valid(figure.torch_light):
		_torch_was_lit = figure.torch_light.visible     # seen from behind, only its amber pool shows: out until he is let go
		figure.torch_light.visible = false
	var space: PhysicsDirectSpaceState3D = director.arena.get_world_3d().direct_space_state
	var aim: Vector3 = _spot + Vector3.UP * tuning.reveal_light_aim_m
	_light_at = _light_place(away, side)
	if not _clear_line(space, _light_at, aim):
		_light_at = _light_place(away, -side)      # a wall in the way of one side: the other
	_fog_shift = away * tuning.reveal_fog_back_m
	light = SpotLight3D.new()
	light.name = "Moonshaft"
	light.light_color = tuning.reveal_light_color
	light.light_energy = 0.0
	light.light_volumetric_fog_energy = tuning.reveal_light_fog_energy
	light.spot_angle = tuning.reveal_light_angle_deg
	light.spot_range = _light_at.distance_to(aim) * 2.0
	light.spot_attenuation = 0.5
	light.spot_angle_attenuation = tuning.reveal_light_edge
	light.shadow_enabled = true
	add_child(light)
	light.global_position = _light_at + _fog_shift * tuning.reveal_light_shift_k      # most of the shaft falls behind the figure, which stands at its near edge
	light.look_at(aim + _fog_shift * tuning.reveal_light_shift_k, Vector3.UP)
	_material = FogMaterial.new()
	_material.albedo = tuning.reveal_fog_albedo
	_material.density = 0.0
	_material.emission = Color.BLACK
	_material.edge_fade = 0.5
	_material.height_falloff = 0.0
	fog = FogVolume.new()
	fog.name = "ShaftMist"
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_CONE
	var axis: Vector3 = _light_at - _spot
	var length: float = axis.length()
	var foot: float = tuning.reveal_fog_foot_m      # the cone goes on under the ground, so that its soft end does not leave the figure's feet in clear air
	fog.size = Vector3(tuning.reveal_fog_radius_m * 2.0, length + foot, tuning.reveal_fog_radius_m * 2.0)
	fog.material = _material
	add_child(fog)
	var up: Vector3 = axis / length
	var x: Vector3 = up.cross(Vector3.FORWARD).normalized()
	fog.global_transform = Transform3D(Basis(x, up, x.cross(up)), _spot + up * (length - foot) * 0.5 + _fog_shift)     # the cone's tip toward the light, its foot behind the figure
	_mount_rim()
	_apply(0.0)


## The rim of the shaft on the figure's edges (an overlay on its meshes, taken off when it is let go).
func _mount_rim() -> void:
	if _rim == null:
		_rim = rim_material(tuning)
	_rim.set_shader_parameter(&"light_pos", _light_at)
	_rimmed = overlay_rim(figure, _rim)


func _strip_rim() -> void:
	for mi: MeshInstance3D in _rimmed:
		if is_instance_valid(mi) and mi.material_overlay == _rim:
			mi.material_overlay = null
	_rimmed.clear()


func _light_place(away: Vector3, side: Vector3) -> Vector3:
	return _spot + away * tuning.reveal_light_back_m + side * tuning.reveal_light_side_m + Vector3.UP * tuning.reveal_light_height_m


## True when the reveal must end at once: the figure was struck (or is gone), the player is upon it, or he has left.
func interrupted() -> bool:
	if figure == null or not is_instance_valid(figure) or not figure.is_alive():
		return true
	if figure.hits_taken > 0 or figure.health < _health0:
		return true
	var away: float = figure.global_position.distance_to(player.global_position)
	return away <= tuning.reveal_break_m or away >= tuning.reveal_leave_m


## The envelope at `t` seconds of the reveal: up, hold, down.
func level_at(t: float) -> float:
	var up: float = smoothstep(0.0, maxf(tuning.reveal_fade_in_s, 0.01), t)
	var down: float = 1.0 - smoothstep(tuning.reveal_fade_in_s + hold_s, maxf(total_s(), tuning.reveal_fade_in_s + hold_s + 0.01), t)
	return minf(up, down)


func set_time(t: float) -> void:
	_apply(level_at(t))


func _apply(v: float) -> void:
	level = clampf(v, 0.0, 1.0)
	if light != null:
		light.light_energy = tuning.reveal_light_energy * level
		light.visible = level > 0.001
	if fog != null:
		_material.density = tuning.reveal_fog_density * level
		_material.emission = tuning.reveal_fog_emission * level
		fog.visible = level > 0.001
	if _rim != null:
		_rim.set_shader_parameter(&"level", level)
	_veil(level)


func _veil(v: float) -> void:
	if director != null and director.darkness != null and is_instance_valid(director.darkness):
		director.darkness.set_reveal(_light_at, _spot, tuning.reveal_veil_inner_m, tuning.reveal_veil_outer_m, v * tuning.reveal_veil_k, tuning.reveal_veil_back_k)


## The figure comes to itself: it moves, sees and fights.
func release() -> void:
	if _released:
		return
	_released = true
	_strip_rim()
	if figure != null and is_instance_valid(figure) and is_instance_valid(figure.torch_light) and _torch_was_lit:
		figure.torch_light.visible = true
	if figure != null and is_instance_valid(figure) and figure.is_alive():
		figure.staged = false
		figure.set_eyes_open(true)
		figure.aggro()


## The stage is over: the figure is let go now, what light is left goes out in `reveal_break_fade_s`, and the node frees itself.
func dismiss() -> void:
	release()
	_dismissed = true
	_fade_from = level
	_fade_left_s = tuning.reveal_break_fade_s
	if level <= 0.01:
		_drop()


func _physics_process(delta: float) -> void:
	if not _dismissed:
		return
	_fade_left_s -= delta
	if _fade_left_s <= 0.0:
		_drop()
		return
	_apply(_fade_from * _fade_left_s / maxf(tuning.reveal_break_fade_s, 0.001))


func _drop() -> void:
	_apply(0.0)
	queue_free()


func _exit_tree() -> void:
	release()                      # an aborted wave: whatever is left of it is not left standing
	_veil(0.0)
