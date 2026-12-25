extends TestCase
## Everything drawn on a held lantern or torch goes through the viewmodel projection (shaders/inc/viewmodel.gdshaderinc):
## what does not is drawn by the world camera and floats off the hand, as the torch's flame did.

const SLOTS: GDScript = preload("res://tests/unit/render/test_instance_slots.gd")
const TORCH: String = "res://scenes/props/held/torch.tscn"
const VISIBLE_ALPHA: float = 0.25      # where the flame sprite is seen to begin


func test_everything_held_is_drawn_with_the_hands() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	for kind: StringName in [PlayerLantern.KIND_LANTERN, PlayerLantern.KIND_TORCH]:
		var held: PlayerLantern = PlayerLantern.new()
		root.add_child(held)
		held.setup(null, true, kind)
		var drawn: Array[Node] = held.find_children("*", "GeometryInstance3D", true, false)
		assert_true(drawn.size() > 0, String(kind))
		for node: Node in drawn:
			for material: Material in _materials(node as GeometryInstance3D):
				var shaded: ShaderMaterial = material as ShaderMaterial
				var source: String = "" if shaded == null else str(SLOTS.call(&"_source", shaded.shader.code))
				assert_true(source.contains("instance uniform vec4 vm_params") and source.contains("viewmodel_projection("),
						"%s %s is drawn by the world camera" % [kind, node.name])
		root.remove_child(held)
		held.free()


func _materials(node: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	var mesh: MeshInstance3D = node as MeshInstance3D
	var particles: CPUParticles3D = node as CPUParticles3D
	if node.material_override != null:
		out.append(node.material_override)
	elif mesh != null:
		for i: int in range(mesh.mesh.get_surface_count()):
			out.append(mesh.get_active_material(i))
	elif particles != null:
		out.append(particles.mesh.surface_get_material(0))
	else:
		out.append(null)      # a kind nobody thought of yet: it must be looked at
	return out


## With one projection for both, the flame sits on the head if it does so in the torch's own frame: its emitter inside the
## head, and the lowest it is seen at birth no higher than the head's top.
func test_the_flame_stands_on_the_torch_head() -> void:
	var torch: Node3D = (load(TORCH) as PackedScene).instantiate() as Node3D
	var mesh: Node3D = torch.get_node("Mesh") as Node3D
	var flame: CPUParticles3D = mesh.get_node("Flame") as CPUParticles3D
	var head: AABB = AABB()
	var found: bool = false
	for node: Node in mesh.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for i: int in range(mi.mesh.get_surface_count()):
			if mi.mesh.surface_get_material(i).resource_name != "held_tow":
				continue
			var frame: Transform3D = Transform3D.IDENTITY
			var up: Node3D = mi
			while up != mesh:
				frame = up.transform * frame
				up = up.get_parent() as Node3D
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				head = head.expand(frame * v) if found else AABB(frame * v, Vector3.ZERO)
				found = true
	assert_true(found, "the torch has its head")
	var at: Vector3 = flame.position
	assert_true(at.x >= head.position.x and at.x <= head.end.x and at.z >= head.position.z and at.z <= head.end.z
			and at.y >= head.position.y and at.y <= head.end.y, "emitter %s in head %s" % [str(at), str(head)])
	var quad: QuadMesh = flame.mesh as QuadMesh
	var image: Image = ((quad.material as ShaderMaterial).get_shader_parameter(&"texture_albedo") as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var lowest: int = 0
	for y: int in range(0, image.get_height()):
		for x: int in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).a > VISIBLE_ALPHA:
				lowest = y
				break
	var from_centre: float = quad.center_offset.y - (float(lowest) / float(image.get_height()) - 0.5) * quad.size.y
	var foot: float = at.y + from_centre * flame.scale_amount_min * flame.scale_amount_curve.sample(0.0)
	assert_true(foot <= head.end.y + 0.005 and foot >= head.end.y - 0.03, "foot %f, head top %f" % [foot, head.end.y])
	torch.free()
