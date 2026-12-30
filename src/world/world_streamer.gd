class_name WorldStreamer
extends Node3D
## Streams terrain chunks around a tracked target (architecture.md 8.1).
## Chunks within STREAM_LOAD_RADIUS are loaded with ResourceLoader.load_threaded_request, a few at a time, and
## instanced as children of this node, at most STREAM_BUDGET_USEC of node work per frame (nearest
## first); chunks beyond STREAM_UNLOAD_RADIUS are freed, one per frame. The village chunks never
## unload. Only chunk scenes that exist are considered.

signal chunk_loaded(key: Vector2i)
signal chunk_unloaded(key: Vector2i)
signal settled

static var _current: WorldStreamer = null

## Where to stream when no target node is set (the arrival point by default).
@export var focus: Vector3 = TerrainConsts.ARRIVAL_POINT
@export var chunk_dir: String = TerrainConsts.CHUNK_DIR

var target: Node3D = null
var load_radius: float = TerrainConsts.STREAM_LOAD_RADIUS
var unload_radius: float = TerrainConsts.STREAM_UNLOAD_RADIUS
var budget_usec: int = TerrainConsts.STREAM_BUDGET_USEC
var reads_max: int = TerrainConsts.reads_at_once()

var loads_total: int = 0
var unloads_total: int = 0
var max_frame_usec: int = 0     # largest node work spent in one frame (instancing + unloading)
var max_instance_usec: int = 0  # largest single chunk instantiate + add_child

var _existing: Dictionary = {}   # Vector2i -> String scene path
var _loaded: Dictionary = {}     # Vector2i -> Node3D
var _requested: Dictionary = {}  # Vector2i -> String, threaded load in flight
var _packed: Dictionary = {}     # Vector2i -> PackedScene, loaded, waiting for the budget
var _failed: Dictionary = {}     # Vector2i -> true
var _was_settled: bool = false


static func current() -> WorldStreamer:
	return _current


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _ready() -> void:
	TerrainConsts.tune_nav_map(get_world_3d())
	_scan_existing()


func set_target(node: Node3D) -> void:
	target = node
	_was_settled = false


func set_focus(position_xz: Vector3) -> void:
	focus = position_xz
	_was_settled = false


func is_chunk_loaded(key: Vector2i) -> bool:
	return _loaded.has(key)


func loaded_count() -> int:
	return _loaded.size()


func existing_count() -> int:
	return _existing.size()


func loaded_keys() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in _loaded:
		out.append(key)
	return out


## Share of the chunks that should be loaded and are, 0..1 (the loading screen's bar).
func load_share() -> float:
	var pos: Vector3 = _target_position()
	var wanted: int = 0
	var there: int = 0
	for key: Vector2i in _existing:
		if _should_load(key, pos):
			wanted += 1
			if _loaded.has(key) or _failed.has(key):
				there += 1
	return float(there) / float(wanted) if wanted > 0 else 1.0


## True when every chunk that should be loaded is instanced and nothing is pending.
func is_settled() -> bool:
	if not _requested.is_empty() or not _packed.is_empty():
		return false
	var pos: Vector3 = _target_position()
	for key: Vector2i in _existing:
		if _should_load(key, pos) and not _loaded.has(key) and not _failed.has(key):
			return false
	return true


func _scan_existing() -> void:
	_existing.clear()
	var per_side: int = int(TerrainConsts.WORLD_HALF * 2.0 / TerrainConsts.CHUNK_SIZE)
	for ix: int in range(per_side):
		for iz: int in range(per_side):
			var path: String = "%s%s.tscn" % [chunk_dir, TerrainConsts.chunk_name(ix, iz)]
			if ResourceLoader.exists(path):
				_existing[Vector2i(ix, iz)] = path


func _target_position() -> Vector3:
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		return target.global_position
	return focus


