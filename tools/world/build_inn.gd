class_name BuildInn
extends Node
## Builds the inn (poi_inn) and the village gate (poi_gate) of M1-09 from the megakit modules.
## Run: python tools/gd.py tool res://tools/world/build_inn.tscn      (idempotent; rewrites its outputs)
##
## The layout below is data: modules on the 2 m grid (floor and wall centres on odd/even metres as in the
## kit), props, lights. Every static module mesh is merged BY MATERIAL into one ArrayMesh (the whole inn
## is ~12 draw calls instead of ~300) and every collision face of the modules into one trimesh; both
## are saved next to the scene. Doors, the chest, the washbasin, the bed's SleepSpot, lamps and the
## indoor volume stay live nodes. Outputs, all under scenes/world/poi/:
##   poi_inn.tscn  poi_inn_shell.res  poi_inn_faces.res  poi_gate.tscn  poi_gate_shell.res
##   inn_door.tscn  inn_door_leaf.res  inn_chest.tscn  inn_chest_mesh.res
## Local frame of the inn: front (door) wall on z=0 facing +Z, building extends to z=-8, x from -6 to 4.
## The place is turned by "yaw" in pois.json so the door faces the lane.

const OUT: String = "res://scenes/world/poi/"
const MAT_DIR: String = "res://assets/forged/materials/"
const MEGA: String = "res://assets/library/quaternius-medieval-village-megakit/models/"
const FANT: String = "res://assets/library/quaternius-fantasy-props-megakit/models/"
const RUINS: String = "res://assets/library/quaternius-modular-ruins/models/props/quaternius-modular-ruins/lowpoly_prop_quaternius-modular-ruins_%s_unrigged.glb"
const STRUCT: String = MEGA + "structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_%s_unrigged.glb"
const FURN: String = FANT + "furniture/quaternius-fantasy-props-megakit/lowpoly_furniture_quaternius-fantasy-props-megakit_%s_unrigged.glb"
const FPROP: String = FANT + "props/quaternius-fantasy-props-megakit/lowpoly_prop_quaternius-fantasy-props-megakit_%s_unrigged.glb"
const ITEM: String = FANT + "items/quaternius-fantasy-props-megakit/lowpoly_item_quaternius-fantasy-props-megakit_%s_unrigged.glb"

const STAIR_X: float = -4.8
const STAIR_Z: float = -3.3
const FY: float = 0.06            # ground-floor level above the terrain (a 6 cm doorstep: the player steps it)
const UY: float = 3.0             # upper floor
const AMBER: Color = Color(0.851, 0.541, 0.227)   # #D98A3A

const WINDOW_GLASS: String = "res://scenes/world/buildings/inn_window_glow.tres"
const LANTERN_GLOW: float = 2.4   # the flame's spot on an iron lantern's glass; 16 burnt out to white (VIS-24)
const FAR_SHADER: String = "res://shaders/lantern_far.gdshader"
const GATE_FOG_SHARE: float = 0.58     # the gate point in fog weather stands as bright as it did (VIS-24)
const LANTERN_COLOR: Color = Color(1.0, 0.46, 0.14)    # as the village's lanterns (window_glow.tres)
const LANTERN_HEAD: float = 0.18     # half width of the glass at its top
const LANTERN_FOOT: float = 0.13     # and at its foot
const LANTERN_HIGH: float = 0.5
const DOOR_SCENE: String = "res://scenes/world/props/door.tscn"
const CONTAINER_SCENE: String = "res://scenes/world/props/container.tscn"
const SLEEP_SCENE: String = "res://scenes/ui/sleep_spot.tscn"
const WASHBASIN_SCENE: String = "res://scenes/props/forged/washbasin.tscn"

# --- merge state ---
var _surf: Dictionary = {}                  # Material -> SurfaceTool
var _special: Dictionary = {}               # StringName -> {"st": SurfaceTool, "mat": Material}
var _faces: PackedVector3Array = PackedVector3Array()
var _shapes: Array = []                     # [{"shape": Shape3D, "xf": Transform3D}]
var _tris: float = 0.0
var _failed: bool = false
var _mats: Dictionary = {}                  # name -> Material
var _swap: Dictionary = {}                  # shared Material -> Material: set while a kit furniture piece is merged (PM1-R2-I: aged inn wood)


func _ready() -> void:
	var ok: bool = _run()
	print("[BUILD] inn ok=%s" % ok)
	get_tree().quit(0 if ok else 1)


func _run() -> bool:
	_report_ground()
	_make_leaf_and_chest()
	var inn_ok: bool = _build_inn()
	var gate_ok: bool = _build_gate()
	return inn_ok and gate_ok and not _failed


# ------------------------------------------------------------------------------------------ helpers

static func h01(a: int, b: int = 0) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


func _reset() -> void:
	_surf.clear()
	_special.clear()
	_faces = PackedVector3Array()
	_shapes.clear()
	_tris = 0.0


func _m(mat_name: String) -> Material:
	if not _mats.has(mat_name):
		_mats[mat_name] = load(MAT_DIR + mat_name + ".tres")
	return _mats[mat_name]


func _xf(pos: Vector3, yaw_deg: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)


## Puts one kit module (a .glb scene) into the merge: meshes by material, collision into the trimesh /
## the convex list. `flip` turns it upside down (a floor tile used as a ceiling: no collision).
func _put(path: String, pos: Vector3, yaw_deg: float = 0.0, flip: bool = false, collide: bool = true) -> void:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_error("BuildInn: cannot load %s" % path)
		_failed = true
		return
	var root: Node3D = packed.instantiate() as Node3D
	var xf: Transform3D = _xf(pos, yaw_deg)
	if flip:
		xf.basis = xf.basis * Basis(Vector3.RIGHT, PI)
	_swap = _aged_swap() if path.begins_with(FANT) else {}
	_collect(root, xf, collide and not flip)
	_swap = {}
	root.free()


func _collect(node: Node, parent_xf: Transform3D, collide: bool) -> void:
	var xf: Transform3D = parent_xf
	var n3: Node3D = node as Node3D
	if n3 != null:
		xf = parent_xf * n3.transform
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		_tris += float(mi.mesh.get_faces().size()) / 3.0
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat == null:
				mat = _m("mat_inn_plaster")   # PM1-R4-F: yellowed, stained, damp-footed (tools/forge/forge_inn_plaster.py)
			if _swap.has(mat):
				mat = _swap[mat]
			if mat == _m("mat_glass"):
				continue
			if mat == _m("mat_plaster"):
				mat = _m("mat_inn_plaster")   # PM1-R4-F: every kit wall of the inn, inside and out
			elif mat == _m("mat_timber"):
				mat = _m("mat_inn_wood_aged")
			var st: SurfaceTool = _surf_for(mat)
			if mat == _m("mat_slate_roof") and mi.mesh.resource_path.contains(WornTiles.ROOF):
				st.append_from(WornTiles.worn(mi.mesh, s), 0, xf)   # MOOD-7: slipped and missing tiles along the eaves
				continue
			st.append_from(mi.mesh, s, xf)
	var cs: CollisionShape3D = node as CollisionShape3D
	if cs != null and collide and cs.shape != null:
		_add_shape(cs.shape, xf)
	for c: Node in node.get_children():
		_collect(c, xf, collide)


