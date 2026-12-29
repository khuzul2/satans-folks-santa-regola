class_name DressingField
extends Node3D
## Placed props of the village, road and inn interior (PM1-L2): barrels, crates, carts, fences, laundry, graves,
## straw and debris, inn clutter. Data: content_src/world/out/dressing.json, written by tools/world/author_dressing.tscn.
## Every instance is a MultiMesh element, one MultiMeshInstance3D per mesh per 48 m cell, with a visibility range
## by size class; instances that are solid also get one box collider each in one StaticBody3D per cell.
## Heights are never baked: an outdoor instance is snapped to HeightField at load (so a reshaped terrain just works);
## an indoor instance (flag INDOOR) is placed relative to the ground at its POI origin, as the POI scene itself is.
## Delivered as scenes/world/poi/poi_dressing.tscn (PlaceLoader puts its origin on the ground at (0, 0)).
##
## File layout: {"meshes": [{path, end, shadow, solid, aabb_pos, aabb_size}], "groups": [{"poi": id or "", "items":
## [[mesh, x, z, y, yaw_deg, scale, flags], ...]}]}. x, z are local to the POI (turned by its yaw) or world when poi is "".

const DATA_PATH: String = "res://content_src/world/out/dressing.json"
const POIS_PATH: String = "res://content_src/world/pois.json"
const CELL: float = 48.0
const FLAG_INDOOR: int = 1
const FLAG_SOLID: int = 2
const FLAG_FLOAT: int = 4  # y is relative to the snapped ground and the item does not sink (hanging things, stacked props)
const SINK: float = 0.04

var instance_total: int = 0
var multimesh_total: int = 0
var collider_total: int = 0
var _meshes: Array[Dictionary] = []
var _built: bool = false


## A cell's list of one mesh is split: what stands in an inn room with a window of its own is drawn apart, on that room's render layer
## (VIS-24, InnDressing). Its key in the cell is the mesh number plus this.
const APART: int = 100000


func _ready() -> void:
	build()
	var cull: IndoorCull = IndoorCull.new()
	cull.name = "IndoorCull"
	add_child(cull)
	var litter: GroundLitter = GroundLitter.new()
	litter.name = "GroundLitter"
	add_child(litter)
	var floor_of_the_forest: ForestFloor = ForestFloor.new()
	floor_of_the_forest.name = "ForestFloor"
	add_child(floor_of_the_forest)
	var fallen: FallenTrees = FallenTrees.new()
	fallen.name = "FallenTrees"
	add_child(fallen)


func build() -> void:
	if _built:
		return
	_built = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("DressingField: cannot read %s (run tools/world/author_dressing.tscn)" % DATA_PATH)
		return
	var data: Dictionary = parsed
	var field: HeightField = HeightField.shared()
	if field == null:
		return
	var poi_pose: Dictionary = _read_pois()
	for entry: Variant in JsonUtil.get_array(data, "meshes"):
		_meshes.append(_load_mesh(_dict(entry)))
	var origin: Vector3 = global_position if is_inside_tree() else position
	# cell -> mesh index -> Array[Transform3D]; solid colliders per cell
	var cells: Dictionary = {}
	var rooms: Array[DayWindowRoom] = DayWindowRoom.all()
	var solids: Dictionary = {}
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = _dict(g)
		var poi_id: String = JsonUtil.get_string(group, "poi")
		var base: Vector2 = Vector2.ZERO
		var yaw: float = 0.0
		var base_y: float = 0.0
		if poi_id != "":
			if not poi_pose.has(poi_id):
				continue
			var pose: Vector3 = poi_pose[poi_id]
			base = Vector2(pose.x, pose.y)
			yaw = pose.z
			base_y = field.height_at(base.x, base.y)
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(yaw))
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var mi: int = roundi(JsonUtil.to_float(a[0]))
			var lx: float = JsonUtil.to_float(a[1])
			var lz: float = JsonUtil.to_float(a[2])
			var ly: float = JsonUtil.to_float(a[3])
			var item_yaw: float = JsonUtil.to_float(a[4])
			var scl: float = JsonUtil.to_float(a[5])
			var flags: int = roundi(JsonUtil.to_float(a[6]))
			var rot: Vector3 = turn * Vector3(lx, 0.0, lz)
			var wx: float = base.x + rot.x
			var wz: float = base.y + rot.z
			var wy: float = 0.0
			if flags & FLAG_INDOOR != 0:
				wy = base_y + ly
			elif flags & FLAG_FLOAT != 0:
				wy = field.height_at(wx, wz) + ly
			else:
				wy = field.height_at(wx, wz) + ly - SINK
			var tilt: Basis = Basis.IDENTITY
			if a.size() >= 9:
				tilt = Basis.from_euler(Vector3(deg_to_rad(JsonUtil.to_float(a[7])), 0.0, deg_to_rad(JsonUtil.to_float(a[8]))))
			var basis: Basis = turn * Basis(Vector3.UP, deg_to_rad(item_yaw)) * tilt * Basis.from_scale(Vector3.ONE * scl)
			var xf: Transform3D = Transform3D(basis, Vector3(wx, wy, wz) - origin)
			var ck: Vector2i = Vector2i(floori(wx / CELL), floori(wz / CELL))
			if not cells.has(ck):
				cells[ck] = {}
			var per: Dictionary = cells[ck]
			var key: int = mi
			if flags & FLAG_INDOOR != 0 and poi_id == "poi_inn":
				for room: int in range(rooms.size()):
					if rooms[room].holds(Vector3(lx, ly, lz)):
						key += APART * (room + 1)
						break
			if not per.has(key):
				per[key] = []
			var list: Array = per[key]
			list.append(xf)
			instance_total += 1
			var mesh_info: Dictionary = _meshes[mi]
			var wants_solid: bool = mesh_info["solid"]
			if flags & FLAG_SOLID != 0 and wants_solid:
				if not solids.has(ck):
					solids[ck] = []
				var sl: Array = solids[ck]
				sl.append([mi, xf])
	for ck: Vector2i in cells.keys():
		var per_cell: Dictionary = cells[ck]
		var solid_cell: Array = []
		if solids.has(ck):
			solid_cell = solids[ck]
		_build_cell(ck, per_cell, solid_cell)
	var ivy: WallIvy = WallIvy.new()
	add_child(ivy)
	ivy.build(poi_pose, field, origin)
	var smoke: HearthSmoke = HearthSmoke.new()
	add_child(smoke)
	smoke.build(poi_pose, field, origin)


