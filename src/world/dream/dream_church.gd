class_name DreamChurch
extends Node3D
## The Dream's church (game-design.md 3; art-direction.md 7): it hangs upside down over the water. Its paved floor
## is overhead, the columns stand on that floor head down, and the arches plunge into the water, where the mirror
## closes them. Set up from the forged kit (tools/forge/forge_dream_church.py, content_src/models/dream_church.json),
## whose pieces are modelled at the height they hang at: `layout` only turns them and moves them along the floor.
##
## Every kind of piece is one MultiMesh per third of the nave, so that what is behind the player is not drawn; the
## capitals, the richest carving, go row by row and have a lighter twin further off. `build_collision` gives the
## walkable part its solids.

const PIECE: String = "res://assets/forged/props/dream_%s.glb"
const SEED: int = 1564

## Rows of columns, from behind where the player enters to the end wall; a bay lies between two rows.
const ROWS: int = 9
const FIRST_ROW_Z: float = 7.5
const BAY_M: float = 6.5
const COLUMN_X: float = 8.2
const PIER_X: float = 13.0
const FLOOR_Y: float = 17.0
const END_WALL_Z: float = -47.5
## How far to the side a walker gets, into the aisles.
const WALK_X: float = 11.5
const BODY_M: float = 2.2                                        # solids that hang reach up to here over the water
const PEW_X: float = 2.6

## What stands between the piers, by bay: w a window, b a broken one, . nothing (the village shows).
const WINDOWS_LEFT: String = "ww.b..w."
const WINDOWS_RIGHT: String = ".b.w..bw"
## The arches that broke, and the aisle bays that kept their vault, by bay.
const ARCHES_LEFT: String = "aaababaa"
const ARCHES_RIGHT: String = "aaaababa"
const VAULTS_LEFT: String = "..v.v.v."
const VAULTS_RIGHT: String = "..v..v.v"

## The floor overhead, seen on a plan with -Z (the altar) down the page: # paving, G a grave's slab, * loose stones,
## . nothing. The moon comes in through the holes. A stone beside a hole may have broken off toward it.
const FLOOR_CELL_M: float = 3.25
const FLOOR_FIRST: Vector2 = Vector2(-11.375, 5.875)             # x and z of the first cell's middle
const FLOOR_PLAN: Array[String] = [
	"########",
	"########",
	"#G######",
	"*#####G#",
	".###G###",
	"######*#",
	"####.*#*",
	"###G.##.",
	"##*.##*#",
	"*####G##",
	"###*.###",
	"##*..*#*",
	"#*####*#",
	"#G####*#",
	"####*##.",
	"*###.*##",
	"########",
]
const EDGE_SHARE: float = 0.75

## Rows of pews on the water, left and right of the way down the nave; one on the right has tipped over and is going down.
const PEWS_LEFT: Array[float] = [-2.0, -5.0, -8.0]
const PEWS_RIGHT: Array[float] = [-2.0, -5.0, -8.0, -11.0]
const SUNK_PEW: Vector3 = Vector3(2.75, 0.0, -14.0)
## The congregation's rows, still standing on the floor overhead (wherever that floor held).
const HUNG_PEW_ROWS: Array[float] = [1.4, -0.4, -2.2, -4.0, -5.8, -7.6, -9.4, -17.6, -19.4, -21.2, -23.0, -24.8]
## Pews that have let go of the floor and not yet come down: where, and how they are turned (radians).
const LOOSE_PEWS: Array[Vector3] = [Vector3(-2.4, 12.6, -13.2), Vector3(3.9, 10.9, -18.6), Vector3(-4.1, 13.7, -21.5), Vector3(0.8, 14.0, -8.0)]
const LOOSE_TURNS: Array[Vector3] = [Vector3(0.45, 0.5, 0.35), Vector3(-0.3, -0.9, -0.55), Vector3(0.2, 1.3, 0.25), Vector3(-0.15, 0.25, -0.3)]

