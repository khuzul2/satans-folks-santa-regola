class_name Projectile
extends Node3D
## An arrow, a bolt or a thrown knife in flight (architecture.md 6.1). Every physics tick the tip is moved by one
## ballistic step (ProjectileRules) and a RAY is cast from where it was to where it is: nothing is an area overlap, so
## no frame rate lets a shot through a thin target. The first thing met decides:
##   a HitZone         -> HitInfo -> CombatRules.resolve -> receiver.apply_hit; a dodged shot flies on
##   the player's body -> the same, head above `head_height_m`
##   the world         -> sticks (cue by surface)
## It then sticks: parented to the zone or body it hit (so it rides a bone or a door), turned along the flight, its tip
## `stick_depth_m` in. A stuck projectile is an Interactable: pulling it out gives the item back, 70 percent of the time.
## Pooled (ProjectilePool) and capped; the oldest stuck one is taken out when the cap is passed.
##
## The API for the AI (enemy archers and crossbowmen), from any node that is in the tree:
##   var info: HitInfo = Projectile.default_hit(&"proj_bolt", &"en_man_at_arms#3")   # or build your own HitInfo
##   Projectile.fire(self, &"proj_bolt", muzzle, direction * speed, info, self)
## Aim with  ProjectileRules.aim_direction(muzzle, target, speed, tuning.gravity, spec.gravity_scale, spec.drag).

signal hit(info: HitInfo, result: HitResult, point: Vector3)    # it struck a receiver
signal stuck_in(parent: Node, point: Vector3)
signal retrieved(survived: bool)

enum State { POOLED, FLYING, STUCK }

const TUNING_PATH: String = "res://content/rules/ranged.tres"
const RULES_PATH: String = "res://content/rules/combat.tres"
const MASK: int = Layers.WORLD | Layers.DOOR | Layers.HURTBOX | Layers.BODY
const BREAK_STREAM: StringName = &"projectile_break"
const SURFACE_CUES: Dictionary[String, StringName] = {"STONE": &"hit_stone", "WOOD": &"hit_wood", "METAL": &"hit_metal"}

static var _tuning: RangedTuning = null
static var _rules: CombatTuning = null

var spec: ProjectileSpec
var state: State = State.POOLED
var velocity: Vector3 = Vector3.ZERO
var shooter: Node = null
var info: HitInfo = null
var age_s: float = 0.0
var stuck_to: Node3D = null
var struck_receiver: Node = null          # the receiver it hit, if any
var last_result: HitResult = null
var interact: Interactable
var spin_angle: float = 0.0
var length_m: float = 0.5
var on_hit: Callable = Callable()          # the shooter's own listener (set after fire(); a pooled node starts with none)

var _visual: Node3D
var _spin: Node3D
var _exclude: Array[RID] = []
var _ignored: Dictionary[int, bool] = {}   # receivers that dodged it
var _record: Dictionary = {}               # the entry in WorldState.stuck_projectiles
var _pickup_shape: CollisionShape3D


static func tuning() -> RangedTuning:
	if _tuning == null:
		_tuning = load(TUNING_PATH) as RangedTuning
	return _tuning


static func combat_rules() -> CombatTuning:
	if _rules == null:
		_rules = load(RULES_PATH) as CombatTuning
	return _rules


## Fires a projectile of `spec_id` from `origin` with `velocity` (m/s, world). `hit_info` is copied: damage, pierce,
## stagger, severity and tags are the shooter's. `shooter` is never hit by it. Returns the live projectile.
static func fire(host: Node, spec_id: StringName, origin: Vector3, velocity: Vector3, hit_info: HitInfo, shooter_node: Node = null) -> Projectile:
	var pool: ProjectilePool = ProjectilePool.ensure(host)
	var spec_def: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
	if spec_def == null:
		return null
	var p: Projectile = pool.acquire(spec_def)
	p.launch(origin, velocity, hit_info, shooter_node)
	return p


## The hit an enemy's shot of this kind carries by default (the spec's damage, pierce, stagger, severity, tags).
static func default_hit(spec_id: StringName, attacker_id: StringName, faction: Enums.Faction = Enums.Faction.INQUISITION) -> HitInfo:
	var s: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
	var h: HitInfo = HitInfo.new()
	h.attacker_id = attacker_id
	h.attacker_faction = faction
	h.move_id = spec_id
	h.kind = s.kind
	h.damage = s.damage
	h.armour_pierce = s.armour_pierce
	h.stagger = s.stagger
	h.severity = s.severity
	h.tags = s.tags
	return h


