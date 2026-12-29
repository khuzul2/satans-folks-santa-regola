class_name VillageBuilder
extends RefCounted
## Editor-time authoring helper for the village places (M1-10). A VillageBuilder holds a scene root
## and places kit modules, props, doors, lights and boxes into it; save() writes the source scene
## content_src/buildings/<id>.tscn, which tools/world/bake_buildings.gd then merges (draw calls).
## Frame of every place: origin = the POI centre on the ground (where the lane ends); the door side
## looks along local +Z; the building stands behind the origin (towards -Z). Everything snaps to the
## 2 m grid of art-direction.md 7. Rotation about Y: yaw 0 faces +Z, 90 faces +X, 180 -Z, 270 -X.

const PACKS: Dictionary[String, String] = {
	"mk": "quaternius-medieval-village-megakit",
	"mv": "quaternius-medieval-village",
	"fp": "quaternius-fantasy-props-megakit",
	"ru": "quaternius-modular-ruins",
	"gy": "kenney-graveyard-kit",
	"sn": "quaternius-stylized-nature-megakit",
}
const MATERIAL_DIR: String = "res://assets/forged/materials/"
const BUILDING_MATERIAL_DIR: String = "res://scenes/world/buildings/"
const FORGED_PROPS: String = "res://scenes/props/forged/"
const THATCH: String = "res://assets/forged/props/thatch_roof_%dx%d"
const COLLAR: String = "res://assets/forged/props/thatch_collar.glb"
## Meta of a chimney that comes out through thatch: the bake blackens the straw round it.
const STACK_META: StringName = &"stack"
## The collider of a thatched roof: a hipped block, this far outside the walls and this far below the roof's origin.
const THATCH_SOLID_OUT: float = 0.6
const THATCH_SOLID_DOWN: float = 0.9
const DOOR_FLAT: String = "res://scenes/world/props/village_door_flat.tscn"
const DOOR_ROUND: String = "res://scenes/world/props/village_door_round.tscn"

const GLASS: String = "/mat_glass.tres"
const PANE_OUT: float = 0.01
## GLASS-1: glass one looks through. The first glows from afar at night, the second stays dark there.
const CLEAR_LIT: String = BUILDING_MATERIAL_DIR + "clear_window_glow.tres"
const CLEAR_DIM: String = BUILDING_MATERIAL_DIR + "dim_window_glow.tres"
## Meta of a kit window whose own painted glass the bake leaves out: a clear pane stands there.
const CLEAR_META: StringName = &"clear_glass"
## The stone that fills the kit's 4 x 4 m arch wall: its faces inside the thickness of that wall, its reach behind the stones, the steps of an arch.
const ARCH_FRONT: float = -0.05
const ARCH_BACK: float = -0.18
const ARCH_HALF: float = 1.98
const ARCH_TOP: float = 3.97
const ARCH_LAP: float = 0.08
const ARCH_STEPS: int = 7

static var _index: Dictionary[String, String] = {}

var root: Node3D
## Pieces placed while this is on take no running number: the names of all other pieces stay as saves and rules know them.
var extra: bool = false
var _count: int = 0
var _extras: int = 0
var _thatch_faces: PackedVector3Array = PackedVector3Array()


func _init(root_name: String) -> void:
	root = Node3D.new()
	root.name = root_name


## Path of a kit piece, key "<pack alias>/<piece>" (mk megakit, mv village, fp props, ru ruins, gy graveyard, sn nature).
static func module_path(key: String) -> String:
	if _index.is_empty():
		_build_index()
	if not _index.has(key):
		push_error("VillageBuilder: unknown kit piece %s" % key)
		return ""
	return _index[key]


static func has_module(key: String) -> bool:
	if _index.is_empty():
		_build_index()
	return _index.has(key)


static func _build_index() -> void:
	for alias: String in PACKS:
		var pack: String = PACKS[alias]
		var models: String = "res://assets/library/%s/models" % pack
		for category: String in DirAccess.get_directories_at(models):
			var dir: String = "%s/%s/%s" % [models, category, pack]
			for file: String in DirAccess.get_files_at(dir):
				if not file.ends_with("_unrigged.glb"):
					continue
				var marker: String = "_" + pack + "_"
				var at: int = file.find(marker)
				if at < 0:
					continue
				var piece: String = file.substr(at + marker.length())
				piece = piece.trim_suffix("_unrigged.glb")
				_index[alias + "/" + piece] = dir + "/" + file


