class_name PerfProbe
extends Node
## Debug builds: once a second logs `[PERF] frame gpu_ms=.. cpu_ms=.. fps=.. draws=.. prims=.. actors=..`
## (architecture.md 14). GPU/CPU render time come from the viewport's measured render time.

const INTERVAL_S: float = 1.0

var _acc: float = 0.0
var _vp: RID
var last_line: String = ""


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)


func _process(delta: float) -> void:
	_acc += delta
	if _acc < INTERVAL_S:
		return
	_acc = 0.0
	report()


## Logs one PERF line now and returns the fields.
func report() -> Dictionary:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var fields: Dictionary = {
		"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(_vp),
		"cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(_vp),
		"fps": int(fps),
		"draws": int(draws),
		"prims": int(prims),
		"actors": get_tree().get_nodes_in_group(GroupNames.ACTOR).size(),
	}
	Log.info(&"PERF", &"frame", fields)
	last_line = Log.last_line
	return fields