static func copy_hit(src: HitInfo) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = src.attacker_id
	h.attacker_faction = src.attacker_faction
	h.move_id = src.move_id
	h.kind = src.kind
	h.damage = src.damage
	h.armour_pierce = src.armour_pierce
	h.stagger = src.stagger
	h.severity = src.severity
	h.tags = src.tags
	h.part = src.part
	h.point = src.point
	h.direction = src.direction
	h.is_ire = src.is_ire
	h.from_behind = src.from_behind
	return h


func _ready() -> void:
	set_physics_process(false)
	_ensure_interact()


func _ensure_interact() -> void:
	if interact != null:
		return
	interact = Interactable.new()
	interact.name = "Pull"
	interact.collision_layer = 0
	_pickup_shape = CollisionShape3D.new()
	var s: SphereShape3D = SphereShape3D.new()
	s.radius = tuning().pickup_radius_m
	_pickup_shape.shape = s
	interact.add_child(_pickup_shape)
	add_child(interact)
	interact.interacted.connect(_on_interacted)
	interact.enabled = false


## Builds the model for `s` (once per spec: a pooled projectile keeps its model while it is reused for the same spec).
func setup_for(s: ProjectileSpec) -> void:
	_ensure_interact()
	if spec == s and _visual != null:
		return
	spec = s
	if _visual != null:
		_visual.queue_free()
	_visual = ProjectileModel.build(s)
	add_child(_visual)
	_spin = ProjectileModel.spin_of(_visual)
	length_m = ProjectileModel.length_of(_visual)
	(_pickup_shape.shape as SphereShape3D).radius = tuning().pickup_radius_m
	_pickup_shape.position = Vector3(0.0, 0.0, length_m * 0.5)
	interact.prompt_key = s.prompt_key
	interact.hold_time = s.pull_hold_s


# --- flight ---------------------------------------------------------------------------------------------------------

func launch(origin: Vector3, v: Vector3, hit_info: HitInfo, shooter_node: Node) -> void:
	velocity = v
	info = copy_hit(hit_info)
	info.kind = spec.kind
	shooter = shooter_node
	age_s = 0.0
	struck_receiver = null
	last_result = null
	spin_angle = 0.0
	on_hit = Callable()
	_ignored.clear()
	_exclude.clear()
	var body: CollisionObject3D = shooter_node as CollisionObject3D
	if body != null:
		_exclude.append(body.get_rid())
	state = State.FLYING
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_physics_process(true)
	interact.enabled = false
	interact.collision_layer = 0
	_spin.rotation = Vector3.ZERO
	global_transform = Transform3D(_basis_along(v), origin)


static func _basis_along(dir: Vector3) -> Basis:
	var d: Vector3 = dir.normalized() if dir.length() > 0.0001 else Vector3.FORWARD
	var up: Vector3 = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	return Basis.looking_at(d, up)


func _physics_process(delta: float) -> void:
	step(delta)


## One tick of flight. Public so that a test can run it at any frame rate.
func step(dt: float) -> void:
	if state != State.FLYING:
		return
	var t: RangedTuning = tuning()
	age_s += dt
	if age_s > t.max_flight_s or global_position.y < t.kill_floor_y:
		recycle()
		return
	var p0: Vector3 = global_position
	var moved: ProjectileRules.Step = ProjectileRules.step(p0, velocity, dt, t.gravity, spec.gravity_scale, spec.drag)
	if spec.spin_rev_per_s != 0.0:
		spin_angle += TAU * spec.spin_rev_per_s * dt
		_spin.rotation.x = spin_angle
	if _cast(p0, moved.position):
		return
	velocity = moved.velocity
	global_transform = Transform3D(_basis_along(velocity), moved.position)


