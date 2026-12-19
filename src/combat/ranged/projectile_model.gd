class_name ProjectileModel
extends RefCounted
## The look of a projectile, shared by the flying Projectile and by the arrow or bolt the first-person rig holds: a node
## whose ORIGIN IS THE TIP, the shaft running toward +Z (a thing that flies along -Z), with a `Spin` pivot at the middle
## of the shaft that turns a thrown knife end over end. `length` is stored as metadata.

static func build(spec: ProjectileSpec, kit: bool = true) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Visual_%s" % spec.id
	var spin: Node3D = Node3D.new()
	spin.name = "Spin"
	root.add_child(spin)
	var model: Node3D = spec.model.instantiate() as Node3D
	model.name = "Model"
	spin.add_child(model)
	model.rotation = Vector3(deg_to_rad(spec.model_rotation_deg.x), deg_to_rad(spec.model_rotation_deg.y), deg_to_rad(spec.model_rotation_deg.z))
	if kit:
		dress(model)
	var box: AABB = bounds_of(model)
	var length: float = maxf(box.size.z, 0.05)
	var centre: Vector3 = box.get_center()
	spin.position = Vector3(0.0, 0.0, length * 0.5)
	model.position = Vector3(-centre.x, -centre.y, -box.position.z) - spin.position
	root.set_meta(&"length", length)
	return root


static func length_of(root: Node3D) -> float:
	var v: Variant = root.get_meta(&"length", 0.5)
	var f: float = v
	return f


static func spin_of(root: Node3D) -> Node3D:
	return root.get_node("Spin") as Node3D


## Bounds of every mesh under `root`, in the frame of root's parent (so the model's own rotation counts).
static func bounds_of(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var mi: MeshInstance3D = cur as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var tf: Transform3D = Transform3D.IDENTITY
		var n: Node3D = mi
		while n != null:
			tf = n.transform * tf
			if n == root:
				break
			n = n.get_parent() as Node3D
		var b: AABB = tf * mi.mesh.get_aabb()
		box = b if not found else box.merge(b)
		found = true
	return box


## Kit materials in place of the glTF ones (the same table as the held items).
static func dress(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s: int in range(mi.mesh.get_surface_count()):
			var src: Material = mi.mesh.surface_get_material(s)
			var key: String = src.resource_name if src != null else ""
			if FpRig.MATERIALS.has(key):
				mi.set_surface_override_material(s, load(FpRig.MAT_DIR + FpRig.MATERIALS[key]) as Material)
	for c: Node in node.get_children():
		dress(c)
