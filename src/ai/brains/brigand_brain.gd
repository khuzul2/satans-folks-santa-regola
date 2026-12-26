class_name BrigandBrain
extends HumanoidBrain
## A brigand of the wave of the Brigands (game-design.md 8.8): men of a rival village with a torch in one hand and a simple weapon in the
## other. Smarter than the horde: they hold the guard up now and then (the watchman's guard roll), shuffle round to the player's flank
## instead of walking straight in, and they break. A brigand flees at half its health (like the villager), and the whole band flees when
## `brigand_rout_frac` of it is down or has already run. One that has run `brigand_escape_m` from the player is gone into the dark.

var _tuning: AmbushTuning
var _band_check_s: float = 0.5


func setup(a: CombatActor) -> void:
	super.setup(a)
	_tuning = AmbushTuning.load_default()


func on_ally_died(_ally: CombatActor) -> void:
	_check_band()


## Called by the director's tick too: the band's morale is the share of it that is dead or has run.
func _check_band() -> void:
	if fled or state == S.DEAD or state == S.FLEE or state == S.COWER:
		return
	var total: int = 0
	var down: int = 0
	for node: Node in actor.get_tree().get_nodes_in_group(&"combat_actor"):
		var o: CombatActor = node as CombatActor
		if o == null or o.archetype == null or o.archetype.id != arch.id:
			continue
		total += 1
		if o.is_dead() or (o.brain != null and o.brain.fled):
			down += 1
	if total > 0 and float(down) / float(total) >= _tuning.brigand_rout_frac:
		_flee()


func tick(delta: float) -> void:
	super.tick(delta)
	_band_check_s -= delta
	if _band_check_s <= 0.0:
		_band_check_s = 0.5
		_check_band()
	if state == S.FLEE and actor.body == CombatActor.Body.LIVE:
		var t: Node3D = _target()
		if t != null and _dist() >= _tuning.brigand_escape_m:
			actor.reacted.emit(&"escaped")
			actor.queue_free()
