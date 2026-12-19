extends Node
## M2-Z proof: the night ambush in the REAL game path. Boots scenes/main.tscn, opens the pause menu, goes to the yard, arms
## the player, picks "Night ambush (prototype)" in the fight chooser, and takes shots of the real window while a DuelBot plays
## the wave: the tell (fog rolling in under the real WorldEnvironmentController, moans), the first burst sprinting in, the middle
## of the fight and the aftermath. Logs the fog (the clock's weather and the environment's fog density) and the moans heard.
##   python tools/gd.py play --background res://tools/playtest/horde_real.tscn -- --out=<abs dir> [--hour=22.5]
## Every line starts with `[HR]`.

const MAIN: String = "res://scenes/main.tscn"
const DT: float = 1.0 / 60.0

var _out: String = ""
var _hour: float = 22.5
var _main: GameMain
var _dir: WaveDirector
var _bot: DuelBot
var _driving: bool = false
var _frame: int = 0
var _shots: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--hour="):
			_hour = a.substr(7).to_float()
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	if _driving and _dir != null and is_instance_valid(_dir):
		_bot._drive_wave(_dir, _frame)
		_frame += 1
		if Game.state.player.wound_points >= 7:
			Game.set_wounds(0, 0.0)             # a camera, not a duel


func _log(line: String) -> void:
	print("[HR] ", line)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _until(cond: Callable, limit_s: float = 90.0) -> bool:
	var left: int = int(limit_s / DT)
	while left > 0:
		if cond.call():
			return true
		await get_tree().physics_frame
		left -= 1
	return false


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	_shots += 1
	img.save_png("%s/%s.png" % [_out, shot_name])
	_log("SHOT %s fog=%s weather=%d moans=%d alive=%d" % [shot_name, _fog_state(), int(Game.state.time.weather), _dir.moans_played if _dir != null else 0, _dir.alive_count() if _dir != null else 0])


func _fog_state() -> String:
	var found: Array[Node] = get_tree().root.find_children("*", "WorldEnvironment", true, false)
	if found.is_empty():
		return "no_env"
	var node: Node = found[0]
	var we: WorldEnvironment = node as WorldEnvironment
	if we.environment == null:
		return "no_env"
	var vols: int = 0
	for n: Node in get_tree().root.find_children("*", "FogVolume", true, false):
		if (n as FogVolume).is_visible_in_tree():
			vols += 1
	for c: Node in get_tree().root.find_children("*", "WorldEnvironmentController", true, false):
		var ctl: WorldEnvironmentController = c as WorldEnvironmentController
		_log("CTL follow=%s weather_to=%d t=%.2f eff_vol=%.4f vis=%.1f" % [str(ctl.follow_clock), ctl._weather_to, ctl._weather_t, ctl.last.volumetric_density, ctl.last.visibility])
	return "fog=%s vol=%s vol_density=%.4f fog_volumes_visible=%d" % [str(we.environment.fog_enabled), str(we.environment.volumetric_fog_enabled), we.environment.volumetric_fog_density, vols]


func _near(radius: float) -> int:
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive() and a.global_position.distance_to(_main.yard.player.global_position) <= radius:
			n += 1
	return n


func _in_view() -> int:
	var cam: Camera3D = _main.yard.player.camera
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive() and cam.is_position_in_frustum(a.global_position + Vector3.UP):
			n += 1
	return n


func _dead_fodder() -> int:
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_dead() and a.is_fodder():
			n += 1
	return n


func _run() -> void:
	Settings.subtitles = true
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	_main.pause_menu.set_in_yard(false)
	_main.pause_menu.open()
	_log("pause menu open, asking for the yard")
	_main.pause_menu.close()
	_main.pause_menu.yard_button.pressed.emit()
	await _until(func() -> bool: return _main.in_yard, 30.0)
	_log("in yard: %s hour=%.2f" % [str(_main.in_yard), Clock.now_hours()])
	await _frames(30)
	var panel: FightPanel = _main.yard_controller.panel
	panel.open()
	panel.arm_button.pressed.emit()
	Game.state.time.weather = Enums.Weather.CLEAR      # a clear night, so that the tell's fog is seen rolling in
	Bus.weather_changed.emit(Enums.Weather.CLEAR)
	for c: Node in get_tree().root.find_children("*", "WorldEnvironmentController", true, false):
		(c as WorldEnvironmentController).snap()
	await _frames(30)
	panel.open()
	panel.ambush_button.pressed.emit()
	await _frames(2)
	var found: Array[Node] = get_tree().get_nodes_in_group(WaveDirector.GROUP)
	var first: Node = found[0]
	_dir = first as WaveDirector
	_bot = DuelBot.new()
	add_child(_bot)
	_bot.arena = _main.yard
	_bot.player = _main.yard.player
	_bot.sidestep_skill = 0.5
	_bot._rng = Rng.stream(&"duel_bot")
	var gate: Vector3 = _dir.gates()[0]
	var to: Vector3 = gate - _main.yard.player.global_position
	_main.yard.player.set_look(atan2(-to.x, -to.z), 0.02)
	_log("wave started: fodder=%d elites=%d bursts=%d" % [_dir.fodder_planned, _dir.elites_planned, _dir.bursts_planned])
	await _until(func() -> bool: return _dir.time_s >= 3.0)
	_log("BEFORE %s" % _fog_state())
	await _shot("01_tell_faint")
	await _until(func() -> bool: return _dir.time_s >= 10.0)
	await _shot("02_tell_close")
	await _until(func() -> bool: return _dir.phase == WaveDirector.Phase.BURSTS)
	_driving = true
	await _until(func() -> bool: return _dir.actors.size() > 0)
	await _frames(150)
	await _shot("03_first_burst_sprinting")
	await _until(func() -> bool: return _in_view() >= 8 or _dir.phase == WaveDirector.Phase.FIGHT, 40.0)
	await _shot("04_midwave_crowd")
	await _until(func() -> bool: return _dead_fodder() >= 4 and _near(6.0) >= 3, 60.0)
	await _shot("05_midwave_several_down")
	await _frames(30)
	await _shot("06_midwave_b")
	_log("view=%d near=%d dead=%d" % [_in_view(), _near(6.0), _dead_fodder()])
	await _until(func() -> bool: return _dir.is_done(), 120.0)
	await _frames(20)
	await _shot("07_after")
	_log("done wounds=%d fog_after=%s" % [Game.state.player.wound_points, _fog_state()])
	get_tree().quit()
