class_name PaleDetail
extends Node
## LOOK-9: mounts the pale detail of one enemy (shaders/pale_detail.gdshader) as a material_overlay on its body, for archetypes with
## `pale_strength` above 0. Off by day, in lamp light (the lamps of the yard, the player's lit hand light, lights he has dropped) and on a
## body that is down or dead: the overlay is then taken off, so that nothing is drawn. It takes only a free overlay slot: while another
## overlay holds it (the rim of the reveal) it waits, and takes it again when that one is gone. A body darkened by `pale_body_dim` gets its
## own look back while it winds up and strikes, so that the warning reads as it did. Looks only; nothing in the game reads it.

const TUNING_PATH: String = "res://content/light/pale_detail_tuning.tres"
const SHADER_PATH: String = "res://shaders/pale_detail.gdshader"
const NODE_NAME: StringName = &"PaleDetail"
const PREWARM_ARCHETYPE: String = "res://content/actors/arch_demon.tres"
const PREWARM_FRAMES: int = 2

static var _warmed_shader: Shader                 # held, or the shader and what was compiled for it go with the prewarm's material

var actor: CombatActor
var material: ShaderMaterial
var level: float = 0.0
var dim: float = 0.0                              # how far the rest of the body is darkened now
var tuning: PaleDetailTuning
var _meshes: Array[MeshInstance3D] = []
var _bone: int = -1


## Null when this body wears none.
static func mount(p_actor: CombatActor) -> PaleDetail:
	var a: ArchetypeDef = p_actor.archetype
	if a == null or a.pale_strength <= 0.0 or a.pale_segments == 0 or p_actor.model_root == null or p_actor.skeleton == null:
		return null
	var p: PaleDetail = PaleDetail.new()
	p.name = NODE_NAME
	p.actor = p_actor
	p.tuning = load(TUNING_PATH) as PaleDetailTuning
	for node: Node in p_actor.model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.skin != null:
			p._meshes.append(mi)
	p._bone = p_actor.skeleton.find_bone(a.pale_bone) if a.pale_bone != &"" else -1
	var m: ShaderMaterial = make_material(a, p.tuning, p._bone >= 0)
	p.material = m
	p_actor.add_child(p)
	return p


## The overlay's material for the body of archetype `a`, not yet shown (level 0). `has_bone`: the bone its sphere mask hangs on is there.
static func make_material(a: ArchetypeDef, t: PaleDetailTuning, has_bone: bool) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(SHADER_PATH) as Shader
	m.render_priority = -1                          # under the veil of Red Eyes in the Night, which then darkens it with the body
	m.set_meta(NODE_NAME, true)
	m.set_shader_parameter(&"pale_color", Color(t.pale_color.r, t.pale_color.g, t.pale_color.b) * a.pale_strength)
	m.set_shader_parameter(&"form_floor", t.form_floor)
	m.set_shader_parameter(&"dark_color", t.dark_color)
	m.set_shader_parameter(&"softness", t.softness)
	m.set_shader_parameter(&"segments", a.pale_segments)
	m.set_shader_parameter(&"use_sphere", has_bone and a.pale_radius_m > 0.0)
	m.set_shader_parameter(&"outside", a.pale_outside)
	m.set_shader_parameter(&"sphere_centre", a.pale_offset)
	m.set_shader_parameter(&"sphere_radius", a.pale_radius_m)
	m.set_shader_parameter(&"level", 0.0)
	return m


## Draws the overlay once on a real enemy body in a tiny off-screen viewport while the game loads, so that the first enemy that wears it
## compiles nothing. Only the model is used: no actor, no group, no sound. The viewport takes the game view's own render settings,
## which the compiled pipeline depends on.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var a: ArchetypeDef = load(PREWARM_ARCHETYPE) as ArchetypeDef
	var packed: PackedScene = null
	for path: String in a.model_candidates:
		if ResourceLoader.exists(path):
			packed = load(path) as PackedScene
			break
	if packed == null and not a.models.is_empty():
		packed = a.models[0]
	if packed == null:
		return
	var root: Viewport = host.get_tree().root
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	port.msaa_3d = root.msaa_3d
	port.use_taa = root.use_taa
	port.screen_space_aa = root.screen_space_aa
	port.use_hdr_2d = root.use_hdr_2d
	port.scaling_3d_mode = root.scaling_3d_mode
	port.scaling_3d_scale = root.scaling_3d_scale
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.2, 4.0)
	port.add_child(cam)
	cam.current = true
	port.add_child(DirectionalLight3D.new())
	var body: Node = packed.instantiate()
	port.add_child(body)
	var m: ShaderMaterial = make_material(a, load(TUNING_PATH) as PaleDetailTuning, false)
	m.set_shader_parameter(&"level", 1.0)
	_warmed_shader = m.shader
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.skin != null:
			mi.material_overlay = m
	for i: int in range(PREWARM_FRAMES):
		await host.get_tree().process_frame
	port.queue_free()