## Casts the segment. True when the projectile ended here (stuck or gone).
func _cast(from: Vector3, to: Vector3) -> bool:
	var t: RangedTuning = tuning()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = _exclude.duplicate()
	for hop: int in range(t.max_ray_hops):
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, MASK, exclude)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		q.hit_from_inside = false
		var r: Dictionary = space.intersect_ray(q)
		if r.is_empty():
			return false
		var collider: Object = r["collider"]
		var point: Vector3 = r["position"]
		var normal: Vector3 = r["normal"]
		var co: CollisionObject3D = collider as CollisionObject3D
		var dir: Vector3 = (to - from).normalized()
		var zone: HitZone = collider as HitZone
		if zone != null:
			var recv: Node = zone.receiver()
			if recv == null or recv == shooter or _ignored.has(recv.get_instance_id()):
				exclude.append(zone.get_rid())
				continue
			if _strike(recv, zone.part, zone.surface, point, dir, zone):
				return true
			exclude.append(zone.get_rid())
			continue
		var node: Node = collider as Node
		if node != null and node.is_in_group(GroupNames.PLAYER):
			if node == shooter:
				exclude.append(co.get_rid())
				continue
			var feet: float = (node as Node3D).global_position.y
			var part: Enums.BodyPart = Enums.BodyPart.HEAD if point.y - feet > t.head_height_m else Enums.BodyPart.TORSO
			if _strike(node, part, &"flesh", point, dir, null):
				return true
			exclude.append(co.get_rid())
			continue
		if co != null and (co.collision_layer & (Layers.WORLD | Layers.DOOR)) == 0:
			exclude.append(co.get_rid())       # an actor's body capsule: its hit zones decide, not the capsule
			continue
		_stick_in_world(co as Node3D, point, normal, dir)
		return true
	return false


## A receiver was met. False when it dodged (the shot flies on).
func _strike(recv: Node, part: Enums.BodyPart, surface: StringName, point: Vector3, dir: Vector3, zone: HitZone) -> bool:
	var h: HitInfo = copy_hit(info)
	h.part = part
	h.point = point
	h.direction = dir
	if not recv.has_method(&"defender_state") or not recv.has_method(&"apply_hit"):
		return false
	var def_state: DefenderState = recv.call(&"defender_state")
	var result: HitResult = CombatRules.resolve(h, def_state, combat_rules())
	if result.outcome == Enums.HitOutcome.EVADED:
		_ignored[recv.get_instance_id()] = true
		recv.call(&"apply_hit", h, result)
		return false
	var blow: BladePlane.Blow = null
	if ExactCuts.enabled and result.outcome == Enums.HitOutcome.HIT and recv is CombatActor and h.attacker_id == &"player":
		var wound_class: ExactWoundClass = ExactCuts.tuning().class_for(spec.id, h.tags)
		if wound_class != null:
			blow = BladePlane.point(point - dir, dir, point, wound_class)
			(recv as CombatActor).exact_blow = blow
	recv.call(&"apply_hit", h, result)
	if recv is CombatActor:
		(recv as CombatActor).exact_blow = null
	# an exact wound bleeds at the skin itself, and the shaft stands in it
	var wounded: bool = blow != null and blow.struck_at != Vector3.ZERO
	if wounded:
		point = blow.struck_at
	struck_receiver = recv
	last_result = result
	if result.outcome == Enums.HitOutcome.HIT and (surface == &"flesh" or surface == &"bone"):
		var child: bool = recv.has_method(&"is_child") and recv.call(&"is_child") == true
		var sev: float = clampf(result.damage_dealt / 60.0, 0.25, 1.0)
		if not wounded:
			BloodFx.spawn_hit(point, -dir, sev, BloodFx.Kind.PIERCE, child)
		Audio.play_cue(CombatCues.hit(surface, spec.tags), point)
	else:
		Audio.play_cue(CombatCues.hit(surface, spec.tags), point)
	hit.emit(h, result, point)
	if on_hit.is_valid():
		on_hit.call(h, result, point)
	var parent_node: Node3D = zone if zone != null else (recv as Node3D)
	if recv.is_in_group(GroupNames.PLAYER):
		_make_noise(point)
		recycle()                          # a shot that reached the player is spent (it does not ride the first-person body)
		return true
	_stick(parent_node, point, _hung(dir) if wounded else dir)
	return true


## A thrown knife that wounds exactly (trial "exact cuts") comes to rest turned end over end a little, its handle drooping:
## stuck dead along its flight it showed only its round pommel and read as a tube.
func _hung(dir: Vector3) -> Vector3:
	var side: Vector3 = dir.cross(Vector3.UP)
	if spec.id != &"proj_throwing_knife" or side.length() < 0.1:
		return dir
	return dir.rotated(side.normalized(), deg_to_rad(ExactCuts.tuning().knife_hang_deg))


