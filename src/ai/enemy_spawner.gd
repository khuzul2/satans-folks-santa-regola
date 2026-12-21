class_name EnemySpawner
extends RefCounted
## Makes enemies from their ActorDef (`en_*`): the scene, the numbered id, the place.


## en_wolf is also the id of the Soul tests' stand-in def, so the wolf's real def is en_wolf_timber; callers keep saying en_wolf.
const ALIASES: Dictionary[StringName, StringName] = {&"en_wolf": &"en_wolf_timber"}


## Spawns `actor_id` (e.g. &"en_wolf") under `parent` at `where`, facing `face_to` if given. `aware`: knows the player at once.


static func spawn(parent: Node, actor_id: StringName, where: Vector3, aware: bool = false, face_to: Vector3 = Vector3.INF,
		variant: int = -1) -> CombatActor:
	var def: ActorDef = Content.actor(ALIASES[actor_id] if ALIASES.has(actor_id) else actor_id)
	if def == null or def.scene == null:
		push_error("EnemySpawner: no actor %s" % actor_id)
		return null
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.variant = variant
	a.start_aware = aware
	var home: Node3D = parent as Node3D
	if home != null:
		a.position = home.to_local(where)      # P3-Q: placed before it enters the tree: a body born at the origin would shove the player (solid to bodies) aside
	parent.add_child(a)
	a.global_position = where
	if face_to != Vector3.INF:
		var d: Vector3 = face_to - where
		a.rotation.y = atan2(-d.x, -d.z)
	return a


## `count` wolves on a ring of `radius` around `centre`.
static func spawn_pack(parent: Node, centre: Vector3, count: int, radius: float, aware: bool = false) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for i: int in range(count):
		var ang: float = TAU * float(i) / float(maxi(count, 1)) + 0.4
		var w: CombatActor = spawn(parent, &"en_wolf", centre + Vector3(cos(ang), 0.05, sin(ang)) * radius, aware, centre)
		if w != null:
			out.append(w)
	return out
