extends TestCase
## A node that is freed in the frame it entered (VillageDirector._prewarm does it with a watchman and his lantern) never
## reaches the flames' deferred look at it: no engine error, and nothing is adopted.


class Catch extends Logger:
	var seen: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool,
			_error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		seen.append("%s %s" % [code, rationale])


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## What was logged while `build` made its node, freed it at once and the deferred calls ran.
func _errors_of(writer: Node, build: Callable) -> Array[String]:
	_tree().root.add_child(writer)
	await _tree().process_frame
	var catch: Catch = Catch.new()
	OS.add_logger(catch)
	var gone: Node = build.call()
	_tree().root.add_child(gone)
	gone.free()
	await _tree().process_frame
	await _tree().process_frame
	OS.remove_logger(catch)
	_tree().root.remove_child(writer)
	writer.free()
	return catch.seen


func _lamp() -> Node:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "street_lamp"
	return lamp


func _candle_place() -> Node:
	var place: Node3D = Node3D.new()
	var tuning: LivingFlameTuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
	place.scene_file_path = tuning.candles.keys()[0]
	return place


func _hearth() -> Node:
	var fire: MeshInstance3D = MeshInstance3D.new()
	fire.name = InnDressing.HEARTH_NAME
	return fire


func test_room_flames_pass_over_a_lamp_freed_at_once() -> void:
	assert_eq(await _errors_of(RoomFlames.new(), _lamp), [] as Array[String])


func test_living_flames_pass_over_a_lamp_freed_at_once() -> void:
	assert_eq(await _errors_of(LivingFlames.new(), _lamp), [] as Array[String])


func test_living_flames_pass_over_candles_freed_at_once() -> void:
	assert_eq(await _errors_of(LivingFlames.new(), _candle_place), [] as Array[String])


func test_inn_dressing_passes_over_a_hearth_freed_at_once() -> void:
	var dressing: InnDressing = InnDressing.new()
	dressing.tuning = load(WorldEnvironmentController.TUNING_PATH) as LightTuning
	assert_eq(await _errors_of(dressing, _hearth), [] as Array[String])


func test_a_lamp_that_stays_is_still_adopted() -> void:
	var living: LivingFlames = LivingFlames.new()
	_tree().root.add_child(living)
	var lamp: Node = _lamp()
	_tree().root.add_child(lamp)
	await _tree().process_frame
	await _tree().process_frame
	assert_eq(living._lamps.size(), 1)
	_tree().root.remove_child(living)
	living.free()
	lamp.free()
