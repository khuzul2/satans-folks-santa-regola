class_name EffectsBoard
extends Node3D
## Look-dev board for water.gdshader, flame.gdshader and billboard_tree.gdshader: a rippling pool, the Dream's black pool,
## three flames and a row of tree impostors. Args: --hatch=0.3.

var _hatch: float = 0.30


func _ready() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--hatch="):
			_hatch = raw.substr(8).to_float()
	var hatch_tex: Texture2D = load(MakeWorldMaterial.HATCH_PATH) as Texture2D
	# water
	var pool: PlaneMesh = PlaneMesh.new()
	pool.size = Vector2(5.0, 5.0)
	_place(pool, _water(0.0), Vector3(-3.4, 0.03, 0.0), "Pool")
	_place(pool, _water(1.0), Vector3(3.4, 0.03, 0.0), "DreamPool")
	# flames
	var flame_mat: ShaderMaterial = ShaderMaterial.new()
	flame_mat.shader = load("res://shaders/flame.gdshader") as Shader
	var card: QuadMesh = QuadMesh.new()
	card.size = Vector2(0.55, 1.0)
	var phases: Array[float] = [0.0, 0.37, 0.71]
	var xs: Array[float] = [-0.7, 0.0, 0.7]
	for i: int in range(3):
		var mi: MeshInstance3D = _place(card, flame_mat, Vector3(xs[i], 0.55, -0.4 + float(i) * 0.3), "Flame%d" % i)
		mi.set_instance_shader_parameter(&"flame_phase", phases[i])
		var scale_k: float = 1.0 + 0.25 * float(i)
		mi.scale = Vector3(scale_k, scale_k, scale_k)
	# a stub of black wood under the flames
	var log_mesh: CylinderMesh = CylinderMesh.new()
	log_mesh.top_radius = 0.07
	log_mesh.bottom_radius = 0.07
	log_mesh.height = 1.8
	var log_mat: StandardMaterial3D = StandardMaterial3D.new()
	log_mat.albedo_color = Color.html("#1E1C1D")
	var log_mi: MeshInstance3D = _place(log_mesh, log_mat, Vector3(0.0, 0.06, -0.2), "Log")
	log_mi.rotation.z = deg_to_rad(90.0)
	# tree impostors
	var tree_card: QuadMesh = QuadMesh.new()
	tree_card.size = Vector2(7.0, 13.0)
	var spots: Array[Vector3] = [Vector3(-9.0, 6.5, -4.0), Vector3(9.5, 6.5, -9.0), Vector3(-15.0, 6.5, -22.0),
			Vector3(14.0, 6.5, -34.0), Vector3(-6.0, 6.5, -55.0), Vector3(22.0, 6.5, -80.0), Vector3(-30.0, 6.5, -110.0)]
	for i: int in range(spots.size()):
		var tm: ShaderMaterial = ShaderMaterial.new()
		tm.shader = load("res://shaders/billboard_tree.gdshader") as Shader
		tm.set_shader_parameter(&"tex_hatch", hatch_tex)
		tm.set_shader_parameter(&"hatch_strength", _hatch)
		tm.set_shader_parameter(&"tree_seed", float(i) * 3.7)
		tm.set_shader_parameter(&"tiers", 4.0 + float(i % 3))
		_place(tree_card, tm, spots[i], "Tree%d" % i)


func _water(black: float) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader") as Shader
	mat.set_shader_parameter(&"pool_black", black)
	return mat


func _place(mesh: Mesh, mat: Material, pos: Vector3, label: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi
