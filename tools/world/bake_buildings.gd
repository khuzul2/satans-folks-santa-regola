class_name BakeBuildings
extends Node
## Merges authored places into few draw calls (M1-10, art-direction.md 9: the M0-13 test street cost
## ~2,300 draw calls because every house is dozens of module meshes).
##
## Source: content_src/buildings/<poi id>.tscn, an authored scene (see tools/world/village_builder.gd and
## tools/world/author_village.gd) made of kit modules, forged props and boxes, plus nodes that must stay
## separate: doors, lights (group `lamp`), anything with a script, an Area3D, a Marker3D or meta "keep".
## Output, for every source scene:
##   scenes/world/buildings/<id>.tscn      the source tree with every mergeable node replaced by
##                                          "Mesh"  (one MeshInstance3D, one surface per shared material),
##                                          "Glow"  (window/forge glow panes, no shadows; only if used),
##                                          "Room"  (GLASS-1: what lies inside the walls of a house one can look into),
##                                          "Solid" (one StaticBody3D: one merged ConcavePolygonShape3D of
##                                                   every trimesh module plus the convex shapes of props)
##                                          and the kept nodes untouched (doors keep their door_id, lights their group)
##   scenes/world/buildings/<id>_mesh.res, _glow.res, _solid.res    the merged resources
##   scenes/world/buildings/<id>_shadow.res                         the mesh again, cut up for the shadows (ShadowPieces)
##   scenes/world/poi/<id>.tscn            thin wrapper PlaceLoader instances at the POI centre
## Draw calls of a baked place = surfaces of Mesh + Glow + the kept nodes' own meshes (door leaves).
## Run: python tools/gd.py tool res://tools/world/bake_buildings.tscn [-- --only=poi_baker]
## (idempotent; run author_village.tscn first when a layout changed). Prints one [BAKE] line per place.

const SRC_DIR: String = "res://content_src/buildings/"
const OUT_DIR: String = "res://scenes/world/buildings/"
const POI_DIR: String = "res://scenes/world/poi/"
const KEEP_META: StringName = &"keep"
## Kit lanterns: their meshes are merged into "Glow", which casts no shadow. A lamp hangs inside each of them, and with a
## shadow the lantern's own cage, cap and floor block its light. Posts, arms and walls keep casting.
const NO_SHADOW_PREFIX: String = "no_shadow:"
const LANTERN_PIECES: PackedStringArray = ["_lantern-wall_"]
const LANTERN_META: StringName = &"lantern"      # ... and the pieces built by a tool say so themselves
const CANDLE_PIECES: PackedStringArray = ["_candles-1_", "_candles-2_"]     # MOOD-17: their modelled flames give way to moving cards
## MOOD-7: every vertex of a house carries a mark in UV2 that shaders/inc/house_age.gdshaderinc reads (its first lines give the code).
const UNAGED: PackedStringArray = ["poi_square", "poi_church"]
## The better houses wear differently: the bake swaps these materials for their `_worn` kin there (the inn has its own),
## and turns the sign of their marks: they age by day only, their night stays as it was.
const WORN: PackedStringArray = ["poi_baker", "poi_smith", "poi_rectory", "poi_priest_house"]
const WORN_KIN: PackedStringArray = ["mat_plaster", "mat_timber", "mat_planks"]
const AGE_WINDOW: float = 10.0
const AGE_DOOR: float = 14.0
const AGE_PLAIN: float = 20.0
const AGE_TILES: float = 21.0        # ridge along Z; 22 = ridge along X
const TILES_FOOT: float = 0.64       # the tiles reach this far below the roof's origin
const AGE_GABLE: float = 24.0        # the timbered gable under a tiled roof
const AGE_CHIMNEY: float = 30.0
const AGE_IRON: float = 40.0
const ROOM_THINGS: Array[String] = ["mat_village_props", "mat_iron", "mat_timber", "mat_timber_worn"]      # what stands about in a home and casts a shadow
const ROOM_PLASTER: String = "/mat_plaster.tres"      # under a forged shell the kit's plaster is seen from inside only
const WINDOW_HEAD: float = 2.55
const DOOR_HEAD: float = 2.35
## Rooms one can walk into: they carry no mark, only the outside ages. The box runs along the walls' grid lines.
const ROOMS: Dictionary[String, AABB] = {"poi_smith": AABB(Vector3(-3.0, 0.0, -7.0), Vector3(6.0, 3.05, 6.0))}


class MeshGroup:
	extends RefCounted
	var material: Material
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var tangents: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	var marks: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var has_uv: bool = false
	var has_tangent: bool = false
	var has_color: bool = false
	var no_shadow: bool = false
	var lods: Dictionary = {}               # a forged shell brings its own levels of detail


