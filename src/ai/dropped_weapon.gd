class_name DroppedWeapon
extends RigidBody3D
## A weapon on the ground after a disarm (M2-08), to be picked up. It carries `weapon_id` as meta and as a property and
## sits in the groups "pickup" and "interactable" with the `interact_prompt` key the interaction system shows; taking it
## into the inventory belongs to the interaction and inventory systems.

@export var weapon_id: StringName = &""
@export var interact_prompt: StringName = &"PROMPT_PICK_UP_WEAPON"
@export var lifetime_s: float = 90.0

var _age: float = 0.0


## Spawns the weapon `def` (WeaponDef) at `where` under `parent`, thrown along `push`.
static func spawn(parent: Node, def: WeaponDef, where: Transform3D, push: Vector3) -> DroppedWeapon:
	var w: DroppedWeapon = DroppedWeapon.new()
	w.name = "Dropped_%s" % def.id
	w.weapon_id = def.id
	w.set_meta(&"weapon_id", def.id)
	w.collision_layer = Layers.DEBRIS | Layers.INTERACT
	w.collision_mask = Layers.WORLD
	w.mass = 1.5
	parent.add_child(w)
	w.global_transform = where
	if def.model != null:
		var visual: Node3D = def.model.instantiate() as Node3D
		visual.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3.ZERO)   # blade along +Y laid flat
		w.add_child(visual)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.1, 0.1, maxf(def.reach * 0.6, 0.4))
	shape.shape = box
	w.add_child(shape)
	w.apply_central_impulse(push)
	var rng: RandomNumberGenerator = Rng.stream(&"ai_drop")
	w.angular_velocity = Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), 0.0)
	return w


func _ready() -> void:
	add_to_group(&"pickup")
	add_to_group(GroupNames.INTERACTABLE)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > lifetime_s:
		queue_free()
