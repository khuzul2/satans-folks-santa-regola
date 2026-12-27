class_name FarForest
extends Node3D
## The far canopy: camera-facing pine cards of the tree atlas on the valley walls and hills beyond the near vegetation,
## and on the nearest backdrop ridges beyond the slice, so that the slopes read as forest to the horizon. One
## MultiMesh per cell, a single draw call each and no shadows. Positions come from a hash grid and a noise mask over
## the ground at load (deterministic; nothing is baked, a reshaped terrain just works). Numbers: far_land_tuning.tres.
## Delivered in scenes/world/poi/poi_far_forest.tscn, next to FarTerrain (PlaceLoader puts its origin on the ground at (0, 0)).

## World rectangles that have terrain (the slice); outside them the ground is the backdrop ring.
const RECTS: Array[Rect2] = [Rect2(-128.0, -128.0, 384.0, 448.0), Rect2(-64.0, 320.0, 128.0, 192.0)]
const CARD_GLB: String = "res://assets/forged/nature/pine-2_bb.glb"
const CARD_REACH: float = 4.0            # a turned card may reach this far outside its cell's box
const CARD_HALF_BASE: float = 0.66       # the triangle's corners, as shares of the pine quad's width and height
const CARD_FOOT: float = 0.08
const CARD_APEX: float = 0.72
const NORMAL_PROBE_M: float = 4.0
const SINK: float = 0.3                  # the trunk foot stands this far in the ground
const SALT: int = 7919
const SECOND_TREE: int = 100003          # hash offset of a cell's second tree
const NOISE_SEED: int = 20261218
const BUDGET_INSTANCES: int = 40000      # test limit: all far trees (slice and ring)
const BUDGET_TRIANGLES: int = 60000      # test limit: their triangles if every cell were on screen

var instance_total: int = 0
var multimesh_total: int = 0
var _built: bool = false


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	var field: HeightField = HeightField.shared()
	if field == null:
		return
	var tuning: FarLandTuning = load(FarHaze.TUNING_PATH) as FarLandTuning
	var card: Mesh = card_mesh()
	var origin: Vector3 = global_position if is_inside_tree() else position
	_add_cells("Far", slice_cells(field, tuning), card, FarHaze.tree_material(true), tuning.slice_cell, origin, tuning)
	_add_cells("Ridge", ring_cells(BackdropGround.load_near(), tuning), card, FarHaze.tree_material(false), 0.0, origin, tuning)
	_add_cells("South", south_cells(field, tuning), card, FarHaze.south_tree_material(), 0.0, origin, tuning)


## One triangle cut from the near forest's pine billboard (the quad in the XY plane): a pine fits inside it, at half a
## quad's triangles and under half its overdraw. The shader turns it to the camera.
static func card_mesh() -> Mesh:
	var root: Node = (load(CARD_GLB) as PackedScene).instantiate()
	var found: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	var source: Array = (found[0] as MeshInstance3D).mesh.surface_get_arrays(0)
	root.free()
	var verts: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
	var low: Vector2 = Vector2(INF, INF)        # the quad's lower left corner, metres
	var high: Vector2 = Vector2(-INF, -INF)
	var uv_low: Vector2 = Vector2(INF, INF)     # its texture rectangle (v grows downwards)
	var uv_high: Vector2 = Vector2(-INF, -INF)
	for i: int in range(verts.size()):
		if absf(verts[i].z) > 1.0:
			continue                            # the crossing quad
		low = low.min(Vector2(verts[i].x, verts[i].y))
		high = high.max(Vector2(verts[i].x, verts[i].y))
		uv_low = uv_low.min(uvs[i])
		uv_high = uv_high.max(uvs[i])
	var out_verts: PackedVector3Array = PackedVector3Array()
	var out_uvs: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2(-CARD_HALF_BASE, CARD_FOOT), Vector2(CARD_HALF_BASE, CARD_FOOT), Vector2(0.0, CARD_APEX)]:
		var share: float = corner.x + 0.5       # across the quad, 0..1 (the base reaches a little outside it)
		out_verts.append(Vector3(lerpf(low.x, high.x, share), lerpf(low.y, high.y, corner.y), 0.0))
		out_uvs.append(Vector2(lerpf(uv_low.x, uv_high.x, share), lerpf(uv_high.y, uv_low.y, corner.y)))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Trees on the terrain of the slice: cell -> Array[Transform3D] in world space.
static func slice_cells(field: HeightField, t: FarLandTuning) -> Dictionary:
	var noise: FastNoiseLite = _noise()
	var cells: Dictionary = {}
	for rect: Rect2 in RECTS:
		_merge(cells, _by_columns(floori(rect.position.x / t.slice_step), ceili(rect.end.x / t.slice_step),
				_slice_column.bind(rect, field, t, noise)))
	return cells