## PM1-R2-I: the inn's furniture, props and chest are old, greyed, soot-darkened wood, not the clean shared timber.
func _aged_swap() -> Dictionary:
	return {_m("mat_timber"): _m("mat_inn_wood_aged"), _m("mat_planks"): _m("mat_inn_planks_aged"), _m("mat_iron"): _m("mat_inn_iron")}


func _surf_for(mat: Material) -> SurfaceTool:
	if not _surf.has(mat):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surf[mat] = st
	return _surf[mat]


func _add_shape(shape: Shape3D, xf: Transform3D) -> void:
	var concave: ConcavePolygonShape3D = shape as ConcavePolygonShape3D
	if concave != null:
		var f: PackedVector3Array = concave.get_faces()
		for i: int in range(f.size()):
			_faces.append(xf * f[i])
	else:
		_shapes.append({"shape": shape, "xf": xf})


## A box of plain mesh merged by material, with a box collider when `collide`.
func _box(center: Vector3, size: Vector3, mat: Material, yaw_deg: float = 0.0, collide: bool = true) -> void:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	var xf: Transform3D = _xf(center, yaw_deg)
	_surf_for(mat).append_from(bm, 0, xf)
	_tris += 12.0
	if collide:
		var bs: BoxShape3D = BoxShape3D.new()
		bs.size = size
		_shapes.append({"shape": bs, "xf": xf})


func _cyl(center: Vector3, radius: float, height: float, mat: Material, collide: bool = true) -> void:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	var xf: Transform3D = _xf(center)
	_surf_for(mat).append_from(cm, 0, xf)
	_tris += 16.0
	if collide:
		var cp: CylinderShape3D = CylinderShape3D.new()
		cp.radius = radius
		cp.height = height
		_shapes.append({"shape": cp, "xf": xf})


## Geometry for an own-material mesh (emissive glass, mirror): its own MeshInstance3D, one draw call.
func _special_for(key: StringName, mat: Material) -> SurfaceTool:
	if not _special.has(key):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_special[key] = {"st": st, "mat": mat}
	return _special[key]["st"]


func _special_quad(key: StringName, mat: Material, center: Vector3, size: Vector2, yaw_deg: float) -> void:
	var q: QuadMesh = QuadMesh.new()
	q.size = size
	_special_for(key, mat).append_from(q, 0, _xf(center, yaw_deg))


func _special_box(key: StringName, mat: Material, center: Vector3, size: Vector3, yaw_deg: float = 0.0) -> void:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	_special_for(key, mat).append_from(bm, 0, _xf(center, yaw_deg))


func _commit_surfaces() -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var keys: Array = _surf.keys()
	keys.sort_custom(func(a: Material, b: Material) -> bool: return a.resource_name < b.resource_name)
	for k: Material in keys:
		var st: SurfaceTool = _surf[k]
		var km: Material = k
		st.set_material(km)
		st.commit(mesh)
	return mesh


func _commit_special(key: StringName) -> ArrayMesh:
	var entry: Dictionary = _special[key]
	var st: SurfaceTool = entry["st"]
	var sm: Material = entry["mat"]
	st.set_material(sm)
	return st.commit()


func _save(res: Resource, file: String) -> Resource:
	var path: String = OUT + file
	var err: int = ResourceSaver.save(res, path)
	if err != OK:
		push_error("BuildInn: cannot save %s (%d)" % [path, err])
		_failed = true
		return res
	res.take_over_path(path)
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)


func _node(parent: Node, root: Node, node: Node, node_name: String) -> Node:
	node.name = node_name
	parent.add_child(node)
	node.owner = root
	return node


func _shell_part(root: Node, mesh: Mesh, part_name: StringName, layer: int) -> void:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.layers = layer
	_node(root, root, part, String(part_name))


## MOOD-12: a room lit by day by one window (DayWindowRoom: the rented room, the loft). Its other windows are boarded
## from inside; the boards show from the room only, so the house looks the same outside.
func _day_window(root: Node, room: DayWindowRoom) -> void:
	var holder: DayWindow = DayWindow.new()
	holder.room = room
	_node(root, root, holder, String(room.node_name))
	# the light comes in from just outside the open window, broad and soft, and falls across the room
	var patch: SpotLight3D = SpotLight3D.new()
	patch.position = room.light_from
	patch.transform = patch.transform.looking_at(room.light_to, Vector3.UP)
	patch.light_cull_mask = room.layer      # no shadow, so it must not reach any other room
	patch.light_specular = 0.2
	patch.shadow_enabled = false
	_node(holder, root, patch, "Patch")
	var shaft: MeshInstance3D = _shaft(room.shaft_from, room.shaft_to)
	_node(holder, root, shaft, "Shaft")
	var dust: GPUParticles3D = _dust_motes()
	dust.position = room.dust_at
	_node(holder, root, dust, "Dust")
	for at: Vector4 in room.boards:
		var board: QuadMesh = QuadMesh.new()
		board.size = Vector2(1.3, 1.4)
		board.material = _m("mat_inn_wood_aged")
		var shutter: MeshInstance3D = MeshInstance3D.new()
		shutter.mesh = board
		shutter.position = Vector3(at.x, at.y, at.z)
		shutter.rotation_degrees.y = at.w
		shutter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		shutter.layers = room.layer
		_node(holder, root, shutter, "Shutter%d" % absi(int(at.x)))


## The light's shaft in the dusty air: two crossed planes from the window towards the floor, added on top, faint at
## both ends and along both edges.
func _shaft(from: Vector3, to: Vector3) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along: Vector3 = (to - from).normalized()
	var across: Vector3 = along.cross(Vector3.UP).normalized()
	for side: Vector3 in [across, along.cross(across).normalized()]:
		var a: Vector3 = from - side * 0.35
		var b: Vector3 = from + side * 0.35
		var c: Vector3 = to + side * 0.8
		var d: Vector3 = to - side * 0.8
		var corners: Array[Vector3] = [a, b, c, a, c, d]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in range(6):
			st.set_uv(uvs[i])
			st.add_vertex(corners[i])
	var shaft: MeshInstance3D = MeshInstance3D.new()
	shaft.mesh = st.commit()
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shaft

