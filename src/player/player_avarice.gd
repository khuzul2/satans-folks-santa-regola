class_name PlayerAvarice
extends RefCounted
## The Cede to Avarice outside a talk (game-design.md 4): the same held prompt as Ire, only where it would do something, at a
## locked door or lock in reach or with something of value near. A fight always wins: nothing here while one is on or while Ire
## is offered. Soul owns the Cede and its 20 s; Door and LootContainer open at once by the modifier, ValuableGlints shows the rest.
## The Cede itself names no victim: what is taken afterwards is theft by its own rules.

const VALUABLE: StringName = &"valuable"
const PICK_PROMPT: StringName = &"PROMPT_PICK"

var player: Player
var offered: bool = false
var hold_s: float = 0.0
var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var _armed: bool = false                 # the key has been up since the prompt came
var _interactor: PlayerInteractor = null


func _init(owner_player: Player) -> void:
	player = owner_player


func context() -> CedeContext:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	ctx.position = player.global_position
	return ctx


## A locked thing under the eye that would have to be picked, or something of value close by. Not within the whole reach of the glow: in the village that is nearly everywhere.
func would_do_something() -> bool:
	if _interactor == null:
		var found: Array[Node] = player.find_children("*", "PlayerInteractor", true, false)
		_interactor = found[0] as PlayerInteractor if not found.is_empty() else null
	if _interactor != null:
		var at: Interactable = _interactor.focused()
		if is_instance_valid(at) and at.prompt_key == PICK_PROMPT and at.is_available(player):
			return true
	for n: Node in player.get_tree().get_nodes_in_group(VALUABLE):
		var thing: Node3D = n as Node3D
		if thing != null and thing.is_visible_in_tree() \
				and thing.global_position.distance_to(player.global_position) <= tuning.valuable_prompt_m:
			return true
	return false


func tick(delta: float, cede_held: bool) -> void:
	var fight: bool = player.wounds.dead or player.wounds.in_combat() or player.ire.offered or Soul.is_in_ire()
	if fight or player.dreaming or player.state_id == PlayerFsm.Id.DOWN or not would_do_something():
		if offered and player.ire.offered:
			player.ire.needs_release = cede_held      # a key already down for Avarice must not cede Ire
			offered = false                           # Soul's prompt is Ire's now
			hold_s = 0.0
		withdraw()
		return
	var was: bool = offered
	offered = Soul.offer_cede(Enums.Sin.AVARICE, context())
	if not was:
		_armed = false
	if not offered or not cede_held:
		_armed = offered
		hold_s = 0.0
	elif _armed:
		hold_s += delta
		if hold_s >= Soul.sin_tuning.hold_s - 0.0001:
			hold_s = 0.0
			_armed = false
			var r: CedeResult = Soul.cede(Enums.Sin.AVARICE, context())
			if r.ok:
				withdraw()


func withdraw() -> void:
	hold_s = 0.0
	if offered:
		offered = false
		Soul.withdraw_cede()


## A talk has the prompt now: forget ours without touching it.
func drop() -> void:
	offered = false
	hold_s = 0.0


func hold_fraction() -> float:
	return clampf(hold_s / maxf(Soul.sin_tuning.hold_s, 0.01), 0.0, 1.0) if offered else 0.0
