class_name ProjectilePool
extends Node3D
## One per tree: the parked projectiles (no allocation per shot after the first few) and the list of the stuck ones, capped
## at RangedTuning.stuck_cap (game-design.md 8.5 "stick where they hit"). Created on the first shot, under the viewport of the shooter (the world the shots fly in).

static var _instance: ProjectilePool = null

var _free: Dictionary[StringName, Array] = {}     # spec id -> parked Projectiles
var _stuck: Array[Projectile] = []
var created: int = 0                              # Projectile nodes made so far (tests: reuse instead of allocate)


static func find_pool(from: Node) -> ProjectilePool:
	if _instance != null and is_instance_valid(_instance) and _instance.is_inside_tree():
		if from == null or not from.is_inside_tree() or _instance.get_viewport() == from.get_viewport():
			return _instance
	return null


## The pool of this tree, made under the root when there is none.
static func ensure(from: Node) -> ProjectilePool:
	var existing: ProjectilePool = find_pool(from)
	if existing != null:
		return existing
	var pool: ProjectilePool = ProjectilePool.new()
	pool.name = "ProjectilePool"
	if _instance != null and is_instance_valid(_instance):
		_instance.free()                       # one world at a time (a capture or a test runs in its own viewport)
	from.get_viewport().add_child(pool)
	_instance = pool
	return pool


## Tests and scene changes: frees the pool and everything parked or stuck under it.
static func reset() -> void:
	if _instance != null and is_instance_valid(_instance):
		_instance.free()
	_instance = null


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func acquire(spec: ProjectileSpec) -> Projectile:
	var list: Array = _list(spec.id)
	var p: Projectile = null
	while not list.is_empty() and p == null:
		var cand: Projectile = list.pop_back()
		if is_instance_valid(cand):
			p = cand
	if p == null:
		p = Projectile.new()
		p.name = "Projectile"
		add_child(p)
		created += 1
	elif p.get_parent() != self:
		p.reparent(self, false)
	p.setup_for(spec)
	return p


func _list(id: StringName) -> Array:
	if not _free.has(id):
		_free[id] = []
	return _free[id]


func release(p: Projectile) -> void:
	_stuck.erase(p)
	p.park()
	if p.get_parent() != self:
		p.reparent(self, false)
	p.global_transform = Transform3D.IDENTITY
	var list: Array = _list(p.spec.id)
	if not list.has(p):
		list.append(p)


## A projectile stuck: it counts toward the cap, and the oldest goes when the cap is passed.
func note_stuck(p: Projectile) -> void:
	_stuck.erase(p)
	_stuck.append(p)
	var cap: int = Projectile.tuning().stuck_cap
	while _stuck.size() > cap:
		var old: Projectile = _stuck[0]
		_stuck.remove_at(0)
		if is_instance_valid(old):
			old.recycle()


func forget(p: Projectile) -> void:
	_stuck.erase(p)


func stuck_count() -> int:
	return _stuck.size()


func stuck_list() -> Array[Projectile]:
	return _stuck.duplicate()


## Puts back the stuck projectiles of a loaded save (WorldState.stuck_projectiles) in the world. They hang in the air where
## they were and attach to the first solid thing a short ray along their direction meets.
static func restore_saved(host: Node) -> int:
	var count: int = 0
	var records: Array[Dictionary] = Game.state.world.stuck_projectiles.duplicate()
	Game.state.world.stuck_projectiles.clear()
	for rec: Dictionary in records:
		var item_id: StringName = StringName(str(rec.get("item_id", "")))
		var spec_id: StringName = spec_for_item(item_id)
		if spec_id == &"":
			continue
		var pos: Array = rec.get("position", [])
		var dir: Array = rec.get("direction", [])
		if pos.size() < 3 or dir.size() < 3:
			continue
		var px: float = pos[0]
		var py: float = pos[1]
		var pz: float = pos[2]
		var dx: float = dir[0]
		var dy: float = dir[1]
		var dz: float = dir[2]
		var at: Vector3 = Vector3(px, py, pz)
		var d: Vector3 = Vector3(dx, dy, dz).normalized()
		var info: HitInfo = Projectile.default_hit(spec_id, &"save")
		var p: Projectile = Projectile.fire(host, spec_id, at - d * 0.3, d * 20.0, info, null)
		if p != null:
			p.step(0.03)
			count += 1
	return count


static func spec_for_item(item_id: StringName) -> StringName:
	for s: Resource in Content.all_of(ProjectileSpec):
		var spec: ProjectileSpec = s as ProjectileSpec
		if spec.item_id == item_id:
			return spec.id
	return &""