func _dust_motes() -> GPUParticles3D:
	var dust: GPUParticles3D = GPUParticles3D.new()
	dust.amount = 90
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.position = Vector3(2.75, UY + 1.05, -3.05)
	dust.visibility_aabb = AABB(Vector3(-1.2, -1.2, -0.8), Vector3(2.4, 2.4, 1.6))
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion: ParticleProcessMaterial = ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(0.65, 0.8, 0.35)
	motion.gravity = Vector3(0.0, -0.004, 0.0)
	motion.initial_velocity_min = 0.005
	motion.initial_velocity_max = 0.025
	motion.spread = 180.0
	dust.process_material = motion
	var soft: Gradient = Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var dot: GradientTexture2D = GradientTexture2D.new()
	dot.gradient = soft
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 16
	dot.height = 16
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = dot
	mat.vertex_color_use_as_albedo = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.01, 0.01)
	quad.material = mat
	dust.draw_pass_1 = quad
	return dust


func _emissive(color: Color, energy: float, double_sided: bool = false) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.55)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _lamp(parent: Node, root: Node, node_name: String, pos: Vector3, energy: float, range_m: float, color: Color = AMBER) -> OmniLight3D:
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = false     # LampRegistry owns shadows
	l.position = pos
	_node(parent, root, l, node_name)
	l.add_to_group(GroupNames.LAMP, true)
	return l


func _report_ground() -> void:
	var field: HeightField = HeightField.load_default()
	if field == null:
		return
	for entry: Array in [["inn", 18.0, 92.0], ["gate", 0.0, 118.0]]:
		var cx: float = entry[1]
		var cz: float = entry[2]
		var lo: float = 1.0e9
		var hi: float = -1.0e9
		for dx: int in range(-9, 10, 2):
			for dz: int in range(-9, 10, 2):
				var h: float = field.height_at(cx + dx, cz + dz)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		print("[BUILD] ground %s centre=%.3f range %.3f..%.3f within 9 m" % [entry[0], field.height_at(cx, cz), lo, hi])


# ------------------------------------------------------------------------------ door leaf and chest

## Merges every mesh of a kit scene with its node transforms baked in (the glb's own rotation included).
func _mesh_of(path: String) -> Mesh:
	var root: Node = (load(path) as PackedScene).instantiate()
	var saved: Dictionary = _surf
	_surf = {}
	_collect(root, Transform3D.IDENTITY, false)
	var out: ArrayMesh = _commit_surfaces()
	_surf = saved
	root.free()
	return out


func _make_leaf_and_chest() -> void:
	_save(_mesh_of(STRUCT % "door-1-flat"), "inn_door_leaf.res")
	_swap = _aged_swap()
	_save(_mesh_of(RUINS % "chest"), "inn_chest_mesh.res")
	_swap = {}
	var door: String = """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://scenes/world/props/door.tscn" id="1"]
[ext_resource type="ArrayMesh" path="res://scenes/world/poi/inn_door_leaf.res" id="2"]

[sub_resource type="BoxShape3D" id="Panel"]
size = Vector3(1.12, 2.12, 0.1)

[sub_resource type="BoxShape3D" id="Reach"]
size = Vector3(1.3, 2.2, 0.8)

[node name="InnDoor" instance=ExtResource("1")]

[node name="Shape" parent="." index="0"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.56, 1.06, 0)
shape = SubResource("Panel")

[node name="Mesh" parent="." index="1"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)
mesh = ExtResource("2")

[node name="Shape" parent="Interactable" index="0"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.56, 1.1, 0)
shape = SubResource("Reach")
"""
	_write_text("inn_door.tscn", door)
	var chest: String = """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://scenes/world/props/container.tscn" id="1"]
[ext_resource type="ArrayMesh" path="res://scenes/world/poi/inn_chest_mesh.res" id="2"]

[node name="InnChest" instance=ExtResource("1")]
size = Vector3(1.18, 0.91, 0.82)

[node name="Mesh" parent="." index="1"]
visible = false

[node name="Visual" type="MeshInstance3D" parent="." index="3"]
mesh = ExtResource("2")
"""
	_write_text("inn_chest.tscn", chest)


