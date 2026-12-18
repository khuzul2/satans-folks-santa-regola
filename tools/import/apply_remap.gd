@tool
class_name KitImport
extends EditorScenePostImport
## Post-import script for every kit glb (architecture.md 11, 13; M0-13). Set by tools/import/set_import_script.py
## in each kit's .import file. 1) swaps every kit material for the shared one named in
## content_src/materials/remap.json (post-import nodes are already MeshInstance3D with ArrayMesh in 4.7); 2) adds collision (StaticBody3D "Collision", layer 1) per the pack's rules.
## Never run at run time: the result is baked into the imported scene.

const REMAP_PATH: String = "res://content_src/materials/remap.json"
const LIB_PREFIX: String = "res://assets/library/"
const FORGED_NATURE_PREFIX: String = "res://assets/forged/nature/"
const FORGED_KITS_PREFIX: String = "res://assets/forged/kits/"

static var _remap_cache: Dictionary = {}


static func load_remap() -> Dictionary:
	if _remap_cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REMAP_PATH))
		if parsed is Dictionary:
			var d: Dictionary = parsed
			_remap_cache = d
	return _remap_cache


## Pack key of a source path: folder under assets/library or assets/forged/kits (merged pieces of that pack), or
## "forged-nature" for generated tree LODs and cards.
static func pack_of(source: String) -> String:
	if source.begins_with(FORGED_NATURE_PREFIX):
		return "forged-nature"
	if source.begins_with(FORGED_KITS_PREFIX):
		return source.substr(FORGED_KITS_PREFIX.length()).get_slice("/", 0)
	if source.begins_with(LIB_PREFIX):
		return source.substr(LIB_PREFIX.length()).get_slice("/", 0)
	return ""


## Piece name: file name without extension, without the "lowpoly_<category>_<pack>_" prefix and without _unrigged.
static func piece_of(source: String, pack: String) -> String:
	var base: String = source.get_file().get_basename()
	var marker: String = "_" + pack + "_"
	var at: int = base.find(marker)
	if at >= 0:
		base = base.substr(at + marker.length())
	for suffix: String in ["_unrigged", "_rigged-animated"]:
		if base.ends_with(suffix):
			base = base.substr(0, base.length() - suffix.length())
	return base


static func matches_any(name: String, patterns: Array) -> bool:
	for p: Variant in patterns:
		if name.match(str(p)):
			return true
	return false


## Material name -> shared material name for a piece, or "" when the pack has no mapping for it.
static func shared_material_name(pack_cfg: Dictionary, piece: String, mat_name: String) -> String:
	var overrides: Array = pack_cfg.get("overrides", [])
	for o: Variant in overrides:
		var od: Dictionary = o
		if piece.match(str(od.get("match", ""))):
			var om: Dictionary = od.get("materials", {})
			if om.has(mat_name):
				return str(om[mat_name])
	var mats: Dictionary = pack_cfg.get("materials", {})
	if mats.has(mat_name):
		return str(mats[mat_name])
	return str(pack_cfg.get("default", ""))


static func collision_shape_kind(pack_cfg: Dictionary, piece: String) -> String:
	var col: Dictionary = pack_cfg.get("collision", {})
	var rules: Array = col.get("rules", [])
	for r: Variant in rules:
		var rd: Dictionary = r
		if piece.match(str(rd.get("match", ""))):
			return str(rd.get("shape", "none"))
	return str(col.get("default", "none"))


func _post_import(scene: Node) -> Object:
	var source: String = get_source_file()
	var pack: String = pack_of(source)
	var remap: Dictionary = load_remap()
	var packs: Dictionary = remap.get("packs", {})
	if not packs.has(pack):
		push_warning("kit import: no remap for pack '%s' (%s)" % [pack, source])
		return scene
	var pack_cfg: Dictionary = packs[pack]
	var piece: String = piece_of(source, pack)
	var skip: Array = pack_cfg.get("skip", [])
	if matches_any(piece, skip):
		return scene
	var dir: String = str(remap.get("materials_dir", ""))
	var kind: String = collision_shape_kind(pack_cfg, piece)
	_walk(scene, scene, pack_cfg, piece, dir, kind)
	return scene


func _walk(node: Node, root: Node, pack_cfg: Dictionary, piece: String, dir: String, kind: String) -> void:
	for child: Node in node.get_children():
		_walk(child, root, pack_cfg, piece, dir, kind)
	_visit(node, root, pack_cfg, piece, dir, kind)


func _visit(node: Node, root: Node, pack_cfg: Dictionary, piece: String, dir: String, kind: String) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var mesh: ArrayMesh = mi.mesh as ArrayMesh
	if mesh == null:
		push_warning("kit import: %s mesh is not an ArrayMesh" % piece)
		return
	for s: int in mesh.get_surface_count():
		var old: Material = mesh.surface_get_material(s)
		var old_name: String = old.resource_name if old != null else ""
		var shared: String = shared_material_name(pack_cfg, piece, old_name)
		if shared == "":
			push_warning("kit import: %s surface %d material '%s' has no mapping" % [piece, s, old_name])
			continue
		var res: Material = load(dir + "/" + shared + ".tres") as Material
		if res == null:
			push_warning("kit import: shared material %s missing" % shared)
			continue
		mesh.surface_set_material(s, res)
	if kind != "none":
		_add_collision(mi, root, mesh, kind)


func _add_collision(mi: MeshInstance3D, root: Node, mesh: ArrayMesh, kind: String) -> void:
	var shape: Shape3D = null
	var offset: Vector3 = Vector3.ZERO
	match kind:
		"trimesh":
			shape = mesh.create_trimesh_shape()
		"convex":
			shape = mesh.create_convex_shape(true, false)
		"box":
			var box: BoxShape3D = BoxShape3D.new()
			var aabb: AABB = mesh.get_aabb()
			box.size = aabb.size
			offset = aabb.get_center()
			shape = box
	if shape == null:
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	mi.add_child(body)
	body.owner = root
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	cs.position = offset
	body.add_child(cs)
	cs.owner = root
