class_name MobController
extends WaveController
## The Mob (game-design.md 8.8): villagers with torches and a zealot who carries a raised cross and urges them on from behind: he keeps
## the others between himself and the player until half of them are down or run, or the player is on him. His fall does not end it: the
## mob wavers, a few run (the hurt first; none on Hard) and the rest come on angrier. It breaks for good only when the last burst has
## come and few of all its villagers still fight (DifficultyDef.mob_break_share). In the real game every kill counts as murder; the
## yard books nothing that follows the player out of it (YardController isolates the yard), so here it is only a fight.

const COWER_GONE_S: float = 3.0
const SCAN_S: float = 0.5

var zealot: CombatActor
var zealot_down: bool = false
var broken: bool = false
var _scan_s: float = 0.0
var _falter_left_s: float = 0.0
var _lost: Dictionary[int, bool] = {}      # instance id -> a villager that is down or has run: it fights no more


func _on_spawn(a: CombatActor) -> void:
	if is_actor(a, &"en_zealot"):
		zealot = a
		var z: HumanoidBrain = a.brain as HumanoidBrain
		if z != null and not _half_lost():
			z.hold_back_m = tuning.mob_zealot_ring_m
			z.hold_engage_m = tuning.mob_zealot_engage_m
			var rel: Vector3 = a.global_position - director.player.global_position
			z.hold_bearing = atan2(rel.x, rel.z)
		return
	# A villager of the mob does not run at the first death round him (the crowd holds); it runs when it is badly hurt.
	var own: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	own.flee_on_ally_death = false
	own.flee_health_frac = tuning.mob_flee_health_frac     # a mob holds longer than one villager
	own.fodder_tier = true                       # the cleave of a swing: a mob is a crowd
	a.archetype = own
	a.brain.arch = own
	a.apply_difficulty_health()                  # fodder now: the level does not make it tougher
	a.health_max = minf(a.health_max, tuning.mob_villager_health)
	a.health = a.health_max
	var b: HumanoidBrain = a.brain as HumanoidBrain
	if b == null:
		return
	b.may_flee = _may_flee
	if broken:
		_run(a)
	elif zealot_down:
		b.rage_cooldown_mult = tuning.mob_rage_cooldown_mult      # a burst that comes late comes angry
		if _falter_left_s > 0.0:
			b.falter(_falter_left_s)


## A villager that has run far enough, or has cowered a while, is gone into the dark (as the brigands are).
func _tick(delta: float) -> void:
	if _falter_left_s > 0.0:
		_falter_left_s -= delta
		if _falter_left_s <= 0.0:
			_after_falter()
	_scan_s -= delta
	if _scan_s > 0.0:
		return
	_scan_s = SCAN_S
	for a: CombatActor in director.actors:
		if not is_instance_valid(a) or a == zealot:
			continue
		if not a.is_alive():
			_lost[a.get_instance_id()] = true
			continue
		if not a.is_routed():
			continue
		_lost[a.get_instance_id()] = true
		var b: Brain = a.brain
		var far: bool = a.distance_to_target() >= tuning.brigand_escape_m
		if far or (b.state == Brain.S.COWER and b.state_time > COWER_GONE_S):
			a.reacted.emit(&"escaped")
			a.queue_free()
	_lead()
	_check_break()


## The zealot's place: behind the others, as the player sees them, while they are more than half.
func _lead() -> void:
	if zealot == null or not is_instance_valid(zealot) or not zealot.is_alive():
		return
	var z: HumanoidBrain = zealot.brain as HumanoidBrain
	if z == null or not z.is_holding_back():
		return
	if broken or _half_lost():
		z.hold_back_m = 0.0
		return
	var sum: Vector3 = Vector3.ZERO
	for a: CombatActor in _standing():
		sum += (a.global_position - director.player.global_position).normalized()
	if sum.length() > 0.5:
		z.hold_bearing = atan2(sum.x, sum.z)


func _half_lost() -> bool:
	return director.fodder_planned > 0 and _lost.size() * 2 >= director.fodder_planned


## The villagers in the yard who still fight.
func _standing() -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for a: CombatActor in director.actors:
		if is_instance_valid(a) and a != zealot and a.is_alive() and not a.is_routed():
			out.append(a)
	return out


## The share of all the wave's villagers, both bursts, that still fight.
func share_fighting() -> float:
	return float(director.fodder_planned - _lost.size()) / float(maxi(director.fodder_planned, 1))


func _on_died(a: CombatActor) -> void:
	if a != zealot:
		_lost[a.get_instance_id()] = true
		_check_break()
		return
	if zealot_down:
		return
	zealot_down = true
	if broken:
		return
	director.say(&"SUB_MOB_FALTERS")
	_falter_left_s = tuning.mob_falter_s
	for o: CombatActor in _standing():
		(o.brain as HumanoidBrain).falter(_falter_left_s)


## A few run, the hurt ones first; the rest stay and come on angrier.
func _after_falter() -> void:
	var standing: Array[CombatActor] = _standing()
	standing.sort_custom(func(l: CombatActor, r: CombatActor) -> bool: return l.health / l.health_max < r.health / r.health_max)
	var runners: int = roundi(float(standing.size()) * Difficulty.now().mob_runner_frac) if tuning.mob_break_flee else 0
	for i: int in range(standing.size()):
		if i < runners:
			_run(standing[i])
		else:
			(standing[i].brain as HumanoidBrain).rage_cooldown_mult = tuning.mob_rage_cooldown_mult


func _check_break() -> void:
	if broken or not tuning.mob_break_flee or _falter_left_s > 0.0:
		return
	if director.bursts_in() < director.bursts_planned or director.queued_bodies() > 0:
		return                                     # only when the last burst has come
	var share: float = Difficulty.now().mob_break_share
	if zealot != null and is_instance_valid(zealot) and zealot.is_alive():
		share -= tuning.mob_zealot_share_less
	if share_fighting() > share + 0.0001:
		return
	broken = true
	director.say(&"SUB_MOB_BREAKS")
	for o: CombatActor in _standing():
		_run(o)


func _may_flee() -> bool:
	var running: int = 0
	for a: CombatActor in director.actors:
		if is_instance_valid(a) and a != zealot and a.is_alive() and a.is_routed():
			running += 1
	return running < tuning.mob_running_max


func _run(a: CombatActor) -> void:
	var b: HumanoidBrain = a.brain as HumanoidBrain
	if b != null and not b.fled:
		b._flee()
		_lost[a.get_instance_id()] = true


## Whoever knows the rules goes for the zealot as soon as he is within reach: while he hangs back behind the others, only if he is close.
func preferred_target(actors: Array[CombatActor], from: Vector3) -> CombatActor:
	if zealot == null or not is_instance_valid(zealot) or not zealot.is_alive() or zealot.is_routed():
		return null
	var d: float = zealot.global_position.distance_to(from)
	var held: bool = zealot.brain is HumanoidBrain and (zealot.brain as HumanoidBrain).is_holding_back()
	if d < (3.5 if held else 5.0):
		return zealot                    # at arm's length of the zealot, whoever else is there
	if held:
		return null                      # through the crowd first
	for a: CombatActor in actors:
		if a != zealot and is_instance_valid(a) and a.is_alive() and not a.is_routed() and a.global_position.distance_to(from) < 2.0:
			return null                  # the one at the elbow first
	return zealot if d < 16.0 else null


func stats() -> Dictionary:
	return {"broken": broken, "zealot_down": zealot_down, "lost": _lost.size(), "villagers": director.fodder_planned}