func _write_text(file: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(OUT + file, FileAccess.WRITE)
	if f == null:
		push_error("BuildInn: cannot write %s" % file)
		_failed = true
		return
	f.store_string(text)
	f.close()


# ------------------------------------------------------------------------------------------- the inn

const XS: Array[int] = [-5, -3, -1, 1, 3]
const ZS: Array[int] = [-7, -5, -3, -1]


func _build_inn() -> bool:
	_reset()
	_ground_floor()
	_upper_floor()
	_roof()
	_furniture_ground()
	_furniture_upper()
	_lantern_pole()
	var shell_mesh: ArrayMesh = _commit_surfaces()
	# the fireplace, the ceiling over the taproom and the rented room are meshes of their own: the hearth lights them apart
	var parts: Array[ArrayMesh] = InnDressing.split_shell(shell_mesh, _commit_special(&"HearthFire").get_aabb())
	var shell: Resource = _save(parts[0], "poi_inn_shell.res")
	var fireplace: Resource = _save(parts[1], "poi_inn_fireplace.res")
	var ceiling: Resource = _save(parts[2], "poi_inn_ceiling.res")
	var rooms: Array[DayWindowRoom] = DayWindowRoom.all()
	var room_meshes: Array[Resource] = []
	for i: int in range(rooms.size()):
		var file: String = "poi_inn_room.res" if i == 0 else "poi_inn_room%d.res" % i
		room_meshes.append(_save(parts[3 + i], file))
	var faces_shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	faces_shape.set_faces(_faces)
	var faces_res: Resource = _save(faces_shape, "poi_inn_faces.res")
	print("[BUILD] inn triangles=%d collision_faces=%d convex_shapes=%d surfaces=%d" % [
		_tris, float(_faces.size()) / 3.0, _shapes.size(), shell_mesh.get_surface_count()])

	var root: Node3D = Node3D.new()
	root.name = "PoiInn"
	var shell_node: MeshInstance3D = MeshInstance3D.new()
	shell_node.mesh = shell as Mesh
	shell_node.set_meta(InnDressing.TRIANGLES, InnDressing.triangles_of(shell_mesh))    # the parts must add up to this
	_node(root, root, shell_node, "Shell")
	_shell_part(root, fireplace as Mesh, InnDressing.FIREPLACE_NAME, RoomFlames.FIREPLACE_LAYER)
	_shell_part(root, ceiling as Mesh, InnDressing.CEILING_NAME, RoomFlames.CEILING_LAYER)
	for i: int in range(rooms.size()):
		_shell_part(root, room_meshes[i] as Mesh, rooms[i].part, rooms[i].layer)
	var chimney: MeshInstance3D = MeshInstance3D.new()
	chimney.mesh = _save(HouseShell.of("poi_inn_chimney").mesh(), "poi_inn_chimney.res") as Mesh      # python3 tools/forge/houses/build.py poi_inn_chimney
	_node(root, root, chimney, "Chimney")
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	_node(root, root, body, "ShellBody")
	var faces_node: CollisionShape3D = CollisionShape3D.new()
	faces_node.shape = faces_res as Shape3D
	_node(body, root, faces_node, "Faces")
	var index: int = 0
	for entry: Dictionary in _shapes:
		var c: CollisionShape3D = CollisionShape3D.new()
		c.shape = entry["shape"]
		c.transform = entry["xf"]
		_node(body, root, c, "Solid%d" % index)
		index += 1
	# own-material meshes
	for key: StringName in _special.keys():
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _commit_special(key)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_node(root, root, mi, String(key))
	_inn_nodes(root)
	for room: DayWindowRoom in DayWindowRoom.all():
		_day_window(root, room)
	var packed: PackedScene = PackedScene.new()
	var err: int = packed.pack(root)
	if err != OK:
		push_error("BuildInn: pack failed %d" % err)
		return false
	err = ResourceSaver.save(packed, OUT + "poi_inn.tscn")
	root.free()
	return err == OK


func _slab(center: Vector3, size: Vector3) -> void:
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = size
	_shapes.append({"shape": bs, "xf": _xf(center)})


func _stair_ramp() -> void:
	var xa: float = STAIR_X - 0.88
	var xb: float = STAIR_X + 0.88
	var z_foot: float = STAIR_Z
	var z_top: float = STAIR_Z - 3.9
	var pts: PackedVector3Array = PackedVector3Array()
	for x: float in [xa, xb]:
		pts.append(Vector3(x, 0.09, z_foot))
		pts.append(Vector3(x, 3.03, z_top))
		pts.append(Vector3(x, -0.2, z_foot))
		pts.append(Vector3(x, -0.2, z_top))
	var ramp: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	ramp.points = pts
	_shapes.append({"shape": ramp, "xf": Transform3D.IDENTITY})
	# the landing strip at the stair head
	var slab: BoxShape3D = BoxShape3D.new()
	slab.size = Vector3(1.76, 0.25, 0.5)
	_shapes.append({"shape": slab, "xf": _xf(Vector3(STAIR_X, 2.905, STAIR_Z - 4.15))})


func _wall(kind: String, x: float, z: float, yaw: float, y: float, brick: bool) -> void:
	var prefix: String = "wall-uneven-brick-" if brick else "wall-plaster-"
	_put(STRUCT % (prefix + kind), Vector3(x, y, z), yaw)
	var win: String = ""
	var shutter: String = ""
	match kind:
		"window-wide-flat":
			win = "window-wide-flat1"
			shutter = "window-shutters-wide-flat-open"
		"window-wide-round":
			win = "window-wide-round1"
			shutter = "window-shutters-wide-round-open"
		"window-thin-round":
			win = "window-thin-round1"
			shutter = "window-shutters-thin-round-open"
		"door-flat":
			_put(STRUCT % "door-frame-flat-wood-dark", Vector3(x, y, z), yaw)
	if win != "":
		_put(STRUCT % win, Vector3(x, y, z), yaw)
		_put(STRUCT % shutter, Vector3(x, y, z), yaw)
		_glow(x, z, yaw, y, win)


## GLASS-1: the clear pane of a window, in the shape of the kit's glass, whose own opaque sheet stays out (`_collect`). It lets one look
## in from near by and is the warm pane from afar at night; NightLights feeds it.
func _glow(x: float, z: float, yaw: float, y: float, win: String) -> void:
	var maker: VillageBuilder = VillageBuilder.new("Pane")
	var pane: MeshInstance3D = maker.window_pane("mk/" + win, Vector3.ZERO, 0.0, null)
	_special_for(&"WindowGlow", load(WINDOW_GLASS) as Material).append_from(pane.mesh, 0, _xf(Vector3(x, y, z), yaw))
	maker.root.free()


## A row of wall modules: entries are [position along the row, kind]; `along_x` rows run along X at z=fixed.
func _wall_row(entries: Array, fixed: float, yaw: float, along_x: bool, y: float, brick: bool) -> void:
	for e: Array in entries:
		var pos: float = e[0]
		var kind: String = e[1]
		if along_x:
			_wall(kind, pos, fixed, yaw, y, brick)
		else:
			_wall(kind, fixed, pos, yaw, y, brick)


func _corners(kind: String, y: float) -> void:
	for cx: float in [-6.0, 4.0]:
		for cz: float in [0.0, -8.0]:
			_put(STRUCT % kind, Vector3(cx, y, cz))


func _ground_floor() -> void:
	for x: int in XS:
		for z: int in ZS:
			_put(STRUCT % "floor-uneven-brick", Vector3(x, FY, z))
	# ceiling of the common room: the upper floor's underside (tiles turned over), open over the stair
	for x: int in XS:
		for z: int in ZS:
			if x == -5 and z <= -5:
				continue          # open above the stair
			_put(STRUCT % "floor-wood-dark", Vector3(x, UY - 0.02, z), 0.0, true)
	_wall_row([[-5, "window-wide-flat"], [-3, "window-wide-flat"], [-1, "door-flat"], [1, "window-wide-flat"], [3, "window-wide-flat"]], 0.0, 0.0, true, 0.0, true)
	_wall_row([[-5, "straight"], [-3, "window-thin-round"], [-1, "straight"], [1, "window-wide-flat"], [3, "straight"]], -8.0, 180.0, true, 0.0, true)
	_wall_row([[-7, "straight"], [-5, "straight"], [-3, "window-wide-round"], [-1, "straight"]], -6.0, -90.0, false, 0.0, true)
	_wall_row([[-7, "straight"], [-5, "window-thin-round"], [-3, "straight"], [-1, "window-wide-flat"]], 4.0, 90.0, false, 0.0, true)
	_corners("corner-exterior-brick", 0.0)
	# the stair: along the west wall rising north, stringer toward the room, foot open to the room
	# Collision is a ramp, not the treads: the kit's treads are 0.30 m deep, too short for the player's
	# step assist (a riser two treads ahead blocks its look-ahead). The ramp runs through the treads.
	_put(STRUCT % "stair-interior-solid", Vector3(STAIR_X, 0.0, STAIR_Z), 0.0, false, false)
	_stair_ramp()


func _upper_floor() -> void:
	for x: int in XS:
		for z: int in ZS:
			if x == -5 and z <= -5:
				continue          # the stairwell
			_put(STRUCT % "floor-wood-dark", Vector3(x, UY, z))
	# The kit's planks have hairline gaps between them: a solid slab under the upper floor (collision
	# only) keeps rays and the player from finding them. Open over the stairwell (x -6..-4, z -8..-4).
	_slab(Vector3(0.0, UY - 0.03, -4.0), Vector3(8.0, 0.06, 8.0))
	_slab(Vector3(-5.0, UY - 0.03, -2.0), Vector3(2.0, 0.06, 4.0))
	# ceiling of the upper rooms: the roof space above stays closed
	for x: int in XS:
		for z: int in ZS:
			_put(STRUCT % "floor-wood-dark", Vector3(x, 2.0 * UY - 0.02, z), 0.0, true)
	# outer walls, plaster
	_wall_row([[-5, "window-wide-flat"], [-3, "straight"], [-1, "window-wide-flat"], [1, "window-wide-flat"], [3, "window-wide-flat"]], 0.0, 0.0, true, UY, false)
	_wall_row([[-5, "straight"], [-3, "straight"], [-1, "straight"], [1, "window-wide-flat"], [3, "straight"]], -8.0, 180.0, true, UY, false)
	_wall_row([[-7, "straight"], [-5, "straight"], [-3, "window-wide-round"], [-1, "straight"]], -6.0, -90.0, false, UY, false)
	_wall_row([[-7, "window-thin-round"], [-5, "straight"], [-3, "window-wide-flat"], [-1, "straight"]], 4.0, 90.0, false, UY, false)
	_corners("corner-exterior-wood", UY)
	# partition between the corridor (north) and the rooms (south): z=-6; doorways to the loft and the safe room
	_wall_row([[-3, "straight"], [-1, "door-flat"], [1, "door-flat"], [3, "straight"]], -6.0, 180.0, true, UY, false)
	# the stairwell (x -6..-4, z -8..-4): walled on the east (doorway at the landing) and the south
	_wall_row([[-7, "door-flat"], [-5, "straight"]], -4.0, 90.0, false, UY, false)
	_wall_row([[-5, "straight"]], -4.0, 180.0, true, UY, false)
	# partition between the loft (west) and the safe room (east): x=0
	for z: int in [-5, -3, -1]:
		_put(STRUCT % "wall-plaster-straight", Vector3(0.0, UY, z), 90.0)


func _roof() -> void:
	_put(STRUCT % "roof-round-tiles-6x10", Vector3(-1.0, 2.0 * UY + 0.856, -4.0), 90.0)
	_put(STRUCT % "roof-front-brick8", Vector3(-6.0, 2.0 * UY + 0.1, -4.0), -90.0)
	_put(STRUCT % "roof-front-brick8", Vector3(4.0, 2.0 * UY + 0.1, -4.0), 90.0)


func _furniture_ground() -> void:
	var table: String = FURN % "table-large"
	var bench: String = FURN % "bench"
	_put(table, Vector3(-1.7, FY, -3.3))
	_put(bench, Vector3(-1.7, FY, -4.2))
	_put(bench, Vector3(-1.7, FY, -2.4), 180.0)
	_put(table, Vector3(1.2, FY, -5.4))
	_put(bench, Vector3(1.2, FY, -6.3))
	_put(bench, Vector3(1.2, FY, -4.5), 180.0)
	_put(FURN % "stool", Vector3(2.9, FY, -1.3), 30.0)
	_put(FURN % "stool", Vector3(2.2, FY, -1.5), -20.0)
	# along the back wall
	_put(FPROP % "barrel", Vector3(0.9, FY, -7.25))
	_put(FPROP % "barrel", Vector3(1.75, FY, -7.25))
	_put(FPROP % "barrel", Vector3(3.0, FY, -7.15))
	_put(FPROP % "crate-wooden", Vector3(3.1, FY, -6.2), 12.0)
	_put(FURN % "cabinet", Vector3(-0.3, FY, -7.45))
	# on the tables
	_put(FPROP % "candle-stick-triple", Vector3(-1.7, FY + 0.81, -3.3))
	_put(FPROP % "candle-stick-triple", Vector3(1.2, FY + 0.81, -5.4))
	_put(ITEM % "mug", Vector3(-2.4, FY + 0.81, -3.2))
	_put(ITEM % "mug", Vector3(-1.0, FY + 0.81, -3.5))
	_put(ITEM % "table-plate", Vector3(1.9, FY + 0.81, -5.2))
	_put(ITEM % "mug", Vector3(0.5, FY + 0.81, -5.6))
	_hearth()


func _hearth() -> void:
	var stone: Material = _m("mat_inn_hearth_stone")   # PM1-R4-F: sooted
	var timber: Material = _m("mat_inn_wood_aged")
	var black: Material = _m("mat_black")
	var z0: float = -3.0      # these boxes are the core and what one walks into; its stones, logs and beam are assets/forged/props/hearth_inn.glb (InnDressing)
	_box(Vector3(3.30, FY + 0.10, z0), Vector3(0.80, 0.20, 2.60), stone)
	_box(Vector3(3.30, FY + 0.70, z0 + 1.1), Vector3(0.80, 1.00, 0.40), stone)
	_box(Vector3(3.30, FY + 0.70, z0 - 1.1), Vector3(0.80, 1.00, 0.40), stone)
	_box(Vector3(3.30, FY + 1.375, z0), Vector3(0.80, 0.35, 2.60), stone)
	_box(Vector3(3.35, FY + 1.62, z0), Vector3(0.95, 0.14, 2.90), timber)
	_box(Vector3(3.41, FY + 2.24, z0), Vector3(0.56, 1.24, 1.90), stone)
	_box(Vector3(3.64, FY + 0.72, z0), Vector3(0.05, 1.0, 1.8), black, 0.0, false)
	var flame: StandardMaterial3D = _emissive(Color(1.0, 0.3, 0.05), 1.3)
	flame.resource_name = "mat_hearth_flame"
	_special_box(&"HearthFire", flame, Vector3(3.3, FY + 0.62, z0), Vector3(0.14, 0.62, 0.14))
	_special_box(&"HearthFire", flame, Vector3(3.3, FY + 0.50, z0 - 0.3), Vector3(0.12, 0.42, 0.12), 25.0)
	_special_box(&"HearthFire", flame, Vector3(3.3, FY + 0.46, z0 + 0.3), Vector3(0.12, 0.36, 0.12), -30.0)
	_special_box(&"HearthFire", flame, Vector3(3.3, FY + 0.36, z0), Vector3(0.45, 0.10, 1.1))


func _furniture_upper() -> void:
	var y: float = UY
	# --- safe room (x 0..4, z -6..0) ---
	_rough_bed(Vector3(2.75, y, -4.45))
	_put(FURN % "stool", Vector3(0.42, y, -5.4))
	_put(FPROP % "candle-stick", Vector3(0.42, y + 0.59, -5.4))
	_put(FURN % "workbench", Vector3(2.0, y, -0.85), 180.0)
	_put(ITEM % "potion-1", Vector3(1.4, y + 0.9, -0.8))
	_put(ITEM % "potion-2", Vector3(1.7, y + 0.9, -0.85))
	_put(ITEM % "small-bottles-1", Vector3(2.3, y + 0.9, -0.75))
	_put(FPROP % "pot-1", Vector3(2.9, y + 0.9, -0.85))
	_put(FPROP % "candle-stick", Vector3(1.0, y + 0.9, -0.9))
	_put(FPROP % "bucket-wooden-1", Vector3(0.75, y, -1.2))
	# mirror on the partition wall above the washbasin (own material: one extra draw call)
	var frame: Material = _m("mat_brass")
	var mirror_mat: StandardMaterial3D = StandardMaterial3D.new()
	mirror_mat.resource_name = "mat_mirror"
	mirror_mat.albedo_color = Color(0.62, 0.66, 0.66)
	mirror_mat.metallic = 0.55
	mirror_mat.roughness = 0.18
	_box(Vector3(0.12, y + 1.62, -2.6), Vector3(0.05, 1.3, 0.8), frame, 0.0, false)
	_special_quad(&"Mirror", mirror_mat, Vector3(0.15, y + 1.62, -2.6), Vector2(0.66, 1.16), 90.0)
	# --- loft / storage (x -6..0, z -6..0) ---
	_put(FPROP % "crate-wooden", Vector3(-5.1, y, -0.95), 8.0)
	_put(FPROP % "crate-wooden", Vector3(-5.1, y + 0.93, -0.95), 30.0)
	_put(FPROP % "crate-wooden", Vector3(-4.1, y, -0.9), -6.0)
	_put(FPROP % "barrel", Vector3(-5.1, y, -2.4))
	_put(FPROP % "barrel", Vector3(-5.1, y, -3.3))
	_put(FPROP % "barrel", Vector3(-4.25, y, -2.8))
	_put(FURN % "bookcase-2", Vector3(-3.0, y, -5.45))
	_put(FPROP % "barrel", Vector3(-0.55, y, -0.55))
	_put(FPROP % "crate-metal", Vector3(-0.9, y, -0.9), 20.0)
	_put(FPROP % "farm-crate-empty", Vector3(-1.9, y, -0.8))
	_put(ITEM % "bag", Vector3(-4.1, y + 0.93, -0.9))
	_put(FPROP % "candle-stick-triple", Vector3(-2.2, y, -5.5) + Vector3(0.0, 1.0, 0.0))


## PM1-L2 / R2-I: a poor man's bed instead of the kit's neat one: a worn, greyed plank frame on short posts (the straw tick, blanket
## and sack pillow are the dressing mesh dr/straw_mattress laid on it by DressingField). Same footprint centre, same SleepSpot.
## Boards are slightly crooked and uneven so that nothing reads as new timber.
func _rough_bed(at: Vector3) -> void:
	var timber: Material = _m("mat_inn_wood_aged")
	var planks: Material = _m("mat_inn_planks_aged")
	var w: float = 1.25
	var l: float = 2.1
	# slats: separate boards with gaps, each a little off true; the collision is one slab under them
	_box(at + Vector3(0.0, 0.24, 0.0), Vector3(w, 0.1, l), planks, 0.0, true)
	for i: int in range(7):
		var z: float = -l * 0.5 + 0.17 + float(i) * 0.29
		var tilt: float = (h01(31, i) - 0.5) * 5.0
		_box(at + Vector3(0.0, 0.295, z), Vector3(w - 0.1, 0.02, 0.25 - 0.02 * h01(32, i)), planks, tilt, false)
	for sx: float in [-1.0, 1.0]:
		_box(at + Vector3(sx * (w * 0.5 - 0.03), 0.38, 0.0), Vector3(0.06, 0.16, l), timber, 0.0, false)
		for sz: float in [-1.0, 1.0]:
			_box(at + Vector3(sx * (w * 0.5 - 0.04), 0.17, sz * (l * 0.5 - 0.05)), Vector3(0.09, 0.34, 0.09), timber, float(sx * sz) * 6.0, false)
	_box(at + Vector3(0.0, 0.33, -l * 0.5 + 0.03), Vector3(w, 0.2, 0.06), timber, 0.0, false)
	# headboard: five unequal vertical boards
	for i: int in range(5):
		var hgt: float = 0.30 + 0.09 * h01(33, i)
		_box(at + Vector3(-0.5 + float(i) * 0.25, 0.26 + hgt * 0.5, -l * 0.5 + 0.03), Vector3(0.235, hgt, 0.07), planks if i % 2 == 0 else timber, (h01(34, i) - 0.5) * 4.0, false)
	_box(at + Vector3(0.0, 0.26, l * 0.5 - 0.03), Vector3(w, 0.18, 0.06), timber, 0.0, false)
	# a cross-brace under the slats and a split-off board end on the floor beside the bed
	_box(at + Vector3(0.0, 0.17, 0.2), Vector3(w - 0.1, 0.05, 0.07), timber, 0.0, false)
	_box(at + Vector3(0.78, 0.02, 0.5), Vector3(0.04, 0.03, 0.5), planks, 25.0, false)


func _lantern_pole() -> void:
	var timber: Material = _m("mat_timber")
	var iron: Material = _m("mat_iron")
	var base: Vector3 = Vector3(2.2, 0.0, 3.4)
	_cyl(base + Vector3(0.0, 2.3, 0.0), 0.09, 4.6, timber)
	_box(base + Vector3(-0.55, 4.45, 0.0), Vector3(1.2, 0.1, 0.1), timber, 0.0, false)
	var lamp_c: Vector3 = base + Vector3(-1.05, 3.72, 0.0)
	# PM1-F2: it must read at 60 m on a dark road (the far card does that: _lantern_far).
	_iron_lantern(lamp_c, 4.4)


## The iron lantern of the inn's pole and of the gate, its glass centred on `lamp_c`, its chain up to the height `hang_to`.
## Glass and iron are meshes of their own that cast no shadow (VIS-10): the cap and floor would darken the road.
func _iron_lantern(lamp_c: Vector3, hang_to: float) -> void:
	var iron: Material = _m("mat_iron")
	# hung by a short chain clear of the arm; wider at the top than at the foot, a bar on every corner and down the
	# middle of every side, a peaked cap: its shape says lantern where the light burns away the rest
	_lantern_glass(lamp_c)
	var low: float = -LANTERN_HIGH * 0.5
	var high: float = LANTERN_HIGH * 0.5
	var out_low: float = LANTERN_FOOT + 0.004
	var out_high: float = LANTERN_HEAD + 0.004
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_lantern_bar(iron, lamp_c, Vector3(x * out_low, low, z * out_low), Vector3(x * out_high, high, z * out_high), 0.048)
		_lantern_bar(iron, lamp_c, Vector3(x * out_low, low, 0.0), Vector3(x * out_high, high, 0.0), 0.042)
		_lantern_bar(iron, lamp_c, Vector3(0.0, low, x * out_low), Vector3(0.0, high, x * out_high), 0.042)
	var brim: float = LANTERN_HEAD * 2.0 + 0.08
	var sole: float = LANTERN_FOOT * 2.0 + 0.08
	_special_box(&"LanternIron", iron, lamp_c + Vector3(0.0, high + 0.022, 0.0), Vector3(brim, 0.044, brim))
	var cap: CylinderMesh = CylinderMesh.new()
	cap.bottom_radius = (LANTERN_HEAD + 0.02) * sqrt(2.0)
	cap.top_radius = 0.035 * sqrt(2.0)
	cap.height = 0.14
	cap.radial_segments = 4
	cap.rings = 0
	_special_for(&"LanternIron", iron).append_from(cap, 0, _xf(lamp_c + Vector3(0.0, high + 0.114, 0.0), 45.0))
	_special_box(&"LanternIron", iron, lamp_c + Vector3(0.0, low - 0.022, 0.0), Vector3(sole, 0.044, sole))
	_special_box(&"LanternIron", iron, lamp_c + Vector3(0.0, low - 0.085, 0.0), Vector3(0.08, 0.08, 0.08))
	var at: Vector3 = lamp_c + Vector3(0.0, high + 0.21, 0.0)
	var link: int = 0
	while at.y - 0.04 < hang_to - 0.03:    # the chain, turned by a quarter link by link
		_special_box(&"LanternIron", iron, at, Vector3(0.05, 0.08, 0.018), 90.0 * float(link % 2))
		at.y += 0.062
		link += 1


## The iron lantern alone, for the places VillageBuilder authors: glass centred on the origin, chain up to `hang_to`.
func iron_lantern_parts(hang_to: float) -> Dictionary[StringName, ArrayMesh]:
	_special.clear()
	_iron_lantern(Vector3.ZERO, hang_to)
	return {&"LanternIron": _commit_special(&"LanternIron"), &"LanternGlass": _commit_special(&"LanternGlass")}


## The four panes, each with its own 0..1 UV, so that the flame's glow sits in the middle low down on every side.
func _lantern_glass(center: Vector3) -> void:
	var st: SurfaceTool = _special_for(&"LanternGlass", _lantern_material())
	var half: float = LANTERN_HIGH * 0.5
	for side: int in range(4):
		var turn: Basis = Basis(Vector3.UP, float(side) * PI * 0.5)
		var corners: Array[Vector3] = [
			Vector3(-LANTERN_HEAD, half, LANTERN_HEAD), Vector3(LANTERN_HEAD, half, LANTERN_HEAD),
			Vector3(LANTERN_FOOT, -half, LANTERN_FOOT), Vector3(-LANTERN_FOOT, -half, LANTERN_FOOT)]
		var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(turn * Vector3(0.0, 0.0, 1.0))
			st.set_uv(uvs[i])
			st.add_vertex(center + turn * corners[i])


func _lantern_bar(mat: Material, center: Vector3, from: Vector3, to: Vector3, thick: float) -> void:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(thick, from.distance_to(to), thick)
	var lean: Basis = Basis(Quaternion(Vector3.UP, from.direction_to(to)))
	_special_for(&"LanternIron", mat).append_from(bm, 0, Transform3D(lean, center + (from + to) * 0.5))


var _lantern_mat: StandardMaterial3D


func _lantern_material() -> StandardMaterial3D:
	if _lantern_mat == null:
		_lantern_mat = _emissive(LANTERN_COLOR, LANTERN_GLOW)
		_lantern_mat.albedo_color = Color(0.10, 0.08, 0.06)    # by day smoked glass, not a pale slab
		_lantern_mat.roughness = 0.65
		_lantern_mat.emission_texture = _flame_spot()
		_lantern_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_lantern_mat.resource_name = "mat_inn_lantern"
	return _lantern_mat


## Brightest low in the middle, where the flame is, darker to the edges and the top.
func _flame_spot() -> GradientTexture2D:
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 1.0, 1.0), Color(0.72, 0.68, 0.62), Color(0.3, 0.25, 0.2)])
	var spot: GradientTexture2D = GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.68)
	spot.fill_to = Vector2(0.5, 0.05)
	spot.width = 64
	spot.height = 64
	return spot


