class_name ExactYard
extends Node
## Hand test of the exact-cuts trial, from the start of the game: the user argument `--exact-yard` puts the player in the
## combat yard with the arming sword, facing one brigand (model 0); a fresh one walks in a while after it falls. The trial
## itself is switched by `--exact-cuts`: without it the same yard shows today's cuts, to compare.

const ARG: String = "--exact-yard"
const SWORD_SLOT: int = 4
const BRIGAND: StringName = &"en_brigand"
const AHEAD_M: float = 4.0
const AGAIN_S: float = 6.0

var brigand: CombatActor = null
var _main: GameMain
var _again_left: float = -1.0


func run(main: GameMain) -> void:
	_main = main
	main.yard_entered.connect(_on_yard)
	main.enter_yard()


func _on_yard() -> void:
	var player: Player = _main.yard.player
	player.combat.equip_slot(SWORD_SLOT)
	_spawn()
	print("[EXACT] yard: exact cuts %s, one brigand ahead" % ("on" if ExactCuts.enabled else "off"))


func _spawn() -> void:
	var player: Player = _main.yard.player
	var ahead: Vector3 = -player.global_transform.basis.z
	brigand = YardFights.spawn_one(_main.yard, BRIGAND, player.global_position + ahead * AHEAD_M, player.global_position, 0)


func _process(delta: float) -> void:
	if not _main.in_yard or _main.yard == null or brigand == null:
		return
	if is_instance_valid(brigand) and brigand.is_alive():
		_again_left = AGAIN_S
		return
	_again_left -= delta
	if _again_left < 0.0:
		_again_left = AGAIN_S
		_spawn()
