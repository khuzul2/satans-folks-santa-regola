class_name WaveController
extends RefCounted
## The rules of one kind of night ambush that are not the director's (P3-F, game-design.md 8.8): the perk of the Straw Men, the Penitents,
## the Mob and the Three Sisters. The WaveDirector owns the tell, the mist, the bursts and the end of the wave; its controller hears of every
## body that comes in (`on_spawn`) and every one that dies (`on_died`), is ticked while the wave fights, and may say who the bot should
## go for. The base does nothing: the four older kinds have no controller.

var director: WaveDirector
var tuning: AmbushTuning


static func create(id: StringName) -> WaveController:
	match id:
		&"straw":
			return StrawController.new()
		&"penitents":
			return PenitentController.new()
		&"mob":
			return MobController.new()
		&"sisters":
			return SisterController.new()
	return WaveController.new()


func begin(d: WaveDirector) -> void:
	director = d
	tuning = d.tuning
	_begin()


func tick(delta: float) -> void:
	_tick(delta)


func on_spawn(a: CombatActor) -> void:
	_on_spawn(a)


func on_died(a: CombatActor) -> void:
	_on_died(a)


## The wave is over (or freed): whatever the controller put into the world goes.
func finish() -> void:
	_finish()


## Who a player who knows the rules goes for first, or null for the nearest. `actors` = the wave's bodies, `from` = where the player stands.
func preferred_target(_actors: Array[CombatActor], _from: Vector3) -> CombatActor:
	return null


## What the controller did, for tests and the bot's report.
func stats() -> Dictionary:
	return {}


func _begin() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _on_spawn(_a: CombatActor) -> void:
	pass


func _on_died(_a: CombatActor) -> void:
	pass


func _finish() -> void:
	pass


func is_actor(a: CombatActor, def_id: StringName) -> bool:
	return a != null and a.actor_def != null and a.actor_def.id == def_id


func alive_of(def_id: StringName) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for a: CombatActor in director.actors:
		if is_instance_valid(a) and a.is_alive() and is_actor(a, def_id):
			out.append(a)
	return out