static func _slice_column(gx: int, rect: Rect2, field: HeightField, t: FarLandTuning, noise: FastNoiseLite) -> Dictionary:
	var cells: Dictionary = {}
	for gz: int in range(floori(rect.position.y / t.slice_step), ceili(rect.end.y / t.slice_step)):
		var at: Vector2 = Vector2(float(gx) + _hash01(gx, gz, 1), float(gz) + _hash01(gx, gz, 2)) * t.slice_step
		if not rect.has_point(at) or not _free_ground(at, t):
			continue
		if _hash01(gx, gz, 3) > _density(noise, at, t):
			continue
		_add_tree(cells, t.slice_cell, gx, gz, at, field.height_at(at.x, at.y))
		if _hash01(gx, gz, 9) >= 1.0 / _normal_y(field, at) - t.steep_fill_from:
			continue
		var more: Vector2 = Vector2(float(gx) + _hash01(gx, gz, 10), float(gz) + _hash01(gx, gz, 11)) * t.slice_step
		if rect.has_point(more) and _free_ground(more, t):
			_add_tree(cells, t.slice_cell, gx + SECOND_TREE, gz, more, field.height_at(more.x, more.y))
	return cells


## Trees on the nearest backdrop ridges, within ring_reach of the slice: same noise, so the forest runs on over the
## terrain's edge; bounded by slope and by a ragged tree line.
static func ring_cells(ground: BackdropGround, t: FarLandTuning) -> Dictionary:
	var noise: FastNoiseLite = _noise()
	var ragged: FastNoiseLite = _noise()
	ragged.seed = NOISE_SEED + 1
	ragged.frequency = 0.02
	var area: Rect2 = RECTS[0].merge(RECTS[1]).grow(t.ring_reach)
	return _by_columns(floori(area.position.x / t.ring_step), ceili(area.end.x / t.ring_step),
			_ring_column.bind(area, ground, t, noise, ragged))


static func _ring_column(gx: int, area: Rect2, ground: BackdropGround, t: FarLandTuning, noise: FastNoiseLite,
		ragged: FastNoiseLite) -> Dictionary:
	var cells: Dictionary = {}
	var min_y: float = cos(deg_to_rad(t.min_slope_deg))
	var max_y: float = cos(deg_to_rad(t.max_slope_deg))
	for gz: int in range(floori(area.position.y / t.ring_step), ceili(area.end.y / t.ring_step)):
		var at: Vector2 = Vector2(float(gx) + _hash01(gx, gz, 7), float(gz) + _hash01(gx, gz, 8)) * t.ring_step
		var out_m: float = slice_distance(at)
		if out_m <= 0.0 or out_m > t.ring_reach or not _free_ground(at, t):
			continue
		if _hash01(gx, gz, 3) > _density(noise, at, t):
			continue
		var hit: Vector2 = ground.sample(at.x, at.y)   # height, normal.y
		if is_nan(hit.x) or hit.y > min_y or hit.y < max_y:
			continue
		if hit.x > t.tree_line + t.tree_line_jitter * ragged.get_noise_2d(at.x, at.y):
			continue
		_add_tree(cells, t.ring_cell, gx, gz, at, hit.x)
		# A steep face shows more surface than its grid cell covers: fill it with a second tree.
		if _hash01(gx, gz, 9) >= 1.0 / hit.y - t.steep_fill_from:
			continue
		var more: Vector2 = Vector2(float(gx) + _hash01(gx, gz, 10), float(gz) + _hash01(gx, gz, 11)) * t.ring_step
		var there: Vector2 = ground.sample(more.x, more.y)
		var more_m: float = slice_distance(more)
		if more_m > 0.0 and more_m <= t.ring_reach and _free_ground(more, t) and not is_nan(there.x) and there.y >= max_y \
				and there.x <= t.tree_line + t.tree_line_jitter * ragged.get_noise_2d(more.x, more.y):
			_add_tree(cells, t.ring_cell, gx + SECOND_TREE, gz, more, there.x)
	return cells


## Trees that close the south end behind the arrival (P3-86): across the floor beyond the road's end and up both walls
## of the last stretch of the valley. Seen from the arrival road, where they are too near for the slice's far trees.
static func south_cells(field: HeightField, t: FarLandTuning) -> Dictionary:
	var cells: Dictionary = {}
	var rect: Rect2 = RECTS[1]
	for gx: int in range(floori(rect.position.x / t.south_step), ceili(rect.end.x / t.south_step)):
		for gz: int in range(floori(t.south_walls_from_z / t.south_step), ceili(rect.end.y / t.south_step)):
			var at: Vector2 = Vector2(float(gx) + _hash01(gx, gz, 12), float(gz) + _hash01(gx, gz, 13)) * t.south_step
			var ragged: float = (_hash01(gx, gz, 14) - 0.5) * 2.0 * t.south_ragged_m
			if not rect.has_point(at) or at.y < t.south_walls_from_z:
				continue
			if at.y < t.south_from_z + ragged and absf(at.x) < t.south_walls_x + ragged:
				continue
			_add_tree(cells, t.slice_cell, gx, gz, at, field.height_at(at.x, at.y))
	return cells