static func material(name_or_path: String) -> Material:
	var path: String = name_or_path
	if not path.begins_with("res://"):
		path = MATERIAL_DIR + name_or_path + ".tres"
	var mat: Material = load(path) as Material
	if mat == null:
		push_error("VillageBuilder: missing material %s" % path)
	return mat


## Deterministic hash in 0..1 (no RNG in authoring: the same code gives the same village).
static func hash01(a: int, b: int = 0, c: int = 0, d: int = 0) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


func _next_name(label: String) -> String:
	if extra:
		_extras += 1
		return "extra_%s_%d" % [label.replace("/", "_"), _extras]
	_count += 1
	return "%s_%d" % [label.replace("/", "_"), _count]


## Leaves out `count` running numbers, for pieces that a house once had and lost.
func skip(count: int = 1) -> void:
	_count += count


## The next piece takes the running number `at`: lamps keep the names that saves, rules and tests know when a building is rebuilt.
func number(at: int) -> void:
	_count = at - 1


func _place(node: Node3D, label: String, pos: Vector3, yaw_deg: float, scl: float) -> void:
	node.name = _next_name(label)
	node.position = pos
	node.rotation_degrees.y = yaw_deg
	if not is_equal_approx(scl, 1.0):
		node.scale = Vector3.ONE * scl
	root.add_child(node)
	node.owner = root


## One kit module (merged by the bake).
func mod(key: String, pos: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0, scl: float = 1.0) -> Node3D:
	var path: String = module_path(key)
	if path == "":
		return null
	var packed: PackedScene = load(path) as PackedScene
	var node: Node3D = packed.instantiate() as Node3D
	_place(node, key, pos, yaw_deg, scl)
	return node


## Any scene (a forged prop, an authored sub-scene), merged by the bake unless it carries a script or a light.
func scene(path: String, pos: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0, scl: float = 1.0) -> Node3D:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_error("VillageBuilder: cannot load %s" % path)
		return null
	var node: Node3D = packed.instantiate() as Node3D
	_place(node, path.get_file().get_basename(), pos, yaw_deg, scl)
	return node


func forged(prop: String, pos: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0, scl: float = 1.0) -> Node3D:
	return scene(FORGED_PROPS + prop + ".tscn", pos, yaw_deg, scl)


## A thatched roof (tools/forge/forge_mood.py) over `span` x `length` metres, ridge along local Z, `pos` = the origin of the kit's
## tiled roofs. Its collider is one simple hipped block. `high` takes the piece for two storeys. Returns the height of the ridge above `pos`.
func thatch(span: int, length: int, pos: Vector3, yaw_deg: float, mirrored: bool, high: bool = false) -> float:
	var path: String = THATCH % [span, length] + ("_high" if high else "")
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var rise: float = JsonUtil.get_float(JsonUtil.get_dict(recipe, "params"), "rise")
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, "thatch", pos, yaw_deg, 1.0)
	if mirrored:
		body.scale = Vector3(-1.0, 1.0, 1.0)
	var mesh_node: Node3D = (load(path + ".glb") as PackedScene).instantiate() as Node3D
	mesh_node.name = "Roof"
	body.add_child(mesh_node)
	mesh_node.owner = root
	_thatch_faces.clear()
	for part: Node in mesh_node.find_children("*", "MeshInstance3D", true, false):
		var part_mesh: MeshInstance3D = part as MeshInstance3D
		var to_house: Transform3D = body.transform * mesh_node.transform
		if part_mesh != mesh_node:
			to_house = to_house * part_mesh.transform
		for corner: Vector3 in part_mesh.mesh.get_faces():
			_thatch_faces.append(to_house * corner)
	var x: float = span * 0.5 + THATCH_SOLID_OUT
	var z: float = length * 0.5 + THATCH_SOLID_OUT
	var ridge: float = length * 0.5 - span * 0.2
	var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
			Vector3(-x, -THATCH_SOLID_DOWN, -z), Vector3(x, -THATCH_SOLID_DOWN, -z), Vector3(x, -THATCH_SOLID_DOWN, z),
			Vector3(-x, -THATCH_SOLID_DOWN, z), Vector3(0.0, rise, -ridge), Vector3(0.0, rise, ridge)])
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	shape_node.shape = hull
	shape_node.name = "Shape"
	body.add_child(shape_node)
	shape_node.owner = root
	return rise