func _read_pois() -> Dictionary:
	var out: Dictionary = {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	if not parsed is Dictionary:
		return out
	var root: Dictionary = parsed
	for e: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = _dict(e)
		out[JsonUtil.get_string(poi, "id")] = Vector3(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"), JsonUtil.get_float(poi, "yaw"))
	return out


func _load_mesh(info: Dictionary) -> Dictionary:
	var out: Dictionary = {"parts": [], "end": JsonUtil.get_float(info, "end", 60.0), "shadow": JsonUtil.get_bool(info, "shadow"),
			"solid": JsonUtil.get_bool(info, "solid"), "box": AABB()}
	var packed: PackedScene = load(VillageProps.scene_for(JsonUtil.get_string(info, "path"))) as PackedScene
	if packed == null:
		push_error("DressingField: cannot load %s" % JsonUtil.get_string(info, "path"))
		return out
	var root: Node3D = packed.instantiate() as Node3D
	var parts: Array = out["parts"]
	var box: AABB = AABB()
	var first: bool = true
	for mi: MeshInstance3D in _meshes_of(root):
		var rel: Transform3D = _relative(mi, root)
		parts.append({"mesh": mi.mesh, "xf": rel})
		var b: AABB = rel * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var sb: Array = JsonUtil.get_array(info, "solid_box")
	if sb.size() >= 3:
		var sx: float = JsonUtil.to_float(sb[0])
		var sy: float = JsonUtil.to_float(sb[1])
		var sz: float = JsonUtil.to_float(sb[2])
		var at_x: float = JsonUtil.to_float(sb[3]) if sb.size() > 3 else 0.0   # where its middle lies along the model's X
		box = AABB(Vector3(at_x - sx * 0.5, 0.0, -sz * 0.5), Vector3(sx, sy, sz))
	out["box"] = box
	root.free()
	return out


static func _meshes_of(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		out.append(mi)
	for c: Node in node.get_children():
		out.append_array(_meshes_of(c))
	return out


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node3D = node
	while cur != null and cur != root:
		xf = cur.transform * xf
		cur = cur.get_parent() as Node3D
	return xf


func _build_cell(ck: Vector2i, per: Dictionary, solid_list: Array) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "Cell_%d_%d" % [ck.x, ck.y]
	add_child(holder)
	for key: Variant in per.keys():
		var listed: int = key
		var info: Dictionary = _meshes[listed % APART]
		var xfs: Array = per[key]
		var parts: Array = info["parts"]
		var range_end: float = info["end"]
		var casts: bool = info["shadow"]
		for part: Variant in parts:
			var p: Dictionary = part
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = p["mesh"]
			mm.instance_count = xfs.size()
			var rel: Transform3D = p["xf"]
			for i: int in range(xfs.size()):
				var xf: Transform3D = xfs[i]
				mm.set_instance_transform(i, xf * rel)
			var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
			inst.multimesh = mm
			inst.visibility_range_end = range_end
			inst.visibility_range_end_margin = 4.0
			inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if listed >= APART:
				inst.layers = DayWindowRoom.all()[listed / APART - 1].layer
			holder.add_child(inst)
			multimesh_total += 1
	if solid_list.is_empty():
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Solids"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	holder.add_child(body)
	for s: Variant in solid_list:
		var pair: Array = s
		var info2: Dictionary = _meshes[_idx(pair[0])]
		var xf2: Transform3D = pair[1]
		var box: AABB = info2["box"]
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = box.size * xf2.basis.get_scale()
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = shape
		var unscaled: Basis = xf2.basis.orthonormalized()
		cs.transform = Transform3D(unscaled, xf2.origin + unscaled * (box.get_center() * xf2.basis.get_scale()))
		body.add_child(cs)
		collider_total += 1


static func _dict(v: Variant) -> Dictionary:
	if v is Dictionary:
		var d: Dictionary = v
		return d
	return {}


static func _idx(v: Variant) -> int:
	var i: int = v
	return i