## True for an overlay of this kind: another effect may take its slot.
static func is_pale(m: Material) -> bool:
	return m != null and m.has_meta(NODE_NAME)


func _ready() -> void:
	refresh(INF)


func _process(delta: float) -> void:
	refresh(delta)


## The level `delta` seconds on (INF: at once), and the overlay put on or taken off with it.
func refresh(delta: float) -> void:
	var goal: float = _goal()
	level = goal if is_inf(delta) else move_toward(level, goal, tuning.fade_per_s * delta)
	var dim_goal: float = 0.0 if _striking() else actor.archetype.pale_body_dim
	dim = dim_goal if is_inf(delta) else move_toward(dim, dim_goal, tuning.dim_per_s * delta)
	for mi: MeshInstance3D in _meshes:
		if not is_instance_valid(mi):
			continue
		if level > 0.0 and mi.material_overlay == null:
			mi.material_overlay = material
		elif level <= 0.0 and mi.material_overlay == material:
			mi.material_overlay = null
	if level > 0.0:
		_feed()


func _striking() -> bool:
	return actor.brain != null and (actor.brain.state == Brain.S.WINDUP or actor.brain.state == Brain.S.ACTIVE)


func worn() -> bool:
	for mi: MeshInstance3D in _meshes:
		if is_instance_valid(mi) and mi.material_overlay == material:
			return true
	return false


func _goal() -> float:
	if actor.body == CombatActor.Body.DEAD or actor.body == CombatActor.Body.DOWNED or not actor.is_inside_tree():
		return 0.0
	var night: float = night_at(_hour(), tuning)
	if night <= 0.0:
		return 0.0
	return night * (1.0 - _lamp_share(actor.global_position + Vector3.UP))


static func night_at(hour: float, t: PaleDetailTuning) -> float:
	if hour >= 12.0:
		return smoothstep(t.dusk_start_h, t.dusk_full_h, hour)
	return 1.0 - smoothstep(t.dawn_start_h, t.dawn_end_h, hour)


func _hour() -> float:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	return env.hour() if env != null else Game.state.time.hour


## 0..1: how much a light shows the point `at`.
func _lamp_share(at: Vector3) -> float:
	var share: float = 0.0
	for node: Node in actor.get_tree().get_nodes_in_group(GroupNames.LAMP):
		share = maxf(share, _share_of(node as OmniLight3D, at))
	var player: Player = actor.target() as Player
	if player != null and player.off_hand != null:
		var held: PlayerLantern = player.off_hand.held_light()
		if held != null and held.is_burning():
			share = maxf(share, _share_of(held.flame, at))
		for d: DroppedLight in player.off_hand.dropped:
			if is_instance_valid(d) and d.is_burning():
				share = maxf(share, _share_of(d.flame, at))
	return share


func _share_of(l: OmniLight3D, at: Vector3) -> float:
	if l == null or not l.is_visible_in_tree() or l.light_energy <= 0.0:
		return 0.0
	return 1.0 - smoothstep(l.omni_range * tuning.lamp_full_frac, l.omni_range * tuning.lamp_none_frac, FlameMotion.home_of(l).distance_to(at))


## The light's direction and, for a sphere mask, where its bone is now.
func _feed() -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	var toward: Vector3 = env.moon.global_basis.z if env != null and env.moon != null else Vector3.ZERO
	material.set_shader_parameter(&"sky_dir", (toward + Vector3.UP * tuning.sky_up_share).normalized())
	material.set_shader_parameter(&"level", level)
	material.set_shader_parameter(&"body_dim", dim)
	if _bone < 0 or _meshes.is_empty() or not is_instance_valid(_meshes[0]):
		return
	var bone: Transform3D = actor.skeleton.global_transform * actor.skeleton.get_bone_global_pose(_bone)
	material.set_shader_parameter(&"bone_inv", Projection(bone.affine_inverse() * _meshes[0].global_transform))