## Horizontal distance from `pos` to the nearest point of chunk `key`.
func _distance_to(key: Vector2i, pos: Vector3) -> float:
	var origin: Vector3 = TerrainConsts.chunk_origin(key.x, key.y)
	var dx: float = maxf(maxf(origin.x - pos.x, pos.x - (origin.x + TerrainConsts.CHUNK_SIZE)), 0.0)
	var dz: float = maxf(maxf(origin.z - pos.z, pos.z - (origin.z + TerrainConsts.CHUNK_SIZE)), 0.0)
	return sqrt(dx * dx + dz * dz)


func _should_load(key: Vector2i, pos: Vector3) -> bool:
	return TerrainConsts.is_village(key.x, key.y) or _distance_to(key, pos) <= load_radius


func _should_keep(key: Vector2i, pos: Vector3) -> bool:
	return TerrainConsts.is_village(key.x, key.y) or _distance_to(key, pos) <= unload_radius


func _process(_delta: float) -> void:
	var pos: Vector3 = _target_position()
	_poll_loads()
	_request_chunks(pos)
	var started: int = Time.get_ticks_usec()
	_instantiate_budgeted(pos, started)
	_unload_one(pos)
	max_frame_usec = maxi(max_frame_usec, Time.get_ticks_usec() - started)
	if not _was_settled and is_settled():
		_was_settled = true
		settled.emit()


## Nearest first, and never more at once than leaves the engine threads to compile with. No sub-threads: they would each keep one, too.
func _request_chunks(pos: Vector3) -> void:
	var slots: int = reads_max - _requested.size()
	if slots <= 0:
		return
	var wanted: Array[Vector2i] = []
	for key: Vector2i in _existing:
		if _loaded.has(key) or _requested.has(key) or _packed.has(key) or _failed.has(key):
			continue
		if _should_load(key, pos):
			wanted.append(key)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _distance_to(a, pos) < _distance_to(b, pos))
	for key: Vector2i in wanted.slice(0, slots):
		var path: String = _existing[key]
		if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
			_requested[key] = path
		else:
			_failed[key] = true
			push_error("WorldStreamer: cannot request %s" % path)


func _poll_loads() -> void:
	var done: Array[Vector2i] = []
	for key: Vector2i in _requested:
		var path: String = _requested[key]
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
			if res != null:
				_packed[key] = res
			else:
				_failed[key] = true
			done.append(key)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed[key] = true
			push_error("WorldStreamer: load failed %s" % path)
			done.append(key)
	for key: Vector2i in done:
		_requested.erase(key)


func _instantiate_budgeted(pos: Vector3, frame_start: int) -> void:
	var instanced: int = 0
	while not _packed.is_empty():
		if instanced > 0 and Time.get_ticks_usec() - frame_start >= budget_usec:
			break
		var key: Vector2i = _nearest_waiting(pos)
		var packed: PackedScene = _packed[key]
		_packed.erase(key)
		if not _should_keep(key, pos):
			continue  # the target moved away while it loaded
		var t0: int = Time.get_ticks_usec()
		var inst: Node3D = packed.instantiate() as Node3D
		inst.position = TerrainConsts.chunk_origin(key.x, key.y)
		add_child(inst)
		max_instance_usec = maxi(max_instance_usec, Time.get_ticks_usec() - t0)
		_loaded[key] = inst
		loads_total += 1
		instanced += 1
		chunk_loaded.emit(key)


func _nearest_waiting(pos: Vector3) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var best_d: float = INF
	for key: Vector2i in _packed:
		var d: float = _distance_to(key, pos)
		if d < best_d:
			best_d = d
			best = key
	return best


func _unload_one(pos: Vector3) -> void:
	for key: Vector2i in _loaded:
		if _should_keep(key, pos):
			continue
		var inst: Node3D = _loaded[key]
		_loaded.erase(key)
		remove_child(inst)
		inst.queue_free()
		unloads_total += 1
		chunk_unloaded.emit(key)
		return