## Pieces with a lighter twin (`<id>_far`), drawn instead beyond this distance.
const FAR: Dictionary[StringName, float] = {&"capital": 15.0}
const FAR_SOFT_M: float = 0.6

## Meshes of the kit by piece, kept between Dreams.
static var _meshes: Dictionary[StringName, Mesh] = {}


class Piece extends RefCounted:
	var id: StringName
	var at: Transform3D

	func _init(p_id: StringName, p_at: Transform3D) -> void:
		id = p_id
		at = p_at


func build() -> void:
	name = "Church"
	var groups: Dictionary[StringName, Dictionary] = {}
	for piece: Piece in layout():
		var zone: int = zone_of(piece.at.origin.z)
		if FAR.has(piece.id):
			zone = roundi((FIRST_ROW_Z - piece.at.origin.z) / BAY_M)
		if not groups.has(piece.id):
			groups[piece.id] = {}
		if not groups[piece.id].has(zone):
			groups[piece.id][zone] = [] as Array[Transform3D]
		var list: Array[Transform3D] = groups[piece.id][zone]
		list.append(piece.at)
	for id: StringName in groups:
		for zone: int in groups[id]:
			var list: Array[Transform3D] = groups[id][zone]
			var node: MultiMeshInstance3D = _add(id, zone, list)
			if FAR.has(id):
				node.visibility_range_end = FAR[id]
				node.visibility_range_end_margin = FAR_SOFT_M
				var far: MultiMeshInstance3D = _add(StringName("%s_far" % id), zone, list)
				far.visibility_range_begin = FAR[id]
				far.visibility_range_begin_margin = FAR_SOFT_M
	add_child(_font_water())


## The third of the nave a piece at `z` is drawn with.
static func zone_of(z: float) -> int:
	return clampi(floori((FIRST_ROW_Z - z) / (BAY_M * 3.0)), 0, 2)


static func mesh(id: StringName) -> Mesh:
	if not _meshes.has(id):
		var scene: Node = (load(PIECE % id) as PackedScene).instantiate()
		var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		_meshes[id] = (found[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[id]


func _add(id: StringName, zone: int, list: Array[Transform3D]) -> MultiMeshInstance3D:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh(id)
	many.instance_count = list.size()
	for i: int in range(list.size()):
		many.set_instance_transform(i, list[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "%s_%d" % [id, zone]
	node.multimesh = many
	node.layers = DreamWorld.RENDER_LAYER
	# the stone darkens toward the water, wherever the Dream has been put
	node.set_instance_shader_parameter(&"ground_y", DreamWorld.DEPTH_M)
	add_child(node)
	return node


# --- where everything hangs -------------------------------------------------------------------------------

static func row_z(row: int) -> float:
	return FIRST_ROW_Z - BAY_M * float(row)


static func bay_z(bay: int) -> float:
	return row_z(bay) - BAY_M * 0.5


## Every piece of the church, the furniture included, in the Dream's own metres.
static func layout() -> Array[Piece]:
	var out: Array[Piece] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	for side: float in [-1.0, 1.0]:
		_side(out, side, rng)
	_end(out)
	_floor(out, rng)
	_pews(out, rng)
	out.append(Piece.new(&"altar", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, DreamWorld.TOWER_Z))))
	out.append(Piece.new(&"font", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, DreamWorld.FONT_Z))))
	return out


static func _turned(yaw: float, x: float, z: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.0, z))