class Merge:
	extends RefCounted
	var groups: Dictionary[String, MeshGroup] = {}
	var faces: PackedVector3Array = PackedVector3Array()
	var convex: Array[PackedVector3Array] = []
	var nodes_merged: int = 0
	var src_surfaces: int = 0
	var kept: int = 0
	var aged: bool = false
	var worn: bool = false                 # its plaster and wood are the `_worn` ones
	var chimney_top: float = 0.0
	var stack: Vector2 = Vector2.INF       # where a chimney comes out of the thatch (x, z)
	var room: AABB = AABB()
	var shell: HouseShell = null           # the forged outside, null = the kit's
	var seen_into: AABB = AABB()           # GLASS-1: a house with a HouseRoom: the space between the inner faces of its walls


## What the age mark needs to know of the kit piece a mesh belongs to.
class Piece:
	extends RefCounted
	var kind: float = AGE_PLAIN
	var head: float = 0.0
	var ridge_x: bool = false              # tiles: the ridge runs along the house's X
	var inverse: Transform3D = Transform3D.IDENTITY
	var path: String = ""
	var shown: bool = false                # a forged thing stands in for it and is in the bake already


func _ready() -> void:
	var only: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.substr(7)
	var ok: bool = _run(only)
	get_tree().quit(0 if ok else 1)


func _run(only: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(POI_DIR))
	var files: PackedStringArray = DirAccess.get_files_at(SRC_DIR)
	var all_ok: bool = true
	var count: int = 0
	var draw_total: int = 0
	for file: String in files:
		if not file.ends_with(".tscn"):
			continue
		var id: String = file.get_basename()
		if only != "" and id != only:
			continue
		var draws: int = bake(id)
		if draws < 0:
			all_ok = false
		else:
			draw_total += draws
			count += 1
	for file: String in files:
		var base: String = file.get_basename()
		if file.ends_with(".tscn") and not base.contains("__") and (only == "" or only.begins_with(base)):
			_write_wrapper(base, files)
	print("[BAKE] done places=%d surfaces_total=%d ok=%s" % [count, draw_total, all_ok])
	return all_ok


## Bakes one place; returns the number of mesh surfaces left in the baked scene, or -1 on failure.
func bake(id: String) -> int:
	var packed: PackedScene = load(SRC_DIR + id + ".tscn") as PackedScene
	if packed == null:
		push_error("BakeBuildings: cannot load source %s" % id)
		return -1
	var root: Node3D = packed.instantiate() as Node3D
	var merge: Merge = Merge.new()
	merge.aged = not id.contains("__") and not UNAGED.has(id)
	merge.worn = WORN.has(id)
	if merge.aged:
		merge.chimney_top = _chimney_top(root)
		merge.stack = _stack(root)
		merge.room = ROOMS.get(id, AABB())
	merge.seen_into = _seen_into(root)
	merge.shell = HouseShell.of(id)
	_process_children(root, root, merge)
	_fold_small_fittings(merge)
	var room_mesh: ArrayMesh = _take_room(merge)
	_lay_shell(merge)
	var key_list: Array[String] = []
	for key: String in merge.groups:
		key_list.append(key)
	key_list.sort()
	var solid_mesh: ArrayMesh = ArrayMesh.new()
	var glow_mesh: ArrayMesh = ArrayMesh.new()
	var tris: int = 0
	for key: String in key_list:
		var group: MeshGroup = merge.groups[key]
		var target: ArrayMesh = glow_mesh if group.no_shadow or _is_glow(group.material) else solid_mesh
		var arrays: Array = _arrays_of(group, merge.aged and (target == solid_mesh or group.no_shadow))
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods(group, arrays))
		target.surface_set_material(target.get_surface_count() - 1, group.material)
		tris += group.indices.size() / 3
	var surfaces: int = 0
	if solid_mesh.get_surface_count() > 0:
		var mesh_node: MeshInstance3D = MeshInstance3D.new()
		mesh_node.name = "Mesh"
		mesh_node.mesh = _save_res(solid_mesh, id + ShadowPieces.MESH_END)
		_save_res(ShadowPieces.pieces_of(solid_mesh), id + ShadowPieces.SET_END)
		root.add_child(mesh_node)
		mesh_node.owner = root
		root.move_child(mesh_node, 0)
		surfaces += solid_mesh.get_surface_count()
	if room_mesh.get_surface_count() > 0:
		var room: MeshInstance3D = _room_node(room_mesh, id)
		root.add_child(room)
		room.owner = root
		_room_shadow(root, room, _things_of(room_mesh), id + "_room_shadow.res")
	var inside: HouseShell = HouseShell.of(id + HouseShell.INSIDE_END)
	if inside != null:
		_lay_inside(inside, root, id)
	if glow_mesh.get_surface_count() > 0:
		var glow_node: MeshInstance3D = MeshInstance3D.new()
		glow_node.name = "Glow"
		glow_node.mesh = _save_res(glow_mesh, id + "_glow.res")
		glow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(glow_node)
		glow_node.owner = root
		surfaces += glow_mesh.get_surface_count()
	var shape_count: int = 0
	if merge.faces.size() > 0 or not merge.convex.is_empty():
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "Solid"
		body.collision_layer = 1
		body.collision_mask = 0
		root.add_child(body)
		body.owner = root
		if merge.faces.size() > 0:
			var trimesh: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			trimesh.set_faces(merge.faces)
			var trimesh_node: CollisionShape3D = CollisionShape3D.new()
			trimesh_node.name = "Trimesh"
			trimesh_node.shape = _save_res(trimesh, id + "_solid.res")
			body.add_child(trimesh_node)
			trimesh_node.owner = root
			shape_count += 1
		var index: int = 0
		for points: PackedVector3Array in merge.convex:
			var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
			hull.points = points
			var hull_node: CollisionShape3D = CollisionShape3D.new()
			hull_node.name = "Hull_%d" % index
			hull_node.shape = hull
			body.add_child(hull_node)
			hull_node.owner = root
			index += 1
			shape_count += 1
	# One NightLights per baked place puts its lamps and glow panes on the shared dusk curve.
	if glow_mesh.get_surface_count() > 0 or not root.find_children("*", "Light3D", true, false).is_empty():
		var night: NightLights = NightLights.new()
		night.name = "NightLights"
		root.add_child(night)
		night.owner = root
	# Kept nodes with their own meshes (door leaves) are draw calls too.
	var kept_surfaces: int = _count_surfaces(root, root)
	var out: PackedScene = PackedScene.new()
	if out.pack(root) != OK:
		push_error("BakeBuildings: pack failed for %s" % id)
		root.free()
		return -1
	var out_path: String = OUT_DIR + id + ".tscn"
	if ResourceSaver.save(out, out_path) != OK:
		push_error("BakeBuildings: save failed for %s" % out_path)
		root.free()
		return -1
	print("[BAKE] %s merged_nodes=%d src_surfaces=%d baked_surfaces=%d (mesh=%d glow=%d) tris=%d faces=%d shapes=%d kept=%d" % [
			id, merge.nodes_merged, merge.src_surfaces, surfaces + kept_surfaces, solid_mesh.get_surface_count(),
			glow_mesh.get_surface_count(), tris, merge.faces.size() / 3, shape_count, merge.kept])
	root.free()
	return surfaces + kept_surfaces