## Height of the straw above the point x, z, -INF beside the roof.
func thatch_height(x: float, z: float) -> float:
	var top: float = -INF
	for i: int in range(0, _thatch_faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(x, 40.0, z), Vector3(x, 0.0, z), _thatch_faces[i],
				_thatch_faces[i + 1], _thatch_faces[i + 2])
		if hit is Vector3:
			var at: Vector3 = hit
			top = maxf(top, at.y)
	return top


## The upper part of a chimney, out through the thatch at x, z, with its mouth at `top` and a roll of straw round its foot.
func stack(x: float, z: float, top: float) -> void:
	var foot: float = top
	for corner: Vector2 in [Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(-0.45, 0.45), Vector2(0.45, 0.45)]:
		foot = minf(foot, thatch_height(x + corner.x, z + corner.y) - 0.3)
	var side: float = 0.6
	var along_x: float = (thatch_height(x + side, z) - thatch_height(x - side, z)) / (2.0 * side)
	var along_z: float = (thatch_height(x, z + side) - thatch_height(x, z - side)) / (2.0 * side)
	# the kit's piece stands against a wall and has none of its own at the foot of its +X side: that side goes uphill, into the straw
	var uphill: float = (0.0 if along_x > 0.0 else 180.0) if absf(along_x) >= absf(along_z) else (-90.0 if along_z > 0.0 else 90.0)
	var node: Node3D = mod("mk/prop-chimney2", Vector3(x, foot, z), uphill)
	node.scale = Vector3(0.88, (top - foot) / 3.0, 0.88)      # the piece is 3 m tall
	node.set_meta(STACK_META, true)
	extra = true
	var collar: Node3D = scene(COLLAR, Vector3(x, 0.0, z))
	extra = false
	# sheared, not turned: the chimney stands upright, the straw follows the slope
	collar.transform = Transform3D(Basis(Vector3(1.0, along_x, 0.0), Vector3.UP, Vector3(0.0, along_z, 1.0)),
			Vector3(x, thatch_height(x, z), z))


## A model without a scene of its own, with one plain box as its collider (`size` in metres, standing on the ground; zero = not solid).
## The block's foot stands `aside` from the origin of the model.
func model(path: String, pos: Vector3, yaw_deg: float, size: Vector3 = Vector3.ZERO, scl: float = 1.0, aside: Vector3 = Vector3.ZERO) -> Node3D:
	if size == Vector3.ZERO:
		return scene(path, pos, yaw_deg, scl)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, path.get_file().get_basename(), pos, yaw_deg, scl)
	var mesh_node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	mesh_node.name = "Model"
	body.add_child(mesh_node)
	mesh_node.owner = root
	var points: PackedVector3Array = PackedVector3Array()
	for x: float in [-0.5, 0.5]:
		for y: float in [0.0, 1.0]:
			for z: float in [-0.5, 0.5]:
				points.append(Vector3(x, y, z) * size + aside)
	_solid(body, points)
	return body


func _solid(body: StaticBody3D, points: PackedVector3Array) -> void:
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	shape_node.shape = shape
	shape_node.name = "Shape"
	body.add_child(shape_node)
	shape_node.owner = root


## A solid block that shows nothing: for things that are drawn together with others.
func block(size: Vector3, pos: Vector3, label: String = "block") -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, label, pos, 0.0, 1.0)
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	shape_node.shape = shape
	shape_node.name = "Shape"
	body.add_child(shape_node)
	shape_node.owner = root


## A named place that the bake keeps (a Marker3D), for things that come later. Its name is exactly `label`.
func marker(label: String, pos: Vector3, yaw_deg: float) -> Marker3D:
	var node: Marker3D = Marker3D.new()
	node.name = label
	node.position = pos
	node.rotation_degrees.y = yaw_deg
	root.add_child(node)
	node.owner = root
	return node


## A solid box (mesh with a shared material and a box collider), centre `pos`.
func box(size: Vector3, pos: Vector3, mat_name: String, yaw_deg: float = 0.0, solid: bool = true) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, "box", pos, yaw_deg, 1.0)
	var mesh_node: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	mesh_node.material_override = material(mat_name)
	mesh_node.name = "Mesh"
	body.add_child(mesh_node)
	mesh_node.owner = root
	if solid:
		var shape_node: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		shape_node.shape = shape
		shape_node.name = "Shape"
		body.add_child(shape_node)
		shape_node.owner = root
	return body