## One arcade with its aisle and the outer wall. The kit is made for the right side; the left has it turned round.
static func _side(out: Array[Piece], side: float, rng: RandomNumberGenerator) -> void:
	var round_yaw: float = 0.0 if side > 0.0 else PI
	var windows: String = WINDOWS_RIGHT if side > 0.0 else WINDOWS_LEFT
	var arches: String = ARCHES_RIGHT if side > 0.0 else ARCHES_LEFT
	var vaults: String = VAULTS_RIGHT if side > 0.0 else VAULTS_LEFT
	for row: int in range(ROWS):
		var z: float = row_z(row)
		# no two of a kind show the same face, and none hangs quite straight
		var lean: Basis = Basis(Vector3.RIGHT, rng.randf_range(-0.005, 0.005)) * Basis(Vector3.BACK, rng.randf_range(-0.005, 0.005))
		var column: Basis = lean * Basis(Vector3.UP, PI * 0.5 * float(rng.randi_range(0, 3)))
		# it leans from the floor it stands on, so its foot stays there
		var foot: Vector3 = Vector3(side * COLUMN_X, FLOOR_Y, z)
		out.append(Piece.new(&"column", Transform3D(column, foot - column * Vector3(0.0, FLOOR_Y, 0.0))))
		out.append(Piece.new(&"capital", _turned(PI * 0.5 * float(rng.randi_range(0, 3)), side * COLUMN_X, z)))
		out.append(Piece.new(&"pier", _turned(round_yaw, side * PIER_X, z)))
	for bay: int in range(ROWS - 1):
		var z: float = bay_z(bay)
		var arch: StringName = &"arch_broken" if arches[bay] == "b" else &"arch"
		out.append(Piece.new(arch, _turned(PI * float(rng.randi_range(0, 1)), side * COLUMN_X, z)))
		var window: String = windows[bay]
		if window != ".":
			out.append(Piece.new(&"window" if window == "w" else &"window_broken", _turned(round_yaw, side * PIER_X, z)))
		out.append(Piece.new(&"wall_broken" if window == "." else &"wall", _turned(round_yaw, side * PIER_X, z)))
		_vault(out, side, bay, vaults[bay] == "v", rng)


## The cross ribs of an aisle bay with the boss they meet at, low over the water, or only the stumps on the capitals.
static func _vault(out: Array[Piece], side: float, bay: int, whole: bool, rng: RandomNumberGenerator) -> void:
	var middle: Vector3 = boss_at(side, bay)
	for corner: Vector3 in vault_corners(side, bay):
		var way: Vector3 = middle - corner
		var yaw: float = atan2(-way.z, way.x)
		if whole:
			out.append(Piece.new(&"rib", _turned(yaw, corner.x, corner.z)))
		elif absf(corner.x) < PIER_X:                      # the piers have stumps of their own
			out.append(Piece.new(&"rib_broken", _turned(yaw, corner.x, corner.z)))
	if whole:
		out.append(Piece.new(&"boss", _turned(rng.randf_range(0.0, TAU), middle.x, middle.z)))


static func boss_at(side: float, bay: int) -> Vector3:
	return Vector3(side * (COLUMN_X + PIER_X) * 0.5, 0.0, bay_z(bay))


