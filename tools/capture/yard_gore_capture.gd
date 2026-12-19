extends CaptureRunner
## M2-R proof: gore in the real yard. A villager (body variant 3) takes a sword blow in Ire on the arm through the real swing and
## the arm comes off; a staggered watchman is executed and his head comes off. At night, from the player's eyes and from the side.
## python tools/gd.py capture yard_gore_capture --out C:\dev\sfsr-review\m2r\gore --size=1600x900

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4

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
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.set_lantern_lit(true)
	_p.combat.equip_slot(SWORD_SLOT)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	await _frames(10)
	_step(40)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _hold(action: StringName, frames: int = 30) -> void:
	var held: Array[StringName] = [action]
	_step(frames, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	_step(1)


func _press(action: StringName) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held))
	_step(1)


func _cede() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	_hold(InputActions.CEDE)


## `n` render frames while the player is stepped by hand too: the swing and the limb physics run on.
func _play(n: int) -> void:
	for i: int in range(n):
		_step(1)
		await get_tree().physics_frame


func _side_view(from: Vector3, target: Vector3) -> void:
	camera.make_current()
	point_camera(from, target, 55.0)


func _run_shots() -> void:
	var here: Vector3 = _p.global_position
	var v: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, here + Vector3(0.0, 0.0, -1.1), here, 3)
	await _frames(3)
	v.set_physics_process(false)
	v.health = 100000.0
	for z: HitZone in v.zones:
		if z.part != Enums.BodyPart.ARM_L and z.part != Enums.BodyPart.ARM_R:
			z.collision_layer = 0
	var d: Dismemberment = v.get_node("Dismemberment") as Dismemberment
	await save_shot("01_villager_before")
	_cede()
	await _play(3)
	await save_shot("02_ire_on")
	var swings: int = 0
	while d.severed_mask == 0 and swings < 8:
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
		if swings == 0:
			await _play(4)
			await save_shot("03_swing")
		await _play(26)
		swings += 1
	await save_shot("04_arm_off_first_person")
	await _play(50)
	await save_shot("05_limb_on_the_ground")
	_side_view(here + Vector3(2.2, 1.5, -2.6), v.global_position + Vector3(0.0, 1.0, 0.0))
	await _play(2)
	await save_shot("06_villager_from_the_side")
	_p.camera.make_current()
	v.queue_free()
	DismemberGuard.clear()
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	await _play(5)
	var w: CombatActor = YardFights.spawn_one(_arena, YardFights.WATCHMAN, here + Vector3(0.0, 0.0, -1.9), here)
	await _frames(3)
	w.set_physics_process(false)
	w.apply_stagger(30.0)
	if not Soul.is_in_ire():
		_cede()
	_step(3)
	await save_shot("07_watchman_staggered_prompt")
	_press(PlayerExecution.ACTION)
	await _play(30)
	await save_shot("08_execution_raise")
	await _play(22)
	await save_shot("09_execution_strike")
	await _play(70)
	await save_shot("10_head_on_the_ground")
	_side_view(here + Vector3(-2.4, 1.4, -3.4), w.global_position + Vector3(0.0, 0.9, 0.0))
	await _play(2)
	await save_shot("11_watchman_from_the_side")