## A flat disc (visual ground cover such as the square's cobbles). Top face at y = pos.y + height/2.
func disc(radius: float, height: float, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 48
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = material(mat_name)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(node, "disc", pos, 0.0, 1.0)
	return node


## A flat rectangle on the ground (visual only), size in X and Z.
func slab(size_xz: Vector2, height: float, pos: Vector3, mat_name: String, yaw_deg: float = 0.0) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(size_xz.x, height, size_xz.y)
	node.mesh = mesh
	node.material_override = material(mat_name)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(node, "slab", pos, yaw_deg, 1.0)
	return node


## A glowing pane (window, forge mouth). Faces local +Z; mat is window_glow or forge_glow.
func glow(size: Vector2, pos: Vector3, yaw_deg: float, mat_name: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(BUILDING_MATERIAL_DIR + mat_name + ".tres")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(node, "glow", pos, yaw_deg, 1.0)
	return node


## A pane in the shape of the glass of the kit window `key`, a finger before it and behind the bars of its frame, facing local +Z.
## It takes the running number of a pane made by glow().
func window_pane(key: String, pos: Vector3, yaw_deg: float, mat: Material) -> MeshInstance3D:
	var holder: Node = (load(module_path(key)) as PackedScene).instantiate()
	var glass: PackedVector3Array = PackedVector3Array()
	for child: Node in holder.find_children("*", "MeshInstance3D", true, false):
		var source: Mesh = (child as MeshInstance3D).mesh
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node3D = child as Node3D
		while cur != null:
			xf = cur.transform * xf
			cur = cur.get_parent() as Node3D
		for i: int in range(source.get_surface_count()):
			var own: Material = source.surface_get_material(i)
			if own == null or not own.resource_path.ends_with(GLASS):
				continue
			var arrays: Array = source.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for k: int in indices:
				glass.append(xf * verts[k] + Vector3(0.0, 0.0, PANE_OUT))
	holder.free()
	if glass.is_empty():
		push_error("VillageBuilder: no glass in %s" % key)
	return _sheet(glass, "glow", pos, yaw_deg, mat, false)


## GLASS-1: a clear pane in the kit window `frame` (the piece `key`, placed at `pos`), seen from both sides. A lit one takes a running
## number, as lit panes always did; the others take none.
func clear_pane(frame: Node3D, key: String, pos: Vector3, yaw_deg: float, lit: bool) -> void:
	frame.set_meta(CLEAR_META, true)
	var had: bool = extra
	extra = had or not lit
	window_pane(key, pos, yaw_deg, material(CLEAR_LIT if lit else CLEAR_DIM))
	extra = had


## Half the outline of a pointed arch, from the sill up: (half width, height). The kit's arch wall, its windows and its doors share the form.
static func arch_profile(half: float, sill: float, spring: float, apex: float) -> PackedVector2Array:
	var rise: float = apex - spring
	var centre: float = (rise * rise - half * half) / (2.0 * half)
	var out: PackedVector2Array = PackedVector2Array([Vector2(half, sill)])
	for i: int in range(ARCH_STEPS):
		var a: float = atan2(rise, centre) * i / ARCH_STEPS
		out.append(Vector2((half + centre) * cos(a) - centre, spring + (half + centre) * sin(a)))
	out.append(Vector2(0.0, apex))
	return out


## Fills the opening of ru/wall-arch-gothic with a dressed stone wall that stands inside the thickness of the kit wall and reaches behind
## its stones on all sides: no gap from any angle. It leaves the opening `inner` (at the back) free; the sides splay out by `splay`.
## Its collider closes the whole arch, unless one can walk through it (`shut` false: the caller sets what stops the player).
func arch_wall(inner: PackedVector2Array, splay: float, pos: Vector3, yaw_deg: float, mat_name: String, shut: bool = true) -> void:
	var outer: PackedVector2Array = PackedVector2Array()
	for i: int in range(inner.size()):
		var up: float = float(i) / (inner.size() - 1)
		outer.append(Vector2(inner[i].x + splay * (1.0 if i + 1 < inner.size() else 0.0), maxf(inner[i].y + splay * (-0.8 if i == 0 else up), 0.0)))
	var tris: PackedVector3Array = PackedVector3Array()
	_arch_face(tris, outer, ARCH_FRONT, true)
	_arch_face(tris, inner, ARCH_BACK, false)
	for side: float in [-1.0, 1.0]:
		for i: int in range(inner.size() - 1):
			_quad(tris, [Vector3(side * outer[i].x, outer[i].y, ARCH_FRONT), Vector3(side * inner[i].x, inner[i].y, ARCH_BACK),
					Vector3(side * inner[i + 1].x, inner[i + 1].y, ARCH_BACK), Vector3(side * outer[i + 1].x, outer[i + 1].y, ARCH_FRONT)], side > 0.0)
	_quad(tris, [Vector3(-outer[0].x, outer[0].y, ARCH_FRONT), Vector3(outer[0].x, outer[0].y, ARCH_FRONT),
			Vector3(inner[0].x, inner[0].y, ARCH_BACK), Vector3(-inner[0].x, inner[0].y, ARCH_BACK)], false)
	extra = true
	_sheet(tris, "arch_wall", pos, yaw_deg, material(mat_name), true)
	if not shut:
		extra = false
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, "arch_solid", pos, yaw_deg, 1.0)
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(3.0, 3.7, ARCH_FRONT - ARCH_BACK)
	shape_node.shape = shape
	shape_node.name = "Shape"
	shape_node.position = Vector3(0.0, 1.85, (ARCH_FRONT + ARCH_BACK) * 0.5)
	body.add_child(shape_node)
	shape_node.owner = root
	extra = false


## A pane of clear glass behind an arch_wall with the opening `inner`: the same outline, a hand wider all round.
func arch_pane(inner: PackedVector2Array, pos: Vector3, yaw_deg: float, mat: Material) -> void:
	var tris: PackedVector3Array = PackedVector3Array()
	var z: float = ARCH_BACK - 0.003
	for i: int in range(inner.size() - 1):
		var low: Vector2 = inner[i] + Vector2(ARCH_LAP, -ARCH_LAP if i == 0 else 0.0)
		var high: Vector2 = inner[i + 1] + Vector2(ARCH_LAP, ARCH_LAP if i + 2 == inner.size() else 0.0)
		_quad(tris, [Vector3(-low.x, low.y, z), Vector3(low.x, low.y, z), Vector3(high.x, high.y, z), Vector3(-high.x, high.y, z)], false)
	_sheet(tris, "glow", pos, yaw_deg, mat, false)


## One side of an arch_wall: a rectangle as large as the kit wall, less the opening `hole`.
func _arch_face(tris: PackedVector3Array, hole: PackedVector2Array, z: float, front: bool) -> void:
	for i: int in range(hole.size() - 1):
		var a: Vector2 = hole[i]
		var c: Vector2 = hole[i + 1]
		_quad(tris, [Vector3(-ARCH_HALF, a.y, z), Vector3(-a.x, a.y, z), Vector3(-c.x, c.y, z), Vector3(-ARCH_HALF, c.y, z)], not front)
		_quad(tris, [Vector3(a.x, a.y, z), Vector3(ARCH_HALF, a.y, z), Vector3(ARCH_HALF, c.y, z), Vector3(c.x, c.y, z)], not front)
	for band: Vector2 in [Vector2(0.0, hole[0].y), Vector2(hole[-1].y, ARCH_TOP)]:
		_quad(tris, [Vector3(-ARCH_HALF, band.x, z), Vector3(ARCH_HALF, band.x, z), Vector3(ARCH_HALF, band.y, z), Vector3(-ARCH_HALF, band.y, z)], not front)


## Two triangles; the corners run counter-clockwise as seen from the front, or clockwise with `turned`.
static func _quad(tris: PackedVector3Array, corners: Array[Vector3], turned: bool) -> void:
	for k: int in ([0, 1, 2, 0, 2, 3] if turned else [0, 2, 1, 0, 3, 2]):
		var corner: Vector3 = corners[k]
		tris.append(corner)


## A mesh of loose triangles (clockwise from the front) with flat normals, its UV 0 to 1 over its outline.
func _sheet(tris: PackedVector3Array, label: String, pos: Vector3, yaw_deg: float, mat: Material, shadow: bool) -> MeshInstance3D:
	var box: AABB = AABB(tris[0], Vector3.ZERO) if not tris.is_empty() else AABB()
	for p: Vector3 in tris:
		box = box.expand(p)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for p: Vector3 in tris:
		tool.set_uv(Vector2((p.x - box.position.x) / maxf(box.size.x, 0.001), (box.end.y - p.y) / maxf(box.size.y, 0.001)))
		tool.add_vertex(p)
	tool.generate_normals()
	tool.generate_tangents()
	tool.index()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(node, label, pos, yaw_deg, 1.0)
	return node


## A ready mesh with one shared material, merged by the bake like any other piece.
func sheet(mesh: ArrayMesh, label: String, pos: Vector3, yaw_deg: float, mat_name: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(mat_name)
	_place(node, label, pos, yaw_deg, 1.0)
	return node


## The iron lantern of the inn and the gate, by the inn builder's own function: its glass centred on `pos`, its chain up to the height
## `hang_to`. It takes three numbers, as the kit's candle lantern with its two panes does: the names of the lamps after it stay.
func iron_lantern(pos: Vector3, hang_to: float, yaw_deg: float, scl: float = 1.0) -> void:
	var inn: BuildInn = BuildInn.new()
	var parts: Dictionary[StringName, ArrayMesh] = inn.iron_lantern_parts((hang_to - pos.y) / scl)
	inn.free()
	var iron: MeshInstance3D = MeshInstance3D.new()
	iron.mesh = parts[&"LanternIron"]
	iron.set_meta(BakeBuildings.LANTERN_META, true)
	_place(iron, "iron_lantern", pos, yaw_deg, scl)
	var glass: MeshInstance3D = MeshInstance3D.new()
	glass.mesh = parts[&"LanternGlass"]
	glass.material_override = material(BUILDING_MATERIAL_DIR + "iron_lantern_glow.tres")
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(glass, "glow", pos, yaw_deg, scl)
	_count += 1


## A lamp (group `lamp`: LampRegistry gives the nearest ones their shadows) that burns from dusk to dawn: the bake adds
## the place's NightLights, which puts every lamp below it on the shared curve. `day_floor` keeps a share by day.
func lamp(pos: Vector3, color: Color, energy: float, light_range: float, label: String = "lamp",
		day_floor: float = 0.0) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	if day_floor > 0.0:
		light.set_meta(&"day_floor", day_floor)
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.name = _next_name(label)
	light.position = pos
	root.add_child(light)
	light.owner = root
	light.add_to_group(&"lamp", true)
	return light


## A hinged door, closed. `rounded` for the arched frame. Hinge at `pos`, panel runs along local +X.
func door(door_id: StringName, pos: Vector3, yaw_deg: float, rounded: bool, locked: bool = true) -> Node3D:
	return hang(DOOR_ROUND if rounded else DOOR_FLAT, door_id, pos, yaw_deg, locked)


## A door of its own make: any scene that is a Door.
func hang(path: String, door_id: StringName, pos: Vector3, yaw_deg: float, locked: bool) -> Node3D:
	var packed: PackedScene = load(path) as PackedScene
	var node: Node3D = packed.instantiate() as Node3D
	_place(node, String(door_id), pos, yaw_deg, 1.0)
	node.set(&"door_id", door_id)
	node.set(&"locked", locked)
	return node


## MOOD-16: the space inside the walls (`box` round `centre`), for the inside colours (InsideColours). It takes no number
## from the other nodes' names: they stay as they were.
func inside(centre: Vector3, box: Vector3) -> void:
	var volume: InsideVolume = InsideVolume.new()
	volume.size = box
	volume.position = centre
	var have: int = root.find_children("InsideVolume*", "", false, false).size()
	volume.name = "InsideVolume" if have == 0 else "InsideVolume%d" % (have + 1)
	root.add_child(volume)
	volume.owner = root


## The baked bounced light of this building's room (RoomBounce; content/light/bounce_<name>.tres, made by tools/forge/rooms).
func bounce(name: String) -> void:
	var path: String = "res://content/light/bounce_%s.tres" % name
	if not ResourceLoader.exists(path):
		push_warning("VillageBuilder: %s has no baked bounce yet (tools/forge/rooms)" % name)      # it is baked from the finished building
		return
	var room: RoomBounce = RoomBounce.new()
	room.def = load(path) as RoomBounceDef
	room.name = "RoomBounce"
	root.add_child(room)
	room.owner = root


## Plain grouping node (a named empty), for tidiness of the source scene.
func group(label: String) -> Node3D:
	var node: Node3D = Node3D.new()
	_place(node, label, Vector3.ZERO, 0.0, 1.0)
	return node


func save(path: String) -> bool:
	var packed: PackedScene = PackedScene.new()
	var err: int = packed.pack(root)
	if err != OK:
		push_error("VillageBuilder: pack failed for %s (%d)" % [path, err])
		return false
	err = ResourceSaver.save(packed, path)
	if err != OK:
		push_error("VillageBuilder: save failed for %s (%d)" % [path, err])
		return false
	return true
