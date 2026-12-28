class_name MasterWorldBoard
extends Node3D
## Look-dev board for master_world: plaster + timber wall, door planks, cobble floor, stone block, rock, iron.
## Read from the command line (all optional): --hatch=0.30 (hatch_strength), --wet=0..1 (g_wetness),
## --std=1 (same board with StandardMaterial3D, for the GPU comparison), --mud=0.6, --soot=0.4.

var _hatch: float = 0.30
var _wet: float = 0.0
var _std: bool = false
var _mud: float = 0.6
var _soot: float = 0.35


func _ready() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--hatch="):
			_hatch = raw.substr(8).to_float()
		elif raw.begins_with("--wet="):
			_wet = raw.substr(6).to_float()
		elif raw.begins_with("--std="):
			_std = raw.substr(6) == "1"
		elif raw.begins_with("--mud="):
			_mud = raw.substr(6).to_float()
		elif raw.begins_with("--soot="):
			_soot = raw.substr(7).to_float()
	RenderingServer.global_shader_parameter_set(&"g_wetness", _wet)
	_build()


func _material(set_name: String, flat: Color, params: Dictionary) -> Material:
	if _std:
		var sm: StandardMaterial3D = StandardMaterial3D.new()
		sm.albedo_color = flat
		sm.roughness = 0.9
		if set_name != "":
			var base: String = "res://assets/forged/textures/" + set_name + "/"
			sm.albedo_texture = load(MakeWorldMaterial.stored_path(base + "albedo.png")) as Texture2D
			sm.normal_enabled = true
			sm.normal_texture = load(MakeWorldMaterial.stored_path(base + "normal.png")) as Texture2D
			sm.roughness_texture = load(MakeWorldMaterial.stored_path(base + "roughness.png")) as Texture2D
			sm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			sm.ao_enabled = true
			sm.ao_texture = load(MakeWorldMaterial.stored_path(base + "ao.png")) as Texture2D
			sm.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			if params.has("metallic"):
				sm.metallic = 1.0
				sm.metallic_texture = load(MakeWorldMaterial.stored_path(base + "metallic.png")) as Texture2D
				sm.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			if params.has("use_triplanar"):
				sm.uv1_triplanar = true
				sm.uv1_world_triplanar = true
				var tile: float = params.get("tile_metres", 2.0)
				sm.uv1_scale = Vector3.ONE / tile
			elif params.has("uv_scale"):
				sm.uv1_scale = params["uv_scale"]
		return sm
	var p: Dictionary = params.duplicate()
	p["hatch_strength"] = _hatch
	var mat: ShaderMaterial = MakeWorldMaterial.make(set_name, p)
	if set_name == "":
		mat.set_shader_parameter(&"tint", flat)
	return mat


func _add(mesh: Mesh, mat: Material, pos: Vector3, label: String, rot_y: float = 0.0) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = deg_to_rad(rot_y)
	add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b


func _build() -> void:
	var tri: Dictionary = {"use_triplanar": true}
	# cobble floor
	var floor_params: Dictionary = {"use_triplanar": true, "tile_metres": 2.0, "mud_line_height": 0.0}
	_add(_box(Vector3(10.0, 0.1, 6.0)), _material("tex_cobble", Color.WHITE, floor_params), Vector3(0.0, 0.0, 0.5), "Floor")
	# plaster wall: flat colour (ash plaster #8C857A), triplanar world, mud line and soot
	var plaster_params: Dictionary = {"use_triplanar": true, "tile_metres": 3.0, "roughness": 0.9,
			"mud_line_height": _mud, "soot_amount": _soot, "ground_y": 0.05}
	var plaster: Material = _material("", Color.html("#8C857A"), plaster_params)
	if plaster is ShaderMaterial:
		var sm: ShaderMaterial = plaster
		sm.set_shader_parameter(&"roughness", 0.9)
	_add(_box(Vector3(5.2, 3.0, 0.3)), plaster, Vector3(-1.7, 1.55, -1.6), "Plaster")
	# timber frame: UV-less boxes, world triplanar
	var timber: Material = _material("tex_timber", Color.WHITE, {"use_triplanar": true, "tile_metres": 1.2, "mud_line_height": _mud * 0.6, "ground_y": 0.05})
	for x: float in [-4.15, -1.7, 0.75]:
		_add(_box(Vector3(0.24, 3.0, 0.4)), timber, Vector3(x, 1.55, -1.5), "Post")
	_add(_box(Vector3(5.2, 0.24, 0.4)), timber, Vector3(-1.7, 2.95, -1.5), "Beam_top")
	_add(_box(Vector3(5.2, 0.24, 0.4)), timber, Vector3(-1.7, 1.7, -1.5), "Beam_mid")
	var brace: MeshInstance3D = _add(_box(Vector3(0.2, 2.2, 0.36)), timber, Vector3(-3.0, 2.2, -1.52), "Brace")
	brace.rotation.z = deg_to_rad(-38.0)
	# door: planks, UV mode (no triplanar) to test the tangent-space path
	var door: Material = _material("tex_planks", Color.WHITE, {"uv_scale": Vector3(1.0, 2.0, 1.0)})
	if door is ShaderMaterial:
		var dm: ShaderMaterial = door
		dm.set_shader_parameter(&"uv_scale", Vector3(1.0, 2.0, 1.0))
	_add(_box(Vector3(1.3, 2.3, 0.12)), door, Vector3(2.35, 1.2, -1.4), "Door")
	# stone block
	_add(_box(Vector3(1.1, 0.8, 0.8)), _material("tex_church_stone", Color.WHITE, {"use_triplanar": true, "tile_metres": 1.0}), Vector3(0.9, 0.5, 0.7), "Stone", 18.0)
	# rock: faceted sphere
	var rock_mesh: SphereMesh = SphereMesh.new()
	rock_mesh.radius = 0.65
	rock_mesh.height = 1.1
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	_add(rock_mesh, _material("tex_rock", Color.WHITE, {"use_triplanar": true, "tile_metres": 1.5}), Vector3(-2.7, 0.5, 1.2), "Rock", 25.0)
	# iron: bollard + ring (metallic), rusty anvil block
	var iron_params: Dictionary = {"use_triplanar": true, "tile_metres": 0.8, "metallic": 1.0}
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.15
	cyl.bottom_radius = 0.19
	cyl.height = 1.1
	cyl.radial_segments = 8
	_add(cyl, _material("tex_iron", Color.WHITE, iron_params), Vector3(3.3, 0.6, 0.6), "Bollard")
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.34
	ring.rings = 12
	ring.ring_segments = 6
	var ring_mi: MeshInstance3D = _add(ring, _material("tex_rust", Color.WHITE, iron_params), Vector3(3.3, 0.35, 0.6), "Ring")
	ring_mi.rotation.x = deg_to_rad(25.0)
	_add(_box(Vector3(0.7, 0.5, 0.45)), _material("tex_rust", Color.WHITE, iron_params), Vector3(2.0, 0.35, 1.5), "Anvil", -20.0)