## The forged outside goes over what is left of the kit's house, each of its surfaces as it is.
static func _lay_shell(merge: Merge) -> void:
	if merge.shell == null:
		return
	for key: String in merge.groups.keys():
		var group: MeshGroup = merge.groups[key]
		if group.indices.is_empty():
			merge.groups.erase(key)
		else:
			merge.groups[key] = _only(group, group.indices)
	for part: HouseShell.Part in merge.shell.parts:
		var material: Material = VillageBuilder.material(part.material)
		part.marks = _shell_marks(part, merge)
		if merge.groups.has(material.resource_path):
			_join_part(merge.groups[material.resource_path], part)
			continue
		var group: MeshGroup = MeshGroup.new()
		group.material = material
		group.verts = part.verts
		group.normals = part.normals
		group.colors = part.colors
		group.has_color = true
		group.marks = part.marks
		group.uvs = part.uvs
		group.has_uv = not part.uvs.is_empty()
		group.tangents = part.tangents
		group.has_tangent = not part.tangents.is_empty()
		group.indices = part.indices
		group.lods = part.lods
		merge.groups["shell:" + part.material] = group


## The shell's marks as this house bears them: none in an open room, with the minus of a house that ages by day only (house_age.gdshaderinc).
static func _shell_marks(part: HouseShell.Part, merge: Merge) -> PackedVector2Array:
	var out: PackedVector2Array = part.marks.duplicate()
	for i: int in range(out.size()):
		if _in_room(part.verts[i], part.normals[i], merge.room):
			out[i] = Vector2.ZERO
		elif merge.worn:
			out[i].x = -out[i].x
	return out


## A part of the shell joins what the house has of the same material already, its iron: one draw call less. The kit's pieces stay whole at
## every level of detail.
static func _join_part(group: MeshGroup, part: HouseShell.Part) -> void:
	var base: int = group.verts.size()
	var total: int = base + part.verts.size()
	_pad_white(group)
	group.has_color = true
	group.verts.append_array(part.verts)
	group.normals.append_array(part.normals)
	group.colors.append_array(part.colors)
	group.marks.append_array(part.marks)
	if group.has_uv or not part.uvs.is_empty():
		group.has_uv = true
		group.uvs.resize(base)
		group.uvs.append_array(part.uvs)
		group.uvs.resize(total)
	if group.has_tangent or not part.tangents.is_empty():
		group.has_tangent = true
		_pad_tangents(group, base)
		group.tangents.append_array(part.tangents)
		_pad_tangents(group, total)
	var kit: PackedInt32Array = group.indices.duplicate()
	group.indices.append_array(_shifted(part.indices, base))
	group.lods = {}
	for level: Variant in part.lods:
		var light: PackedInt32Array = part.lods[level]
		group.lods[level] = kit + _shifted(light, base)


