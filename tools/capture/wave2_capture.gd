class_name WaveCapture2
extends CaptureRunner
## P3-F proof: one of the four new night ambushes of the combat yard from the player's eyes: the tell at a third and at its end, the first burst,
## and the middle of the fight with the DuelBot at the sticks.
##   python tools/gd.py capture wave2_capture --out <dir> --size=1600x900 --type=straw|penitents|mob|sisters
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
	var type_id: StringName = StringName(arg("type", "straw"))
	_dir = WaveDirector.start(_arena, _p, 1.0, type_id)
	if _dir._subtitle_layer != null:
		_dir._subtitle_layer.reparent(viewport)       # the capture draws into its own viewport, not the window
	_dir.subtitle_host = viewport
	light.force_state(Enums.Weather.FOG, shadow_grade)
	var gate: Vector3 = _dir.gates()[0]
	var to: Vector3 = gate - _p.global_position
	if type_id != WaveDirector.TYPE_SISTERS:
		_p.set_look(atan2(-to.x, -to.z), 0.02)
	await _until(func() -> bool: return _dir.time_s >= 7.0)
	await save_shot("01_%s_tell_early" % type_id)
	await _until(func() -> bool: return _dir.time_s >= 14.0)
	await save_shot("02_%s_tell_late" % type_id)
	await _until(func() -> bool: return _dir.phase == WaveDirector.Phase.BURSTS)
	await _frames(20)
	await save_shot("03_%s_the_end_of_the_tell" % type_id)
	_driving = true
	await _until(func() -> bool: return _dir.actors.size() > 0)
	await _frames(300)
	await save_shot("04_%s_first_burst" % type_id)
	await _until(func() -> bool: return _dir.fight_time_s >= 14.0)
	await save_shot("05_%s_fight" % type_id)
	await _frames(60)
	_p.camera.current = false
	camera.make_current()
	point_camera(_p.global_position + Vector3(0.0, 8.0, 11.0), _p.global_position + Vector3(0.0, 0.5, -2.0), 70.0)
	await save_shot("06_%s_overview" % type_id)
	_driving = false
