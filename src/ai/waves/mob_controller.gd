class_name MobController
extends WaveController
## The Mob (game-design.md 8.8): villagers with torches behind a zealot who carries a raised cross. Downing the zealot breaks the mob: every villager
## still standing runs. The wave is over when everyone is down or has run. In the real game every kill counts as murder; the yard books nothing
## that follows the player out of it (YardController isolates the yard), so here it is only a fight.

const COWER_GONE_S: float = 3.0

var zealot: CombatActor
var broken: bool = false
var _scan_s: float = 0.0


func _on_spawn(a: CombatActor) -> void:
	if is_actor(a, &"en_zealot"):
		zealot = a
		return
	# A villager of the mob does not run at the first death round him (the crowd holds); it runs when the zealot falls or when it is badly hurt.
	var own: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	own.flee_on_ally_death = false
	own.flee_health_frac = 0.3                   # a mob holds longer than one villager
	own.fodder_tier = true                       # the cleave of a swing: a mob is a crowd
	a.archetype = own
	a.brain.arch = own
	if broken:
		_run(a)


## A villager that has run far enough, or has cowered a while, is gone into the dark (as the brigands are).
func _tick(delta: float) -> void:
	_scan_s -= delta
	if _scan_s > 0.0:
		return
	_scan_s = 0.5
	for a: CombatActor in director.actors:
		if not is_instance_valid(a) or not a.is_alive() or a == zealot or not a.is_routed():
			continue
		var b: Brain = a.brain
		var far: bool = a.distance_to_target() >= tuning.brigand_escape_m
		if far or (b.state == Brain.S.COWER and b.state_time > COWER_GONE_S):
			a.reacted.emit(&"escaped")
			a.queue_free()


func _on_died(a: CombatActor) -> void:
	if a != zealot or broken:
		return
	broken = true
	director.say(&"SUB_MOB_BREAKS")
	if not tuning.mob_break_flee:
		return
	for o: CombatActor in director.actors:
		if is_instance_valid(o) and o.is_alive() and o != a:
			_run(o)


func _run(a: CombatActor) -> void:
	var b: HumanoidBrain = a.brain as HumanoidBrain
	if b != null and not b.fled:
		b._flee()


## Whoever knows the rules goes for the zealot as soon as he is near.
func preferred_target(actors: Array[CombatActor], from: Vector3) -> CombatActor:
	if zealot == null or not is_instance_valid(zealot) or not zealot.is_alive() or zealot.is_routed():
		return null
	if zealot.global_position.distance_to(from) < 5.0:
		return zealot                    # at arm's length of the zealot, whoever else is there
	for a: CombatActor in actors:
		if a != zealot and is_instance_valid(a) and a.is_alive() and not a.is_routed() and a.global_position.distance_to(from) < 2.0:
			return null                  # the one at the elbow first
	return zealot if zealot.global_position.distance_to(from) < 16.0 else null


func stats() -> Dictionary:
	return {"broken": broken}
