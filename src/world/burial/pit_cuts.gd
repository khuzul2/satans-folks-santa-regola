class_name PitCuts
extends RefCounted
## The ground open where a grave is (studio/village/plan-graves.md). The terrain, the grass and the litter are not drawn inside
## up to MAX rectangles (shaders/inc/pit_cut.gdshaderinc); nothing changes in the terrain's mesh or collision, which is why a
## pit can open and close at any time. The terrain's shader is swapped for one with the discard only while something is open:
## with no pit the ground is drawn exactly as before (a discard costs early depth).
## Chosen over the terrain's holes (content_src/world/holes.json): those cut whole metre squares out of mesh and collision
## when a chunk is built, and a grave is not a metre square nor known then.

const MAX: int = 4
const VARIANT_MARK: String = "#define PIT_CUT\n"

static var open_rects: Array[Rect2] = []       # the ground of each open pit, squared to the world's axes (x, z), for walks
static var _plain: Shader = null
static var _cut: Shader = null


## A pit: where it is in the world and its opening in its own frame (x, z).
class Cut:
	var at: Transform3D = Transform3D.IDENTITY
	var rect: Rect2 = Rect2()


static func set_open(cuts: Array[Cut]) -> void:
	var boxes: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	var turns: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	open_rects.clear()
	var n: int = mini(cuts.size(), MAX)
	for i: int in range(n):
		var c: Cut = cuts[i]
		var middle: Vector2 = c.rect.get_center()
		var at: Vector3 = c.at * Vector3(middle.x, 0.0, middle.y)
		var yaw: float = c.at.basis.get_euler().y
		boxes[i] = Vector4(at.x, at.z, c.rect.size.x * 0.5, c.rect.size.y * 0.5)
		turns[i] = Vector4(cos(yaw), sin(yaw), 0.0, 0.0)
		open_rects.append(world_rect(c.at, c.rect))
	RenderingServer.global_shader_parameter_set(&"g_pit_box", Projection(boxes[0], boxes[1], boxes[2], boxes[3]))
	RenderingServer.global_shader_parameter_set(&"g_pit_turn", Projection(turns[0], turns[1], turns[2], turns[3]))
	RenderingServer.global_shader_parameter_set(&"g_pit_count", float(n))
	_swap(n > 0)


static func world_rect(at: Transform3D, rect: Rect2) -> Rect2:
	var out: Rect2 = Rect2()
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i: int in range(corners.size()):
		var w: Vector3 = at * Vector3(corners[i].x, 0.0, corners[i].y)
		if i == 0:
			out = Rect2(w.x, w.z, 0.0, 0.0)
		else:
			out = out.expand(Vector2(w.x, w.z))
	return out


## True while the terrain's material draws with the cut.
static func cutting() -> bool:
	return _cut != null and GroundMaterials.all()[0].shader == _cut


## Compiles the terrain's cut shader while the valley loads, so that the first open grave costs no long frame. It is held.
static func prewarm(host: Node) -> void:
	if _cut != null or host == null or not host.is_inside_tree():
		return
	var ground: ShaderMaterial = GroundMaterials.all()[0]
	_make(ground.shader)
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, host.get_tree().root)    # the pipelines of the view that will draw it
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var patch: MeshInstance3D = MeshInstance3D.new()
	patch.mesh = _chunk_patch()
	var material: ShaderMaterial = ground.duplicate() as ShaderMaterial
	material.shader = _cut
	patch.material_override = material
	port.add_child(patch)
	var eye: Camera3D = Camera3D.new()
	eye.position = Vector3(0.0, 2.0, 0.0)
	eye.rotation.x = -PI * 0.5
	eye.current = true
	port.add_child(eye)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation.x = -PI * 0.3
	port.add_child(sun)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.4, 0.6, 0.4)
	port.add_child(lamp)
	host.add_child(port)
	var tree: SceneTree = host.get_tree()
	for i: int in range(3):
		await tree.process_frame
	if is_instance_valid(port):
		port.queue_free()


## A square of ground with the vertex format of a terrain chunk (tools/world/build_terrain.gd): a pipeline is made per format.
static func _chunk_patch() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0), Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func ready_to_cut() -> bool:
	return _cut != null


static func _make(plain: Shader) -> void:
	_plain = plain
	_cut = Shader.new()
	var code: String = _plain.code
	var after: int = code.find("\n", code.find("render_mode")) + 1
	_cut.code = code.substr(0, after) + VARIANT_MARK + code.substr(after)


static func _swap(open: bool) -> void:
	var ground: ShaderMaterial = GroundMaterials.all()[0]
	if open:
		if _cut == null:
			_make(ground.shader)
		ground.shader = _cut
	elif _cut != null and ground.shader == _cut:
		ground.shader = _plain