func _stick_in_world(body: Node3D, point: Vector3, normal: Vector3, dir: Vector3) -> void:
	var cue: StringName = spec.hit_cue
	var label: String = _surface_label(body)
	if SURFACE_CUES.has(label):
		cue = SURFACE_CUES[label]
	Audio.play_cue(cue, point)
	var parent_node: Node3D = body if body != null else null
	if parent_node == null:
		recycle()
		return
	# A grazing shot lies along the surface instead of standing out of it.
	var into: float = -dir.dot(normal)
	var glance: bool = into < 0.12
	_stick(parent_node, point, dir if not glance else (dir - normal * dir.dot(normal)).normalized())


func _surface_label(node: Node) -> String:
	var n: Node = node
	while n != null:
		if n.has_meta(&"surface"):
			return str(n.get_meta(&"surface")).to_upper()
		n = n.get_parent()
	return ""


func _make_noise(point: Vector3) -> void:
	var radius: float = spec.noise_m
	if radius > 0.0:
		var who: StringName = info.attacker_id if info != null else &""
		Bus.noise_made.emit(point, radius, who)


## Fixes the projectile in `parent_node` at `point` along `dir`, tip `stick_depth_m` in.
func _stick(parent_node: Node3D, point: Vector3, dir: Vector3) -> void:
	state = State.STUCK
	set_physics_process(false)
	spin_angle = 0.0
	_spin.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	var depth: float = minf(spec.stick_depth_m, length_m * 0.6)
	var tf: Transform3D = Transform3D(_basis_along(dir), point + dir.normalized() * depth)
	if get_parent() != parent_node:
		reparent(parent_node, false)
	global_transform = tf
	stuck_to = parent_node
	interact.enabled = true
	interact.collision_layer = Layers.INTERACT
	_make_noise(point)
	var pool: ProjectilePool = ProjectilePool.ensure(self)
	pool.note_stuck(self)
	var solid: CollisionObject3D = parent_node as CollisionObject3D
	if solid != null and (solid.collision_layer & Layers.WORLD) != 0:
		_record_world()
	stuck_in.emit(parent_node, point)


func _record_world() -> void:
	if Game.state == null:
		return
	var p: Vector3 = global_position
	var d: Vector3 = -global_transform.basis.z
	_record = {"item_id": String(spec.item_id), "position": [p.x, p.y, p.z], "direction": [d.x, d.y, d.z]}
	Game.state.world.stuck_projectiles.append(_record)


func _forget_record() -> void:
	if _record.is_empty() or Game.state == null:
		return
	Game.state.world.stuck_projectiles.erase(_record)
	_record = {}


# --- pulling out ----------------------------------------------------------------------------------------------------

func _on_interacted(actor: Node) -> void:
	pull_out(actor)


## The player pulls it out: back into the quiver (70 percent) or broken. Returns whether it survived.
func pull_out(actor: Node) -> bool:
	if state != State.STUCK:
		return false
	var survived: bool = Rng.stream(BREAK_STREAM).randf() >= tuning().break_chance
	if survived:
		Game.add_item(spec.item_id, 1)
	Log.info(&"combat", &"projectile_pulled", {"item": spec.item_id, "survived": survived, "actor": actor.name if actor != null else &""})
	retrieved.emit(survived)
	recycle()
	return survived


## Back to the pool: invisible, inert, out of the stuck list.
func recycle() -> void:
	_forget_record()
	var pool: ProjectilePool = ProjectilePool.find_pool(self)
	if pool != null:
		pool.release(self)
	else:
		queue_free()


## Called by the pool when it takes the projectile back.
func park() -> void:
	state = State.POOLED
	set_physics_process(false)
	visible = false
	stuck_to = null
	struck_receiver = null
	shooter = null
	velocity = Vector3.ZERO
	if interact != null:
		interact.enabled = false
		interact.collision_layer = 0


func _exit_tree() -> void:
	if state == State.STUCK:
		_forget_record()
		var pool: ProjectilePool = ProjectilePool.find_pool(null)
		if pool != null:
			pool.forget(self)
