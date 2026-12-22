class_name WeaponTip
extends RefCounted
## The far end of the weapon an enemy holds, in the local frame of its hand bone (AN-6). The telegraph rules measure this point
## for armed enemies, like the capture tool's onion skin, and the hand bone for natural attacks (Vector3.ZERO).

const ACTOR_DIR: String = "res://content/actors/"
const WEAPON_DIR: String = "res://content/weapons/"

static var _cache: Dictionary[StringName, Vector3] = {}


## The tip offset for an archetype: its actor's weapon model, placed by the archetype's hand mount, farthest corner from the grip.
static func of(arch: ArchetypeDef) -> Vector3:
	if _cache.has(arch.id):
		return _cache[arch.id]
	var offset: Vector3 = Vector3.ZERO
	var weapon: WeaponDef = _weapon_of(arch)
	if weapon != null and weapon.model != null:
		var node: Node3D = weapon.model.instantiate() as Node3D
		var box: AABB = bounds(node, Transform3D.IDENTITY)
		var best: Vector3 = Vector3.ZERO
		for i: int in range(8):
			var corner: Vector3 = box.get_endpoint(i)
			if corner.length() > best.length():
				best = corner
		var mount: Transform3D = Transform3D(Basis.from_euler(Vector3(deg_to_rad(arch.hand_rotation_deg.x),
				deg_to_rad(arch.hand_rotation_deg.y), deg_to_rad(arch.hand_rotation_deg.z))), arch.hand_offset)
		offset = mount * best
		node.free()
	_cache[arch.id] = offset
	return offset


static func _weapon_of(arch: ArchetypeDef) -> WeaponDef:
	var actor_path: String = ACTOR_DIR + "en_" + String(arch.id).trim_prefix("arch_") + ".tres"
	if not ResourceLoader.exists(actor_path):
		return null
	var def: ActorDef = load(actor_path) as ActorDef
	if def == null or def.weapon_id == &"":
		return null
	var path: String = WEAPON_DIR + String(def.weapon_id) + ".tres"
	return load(path) as WeaponDef if ResourceLoader.exists(path) else null


## Bounds of the meshes of `node` and its children, `parent` being the transform `node` itself stands at.
static func bounds(node: Node, parent: Transform3D) -> AABB:
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array = [[node, parent]]
	while not todo.is_empty():
		var item: Array = todo.pop_back()
		var cur: Node = item[0]
		var xf: Transform3D = item[1]
		var spatial: Node3D = cur as Node3D
		if spatial != null and cur != node:
			xf = xf * spatial.transform
		var mi: MeshInstance3D = cur as MeshInstance3D
		if mi != null and mi.mesh != null:
			var b: AABB = xf * mi.mesh.get_aabb()
			box = b if not found else box.merge(b)
			found = true
		for c: Node in cur.get_children():
			todo.append([c, xf])
	return box
