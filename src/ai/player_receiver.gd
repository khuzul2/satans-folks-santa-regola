class_name PlayerReceiver
extends RefCounted
## The enemy side of "the player takes a blow" until Player implements `defender_state()` and `apply_hit()` itself
## (then EnemyHit.land uses those and this adapter is not called). It builds the player's DefenderState from
## PlayerState and the Player node, resolves with CombatRules, and applies the answer: wound points through
## Game.set_wounds (which raises Bus.player_wounded), stamina paid for a block, a death through run end.
## Hooks it uses when the Player has them (all optional, looked up by name):
##   player.block_age_s: float      seconds since the block button went down (parry window)
##   player.on_parried(attacker, stagger_s)   called on PARRIED
##   player.on_hit_reaction(info, result)     stagger, flinch, down: the Player's own state change

const BLOCK_STATE: int = 2          # PlayerFsm.Id.BLOCK (named here to keep the adapter free of a hard dependency)

static var last_result: HitResult = null


static func defender_state(player: Player) -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.is_player = true
	d.wound_points = Game.state.player.wound_points
	d.stamina = player.stamina.value if player.stamina != null else 100.0
	d.blocking = player.state_id == PlayerFsm.Id.BLOCK
	d.block_age_s = 1.0
	if player.get(&"block_age_s") != null:
		d.block_age_s = player.get(&"block_age_s")
	d.parry_window_s = 0.18
	if player.tuning != null and player.tuning.get(&"parry_window_s") != null:
		d.parry_window_s = player.tuning.get(&"parry_window_s")
	d.invulnerable = player.is_invulnerable()
	return d


static func hit(player: Player, info: HitInfo, attacker: Node3D, rules: CombatTuning) -> HitResult:
	var state: DefenderState = defender_state(player)
	if attacker != null:
		var to_attacker: Vector3 = attacker.global_position - player.global_position
		to_attacker.y = 0.0
		var facing: Vector3 = -player.global_transform.basis.z
		# A blow from behind the player cannot be blocked (CombatRules uses from_behind only for NPCs and guards).
		info.from_behind = to_attacker.length() > 0.01 and facing.dot(to_attacker.normalized()) < -0.35
	var result: HitResult = CombatRules.resolve(info, state, rules)
	last_result = result
	apply(player, info, result, attacker, rules)
	return result


static func apply(player: Player, info: HitInfo, result: HitResult, attacker: Node3D, rules: CombatTuning) -> void:
	if result.outcome == Enums.HitOutcome.PARRIED:
		if attacker != null and attacker.has_method(&"apply_stagger"):
			attacker.call(&"apply_stagger", result.stagger_s)
		if player.has_method(&"on_parried"):
			player.call(&"on_parried", attacker, result.stagger_s)
		Bus.parry_landed.emit(player.global_position)
		return
	if result.outcome == Enums.HitOutcome.EVADED:
		return
	if result.stamina_cost > 0.0 and player.stamina != null:
		player.spend_stamina(result.stamina_cost)
	if result.severity > 0:
		var points: int = WoundTrack.add_hit(Game.state.player.wound_points, result.severity, rules)
		Game.set_wounds(points, Game.state.player.bleed_out_left_s)
		Bus.actor_damaged.emit(&"player", result)
	if result.killed:
		Game.set_wounds(rules.wound_points_max, 0.0)
	if player.has_method(&"on_hit_reaction"):
		player.call(&"on_hit_reaction", info, result)
