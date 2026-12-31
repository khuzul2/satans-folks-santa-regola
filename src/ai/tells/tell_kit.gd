class_name TellKit
extends RefCounted
## What the tells share (part D of studio/night/plan.md): whether the player can see a place, where the ground is, and the
## game's own things they are made of, asked from AmbushWarmup so that nothing is read at the moment it is needed.

const VIEW_MARGIN_DEG: float = 12.0          # beyond the edge of the picture before a place counts as out of view
const MIST_SIGHT_K: float = 1.35             # beyond the mist's own sight by this share
const NEAR_M: float = 3.0                    # nothing appears or goes this close to the player
const LOOK_HEIGHTS_M: Array[float] = [1.0, 1.8]

const RAVEN_SCENE: String = "res://scenes/props/creatures/en_raven.tscn"
const MOUNDS: Array[String] = ["res://assets/forged/props/grave_mound_a.glb", "res://assets/forged/props/grave_mound_b.glb"]
const CANDLE_SCENE: String = "res://scenes/world/props/dressing/tallow_stub.tscn"
const WISP_SHADER: String = "res://shaders/tell_wisp.gdshader"
const OPEN_STEPS: int = 12
const OPEN_STEP_M: float = 0.6
const MAX_FIGURES: int = 4                   # walking men, and lights of any one tell


## True when the player cannot see a man standing at `at`: behind him, hidden, or beyond the mist.
static func unseen(d: WaveDirector, at: Vector3) -> bool:
	var player: Player = d.player
	var eye: Vector3 = player.camera.global_position if player.camera != null else player.global_position + Vector3.UP * 1.65
	var flat: Vector2 = Vector2(at.x - eye.x, at.z - eye.z)
	var dist: float = flat.length()
	if dist < NEAR_M:
		return false
	if d.mist != null and is_instance_valid(d.mist) and d.mist.strength > 0.01 and dist > d.mist.visibility_m() * MIST_SIGHT_K:
		return true
	var basis: Basis = player.camera.global_transform.basis if player.camera != null else player.global_transform.basis
	var facing: Vector2 = Vector2(-basis.z.x, -basis.z.z)
	var half: float = deg_to_rad(52.0)
	if player.camera != null and player.camera.is_inside_tree():
		var view: Vector2 = player.camera.get_viewport().get_visible_rect().size
		half = atan(tan(deg_to_rad(player.camera.fov) * 0.5) * view.x / maxf(view.y, 1.0))
	if facing.length() > 0.05 and absf(facing.angle_to(flat)) > half + deg_to_rad(VIEW_MARGIN_DEG):
		return true
	var space: PhysicsDirectSpaceState3D = d.arena.get_world_3d().direct_space_state
	for h: float in LOOK_HEIGHTS_M:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * h, Layers.WORLD | Layers.SIGHT)).is_empty():
			return false
	return true


## The ground at `p`, or `p` itself where there is none (a mark beyond the yard's wall).
static func on_ground(d: WaveDirector, p: Vector3) -> Vector3:
	var g: Vector3 = TellGround.ground_at(d, d.arena.get_world_3d().direct_space_state, p)
	return g if g != Vector3.INF else p


## As `on_ground`, but where `p` has no ground (inside a wall, on a ledge) the nearest toward the player that has.
static func open_ground(d: WaveDirector, p: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = d.arena.get_world_3d().direct_space_state
	var toward: Vector3 = Vector3(d.player.global_position.x, p.y, d.player.global_position.z)
	for i: int in range(OPEN_STEPS):
		var g: Vector3 = TellGround.ground_at(d, space, p)
		if g != Vector3.INF:
			return g
		p = p.move_toward(toward, OPEN_STEP_M)
	return p


## The resource at `path` once the warm-up has read it; null until then. A wave without a warm-up (a tell on its own) reads it now.
static func take(d: WaveDirector, path: String) -> Resource:
	if d.warmup != null and is_instance_valid(d.warmup) and d.warmup.paths().has(path) and not AmbushWarmup.held(path):
		return null
	return load(path)


static var _archetypes: Dictionary[StringName, ArchetypeDef] = {}


## The archetype of an ambush actor id, or null. Read once: asked every tick while a body is awaited.
static func archetype_of(actor_id: StringName) -> ArchetypeDef:
	if _archetypes.has(actor_id):
		return _archetypes[actor_id]
	var id: StringName = EnemySpawner.ALIASES[actor_id] if EnemySpawner.ALIASES.has(actor_id) else actor_id
	var def: ActorDef = Content.actor(id)
	if def == null or def.scene == null:
		return null
	var body: CombatActor = def.scene.instantiate() as CombatActor          # never enters the tree: only read
	var out: ArchetypeDef = body.archetype if body.archetype != null else Content.get_def(body.archetype_id) as ArchetypeDef
	body.free()
	_archetypes[actor_id] = out
	return out


## The far-off bodies of an actor: the `_light.glb` beside each of its forged bodies, or the body itself where there is none.
static func light_bodies(arch: ArchetypeDef) -> Array[String]:
	var out: Array[String] = []
	if arch == null:
		return out
	for path: String in arch.model_candidates:
		if not ResourceLoader.exists(path):
			continue
		var light: String = ExactBody.light_file(path)
		out.append(light if light != "" else path)
	return out


## Everything a tell of `type` will take, for AmbushWarmup.
static func resources(type: AmbushType) -> Array[String]:
	var out: Array[String] = []
	match type.tell:
		AmbushType.Tell.TORCHES:
			out.append(PlayerLantern.TORCH_SCENE)
			out.append_array(_figure_files(type.fodder_actor))
		AmbushType.Tell.CROWS:
			out.append(RAVEN_SCENE)
			out.append_array(_figure_files(type.fodder_actor))
		AmbushType.Tell.BELL:
			out.append_array(MOUNDS)
		AmbushType.Tell.CANDLES:
			out.append(CANDLE_SCENE)
		AmbushType.Tell.LIGHTS:
			out.append(WISP_SHADER)
	return out


static func _figure_files(actor_id: StringName) -> Array[String]:
	var arch: ArchetypeDef = archetype_of(actor_id)
	var out: Array[String] = light_bodies(arch)
	if arch != null and arch.clip_library != "" and ResourceLoader.exists(arch.clip_library):
		out.append(arch.clip_library)
	out.append(ActorAnimator.LIBRARY_PATH)
	return out