static func _pad_tangents(group: MeshGroup, count: int) -> void:
	while group.tangents.size() < count * 4:
		group.tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))


static func _shifted(indices: PackedInt32Array, by: int) -> PackedInt32Array:
	var out: PackedInt32Array = indices.duplicate()
	for i: int in range(out.size()):
		out[i] += by
	return out


static func _arrays_of(group: MeshGroup, marked: bool) -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = group.verts
	arrays[Mesh.ARRAY_NORMAL] = group.normals
	if group.has_uv:
		arrays[Mesh.ARRAY_TEX_UV] = group.uvs
	if group.has_tangent:
		arrays[Mesh.ARRAY_TANGENT] = group.tangents
	if group.has_color:
		arrays[Mesh.ARRAY_COLOR] = group.colors
	if marked:
		arrays[Mesh.ARRAY_TEX_UV2] = group.marks
	arrays[Mesh.ARRAY_INDEX] = group.indices
	return arrays


func _save_res(res: Resource, file: String) -> Resource:
	var path: String = OUT_DIR + file
	if ResourceSaver.save(res, path) != OK:
		push_error("BakeBuildings: cannot save %s" % path)
		return res
	res.take_over_path(path)
	return load(path)


## The scene PlaceLoader instances: the building plus its parts (`<id>__<part>.tscn` sources, e.g. a garden or a yard
## that carries its own materials so that each baked building stays within 12 draw calls).
func _write_wrapper(id: String, sources: PackedStringArray) -> void:
	var parts: Array[String] = []
	for file: String in sources:
		if file.ends_with(".tscn") and file.begins_with(id + "__"):
			parts.append(file.get_basename())
	parts.sort()
	var text: String = "[gd_scene load_steps=%d format=3]\n\n" % (2 + parts.size())
	text += "[ext_resource type=\"PackedScene\" path=\"%s%s.tscn\" id=\"1_building\"]\n" % [OUT_DIR, id]
	for i: int in range(parts.size()):
		text += "[ext_resource type=\"PackedScene\" path=\"%s%s.tscn\" id=\"%d_part\"]\n" % [OUT_DIR, parts[i], i + 2]
	text += "\n[node name=\"%s\" type=\"Node3D\"]\n\n" % id
	text += "[node name=\"Building\" parent=\".\" instance=ExtResource(\"1_building\")]\n"
	for i: int in range(parts.size()):
		var label: String = parts[i].substr(id.length() + 2).capitalize().replace(" ", "")
		text += "\n[node name=\"%s\" parent=\".\" instance=ExtResource(\"%d_part\")]\n" % [label, i + 2]
	var file: FileAccess = FileAccess.open(POI_DIR + id + ".tscn", FileAccess.WRITE)
	if file == null:
		push_error("BakeBuildings: cannot write wrapper for %s" % id)
		return
	file.store_string(text)
	file.close()


## A lantern shares its iron with the house's small fittings. Where those are the lesser part they go with it into "Glow"
## (and cast no shadow), so that the lantern costs no extra draw call; a larger iron group, a fence, keeps its own surface and shadow.
func _fold_small_fittings(merge: Merge) -> void:
	for key: String in merge.groups.keys():
		if not key.begins_with(NO_SHADOW_PREFIX):
			continue
		var lantern: MeshGroup = merge.groups[key]
		var plain_key: String = key.substr(NO_SHADOW_PREFIX.length())
		var plain: MeshGroup = merge.groups.get(plain_key)
		if plain == null or plain.indices.size() >= lantern.indices.size() or plain.has_uv != lantern.has_uv \
				or plain.has_tangent != lantern.has_tangent:
			continue
		var base: int = lantern.verts.size()
		lantern.verts.append_array(plain.verts)
		lantern.normals.append_array(plain.normals)
		lantern.uvs.append_array(plain.uvs)
		lantern.marks.append_array(plain.marks)
		lantern.tangents.append_array(plain.tangents)
		if plain.has_color or lantern.has_color:
			_pad_white(plain)
			_pad_white(lantern, base)
			lantern.colors.append_array(plain.colors)
			lantern.has_color = true
		for i: int in plain.indices:
			lantern.indices.append(base + i)
		merge.groups.erase(plain_key)


## Gives every vertex of the group (its first `count`, where given) a colour: white where it had none.
static func _pad_white(group: MeshGroup, count: int = -1) -> void:
	var wanted: int = group.verts.size() if count < 0 else count
	while group.colors.size() < wanted:
		group.colors.append(Color.WHITE)


## MOOD-17: a candle model's modelled flame (its "Light" material, mapped to mat_ember) is left out of the bake: a moving
## flame card stands on the wick there (LivingFlameTuning.candles).
static func _is_static_flame(node: Node, root: Node, mat: Material) -> bool:
	if mat.resource_path.get_file() != "mat_ember.tres":
		return false
	var at: Node = node
	while at != null and at != root:
		for piece: String in CANDLE_PIECES:
			if at.scene_file_path.contains(piece):
				return true
		at = at.get_parent()
	return false


