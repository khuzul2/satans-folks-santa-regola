class_name YardSmoke
extends Node
## The exported build's yard smoke (`--yard` after the user-args `--`): enters the yard from the valley, starts the mixed brawl, swings
## a bot at the nearest enemy for RUN_S seconds, goes back to the valley, prints `[YARD] smoke_ok` and quits. tools/build/build_windows.py
## --yard runs it and fails on script errors or a missing `smoke_ok` line. The bot drives the real Player through feed().

const RUN_S: float = 20.0
const AIM_DROP_M: float = 0.5
const TAP_FRAMES: int = 18

var main: GameMain
var _left_s: float = -1.0
var _frame: int = 0
var swings: int = 0
var enemies_at_start: int = 0
var enemies_at_end: int = 0


func run(m: GameMain) -> void:
	main = m
	await main.enter_yard()
	var yc: YardController = main.yard_controller
	if yc == null or main.yard == null:
		Log.error(&"yard", &"smoke_no_yard")
		get_tree().quit(1)
		return
	var fight: Array[CombatActor] = yc.start_fight(YardFights.FIGHT_BRAWL)
	enemies_at_start = fight.size()
	Log.info(&"yard", &"smoke_fight", {"enemies": enemies_at_start})
	_left_s = RUN_S


func _physics_process(delta: float) -> void:
	if _left_s < 0.0:
		return
	var player: Player = main.yard.get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player if main.yard != null else null
	if player != null:
		_drive(player)
	_frame += 1
	_left_s -= delta
	if _left_s < 0.0:
		_finish()


func _drive(player: Player) -> void:
	var target: CombatActor = null
	var best: float = INF
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a == null or a.body == CombatActor.Body.DEAD:
			continue
		var d: float = a.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			target = a
	if target == null:
		main.yard_controller.start_fight(YardFights.FIGHT_BRAWL)     # the bot won: another round
		return
	var to: Vector3 = target.global_position - player.global_position
	to.y = 0.0
	var reach: float = player.combat.weapon.reach if player.combat.weapon != null else 1.2
	player.set_look(atan2(-to.x, -to.z), -atan2(AIM_DROP_M, maxf(best, 0.8)))
	var move: Vector2 = Vector2(0.0, 1.0) if best > reach * 0.9 else Vector2.ZERO
	var attack: Array[StringName] = []
	if best <= reach + 0.35 and not player.combat.is_busy() and _frame % TAP_FRAMES == 0:
		attack = [InputActions.ATTACK] as Array[StringName]
		swings += 1
	var held: Array[StringName] = []
	held.append_array(attack)
	player.feed(PlayerCommand.make(move, held, attack))


func _finish() -> void:
	_left_s = -1.0
	enemies_at_end = main.yard_controller.enemies_alive() if main.yard_controller != null else 0
	Log.info(&"yard", &"smoke_fight_done", {"swings": swings, "alive": enemies_at_end})
	await main.leave_yard()
	Log.info(&"yard", &"smoke_ok", {"swings": swings, "in_yard": main.in_yard})
	get_tree().quit()
