extends Node
## M1-12: captures of the Dream World as the player sees it: the real game, the bed, the fade, the Dream.
## `python tools/gd.py capture dream_capture --out captures/d1/mirror --dream-look=mirror` (or `smoke`)
## `--software` (a software renderer): nothing is drawn while loading or settling; the frame times mean nothing.

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 90

var _out: String = ""
var _software: bool = false
var _main: GameMain
var _dream: DreamWorld
var _shots: int = 0
var _max_ms: float = 0.0
var _frame_ms: Array[float] = []
var _last_us: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a == "--software":
			_software = true
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _last_us > 0:
		var ms: float = float(now - _last_us) / 1000.0
		_max_ms = maxf(_max_ms, ms)
		_frame_ms.append(ms)
	_last_us = now


func _run() -> void:
	RenderingServer.render_loop_enabled = not _software
	get_viewport().disable_3d = _software
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	_main.opening.fade_out_s = 0.1
	_main.opening.fade_in_s = 0.1
	WorldEnvironmentController.current().force_state(Enums.Weather.CLEAR, 0)
	_max_ms = 0.0
	_frame_ms.clear()
	_main.sleep_spot.interactable.trigger(_main.player)
	for i: int in range(600):
		await get_tree().process_frame
		if _main.opening.dream_node is DreamWorld:
			break
	_dream = _main.opening.dream_node as DreamWorld
	get_viewport().disable_3d = false
	print("[CAPTURE] enter_hitch_ms=%.1f (worst frame from the bed to the Dream)" % _max_ms)
	_frame_ms.clear()
	_dream.idle_timeout_s = 100000.0
	_dream.idle_hint_s = 100000.0
	await _frames(SETTLE_FRAMES)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--env-test="):
			for kv: String in a.substr(11).split(","):
				var parts: PackedStringArray = kv.split(":")
				_dream.dream_environment.set(parts[0], float(parts[1]))
		if a.begins_with("--water-test="):
			for kv: String in a.substr(13).split(","):
				var parts: PackedStringArray = kv.split(":")
				_dream.water_material.set_shader_parameter(StringName(parts[0]), float(parts[1]))
	await _frames(10)
	await _shot("1_spawn")
	await _stand(Vector3(-0.2, 0.0, -5.2), 0.0, 0.0, Vector3(-2.6, 0.55, -8.0))
	await _shot("2_station_pew")
	await _stand(Vector3(0.0, 0.0, -17.6), 0.0, -0.3, Vector3(0.0, 1.9, -20.0))
	await _shot("3_station_font")
	await _stand(Vector3(0.0, 0.0, -31.0), 0.0, 0.0, Vector3(0.0, 0.7, -34.0))
	await _shot("4_station_altar")
	var n: int = 0
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		if spec.id in [&"BED", &"COFFIN", &"REGISTER", &"DOOR"]:
			n += 1
			var st: DreamStation = _dream.station(spec.id)
			await _stand(spec.stand, 0.0, 0.0, spec.at)
			_dream.speech.say(spec.id, st.line_keys())
			await _frames(50)
			await _shot("4%s_place_%s" % ["abcd"[n - 1], String(spec.id).to_lower()])
			await _stand(Vector3(0.0, 0.0, spec.at.z + 2.0), 0.0, 0.0, spec.at)
			await _shot("4%s_from_nave_%s" % ["abcd"[n - 1], String(spec.id).to_lower()])
	_dream.station(&"ALTAR").interactable.trigger(_main.player)
	await _stand(Vector3(0.0, 0.0, DreamWorld.TOWER_Z + 1.6), 0.0, 0.0, Vector3(0.0, 0.7, DreamWorld.TOWER_Z))
	await _frames(30)
	await _shot("4e_altar_wake_prompt")
	await _stand(Vector3(0.0, 0.0, -12.0), 0.0, 0.95)
	await _shot("5_looking_up")
	await _stand(Vector3(1.5, 0.0, -10.0), 0.4, -0.75)
	await _shot("6_looking_at_water")
	await _stand(Vector3(2.0, 0.0, -2.0), 3.0, 0.2)
	await _shot("7_looking_back_to_entry")
	if _dream.dressing != null and not _dream.dressing.fragments.is_empty():
		var fr: DreamDressing.Fragment = _dream.dressing.fragments[0]
		var p: Player = _main.player
		p.velocity = Vector3.ZERO
		p.global_position = fr.node.global_position + Vector3(0.0, 0.0, 4.0)
		var d: Vector3 = fr.node.global_position - p.camera.global_position
		p.rotation.y = atan2(-d.x, -d.z)
		p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		await _frames(1)
		await _shot("8_debug_fragment")
	var post_up: bool = get_tree().get_nodes_in_group(DreamPost.GROUP).size() > 0
	print("[CAPTURE] fragments=%d" % _dream.dressing.fragments.size())
	for fr: DreamDressing.Fragment in _dream.dressing.fragments.slice(0, 4):
		var mi: MeshInstance3D = fr.node as MeshInstance3D
		print("[CAPTURE] frag gpos=%s surfaces=%d aabb=%s vis=%s" % [fr.node.global_position, mi.mesh.get_surface_count(), mi.mesh.get_aabb(), mi.is_visible_in_tree()])
	print("[CAPTURE] post_process_up=%s look=%s" % [post_up, DreamLook.kind_name(_dream.look)])
	_frame_ms.sort()
	if not _frame_ms.is_empty():
		print("[CAPTURE] dream frame_ms p50=%.2f p95=%.2f max=%.2f n=%d" % [_frame_ms[_frame_ms.size() / 2], _frame_ms[int(_frame_ms.size() * 0.95)], _frame_ms[-1], _frame_ms.size()])
	_dream.skip()
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


## Stands the player at `at` (relative to the Dream), turned `yaw`; looks at `look_at` (relative) or tilts by `pitch`.
func _stand(at: Vector3, yaw: float, pitch: float, look_at: Vector3 = Vector3.INF) -> void:
	var p: Player = _main.player
	p.velocity = Vector3.ZERO
	p.global_position = _dream.global_position + at + Vector3(0.0, 0.1, 0.0)
	p.rotation.y = yaw
	p.head.rotation.x = pitch
	await _frames(4)
	if look_at != Vector3.INF:
		var d: Vector3 = (_dream.global_position + look_at) - p.camera.global_position
		p.rotation.y = atan2(-d.x, -d.z)
		p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(40)


func _frames(n: int) -> void:
	for i: int in range(n):
		if _software:
			RenderingServer.render_loop_enabled = i >= n - 14
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	print("[CAPTURE] draws=%d prims=%d" % [int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))])
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
