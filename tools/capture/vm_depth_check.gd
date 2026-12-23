extends CaptureRunner
## P3-V: the viewmodel's depth order with the real shader: a small near box over a big far box, both drawn by shaders/inc/viewmodel.gdshaderinc. The middle of
## the picture must be the near box's colour, for the game's z squash and for 0 and 1. Run by hand: `python tools/gd.py capture vm_depth_check --out <dir>`.

const SOURCE: String = """shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
uniform vec3 colour;
void vertex() {
	PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
}
void fragment() {
	ALBEDO = colour;
}
"""

var _boxes: Array[MeshInstance3D] = []


func _ready() -> void:
	size = Vector2i(640, 360)
	super._ready()


func _build_scene() -> void:
	var camera: Camera3D = Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.03
	world_root.add_child(camera)
	camera.make_current()
	var shader: Shader = Shader.new()
	shader.code = SOURCE
	# the far one is added last and is the bigger one: only the depth can keep it behind
	for spec: Array in [[0.4, 0.04, Vector3(0.0, 1.0, 0.0)], [0.7, 0.3, Vector3(1.0, 0.0, 0.0)]]:
		var dist: float = spec[0]
		var side: float = spec[1]
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter(&"colour", spec[2])
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(side, side, 0.02)
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = box
		node.material_override = material
		node.position = Vector3(0.0, 0.0, -dist)
		world_root.add_child(node)
		_boxes.append(node)


func _run_shots() -> void:
	var feel: CombatFeel = CombatFeel.new()
	for squash: float in [0.0, feel.vm_squash, 1.0]:
		for node: MeshInstance3D in _boxes:
			node.set_instance_shader_parameter(&"vm_params", Vector4(feel.vm_fov_deg, feel.vm_ref_depth_m, squash, feel.vm_scale))
		var name_: String = "vm_depth_%02d" % roundi(squash * 10.0)
		var img: Image = await capture_image(name_, 3, false)
		var middle: Color = img.get_pixel(img.get_width() / 2, img.get_height() / 2)
		if middle.g < 0.5 or middle.r > 0.5:
			fail("squash %.2f: the far box covers the near one (%s)" % [squash, middle])
		if img.save_png(out_dir.path_join(name_ + ".png")) == OK:
			outputs.append(name_ + ".png")