var _far_mat: ShaderMaterial


## The lantern as a point on the road at night: seen from far off, the small glass between its bars is only a few pixels.
## A soft card of size `point` in the flame's colour, turned to the eye and set just in front of the lantern, fades in
## between the distances `fade`. The inn's is larger: it has to guide the player from the road (PM1-F2).
## It only adds light, is hidden while the place's NightLights are out, and walls hide it (LanternFar).
func _lantern_far(root: Node3D, at: Vector3, point: Vector2, glow: float, fade: Vector2) -> LanternFar:
	_far_mat = ShaderMaterial.new()
	_far_mat.resource_name = "mat_inn_lantern_far"
	_far_mat.shader = load(FAR_SHADER) as Shader
	_far_mat.set_shader_parameter(&"color", LANTERN_COLOR)
	_far_mat.set_shader_parameter(&"glow", glow)
	_far_mat.set_shader_parameter(&"fade_m", fade)
	var card: QuadMesh = QuadMesh.new()
	card.size = point
	card.center_offset = Vector3(0.0, 0.0, 0.45)    # turned to the eye with the card: clear of the glass and bars
	var far: LanternFar = LanternFar.new()
	far.mesh = card
	far.material_override = _far_mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.position = at
	_node(root, root, far, "LanternFar")
	return far


