class_name HordeCapture
extends CaptureRunner
## M2-18 proof: the night ambush of the combat yard from the player's eyes. The tell (fog rolling in, moans, the subtitle line),
## the first burst arriving out of the dark, and the middle of the fight with the DuelBot at the sticks (several fodder down).
##   python tools/gd.py capture horde_capture --out <dir> --size=1600x900
## The capture's own light rig stands in for the yard's baked Environment, so the weather the tell asks for (fog) shows.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SHOT_TIMEOUT_S: float = 90.0

var _arena: CombatArena
var _p: Player
var _bot: DuelBot
var _dir: WaveDirector
var _frame: int = 0
var _driving: bool = false


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(5)
	Rng.configure(5, 1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Settings.subtitles = true
	_p = _arena.spawn()
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, 0.0)
	_p.set_lantern_lit(true)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	_bot = DuelBot.new()
	add_child(_bot)
	_bot.arena = _arena
	_bot.player = _p
	_bot.sidestep_skill = 0.5
	_bot.weapon_slot = 5
	_bot._rng = Rng.stream(&"duel_bot")
	await _frames(20)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _physics_process(_delta: float) -> void:
	if _driving and _dir != null and is_instance_valid(_dir):
		_bot._drive_wave(_dir, _frame)
		_frame += 1
		if Game.state.player.wound_points >= 8:
			Game.set_wounds(0, 0.0)             # a camera, not a duel: keep the player on his feet


func _alive_within(radius: float) -> int:
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive() and a.global_position.distance_to(_p.global_position) <= radius:
			n += 1
	return n


func _dead_fodder() -> int:
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_dead() and a.is_fodder():
			n += 1
	return n


## Frames until `cond`, at most SHOT_TIMEOUT_S; true when it came true.
func _until(cond: Callable) -> bool:
	var left: int = int(SHOT_TIMEOUT_S / DT)
	while left > 0:
		if cond.call():
			return true
		await get_tree().physics_frame
		left -= 1
	return false


func _run_shots() -> void:
	_dir = WaveDirector.start(_arena, _p, 1.0)
	if _dir._subtitle_layer != null:
		_dir._subtitle_layer.reparent(viewport)       # the capture draws into its own viewport, not the window
	_dir.subtitle_host = viewport
	light.force_state(Enums.Weather.FOG, shadow_grade)  # the rig does not follow the clock, so it gets the tell's fog by hand
	var gate: Vector3 = _dir.gates()[0]
	var to: Vector3 = gate - _p.global_position
	_p.set_look(atan2(-to.x, -to.z), 0.02)          # the player turns to the first moan
	await _until(func() -> bool: return _dir.time_s >= 2.0)
	await save_shot("01_tell_faint")
	await _until(func() -> bool: return _dir.time_s >= 9.0)
	await save_shot("02_tell_close_fog_and_subtitle")
	await _until(func() -> bool: return _dir.phase == WaveDirector.Phase.BURSTS)
	_driving = true
	await _until(func() -> bool: return _dir.actors.size() > 0)
	await _frames(240)                              # four seconds: the first burst walks out of the dark
	await save_shot("03_first_burst_arriving")
	await _until(func() -> bool: return _dir.actors.size() >= 6 and _alive_within(7.0) >= 2)
	await save_shot("04_horde_closing")
	var frenzy: bool = await _until(func() -> bool: return _dead_fodder() >= 3 and _alive_within(7.0) >= 3)
	print("[CAPTURE] frenzy condition met: ", frenzy, " dead fodder ", _dead_fodder(), " near ", _alive_within(7.0))
	await save_shot("05_midwave_frenzy_a")
	await _frames(40)
	await save_shot("06_midwave_frenzy_b")
	await _frames(40)
	_p.camera.current = false
	camera.make_current()
	point_camera(_p.global_position + Vector3(0.0, 8.0, 11.0), _p.global_position + Vector3(0.0, 0.5, -2.0), 70.0)
	await save_shot("07_midwave_overview")
	_driving = false
