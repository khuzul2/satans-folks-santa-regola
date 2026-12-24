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


## A convex collider without a mesh.
func hull(points: PackedVector3Array, pos: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_place(body, "hull", pos, 0.0, 1.0)
	_solid(body, points)
	return body


## A model without a scene of its own, with one plain box as its collider (`size` in metres, standing on the ground; zero = not solid).
## With `before` the box starts at the model's back and stands wholly in front of it, for a piece that leans on a wall.
func model(path: String, pos: Vector3, yaw_deg: float, size: Vector3 = Vector3.ZERO, scl: float = 1.0, before: bool = false) -> Node3D:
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
				points.append(Vector3(x, y, z + (0.5 if before else 0.0)) * size)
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
	var packed: PackedScene = load(DOOR_ROUND if rounded else DOOR_FLAT) as PackedScene
	var node: Node3D = packed.instantiate() as Node3D
	_place(node, String(door_id), pos, yaw_deg, 1.0)
	node.set(&"door_id", door_id)
	node.set(&"locked", locked)
	return node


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