## Live nodes of the inn: doors, chest, washbasin, bed spot, wake point, lamps, indoor volume.
func _inn_nodes(root: Node3D) -> void:
	var doors: Node3D = Node3D.new()
	_node(root, root, doors, "Doors")
	var door_scene: PackedScene = load(OUT + "inn_door.tscn") as PackedScene
	var front: Door = door_scene.instantiate() as Door
	front.door_id = &"door_inn_front"
	front.position = Vector3(-1.56, FY, 0.0)
	_node(doors, root, front, "FrontDoor")
	var room: Door = door_scene.instantiate() as Door
	room.door_id = &"door_inn_room"
	room.position = Vector3(1.56, UY, -6.0)
	room.rotation_degrees.y = 180.0
	_node(doors, root, room, "RoomDoor")

	var props: Node3D = Node3D.new()
	_node(root, root, props, "Props")
	var chest: LootContainer = (load(OUT + "inn_chest.tscn") as PackedScene).instantiate() as LootContainer
	chest.container_id = &"container_inn_chest"
	chest.position = Vector3(2.75, UY, -2.85)
	_node(props, root, chest, "Chest")
	var basin: Node3D = (load(WASHBASIN_SCENE) as PackedScene).instantiate() as Node3D
	basin.position = Vector3(0.5, UY, -2.6)
	basin.rotation_degrees.y = 90.0
	_node(props, root, basin, "Washbasin")
	var spot: Node3D = (load(SLEEP_SCENE) as PackedScene).instantiate() as Node3D
	spot.position = Vector3(2.75, UY + 0.6, -4.45)
	_node(props, root, spot, "SleepSpot")
	var wake: Marker3D = Marker3D.new()
	wake.position = Vector3(1.15, UY, -4.3)
	wake.rotation_degrees.y = 180.0          # faces +Z: into the room, toward the window
	_node(root, root, wake, "WakePoint")

	var lamps: Node3D = Node3D.new()
	_node(root, root, lamps, "Lamps")
	var hearth: OmniLight3D = _lamp(lamps, root, "Hearth", Vector3(2.5, FY + 1.1, -3.0), 2.8, 11.0, Color(1.0, 0.55, 0.22))
	# the upper floor is 4 cm thick and this lamp's shadow let amber slivers through it into the rented room, whose own
	# meshes lie on a layer of their own (InnDressing): leaving it out costs nothing
	hearth.light_cull_mask &= ~(RoomFlames.ROOM_LAYER | RoomFlames.DOOR_LAYER)
	_lamp(lamps, root, "TableA", Vector3(-1.7, FY + 1.35, -3.3), 0.7, 6.5)
	_lamp(lamps, root, "TableB", Vector3(1.2, FY + 1.35, -5.4), 0.7, 6.5)
	_lamp(lamps, root, "RoomBed", Vector3(0.6, UY + 1.2, -5.2), 0.8, 5.5)
	_lamp(lamps, root, "RoomBench", Vector3(1.0, UY + 1.3, -0.9), 0.7, 5.0)
	_lamp(lamps, root, "Loft", Vector3(-2.2, UY + 1.5, -5.5), 0.7, 6.0)
	_lamp(lamps, root, "Corridor", Vector3(1.0, UY + 2.2, -7.0), 0.5, 4.5)
	_lamp(lamps, root, "StairFoot", Vector3(-3.4, FY + 1.9, -2.6), 0.6, 5.5)
	_lamp(lamps, root, "StairTop", Vector3(-4.2, UY + 2.0, -6.4), 0.5, 4.5)
	var pole_light: OmniLight3D = _lamp(lamps, root, "LanternPole", Vector3(1.15, 3.72, 3.4), 3.2, 60.0)
	pole_light.name = "LanternPole"
	var far: LanternFar = _lantern_far(root, pole_light.position, Vector2(0.75, 0.9), 6.5, Vector2(26.0, 50.0))

	var indoors: InsideVolume = InsideVolume.new()      # MOOD-16: inside the walls, both floors and the stair
	indoors.size = Vector3(9.7, 6.0, 7.7)
	indoors.position = Vector3(-1.0, 3.0, -4.0)
	_node(root, root, indoors, "InsideVolume")

	var bounce: RoomBounce = RoomBounce.new()           # the taproom's baked bounced light (grid in the inn's frame)
	bounce.def = load("res://content/light/bounce_inn.tres") as RoomBounceDef
	_node(root, root, bounce, "RoomBounce")

	var zone: IndoorZone = IndoorZone.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(9.4, 6.4, 7.4)
	var zs: CollisionShape3D = CollisionShape3D.new()
	zs.shape = box
	zs.position = Vector3(-1.0, 3.2, -4.0)
	_node(root, root, zone, "IndoorZone")
	_node(zone, root, zs, "Shape")

	var night: NightLights = NightLights.new()
	night.lights = [pole_light] as Array[Light3D]
	night.materials = [_lantern_material()] as Array[StandardMaterial3D]
	night.glow_meshes = [root.get_node(^"WindowGlow") as GeometryInstance3D] as Array[GeometryInstance3D]
	far.night = night
	_node(root, root, night, "NightLights")


