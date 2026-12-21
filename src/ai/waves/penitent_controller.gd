class_name PenitentController
extends WaveController
## The Penitents (game-design.md 8.8): the band whips itself until one of them notices the player; then all of them do, one after another, and
## turn on the player ("Sinner!" "Repent!" in the subtitles). The cross-bearer's death brings every penitent to its knees for
## `penitent_cross_kneel_s`. Their rage below half health and the kneeling before a raised relic are in PenitentBrain.

var noticed: bool = false
var cross_down: bool = false
var shouts: int = 0
var _queue: Array[PenitentBrain] = []
var _queue_gap_s: float = 0.0
var _bearer: CombatActor


func _on_spawn(a: CombatActor) -> void:
	var b: PenitentBrain = a.brain as PenitentBrain
	if b == null:
		return
	b.on_notice = _on_notice
	if is_actor(a, &"en_cross_bearer"):
		_bearer = a
	if noticed:
		b.notice()


func _on_notice(first: PenitentBrain) -> void:
	if noticed:
		first.notice()
		return
	noticed = true
	first.notice()
	_shout()
	for a: CombatActor in director.actors:
		if is_instance_valid(a) and a.is_alive():
			var b: PenitentBrain = a.brain as PenitentBrain
			if b != null and b != first and not b.noticed:
				_queue.append(b)


func _tick(delta: float) -> void:
	if _queue.is_empty():
		return
	_queue_gap_s -= delta
	if _queue_gap_s > 0.0:
		return
	_queue_gap_s = tuning.penitent_notice_stagger_s
	var b: PenitentBrain = _queue.pop_front()
	if b != null and b.actor != null and is_instance_valid(b.actor) and b.actor.is_alive():
		b.notice()


func _shout() -> void:
	director.say(&"SUB_SINNER" if shouts % 2 == 0 else &"SUB_REPENT")
	shouts += 1


func _on_died(a: CombatActor) -> void:
	if a != _bearer or cross_down:
		return
	cross_down = true
	director.say(&"SUB_CROSS_FALLS")
	for o: CombatActor in director.actors:
		if is_instance_valid(o) and o.is_alive() and o != a:
			var b: PenitentBrain = o.brain as PenitentBrain
			if b != null:
				b.kneel(tuning.penitent_cross_kneel_s)


func stats() -> Dictionary:
	var kneels: int = 0
	var raged: int = 0
	for a: CombatActor in director.actors:
		var b: PenitentBrain = a.brain as PenitentBrain if is_instance_valid(a) else null
		if b != null:
			kneels += b.kneels_made
			raged += 1 if b.enraged else 0
	return {"noticed": noticed, "cross_down": cross_down, "kneels": kneels, "raged": raged}
