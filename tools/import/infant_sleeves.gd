class_name InfantSleevesImport
extends Node
## Makes assets/forged/characters/clips/infant_sleeves.res, one skinned mesh in the space of the folk women's bodies, from the points of
## tools/forge/forge_infant_sleeves.py. Its bones are the binds of the body's own skin, so InfantInArms can show it with that skin.
## Run: godot --headless --path . res://tools/import/infant_sleeves.tscn

const DIR: String = "res://assets/forged/characters/clips/infant_sleeves"
const BODY: String = "res://assets/forged/characters/en_folk_f/en_folk_f.glb"


func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + ".json"))
	var body: Node = (load(BODY) as PackedScene).instantiate()
	var skin: Skin = (body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).skin
	var binds: Dictionary[String, int] = {}
	for i: int in range(skin.get_bind_count()):
		binds[String(skin.get_bind_name(i))] = i
	body.free()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from: int = 0
	for side: String in ["l", "r"]:
		var d: Dictionary = data[side]
		var rest: PackedFloat32Array = _floats(d, "rest")
		var normal: PackedFloat32Array = _floats(d, "normal")
		var uv: PackedFloat32Array = _floats(d, "uv")
		var uv2: PackedFloat32Array = _floats(d, "uv2")
		var colour: PackedFloat32Array = _floats(d, "colour")
		var weights: PackedFloat32Array = _floats(d, "weights")
		var names: Array = d["bones"]
		var count: int = rest.size() / 3
		for i: int in range(count):
			var bones: PackedInt32Array = PackedInt32Array()
			for k: int in range(4):
				bones.append(binds[str(names[i * 4 + k])])
			st.set_normal(Vector3(normal[i * 3], normal[i * 3 + 1], normal[i * 3 + 2]).normalized())
			st.set_uv(Vector2(uv[i * 2], uv[i * 2 + 1]))
			st.set_uv2(Vector2(uv2[i * 2], uv2[i * 2 + 1]))
			st.set_color(Color(colour[i * 4], colour[i * 4 + 1], colour[i * 4 + 2], colour[i * 4 + 3]))
			st.set_bones(bones)
			st.set_weights(weights.slice(i * 4, i * 4 + 4))
			st.add_vertex(Vector3(rest[i * 3], rest[i * 3 + 1], rest[i * 3 + 2]))
		var tris: PackedFloat32Array = _floats(d, "tris")
		for t: int in range(tris.size() / 3):                     # a glb's front is counter-clockwise, Godot's clockwise
			for k: int in [0, 2, 1]:
				st.add_index(from + roundi(tris[t * 3 + k]))
		from += count
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	var err: Error = ResourceSaver.save(mesh, DIR + ".res", ResourceSaver.FLAG_COMPRESS)
	print("[SLEEVES] points=%d triangles=%d err=%d" % [from, mesh.surface_get_array_index_len(0) / 3, err])
	get_tree().quit(0 if err == OK else 1)


func _floats(d: Dictionary, key: String) -> PackedFloat32Array:
	var list: Array = d[key]
	return PackedFloat32Array(list)