## GLASS-1: the kit's opaque glass in a window that has a clear pane of its own.
static func _is_painted_glass(node: Node, root: Node, mat: Material) -> bool:
	if not mat.resource_path.ends_with(VillageBuilder.GLASS):
		return false
	var at: Node = node
	while at != null and at != root:
		if at.has_meta(VillageBuilder.CLEAR_META):
			return true
		at = at.get_parent()
	return false


static func _is_lantern(node: Node) -> bool:
	if node.has_meta(LANTERN_META):
		return true
	for piece: String in LANTERN_PIECES:
		if node.scene_file_path.contains(piece):
			return true
	return false


func _is_glow(mat: Material) -> bool:
	return mat is ShaderMaterial and mat.resource_path.ends_with("_glow.tres")


static func _is_keep(node: Node) -> bool:
	return node.has_meta(KEEP_META) or node.get_script() != null or node is Light3D or node is Area3D \
			or node is AnimatableBody3D or node is Marker3D or node is GPUParticles3D or node is AudioStreamPlayer3D \
			or node is NavigationRegion3D or node is Camera3D or node is OccluderInstance3D


static func _subtree_has_keep(node: Node) -> bool:
	for child: Node in node.get_children():
		if _is_keep(child) or _subtree_has_keep(child):
			return true
	return false


func _process_children(parent: Node, root: Node3D, merge: Merge) -> void:
	for child: Node in parent.get_children():
		var node: Node3D = child as Node3D
		if node == null:
			continue
		if _is_keep(node):
			merge.kept += 1
			continue
		var is_item: bool = node.scene_file_path != "" or node is MeshInstance3D or node is CollisionObject3D \
				or node is CollisionShape3D
		if not is_item:
			_process_children(node, root, merge)
			continue
		if _subtree_has_keep(node):
			push_warning("BakeBuildings: %s holds a node that must stay separate; not merged" % node.name)
			continue
		if not node.visible:
			continue
		_gather(node, root, merge)
		merge.nodes_merged += 1
		parent.remove_child(node)
		node.free()


func _count_surfaces(node: Node, root: Node3D) -> int:
	var total: int = 0
	for child: Node in node.get_children():
		if child == root.get_node_or_null("Mesh") or child == root.get_node_or_null("Glow"):
			continue
		var mesh_node: MeshInstance3D = child as MeshInstance3D
		if mesh_node != null and mesh_node.mesh != null and mesh_node.visible:
			total += mesh_node.mesh.get_surface_count()
		total += _count_surfaces(child, root)
	return total


static func _relative(node: Node, root: Node) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		var spatial: Node3D = cur as Node3D
		if spatial != null:
			xf = spatial.transform * xf
		cur = cur.get_parent()
	return xf


## The top of the chimney stack, 0 without one.
static func _chimney_top(root: Node3D) -> float:
	var top: float = 0.0
	for child: Node in root.get_children():
		if child.scene_file_path.contains("_prop-chimney"):
			top = maxf(top, (child as Node3D).position.y + 3.0 * (child as Node3D).scale.y)
	return top


## Where the chimney comes out through the thatch, Vector2.INF without one.
static func _stack(root: Node3D) -> Vector2:
	for child: Node in root.get_children():
		if child.has_meta(VillageBuilder.STACK_META):
			var at: Vector3 = (child as Node3D).position
			return Vector2(at.x, at.z)
	return Vector2.INF


static func _piece_of(node: Node, root: Node3D) -> Piece:
	var piece: Piece = Piece.new()
	var path: String = node.scene_file_path
	if path.contains("_prop-chimney"):
		piece.kind = AGE_CHIMNEY
	elif path.contains("-door-") or path.contains("_door-frame-"):
		piece.kind = AGE_DOOR
		piece.head = DOOR_HEAD
	elif path.contains("-window-") or path.contains("_window-"):
		piece.kind = AGE_WINDOW
		piece.head = WINDOW_HEAD
	elif path.contains("_roof-front-"):
		piece.kind = AGE_GABLE
	elif path.contains("_roof-round-tiles-"):
		piece.kind = AGE_TILES
		piece.ridge_x = absf(_relative(node, root).basis.z.x) > 0.5
	piece.inverse = _relative(node, root).affine_inverse()
	piece.path = path
	return piece


