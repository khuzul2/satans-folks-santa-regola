class_name SisterController
extends WaveController
## The Three Sisters (game-design.md 8.8): three lights stand round the player in a triangle and a sister stands in each as the wave starts. They
## can only be killed in the order they appeared: a blow on any but the first alive does nothing and the lullaby rises. The next sister's light burns
## bright. The thralls fight until the last sister is dead; then they fall as if asleep.

var order: Array[CombatActor] = []        # the sisters in the order they appeared
var denied: int = 0                       # blows out of order, for tests
var lullaby_db: float = 0.0
var thralls_slept: int = 0
var _lights: Dictionary[int, OmniLight3D] = {}
var _lullaby_left_s: float = 0.0
var _all_down: bool = false
var _time_s: float = 0.0
var _said_rise: bool = false
var _last_rise_s: float = -100.0


func _on_spawn(a: CombatActor) -> void:
	if is_actor(a, &"en_sister"):
		var i: int = order.size()
		order.append(a)
		var spots: Array[Vector3] = director.tell.marks if director.tell != null else []
		if i < spots.size() and not a.staged:          # LOOK-8: the one in the moonlight stays where she was shown
			a.global_position = spots[i]
			var d: Vector3 = director.player.global_position - spots[i]
			a.rotation.y = atan2(-d.x, -d.z)
		a.hit_gate = _gate.bind(a)
		a.hit_ward = _is_ward.bind(a)
		var light: OmniLight3D = OmniLight3D.new()
		light.light_color = Color(0.78, 0.85, 1.0, 1.0)
		light.omni_range = 5.0
		light.light_energy = 0.6
		light.shadow_enabled = false
		light.position = Vector3(0.0, 1.9, 0.0)
		a.add_child(light)
		_lights[i] = light
	elif _all_down:
		_sleep(a)


## The sister who must die next: the first of the order that still stands.
func next_sister() -> CombatActor:
	for a: CombatActor in order:
		if is_instance_valid(a) and a.is_alive():
			return a
	return null


func _is_ward(who: CombatActor) -> bool:
	return who != next_sister()


func _gate(_info: HitInfo, who: CombatActor) -> bool:
	if who == next_sister():
		return true
	denied += 1
	if _time_s - _last_rise_s < tuning.sister_lullaby_rise_gap_s:
		return false                               # P3-J: a club sweeps two sisters at once: one rise for the swing, not one for each body
	_last_rise_s = _time_s
	lullaby_db = minf(lullaby_db + tuning.sister_lullaby_rise_db, tuning.sister_lullaby_max_db)
	_lullaby_left_s = 0.0                          # it rises at once
	Audio.play_cue(&"block", who.global_position + Vector3.UP * 1.2)
	if not _said_rise:
		_said_rise = true
		director.say(&"SUB_LULLABY_RISES")
	return false


func _tick(delta: float) -> void:
	_time_s += delta
	var next: CombatActor = next_sister()
	for i: int in _lights:
		var light: OmniLight3D = _lights[i]
		if not is_instance_valid(light):
			continue
		var is_next: bool = i < order.size() and order[i] == next
		var flicker: float = 0.9 + 0.1 * sin(_time_s * 7.0 + float(i))
		light.light_energy = (tuning.sister_light_next if is_next else 0.6) * flicker
	if next != null:
		_lullaby_left_s -= delta
		if _lullaby_left_s <= 0.0:
			_lullaby_left_s = tuning.sister_lullaby_every_s
			var voice_at: CombatActor = next
			director.play_tell(&"ambush_lullaby", voice_at.global_position + Vector3.UP * 1.5, lullaby_db, 40.0)
	if _all_down:
		for a: CombatActor in director.actors:
			if is_instance_valid(a) and a.is_alive():
				_sleep(a)


func _on_died(a: CombatActor) -> void:
	if not is_actor(a, &"en_sister"):
		return
	var i: int = order.find(a)
	if _lights.has(i) and is_instance_valid(_lights[i]):
		_lights[i].light_energy = 0.0
	if order.size() >= director.elites_planned and next_sister() == null:
		_all_down = true
		director.say(&"SUB_THRALLS_SLEEP")
		for o: CombatActor in director.actors:
			if is_instance_valid(o) and o.is_alive():
				_sleep(o)


## Falls as if asleep: it is down for good, no cry.
func _sleep(a: CombatActor) -> void:
	if is_actor(a, &"en_sister") or not a.is_alive():
		return
	thralls_slept += 1
	a.die(null)


## Whoever knows the rules goes for the next sister, unless a thrall stands at their elbow. Another sister at the elbow does not count
## (AN-18): she is warded, a blow on her only raises the lullaby, so turning to her is what a player who knows the rules does not do.
func preferred_target(actors: Array[CombatActor], from: Vector3) -> CombatActor:
	var next: CombatActor = next_sister()
	if next == null:
		return null
	for a: CombatActor in actors:
		if a != next and is_instance_valid(a) and a.is_alive() and not order.has(a) and a.global_position.distance_to(from) < 2.0:
			return null
	return next


func stats() -> Dictionary:
	return {"denied": denied, "lullaby_db": lullaby_db, "slept": thralls_slept}