static func vault_corners(side: float, bay: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x: float in [COLUMN_X, PIER_X]:
		for row: int in [bay, bay + 1]:
			out.append(Vector3(side * x, 0.0, row_z(row)))
	return out


## The far end: the wall with its rose, and before it the spire, point down over the altar.
static func _end(out: Array[Piece]) -> void:
	out.append(Piece.new(&"end_wall", _turned(0.0, 0.0, END_WALL_Z)))
	out.append(Piece.new(&"rose", _turned(0.0, 0.0, END_WALL_Z)))
	out.append(Piece.new(&"spire", _turned(0.0, 0.0, DreamWorld.TOWER_Z)))


## What is overhead at a cell of FLOOR_PLAN: outside the plan the floor goes on.
static func floor_at(column: int, row: int) -> String:
	if row < 0 or row >= FLOOR_PLAN.size() or column < 0 or column >= FLOOR_PLAN[row].length():
		return "#"
	return FLOOR_PLAN[row][column]


static func floor_holds(column: int, row: int) -> bool:
	var what: String = floor_at(column, row)
	return what == "#" or what == "G"


static func floor_cell(at: Vector3) -> Vector2i:
	return Vector2i(roundi((at.x - FLOOR_FIRST.x) / FLOOR_CELL_M), roundi((FLOOR_FIRST.y - at.z) / FLOOR_CELL_M))


static func _floor(out: Array[Piece], rng: RandomNumberGenerator) -> void:
	# the edge piece broke off toward +X; a quarter turn about Y takes that side to -Z, +Z ...
	var ways: Dictionary[Vector2i, float] = {Vector2i(1, 0): 0.0, Vector2i(0, 1): PI * 0.5, Vector2i(-1, 0): PI, Vector2i(0, -1): -PI * 0.5}
	for row: int in range(FLOOR_PLAN.size()):
		for column: int in range(FLOOR_PLAN[row].length()):
			var x: float = FLOOR_FIRST.x + FLOOR_CELL_M * float(column)
			var z: float = FLOOR_FIRST.y - FLOOR_CELL_M * float(row)
			var what: String = floor_at(column, row)
			var yaw: float = PI * 0.5 * float(rng.randi_range(0, 3))
			var crumbles: bool = rng.randf() < EDGE_SHARE
			if what == ".":
				continue
			if what == "*":
				out.append(Piece.new(&"paving_loose", _turned(yaw, x, z)))
				continue
			if what == "G":
				out.append(Piece.new(&"paving_b", _turned(PI if yaw > 2.0 else 0.0, x, z)))
				continue
			var id: StringName = &"paving_a"
			for way: Vector2i in ways:
				if crumbles and not floor_holds(column + way.x, row + way.y):
					id = &"paving_edge"
					yaw = ways[way]
			out.append(Piece.new(id, _turned(yaw, x, z)))


static func _pews(out: Array[Piece], rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in PEWS_LEFT if side < 0.0 else PEWS_RIGHT:
			var at: Vector3 = Vector3(side * PEW_X + rng.randf_range(-0.05, 0.05), rng.randf_range(-0.03, 0.0), z + rng.randf_range(-0.04, 0.04))
			out.append(Piece.new(&"pew", Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(-0.035, 0.035), rng.randf_range(-0.012, 0.012))), at)))
	out.append(Piece.new(&"pew_sunk", Transform3D(Basis.IDENTITY, SUNK_PEW)))
	var over: Basis = Basis(Vector3.BACK, PI)              # head down, still facing the altar
	for z: float in HUNG_PEW_ROWS:
		for side: float in [-1.0, 1.0]:
			var slack: bool = rng.randf() < 0.16
			var tilt: Vector3 = Vector3(rng.randf_range(-0.02, 0.02), rng.randf_range(-0.05, 0.05), rng.randf_range(-0.01, 0.01))
			var near: Vector2i = floor_cell(Vector3(side * (PEW_X - 1.0), 0.0, z))
			var far: Vector2i = floor_cell(Vector3(side * (PEW_X + 1.0), 0.0, z))
			var missing: bool = rng.randf() < 0.12
			if missing or not floor_holds(near.x, near.y) or not floor_holds(far.x, far.y):
				continue
			var drop: float = 0.0
			if slack:                                      # held by one end
				tilt.z = 0.24 * side
				drop = 0.3
			out.append(Piece.new(&"pew_far", Transform3D(Basis.from_euler(tilt) * over, Vector3(side * PEW_X, FLOOR_Y - drop, z))))
	for i: int in range(LOOSE_PEWS.size()):
		out.append(Piece.new(&"pew_far", Transform3D(Basis.from_euler(LOOSE_TURNS[i]) * over, LOOSE_PEWS[i])))


## The still black water in the font, level with the third course of its bowl.
static func _font_water() -> MeshInstance3D:
	var pool: PlaneMesh = PlaneMesh.new()
	pool.size = Vector2(0.80, 0.80)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.006, 0.008, 0.009)
	mat.roughness = 0.03
	mat.metallic_specular = 0.6
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "FontWater"
	node.mesh = pool
	node.material_override = mat
	node.layers = DreamWorld.RENDER_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(0.0, 1.66, DreamWorld.FONT_Z)
	return node