## The mark of one vertex (`at` in the frame of the house).
static func _mark(at: Vector3, piece: Piece, merge: Merge, material: String) -> Vector2:
	if material == "mat_iron":
		return Vector2(AGE_IRON, 0.0)
	if material == "mat_thatch":
		if merge.stack == Vector2.INF:
			return Vector2(AGE_PLAIN, 0.0)
		return Vector2(AGE_CHIMNEY, merge.stack.distance_to(Vector2(at.x, at.z)))
	if piece.kind == AGE_CHIMNEY:
		return Vector2(AGE_CHIMNEY, merge.chimney_top - at.y)
	if piece.kind == AGE_PLAIN:
		return Vector2(AGE_PLAIN, 0.0)
	var local: Vector3 = piece.inverse * at
	if piece.kind == AGE_GABLE:
		return Vector2(AGE_GABLE, local.y)
	if piece.kind == AGE_TILES:
		return Vector2(AGE_TILES + (1.0 if piece.ridge_x else 0.0), local.y + TILES_FOOT)
	return Vector2(piece.kind + clampf(local.x, -1.9, 1.9), local.y - piece.head)


## In the room: clear of its walls, or on a wall and facing into it.
static func _in_room(at: Vector3, normal: Vector3, room: AABB) -> bool:
	if not room.has_volume() or not room.grow(0.02).has_point(at):
		return false
	return room.grow(-0.05).has_point(at) or normal.dot(room.get_center() - at) > 0.1


## GLASS-1: the space inside a house that has a light for whoever looks in (HouseRoom), without volume for any other place. The walls'
## plaster ends 5 cm inside the InsideVolume, their beams further in; their outer faces lie outside it.
static func _seen_into(root: Node3D) -> AABB:
	if root.find_children("HouseRoom*", "", false, false).is_empty():
		return AABB()
	for node: Node in root.find_children("InsideVolume*", "", false, false):
		var volume: InsideVolume = node as InsideVolume
		return AABB(volume.position - volume.size * 0.5, volume.size)
	return AABB()


## Takes the triangles between the inner faces of the walls out of the house's groups and makes the "Room" mesh of them.
func _take_room(merge: Merge) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	if not merge.seen_into.has_volume():
		return out
	var keys: Array[String] = []
	keys.assign(merge.groups.keys())
	keys.sort()
	for key: String in keys:
		var group: MeshGroup = merge.groups[key]
		if group.no_shadow or _is_glow(group.material):
			continue
		var inner: PackedInt32Array = PackedInt32Array()
		var outer: PackedInt32Array = PackedInt32Array()
		if merge.shell != null and group.material.resource_path.ends_with(ROOM_PLASTER):
			inner = group.indices
		for i: int in range(0, 0 if inner == group.indices else group.indices.size(), 3):
			var middle: Vector3 = (group.verts[group.indices[i]] + group.verts[group.indices[i + 1]] + group.verts[group.indices[i + 2]]) / 3.0
			(inner if merge.seen_into.has_point(middle) else outer).append_array(group.indices.slice(i, i + 3))
		if inner.is_empty():
			continue
		var part: MeshGroup = _only(group, inner)
		var arrays: Array = _arrays_of(part, merge.aged)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, group.material)
		if outer.is_empty():
			merge.groups.erase(key)
		else:
			merge.groups[key] = _only(group, outer)
	return out


## The group with these triangles alone and only the vertices they use.
static func _only(group: MeshGroup, triangles: PackedInt32Array) -> MeshGroup:
	var out: MeshGroup = MeshGroup.new()
	out.material = group.material
	out.has_uv = group.has_uv
	out.has_tangent = group.has_tangent
	out.has_color = group.has_color
	out.no_shadow = group.no_shadow
	var place: Dictionary[int, int] = {}
	for v: int in triangles:
		if not place.has(v):
			place[v] = out.verts.size()
			out.verts.append(group.verts[v])
			out.normals.append(group.normals[v])
			if group.has_uv:
				out.uvs.append(group.uvs[v])
			if group.has_tangent:
				out.tangents.append_array(group.tangents.slice(v * 4, v * 4 + 4))
			if group.has_color:
				out.colors.append(group.colors[v])
			if not group.marks.is_empty():
				out.marks.append(group.marks[v])
		out.indices.append(place[v])
	return out


## Drawn only as near as the panes are clear, without a shadow of its own (the outer walls cast the house's), on the layer of HouseRoom's
## light besides the usual one.
func _room_node(mesh: ArrayMesh, id: String, end: String = "_room.res") -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Room"
	node.mesh = _save_res(mesh, id + end)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = HouseRoom.RENDER_LAYER            # the lamps on the lane leave this layer out (VillageHouses): no wall stops them
	node.visibility_range_end = (load(HouseRoomTuning.PATH) as HouseRoomTuning).seen_m + mesh.get_aabb().size.length() * 0.5
	return node


## The forged inside of a house as its "Room", with what of it casts below it: only near the house, like any room.
func _lay_inside(inside: HouseShell, root: Node3D, id: String) -> void:
	var room: MeshInstance3D = _room_node(inside.mesh(), id, HouseShell.INSIDE_END + ".res")
	room.layers = 1                                      # its own lamps light it, no HouseRoom
	root.add_child(room)
	room.owner = root
	_room_shadow(root, room, inside.shadow_mesh(), id + HouseShell.INSIDE_END + "_shadow.res")


