class_name KitReport
extends Node
## Reports on the IMPORTED kit scenes (after remap): triangles, shared materials, bounds, collision, and the 2 m grid
## check of art-direction.md 7. Writes assets/forged/kits/report.json, prints [KITS] lines, exit 1 on a grid failure
## or an unmapped (non-shared) material. Run: python tools/gd.py tool res://tools/import/kit_report.tscn

const OUT_PATH: String = "res://assets/forged/kits/report.json"
const MATERIALS_DIR: String = "res://assets/forged/materials/"
const GRID: float = 2.0
const TOL: float = 0.0101


class Acc:
	var tri: int = 0
	var surfaces: int = 0
	var mats: Dictionary = {}
	var shapes: Dictionary = {}
	var aabb: AABB = AABB()
	var has: bool = false


func _ready() -> void:
	var ok: bool = _run()
	get_tree().quit(0 if ok else 1)


func _run() -> bool:
	var remap: Dictionary = KitImport.load_remap()
	var packs: Dictionary = remap.get("packs", {})
	var pieces: Dictionary = {}
	var grid_fail: Array[String] = []
	var grid_checked: int = 0
	var grid_exceptions: Array[String] = []
	var foreign: Array[String] = []
	var per_pack: Dictionary = {}
	for pack_key: Variant in packs.keys():
		var pack: String = str(pack_key)
		var cfg: Dictionary = packs[pack]
		var files: Array[String] = _glbs(pack)
		var tri_sum: int = 0
		var mats_all: Dictionary = {}
		for f: String in files:
			var piece: String = KitImport.piece_of(f, pack)
			var skip: Array = cfg.get("skip", [])
			if KitImport.matches_any(piece, skip):
				continue
			var ps: PackedScene = load(f) as PackedScene
			if ps == null:
				foreign.append(f + " (does not load)")
				continue
			var inst: Node = ps.instantiate()
			var info: Acc = Acc.new()
			_collect(inst, Transform3D.IDENTITY, info)
			inst.free()
			var mats: Array = info.mats.keys()
			mats.sort()
			for m: Variant in mats:
				mats_all[m] = true
				if not str(m).begins_with(MATERIALS_DIR):
					foreign.append("%s: %s" % [piece, str(m)])
			var aabb: AABB = info.aabb
			pieces[pack + "/" + piece] = {
				"triangles": info.tri, "surfaces": info.surfaces, "materials": _base_names(mats),
				"bounds_min": _v(aabb.position), "bounds_max": _v(aabb.end), "size": _v(aabb.size),
				"collision": info.shapes.keys()}
			tri_sum += info.tri
			var gcfg: Dictionary = cfg.get("grid", {})
			var exc: Dictionary = gcfg.get("exceptions", {})
			if exc.has(piece):
				grid_exceptions.append("%s/%s: %s" % [pack, piece, str(exc[piece])])
				continue
			var kind: String = _grid_kind(cfg, piece)
			if kind != "":
				grid_checked += 1
				var err: String = _grid_error(kind, aabb)
				if err != "":
					grid_fail.append("%s/%s: %s" % [pack, piece, err])
		per_pack[pack] = {"pieces": files.size(), "triangles": tri_sum, "unique_materials": _base_names(mats_all.keys())}
	var report: Dictionary = {"grid_checked": grid_checked, "grid_failures": grid_fail, "grid_exceptions": grid_exceptions, "foreign_materials": foreign,
			"packs": per_pack, "pieces": pieces}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_PATH).get_base_dir())
	var fa: FileAccess = FileAccess.open(OUT_PATH, FileAccess.WRITE)
	fa.store_string(JSON.stringify(report, "  ", true) + "\n")
	fa.close()
	for pack_key: Variant in per_pack.keys():
		var pk: Dictionary = per_pack[pack_key]
		print("[KITS] %s pieces=%d tris=%d materials=%s" % [pack_key, pk["pieces"], pk["triangles"], pk["unique_materials"]])
	print("[KITS] grid checked=%d failures=%d foreign_materials=%d" % [grid_checked, grid_fail.size(), foreign.size()])
	for g: String in grid_fail:
		print("[KITS] GRID FAIL " + g)
	for g: String in foreign:
		print("[KITS] FOREIGN " + g)
	return grid_fail.is_empty() and foreign.is_empty()


func _glbs(pack: String) -> Array[String]:
	var out: Array[String] = []
	var root: String = "res://assets/library/" + pack if pack != "forged-nature" else "res://assets/forged/nature"
	_scan(root, out)
	_scan("res://assets/forged/kits/" + pack, out)
	out.sort()
	return out


func _scan(dir: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return
	for sub: String in d.get_directories():
		_scan(dir + "/" + sub, out)
	for f: String in d.get_files():
		if f.ends_with(".glb"):
			out.append(dir + "/" + f)


func _collect(node: Node, xf: Transform3D, info: Acc) -> void:
	var here: Transform3D = xf
	var n3: Node3D = node as Node3D
	if n3 != null:
		here = xf * n3.transform
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var mesh: ArrayMesh = mi.mesh as ArrayMesh
		if mesh == null:
			return
		for s: int in mesh.get_surface_count():
			info.surfaces += 1
			info.tri += mesh.surface_get_array_index_len(s) / 3
			var mat: Material = mesh.surface_get_material(s)
			if mat != null:
				info.mats[mat.resource_path] = true
			else:
				info.mats["<none>"] = true
		var box: AABB = here * mesh.get_aabb()
		if info.has:
			info.aabb = info.aabb.merge(box)
		else:
			info.aabb = box
			info.has = true
	var cs: CollisionShape3D = node as CollisionShape3D
	if cs != null and cs.shape != null:
		info.shapes[cs.shape.get_class()] = true
	for c: Node in node.get_children():
		_collect(c, here, info)


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func _base_names(paths: Array) -> Array:
	var out: Array = []
	for p: Variant in paths:
		out.append(str(p).get_file().get_basename())
	out.sort()
	return out


static func _grid_kind(cfg: Dictionary, piece: String) -> String:
	var g: Dictionary = cfg.get("grid", {})
	for kind: String in ["half", "xz", "x"]:
		var pats: Array = g.get(kind, [])
		if KitImport.matches_any(piece, pats):
			return kind
	return ""


static func _off(v: float, unit: float) -> float:
	return absf(v - roundf(v / unit) * unit)


static func _grid_error(kind: String, aabb: AABB) -> String:
	var unit: float = 1.0 if kind == "half" else GRID
	var errs: Array[String] = []
	if _off(aabb.size.x, unit) > TOL or aabb.size.x < unit - TOL:
		errs.append("X %.3f" % aabb.size.x)
	if kind == "xz" and (_off(aabb.size.z, unit) > TOL or aabb.size.z < unit - TOL):
		errs.append("Z %.3f" % aabb.size.z)
	if kind == "half" and _off(aabb.size.z, unit) > TOL and _off(aabb.size.x, unit) > TOL:
		errs.append("neither side a multiple of 1 m")
	return " ".join(errs)