## Runs `column` (gx -> cells) for every gx in [first, last) on the worker threads and joins the results in gx order,
## so the placement is the same as on one thread. Returns when all are done: nothing appears late.
static func _by_columns(first: int, last: int, column: Callable) -> Dictionary:
	NardisFall.outline()                      # read here: the columns ask for it, and the first to ask fills it
	var parts: Array[Dictionary] = []
	parts.resize(last - first)
	var group: int = WorkerThreadPool.add_group_task(func(i: int) -> void: parts[i] = column.call(first + i), last - first)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var cells: Dictionary = {}
	for part: Dictionary in parts:
		_merge(cells, part)
	return cells


static func _merge(cells: Dictionary, more: Dictionary) -> void:
	for key: Vector2i in more:
		if not cells.has(key):
			cells[key] = []
		var list: Array = cells[key]
		var added: Array = more[key]
		list.append_array(added)


## normal.y of the terrain at a point (1 = flat).
static func _normal_y(field: HeightField, at: Vector2) -> float:
	var dx: float = field.height_at(at.x + NORMAL_PROBE_M, at.y) - field.height_at(at.x - NORMAL_PROBE_M, at.y)
	var dz: float = field.height_at(at.x, at.y + NORMAL_PROBE_M) - field.height_at(at.x, at.y - NORMAL_PROBE_M)
	return Vector3(-dx, 2.0 * NORMAL_PROBE_M, -dz).normalized().y


## Distance outside the slice rectangles (0 on them).
static func slice_distance(at: Vector2) -> float:
	var best: float = INF
	for rect: Rect2 in RECTS:
		var d: Vector2 = (at - rect.get_center()).abs() - rect.size * 0.5
		best = minf(best, d.max(Vector2.ZERO).length())
	return best


static func _free_ground(at: Vector2, t: FarLandTuning) -> bool:
	if Geometry2D.is_point_in_polygon(at, NardisFall.outline()):    # the Nardis cliff and the sight of its fall
		return false
	if at.length() < t.village_radius or t.village_rect.has_point(at):
		return false
	return absf(at.x) >= t.road_clear or at.y <= t.road_clear_from_z or at.y >= t.road_clear_to_z


static func _noise() -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.seed = NOISE_SEED
	noise.frequency = 0.012
	return noise


## Clearings from the noise mask, thinning towards the village.
static func _density(noise: FastNoiseLite, at: Vector2, t: FarLandTuning) -> float:
	var mask: float = (noise.get_noise_2d(at.x, at.y) + 1.0) * 0.5
	return 1.1 * smoothstep(0.18, 0.5, mask) * smoothstep(t.village_radius, t.village_radius + t.village_ramp, at.length())


static func _add_tree(cells: Dictionary, cell: float, gx: int, gz: int, at: Vector2, y: float) -> void:
	var scl: float = 0.55 + 0.6 * _hash01(gx, gz, 4)
	var basis: Basis = Basis(Vector3.UP, _hash01(gx, gz, 5) * TAU) \
			* Basis.from_scale(Vector3(scl, scl * (0.85 + 0.35 * _hash01(gx, gz, 6)), scl))
	var key: Vector2i = Vector2i(floori(at.x / cell), floori(at.y / cell))
	if not cells.has(key):
		cells[key] = []
	var list: Array = cells[key]
	list.append(Transform3D(basis, Vector3(at.x, y - SINK, at.y)))


## `grow_cell` > 0: the cells grow with distance (the shader), so a cell is drawn from a cell diagonal before that.
func _add_cells(prefix: String, cells: Dictionary, card: Mesh, material: Material, grow_cell: float, origin: Vector3,
		t: FarLandTuning) -> void:
	for key: Vector2i in cells.keys():
		var xfs: Array = cells[key]
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = card
		mm.instance_count = xfs.size()
		for i: int in range(xfs.size()):
			var xf: Transform3D = xfs[i]
			xf.origin -= origin
			mm.set_instance_transform(i, xf)
		var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
		inst.name = "%s_%d_%d" % [prefix, key.x, key.y]
		inst.multimesh = mm
		inst.material_override = material
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if grow_cell > 0.0:
			inst.visibility_range_begin = maxf(t.grow_begin - grow_cell * 0.75, 0.0)
		inst.visibility_range_end = t.view_end
		inst.extra_cull_margin = CARD_REACH
		add_child(inst)
		instance_total += xfs.size()
		multimesh_total += 1


static func _hash01(a: int, b: int, c: int) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (SALT * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