# --- what a walker meets ----------------------------------------------------------------------------------

## The church's solids on `body`: the walls in the aisles, the arches' feet and the web between them under each
## column, the low vaults, the altar, the font and the pews.
static func build_collision(body: StaticBody3D) -> void:
	for side: float in [-1.0, 1.0]:
		_box(body, Vector3(side * (WALK_X + 0.5), 5.0, -20.0), Vector3(1.0, 12.0, 70.0))
		for row: int in range(ROWS):
			# where two arches part under a column there is a gap as high as a child
			_box(body, Vector3(side * COLUMN_X, 2.3, row_z(row)), Vector3(0.96, 2.6, 1.2))
		var vaults: String = VAULTS_RIGHT if side > 0.0 else VAULTS_LEFT
		for bay: int in range(ROWS - 1):
			for way: float in [-1.0, 1.0]:
				_arch_foot(body, Vector3(side * COLUMN_X, 0.0, bay_z(bay)), way)
			if vaults[bay] == "v":
				_low_vault(body, side, bay)
	_box(body, Vector3(0.0, 0.06, DreamWorld.TOWER_Z), Vector3(3.6, 0.2, 1.9))
	_box(body, Vector3(0.0, 0.6, DreamWorld.TOWER_Z), Vector3(2.6, 0.95, 1.0))
	var font: CylinderShape3D = CylinderShape3D.new()
	font.radius = 0.76
	font.height = 1.9
	_shape(body, font, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.85, DreamWorld.FONT_Z)))
	for z: float in PEWS_LEFT:
		_box(body, Vector3(-PEW_X, 0.45, z), Vector3(2.3, 1.0, 0.6))
	for z: float in PEWS_RIGHT:
		_box(body, Vector3(PEW_X, 0.45, z), Vector3(2.3, 1.0, 0.6))
	_box(body, SUNK_PEW + Vector3(0.1, 0.35, 0.0), Vector3(2.4, 1.0, 0.7), -0.19)


## One side of an arch where it goes down into the water: leaning in toward the middle of the bay, `way` along Z.
static func _arch_foot(body: StaticBody3D, middle: Vector3, way: float) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	for x: float in [-0.47, 0.47]:
		for p: Vector2 in [Vector2(0.98, -0.1), Vector2(2.26, -0.1), Vector2(2.95, 1.6), Vector2(2.95, BODY_M), Vector2(2.14, BODY_M)]:
			points.append(Vector3(x, p.y, p.x * way))
	_hull(body, points, Transform3D(Basis.IDENTITY, middle))


static func _low_vault(body: StaticBody3D, side: float, bay: int) -> void:
	var middle: Vector3 = boss_at(side, bay)
	for corner: Vector3 in vault_corners(side, bay):
		var length: float = middle.distance_to(corner)
		var points: PackedVector3Array = PackedVector3Array()
		for z: float in [-0.13, 0.13]:
			for p: Vector2 in [Vector2(0.45, BODY_M), Vector2(0.95, BODY_M), Vector2(length, 0.9), Vector2(length, 0.0), Vector2(1.6, 0.0)]:
				points.append(Vector3(p.x, p.y, z))
		var way: Vector3 = middle - corner
		_hull(body, points, _turned(atan2(-way.z, way.x), corner.x, corner.z))
	var boss: CylinderShape3D = CylinderShape3D.new()
	boss.radius = 0.42
	boss.height = 1.0
	_shape(body, boss, Transform3D(Basis.IDENTITY, middle + Vector3(0.0, 0.5, 0.0)))


static func _box(body: StaticBody3D, at: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	_shape(body, box, Transform3D(Basis(Vector3.UP, yaw), at))


static func _hull(body: StaticBody3D, points: PackedVector3Array, at: Transform3D) -> void:
	var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	hull.points = points
	_shape(body, hull, at)


static func _shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)
