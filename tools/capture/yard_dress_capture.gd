class_name YardDressCapture
extends CaptureRunner
## M2-T proof: the combat yard at night. From the player start, from three corners, and a mixed brawl just after the
## spawn (frame time is read from the brawl shot). python tools/gd.py capture yard_dress_capture --out <dir> --size=1600x900

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var _arena: CombatArena
var _p: Player


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, -0.05)
	_p.set_lantern_lit(true)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	await _frames(10)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		_p.feed(PlayerCommand.new())
		_p._physics_process(DT)


func _corner(shot_name: String, from: Vector3, target: Vector3) -> void:
	camera.make_current()
	point_camera(from, target, 70.0)
	await save_shot(shot_name)


func _run_shots() -> void:
	_step(30)
	await save_shot("01_player_start")
	await _corner("02_corner_back_west", Vector3(-17.5, 1.7, -7.5), Vector3(8.0, 1.0, 6.0))
	await _corner("03_corner_front_east", Vector3(17.5, 1.7, 17.0), Vector3(-4.0, 1.0, -8.0))
	await _corner("04_corner_front_west", Vector3(-17.5, 1.7, 17.0), Vector3(4.0, 1.0, -8.0))
	await _corner("07_torch_close", Vector3(-15.0, 1.9, 5.0), Vector3(-19.4, 2.2, 5.0))
	_p.camera.make_current()
	YardFights.start(_arena, _p, YardFights.FIGHT_BRAWL)
	await _frames(20)
	_step(20)
	await save_shot("05_brawl_after_spawn")
	var here: Vector3 = _p.global_position
	await _corner("06_overview", here + Vector3(0.0, 9.0, 13.0), Vector3(0.0, 0.0, -2.0))