## What casts a room's shadows, seen by its own lamps and the player's lantern; the sun and the moon leave this layer out in a home.
func _room_shadow(root: Node3D, room: MeshInstance3D, casts: ArrayMesh, file: String) -> void:
	if casts == null:
		return
	var shade: MeshInstance3D = MeshInstance3D.new()
	shade.name = "RoomShadow"
	shade.mesh = _save_res(casts, file)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.visibility_range_end = room.visibility_range_end
	if room.layers & HouseRoom.RENDER_LAYER != 0:
		shade.layers = WorldEnvironmentController.SMALL_THINGS_LAYER
	room.add_child(shade)
	shade.owner = root


## The things in a home's room as one bare mesh: what is made of these materials. Its walls and boards cast nothing into it.
func _things_of(room: ArrayMesh) -> ArrayMesh:
	var corners: PackedVector3Array = PackedVector3Array()
	for s: int in range(room.get_surface_count()):
		if ROOM_THINGS.has(room.surface_get_material(s).resource_path.get_file().get_basename()):
			var arrays: Array = room.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in order:
				corners.append(points[i])
	if corners.is_empty():
		return null
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector3 in corners:
		tool.add_vertex(corner)
	tool.index()
	var out: ArrayMesh = tool.commit()
	out.surface_set_material(0, load(ShadowPieces.PLAIN[BaseMaterial3D.CULL_DISABLED]) as Material)
	return out


## Thatch is dense and most of it is seen from across the square: its surface carries levels of detail. The kit's walls are
## too coarse to gain from it.
static func _lods(group: MeshGroup, arrays: Array) -> Dictionary:
	if not group.lods.is_empty():
		return group.lods
	if not group.material.resource_path.ends_with("/mat_thatch.tres"):
		return {}
	var importer: ImporterMesh = ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var out: Dictionary = {}
	for i: int in range(importer.get_surface_lod_count(0)):
		out[importer.get_surface_lod_size(0, i)] = importer.get_surface_lod_indices(0, i)
	return out


func _gather(node: Node, root: Node3D, merge: Merge, no_shadow: bool = false, piece: Piece = null) -> void:
	var spatial: Node3D = node as Node3D
	if spatial != null and not spatial.visible:
		return
	if piece == null:
		piece = _piece_of(node, root)
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		_add_mesh(mesh_node, _relative(mesh_node, root), merge, no_shadow or _is_lantern(node), piece, root)
	var shape_node: CollisionShape3D = node as CollisionShape3D
	if shape_node != null and shape_node.shape != null and not shape_node.disabled:
		var body: StaticBody3D = shape_node.get_parent() as StaticBody3D
		if body != null and (body.collision_layer & 1) != 0:
			_add_shape(shape_node.shape, _relative(shape_node, root), merge)
	for child: Node in node.get_children():
		_gather(child, root, merge, no_shadow or _is_lantern(node), piece)


