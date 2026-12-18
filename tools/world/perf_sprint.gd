class_name PerfSprint
extends Node
## Windowed frame-time proof for the streamer (M1-16): sprints at 5.4 m/s along the south road
## from the arrival point to the square and on to the east, with the streamed slice world, and
## prints frame-time statistics and chunk load/unload counts. Headless cannot measure render frames.
## Run: python tools/gd.py play res://tools/world/perf_sprint.tscn   (quits by itself; ~2 minutes)

const SPEED: float = 5.4
const EYE_HEIGHT: float = 1.7
const ROADS_PATH: String = "res://content_src/world/roads.json"
const EAST_END: Vector2 = Vector2(100.0, 0.0)
const WARMUP_FRAMES: int = 60

var _field: HeightField
var _mover: Node3D
var _streamer: WorldStreamer
var _points: PackedVector2Array = PackedVector2Array()
var _index: int = 1
var _frames: PackedFloat32Array = PackedFloat32Array()
var _frame_pos: PackedVector3Array = PackedVector3Array()
var _last_usec: int = 0
var _phase: int = 0  # 0 loading, 1 warm-up, 2 sprinting, 3 done
var _warm: int = 0
var _travelled: float = 0.0
var _loads_at_start: int = 0
var _unloads_at_start: int = 0
var _heading: Vector3 = Vector3(0.0, 0.0, -1.0)


func _ready() -> void:
	_field = HeightField.load_default()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	var root: Dictionary = parsed
	var roads: Array = root["roads"]
	for road: Dictionary in roads:
		var road_id: String = road["id"]
		if road_id == "south_road":
			var pts: Array = road["points"]
			for p: Array in pts:
				var px: float = p[0]
				var pz: float = p[1]
				_points.append(Vector2(px, pz))
	_points.append(Vector2(0.0, 0.0))
	_points.append(EAST_END)
	_mover = Node3D.new()
	_mover.name = "Runner"
	add_child(_mover)
	_place(_points[0])
	var camera: Camera3D = Camera3D.new()
	camera.far = 600.0
	camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	_mover.add_child(camera)
	camera.current = true
	var packed: PackedScene = load(TerrainConsts.SLICE_WORLD_PATH) as PackedScene
	add_child(packed.instantiate())
	_streamer = WorldStreamer.current()
	_streamer.set_target(_mover)
	_last_usec = Time.get_ticks_usec()


func _place(p: Vector2) -> void:
	_mover.global_position = Vector3(p.x, _field.height_at(p.x, p.y), p.y)


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var frame_ms: float = (now - _last_usec) / 1000.0
	_last_usec = now
	if _phase == 0:
		if _streamer.is_settled():
			print("[PERF] initial load settled with %d chunks, max single instance %.2f ms" % [_streamer.loaded_count(), _streamer.max_instance_usec / 1000.0])
			_phase = 1
	elif _phase == 1:
		_warm += 1
		if _warm >= WARMUP_FRAMES:
			_phase = 2
			_loads_at_start = _streamer.loads_total
			_unloads_at_start = _streamer.unloads_total
			_streamer.max_frame_usec = 0
			_streamer.max_instance_usec = 0
	elif _phase == 2:
		_frames.append(frame_ms)
		_frame_pos.append(_mover.global_position)
		_advance(delta)
		if _index >= _points.size():
			_phase = 3
			_report()
			get_tree().quit(0)


func _advance(delta: float) -> void:
	var remaining: float = SPEED * delta
	while remaining > 0.0 and _index < _points.size():
		var pos: Vector3 = _mover.global_position
		var to_target: Vector2 = _points[_index] - Vector2(pos.x, pos.z)
		var dist: float = to_target.length()
		if dist <= remaining:
			_place(_points[_index])
			_travelled += dist
			remaining -= dist
			_index += 1
		else:
			var step: Vector2 = to_target / dist * remaining
			_place(Vector2(pos.x, pos.z) + step)
			_heading = Vector3(step.x, 0.0, step.y).normalized()
			_travelled += remaining
			remaining = 0.0
	_mover.look_at(_mover.global_position + _heading, Vector3.UP)


func _report() -> void:
	var sorted: PackedFloat32Array = _frames.duplicate()
	sorted.sort()
	var count: int = sorted.size()
	var total: float = 0.0
	for v: float in sorted:
		total += v
	var worst: Array[String] = []
	for k: int in range(count):
		if _frames[k] >= sorted[maxi(count - 5, 0)]:
			worst.append("%.1fms@(%.0f,%.0f)" % [_frames[k], _frame_pos[k].x, _frame_pos[k].z])
	var over25: int = 0
	for v: float in sorted:
		if v > 25.0:
			over25 += 1
	print("[PERF] sprint %.0f m at %.1f m/s, %d frames" % [_travelled, SPEED, count])
	print("[PERF] frame ms: max=%.2f p99=%.2f p95=%.2f mean=%.2f frames_over_25ms=%d" % [
		sorted[count - 1], sorted[floori(count * 0.99)], sorted[floori(count * 0.95)], total / count, over25])
	print("[PERF] worst: %s" % ", ".join(worst))
	print("[PERF] chunks loaded=%d unloaded=%d resident=%d of %d existing" % [
		_streamer.loads_total - _loads_at_start, _streamer.unloads_total - _unloads_at_start,
		_streamer.loaded_count(), _streamer.existing_count()])
	print("[PERF] streamer node work: max per frame %.2f ms (budget %.1f), max single chunk %.2f ms" % [
		_streamer.max_frame_usec / 1000.0, TerrainConsts.STREAM_BUDGET_USEC / 1000.0, _streamer.max_instance_usec / 1000.0])
	print("[PERF] done ok=%s" % (sorted[count - 1] <= 25.0))
