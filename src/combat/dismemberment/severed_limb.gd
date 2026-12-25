class_name SeveredLimb
extends RigidBody3D
## A cut-off part of a body (architecture.md 6.4): a RigidBody3D carrying a skinned copy of the body mesh, frozen in the pose
## of the cut, with `keep_only` set to the cut segments so only they show (and their stump cap). It lies on the ground,
## sleeps (and is frozen), then after `limb_life_s` sinks into the ground and goes. At most 24 live at once (DismemberGuard).

signal landed(limb: SeveredLimb)

var segment: int = -1                # the segment that was cut (the top of the chain)
var bits: int = 0                    # every segment on this limb
var retiring: bool = false
var tuning: DismemberTuning
var reduced_gore: bool = false

var crawl_target: Node3D = null      # P3-F: a piece of a straw man crawls on toward this body...
var crawl_speed_mps: float = 0.0
var crawl_left_s: float = 0.0
var crawled_m: float = 0.0           # ...and how far it has got, for tests

var _age_s: float = 0.0
var _retire_left: float = 0.0
var _sink_speed: float = 0.0
var _landed: bool = false
var _mesh: MeshInstance3D


## `rig` is the skinned copy (Skeleton3D with the body mesh under it), positioned relative to this body by the caller.
func setup(cut_segment: int, cut_bits: int, rig: Node3D, rig_mesh: MeshInstance3D, box: Vector3, mass_kg: float, t: DismemberTuning) -> void:
	segment = cut_segment
	bits = cut_bits
	tuning = t
	name = "SeveredLimb_%d" % cut_segment
	mass = maxf(mass_kg, 0.1)
	collision_layer = Layers.DEBRIS
	collision_mask = Layers.WORLD | Layers.DEBRIS
	linear_damp = t.linear_damp
	angular_damp = t.angular_damp
	var mat: PhysicsMaterial = PhysicsMaterial.new()
	mat.friction = t.limb_friction
	mat.bounce = t.limb_bounce
	physics_material_override = mat
	can_sleep = true
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(maxf(box.x, t.min_box_m), maxf(box.y, t.min_box_m), maxf(box.z, t.min_box_m))
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)
	add_child(rig)
	_mesh = rig_mesh
	sleeping_state_changed.connect(_on_sleep_changed)
	if ExactCuts.enabled:
		_join_pile.call_deferred()                       # once it is where it starts, and before the next physics step


func _join_pile() -> void:
	if is_inside_tree() and not retiring:
		ExactPile.of(self).add_limb(self)


func _process(delta: float) -> void:
	if retiring:
		_retire_left -= delta
		global_position.y -= _sink_speed * delta
		if _retire_left <= 0.0:
			free_now()
		return
	_crawl(delta)
	_age_s += delta
	if tuning != null and _age_s >= tuning.limb_life_s:
		retire()


## The Straw Men (8.8): a severed piece keeps crawling toward `target` for `seconds` once it has landed.
func start_crawl(target: Node3D, speed_mps: float, seconds: float) -> void:
	crawl_target = target
	crawl_speed_mps = speed_mps
	crawl_left_s = seconds


func _crawl(delta: float) -> void:
	if crawl_left_s <= 0.0 or crawl_target == null or not is_instance_valid(crawl_target) or not _landed:
		return
	crawl_left_s -= delta
	var to: Vector3 = crawl_target.global_position - global_position
	to.y = 0.0
	if to.length() < 0.6:
		return
	var step: Vector3 = to.normalized() * crawl_speed_mps * delta
	global_position += step
	crawled_m += step.length()


func _on_sleep_changed() -> void:
	if not sleeping or _landed or retiring:
		return
	_landed = true
	landed.emit(self)
	# Lying still: stop simulating it. (In a pile it only sleeps: what it lies on may yet be moved from under it.)
	if ExactCuts.enabled:
		return
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true


## Starts sinking into the ground; leaves the cap at once.
func retire() -> void:
	if retiring:
		return
	retiring = true
	DismemberGuard.forget(self)
	collision_layer = 0
	collision_mask = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	_retire_left = maxf(tuning.retire_s if tuning != null else 1.0, 0.05)
	_sink_speed = (tuning.retire_sink_m if tuning != null else 0.4) / _retire_left


func free_now() -> void:
	DismemberGuard.forget(self)
	if is_inside_tree():
		queue_free()
	else:
		call(&"free")    # a bare free() does not compile in a release export (the base-class method is not bound there)


func mesh_instance() -> MeshInstance3D:
	return _mesh