func _add_mesh(mesh_node: MeshInstance3D, xf: Transform3D, merge: Merge, no_shadow: bool, piece: Piece, root: Node = null) -> void:
	var mesh: Mesh = mesh_node.mesh
	var forged: Mesh = VillageProps.mesh_for(piece.path)
	if forged != null:                     # it stands where the kit's piece stood, whatever that one was put together from
		if piece.shown:
			return
		piece.shown = true
		mesh = forged
		xf = piece.inverse.affine_inverse()
	var normal_basis: Basis = xf.basis.inverse().transposed()
	var flip: bool = xf.basis.determinant() < 0.0
	for s: int in range(mesh.get_surface_count()):
		var array_mesh: ArrayMesh = mesh as ArrayMesh
		if array_mesh != null and array_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var mat: Material = null if forged != null else mesh_node.material_override
		if mat == null and forged == null:
			mat = mesh_node.get_surface_override_material(s)
		if mat == null:
			mat = mesh.surface_get_material(s)
		if mat == null:
			push_warning("BakeBuildings: surface without material in %s" % mesh_node.name)
			mat = VillageBuilder.material("mat_plaster")
		if _is_static_flame(mesh_node, root, mat) or _is_painted_glass(mesh_node, root, mat):
			continue
		var at: Transform3D = xf
		if merge.shell != null:
			if merge.shell.replaces(mesh_node, piece.path, mat):
				continue
			at.origin += piece.inverse.basis.inverse() * merge.shell.shift(mat)
			mat = merge.shell.material(mat)
		if merge.worn and WORN_KIN.has(mat.resource_path.get_file().get_basename()):
			mat = VillageBuilder.material(mat.resource_path.get_file().get_basename() + "_worn")
		var key: String = mat.resource_path if mat.resource_path != "" else str(mat.get_instance_id())
		if no_shadow:
			key = NO_SHADOW_PREFIX + key
		var group: MeshGroup = merge.groups.get(key)
		if group == null:
			group = MeshGroup.new()
			group.material = mat
			group.no_shadow = no_shadow
			merge.groups[key] = group
		merge.src_surfaces += 1
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var count: int = verts.size()
		var mat_name: String = mat.resource_path.get_file().get_basename()
		var base: int = group.verts.size()
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		for i: int in range(count):
			group.verts.append(at * verts[i])
			if merge.aged:
				var facing: Vector3 = Vector3.ZERO
				if normals is PackedVector3Array:
					var facings: PackedVector3Array = normals
					facing = (normal_basis * facings[i]).normalized()
				var indoors: bool = _in_room(xf * verts[i], facing, merge.room) or merge.seen_into.has_point(xf * verts[i])
				var mark: Vector2 = Vector2.ZERO if indoors else _mark(xf * verts[i], piece, merge, mat_name)
				group.marks.append(Vector2(-mark.x, mark.y) if merge.worn else mark)
			if normals is PackedVector3Array:
				var normals_in: PackedVector3Array = normals
				group.normals.append((normal_basis * normals_in[i]).normalized())
			else:
				group.normals.append(Vector3.UP)
		# UV, tangent and colour channels: pad earlier or later surfaces so all stay the same length.
		if uvs is PackedVector2Array and not group.has_uv:
			group.has_uv = true
			group.uvs.resize(base)
		if group.has_uv:
			if uvs is PackedVector2Array:
				var uvs_in: PackedVector2Array = uvs
				group.uvs.append_array(uvs_in)
			else:
				group.uvs.resize(base + count)
		if tangents is PackedFloat32Array and not group.has_tangent:
			group.has_tangent = true
			for i: int in range(base):
				group.tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		if group.has_tangent:
			if tangents is PackedFloat32Array:
				var tangents_in: PackedFloat32Array = tangents
				for i: int in range(count):
					var tvec: Vector3 = xf.basis * Vector3(tangents_in[i * 4], tangents_in[i * 4 + 1], tangents_in[i * 4 + 2])
					tvec = tvec.normalized()
					var sign_w: float = -tangents_in[i * 4 + 3] if flip else tangents_in[i * 4 + 3]
					group.tangents.append_array(PackedFloat32Array([tvec.x, tvec.y, tvec.z, sign_w]))
			else:
				for i: int in range(count):
					group.tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		if colors is PackedColorArray and not group.has_color:
			group.has_color = true
			for i: int in range(base):
				group.colors.append(Color.WHITE)
		if group.has_color:
			if colors is PackedColorArray:
				var colors_in: PackedColorArray = colors
				group.colors.append_array(colors_in)
			else:
				for i: int in range(count):
					group.colors.append(Color.WHITE)
		var index_in: Variant = arrays[Mesh.ARRAY_INDEX]
		if index_in is PackedInt32Array:
			var idx: PackedInt32Array = index_in
			var n: int = idx.size()
			for i: int in range(0, n, 3):
				if merge.shell != null and merge.shell.outside(piece.path, piece.inverse * xf * ((verts[idx[i]] + verts[idx[i + 1]] + verts[idx[i + 2]]) / 3.0)):
					continue
				if flip:
					group.indices.append(base + idx[i])
					group.indices.append(base + idx[i + 2])
					group.indices.append(base + idx[i + 1])
				else:
					group.indices.append(base + idx[i])
					group.indices.append(base + idx[i + 1])
					group.indices.append(base + idx[i + 2])
		else:
			for i: int in range(0, count, 3):
				if flip:
					group.indices.append(base + i)
					group.indices.append(base + i + 2)
					group.indices.append(base + i + 1)
				else:
					group.indices.append(base + i)
					group.indices.append(base + i + 1)
					group.indices.append(base + i + 2)


func _add_shape(shape: Shape3D, xf: Transform3D, merge: Merge) -> void:
	var concave: ConcavePolygonShape3D = shape as ConcavePolygonShape3D
	if concave != null:
		var faces: PackedVector3Array = concave.get_faces()
		var flip: bool = xf.basis.determinant() < 0.0
		for i: int in range(0, faces.size(), 3):
			if flip:
				merge.faces.append(xf * faces[i])
				merge.faces.append(xf * faces[i + 2])
				merge.faces.append(xf * faces[i + 1])
			else:
				merge.faces.append(xf * faces[i])
				merge.faces.append(xf * faces[i + 1])
				merge.faces.append(xf * faces[i + 2])
		return
	var convex: ConvexPolygonShape3D = shape as ConvexPolygonShape3D
	if convex != null:
		var points: PackedVector3Array = PackedVector3Array()
		for p: Vector3 in convex.points:
			points.append(xf * p)
		merge.convex.append(points)
		return
	var box: BoxShape3D = shape as BoxShape3D
	if box != null:
		var half: Vector3 = box.size * 0.5
		var corners: PackedVector3Array = PackedVector3Array()
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					corners.append(xf * Vector3(half.x * sx, half.y * sy, half.z * sz))
		merge.convex.append(corners)
		return
	push_warning("BakeBuildings: shape type %s is not merged" % shape.get_class())