# ------------------------------------------------------------------------------------------ the gate

func _build_gate() -> bool:
	_reset()
	var timber: Material = _m("mat_timber")
	var planks: Material = _m("mat_planks")
	var iron: Material = _m("mat_iron")
	# two posts, a cross-beam, a lintel board, the lantern bracket. PM1-F2: the east post stands 1.2 m further out and
	# the east palisade is left off, so that walking north through the gate the inn's lantern pole shows ahead-right.
	var east_post: float = 4.6
	var mid: float = (east_post - 3.4) * 0.5
	_box(Vector3(-3.4, 2.1, 0.0), Vector3(0.5, 5.2, 0.5), timber)
	_box(Vector3(east_post, 2.1, 0.0), Vector3(0.5, 5.2, 0.5), timber)
	_box(Vector3(mid, 4.35, 0.0), Vector3(east_post + 3.4 + 0.4, 0.45, 0.45), timber, 0.0, false)
	_box(Vector3(-3.4, 4.9, 0.0), Vector3(0.65, 0.3, 0.65), iron, 0.0, false)
	_box(Vector3(east_post, 4.9, 0.0), Vector3(0.65, 0.3, 0.65), iron, 0.0, false)
	_iron_lantern(Vector3(mid, 3.26, 0.0), 4.125)    # up to the cross-beam
	# palisade on the west side only: stakes (visual) and one collider
	var side: int = -1
	for i: int in range(8):
		var x: float = side * (4.1 + float(i) * 0.5)
		var h: float = 2.5 + float((i * 5) % 3) * 0.25
		_box(Vector3(x, h * 0.5 - 0.5, 0.0), Vector3(0.34, h + 1.0, 0.34), planks, float(i * 7 % 11), false)
	_box(Vector3(side * 6.1, 1.0, 0.0), Vector3(4.2, 3.2, 0.4), planks, 0.0, true)
	_box(Vector3(side * 6.1, 1.5, 0.0), Vector3(4.2, 0.12, 0.5), timber, 0.0, false)
	var shell_mesh: ArrayMesh = _commit_surfaces()
	var shell: Resource = _save(shell_mesh, "poi_gate_shell.res")
	var root: Node3D = Node3D.new()
	root.name = "PoiGate"
	var shell_node: MeshInstance3D = MeshInstance3D.new()
	shell_node.mesh = shell as Mesh
	_node(root, root, shell_node, "Shell")
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	_node(root, root, body, "ShellBody")
	var index: int = 0
	for entry: Dictionary in _shapes:
		var c: CollisionShape3D = CollisionShape3D.new()
		c.shape = entry["shape"]
		c.transform = entry["xf"]
		_node(body, root, c, "Solid%d" % index)
		index += 1
	for key: StringName in _special.keys():
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _commit_special(key)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_node(root, root, mi, String(key))
	var lamps: Node3D = Node3D.new()
	_node(root, root, lamps, "Lamps")
	var gate_light: OmniLight3D = _lamp(lamps, root, "GateLantern", Vector3(mid, 3.26, 0.4), 2.0, 32.0)
	var far: LanternFar = _lantern_far(root, Vector3(mid, 3.26, 0.0), Vector2(0.42, 0.5), 6.0, Vector2(22.0, 45.0))
	_far_mat.set_shader_parameter(&"fog_share", GATE_FOG_SHARE)
	var night: NightLights = NightLights.new()
	night.lights = [gate_light] as Array[Light3D]
	night.materials = [_lantern_material()] as Array[StandardMaterial3D]
	far.night = night
	_node(root, root, night, "NightLights")
	var packed: PackedScene = PackedScene.new()
	var err: int = packed.pack(root)
	if err != OK:
		push_error("BuildInn: gate pack failed %d" % err)
		return false
	err = ResourceSaver.save(packed, OUT + "poi_gate.tscn")
	root.free()
	print("[BUILD] gate triangles=%d" % _tris)
	return err == OK
