class_name VillageMuster
extends RefCounted
## The watch musters (P3-140, studio/village/plan-66.md part D): after the player has killed several of the village, seen or known to
## the watch, the church bell rings and every watchman and the captain come, those off duty and asleep too (they leave by their
## door). They run to where the player was last seen or known to be. Only as many as the level allows fight at once
## (DifficultyDef.muster_at_once); the others wait on their own side, out of the fight, and one steps in when a place falls free.
## Nothing of it is saved. Owned by VillageWatch, which calls `died`, `check` and `tick`; VillageMood.begin asks `may_fight`.
## The cap holds for a while after the muster ends too (`capped`).

const BELL_CUE: StringName = &"cue_bell_full"
const AUDIO_TUNING: String = "res://content/audio/audio_tuning.tres"
const ARRANGE_S: float = 0.25
const ARRIVE_M: float = 1.0
const RUN_FROM_M: float = 3.0              # farther from their place than this: at a run
const SIDE_HOLD_M: float = 4.0             # the side they wait on is chosen anew when the player has moved this far
const SEARCH_WITHIN_M: float = 4.0         # beyond the waiting distance: they are there, and search
const STALL_S: float = 2.5                 # no headway for this long: they stand where they got to...
const STALL_M: float = 0.3
const HOLD_S: float = 3.0                  # ...this long
const LOOK_TURN_S: float = 2.5             # searching, they look another way this often

const R = VillageRules.Reaction


class Member:
	var delay_s: float = 0.0
	var goal: Vector3 = Vector3.INF
	var bearing: float = NAN
	var best_m: float = INF
	var still_s: float = 0.0
	var hold_s: float = 0.0


var watch: VillageWatch
var active: bool = false
var knows_culprit: bool = false            # somebody saw who it was: they hunt the player, else they only search the place
var known_at: Vector3 = Vector3.ZERO       # where the player was last seen or known to be
var musters: int = 0                       # since the valley was made
var members: Dictionary[StringName, Member] = {}
var bell_left: int = 0

var _died_h: Dictionary[StringName, float] = {}
var _died_at: Dictionary[StringName, Vector3] = {}
var _seen: Dictionary[StringName, bool] = {}
var _counted: Array[StringName] = []
var _quiet_s: float = 0.0                  # since a sight of the player
var _search_s: float = 0.0                 # searched without one
var _ended_h: float = -INF                 # the absolute hour the last one ended
var _arrange_s: float = 0.0
var _bell_s: float = 0.0
var _side: float = 0.0
var _side_at: Vector3 = Vector3.INF


func _init(by: VillageWatch) -> void:
	watch = by


## The player has killed one of the village at `at`. `seen`: somebody saw it done.
func died(id: StringName, at: Vector3, seen: bool) -> void:
	members.erase(id)
	if watch.tuning.muster_deaths <= 0:
		return
	_died_h[id] = Clock.absolute_hours()
	_died_at[id] = at
	_seen[id] = seen
	if active and seen:
		known_at = at
		knows_culprit = true
		_quiet_s = 0.0
		_search_s = 0.0
	check()


## Whether the dead call the watch out now.
func check() -> void:
	if _died_h.is_empty():
		return
	var known: Array[StringName] = []
	var culprit: bool = false
	var now: float = Clock.absolute_hours()
	var watchmen: Array[StringName] = _watchmen()
	for id: StringName in _died_h.keys():
		if now - _died_h[id] > watch.tuning.muster_window_h:
			_died_h.erase(id)
			continue
		var murder: StringName = StringName(VillageRules.FACT_MURDER + String(id))
		var body: StringName = StringName(VillageRules.FACT_BODY + String(id))
		var told: bool = _seen[id]
		var heard_of: bool = false
		for w: StringName in watchmen:
			var knows: Array[StringName] = Game.npc(w).knows
			told = told or knows.has(murder)
			heard_of = heard_of or knows.has(body)
		culprit = culprit or told
		if told or heard_of:
			known.append(id)
	if active:
		knows_culprit = knows_culprit or culprit     # told later who did it, with nobody new dead
	elif _ambush_runs():
		return                                       # none starts while an ambush runs: the dead call them after it
	var dead: Array[StringName] = VillageRules.muster_dead(_died_h, known, _counted, now, watch.tuning)
	if dead.is_empty():
		return
	var latest: StringName = dead[0]
	for id: StringName in dead:
		if _died_h[id] >= _died_h[latest]:
			latest = id
		if not _counted.has(id):
			_counted.append(id)
	if active:
		return
	_start(_died_at[latest], culprit)


func _ambush_runs() -> bool:
	for n: Node in watch.get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var w: WaveDirector = n as WaveDirector
		if w != null and not w.is_queued_for_deletion() and not w.is_done():
			return true
	return false


func _start(at: Vector3, culprit: bool) -> void:
	active = true
	musters += 1
	knows_culprit = culprit
	known_at = at
	_quiet_s = 0.0
	_search_s = 0.0
	_arrange_s = 0.0
	_side_at = Vector3.INF
	members.clear()
	bell_left = watch.tuning.muster_bell_strokes
	_bell_s = 0.0
	_call_the_watch()
	Log.info(&"ai", &"watch_musters", {"called": members.size(), "culprit": culprit, "hour": Clock.now_hours()})


## Every living watchman and the captain who is in the village (one who comes into it later is called then).
func _call_the_watch() -> void:
	var t: VillageTuning = watch.tuning
	var director: VillageDirector = VillageDirector.current()
	for id: StringName in _watchmen():
		if members.has(id) or (director != null and director.people().has(id) and (not director.in_village(id) or director.under_candle(id))):
			continue
		var m: Member = Member.new()
		m.delay_s = t.muster_duty_s
		if director != null and director.slot_of(id) != null:
			if director.is_asleep(id):
				m.delay_s = t.muster_wake_s
			elif not String(director.slot_of(id).activity).begins_with("watch"):
				m.delay_s = t.muster_rouse_s
		m.delay_s += float(members.size() % 4) * 0.4          # not all in step
		members[id] = m


func _watchmen() -> Array[StringName]:
	var out: Array[StringName] = []
	var director: VillageDirector = VillageDirector.current()
	if director != null:
		out.assign(director.people())
	for id: StringName in watch.moods:
		if not out.has(id):
			out.append(id)
	return out.filter(func(id: StringName) -> bool: return Game.npc(id).alive and watch.is_watchman(id))


func tick(delta: float) -> void:
	_ring(delta)
	if not active:
		return
	var player: Node3D = watch.get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	if player == null or Game.state.player.wound_points >= 9:
		finish()
		return
	var director: VillageDirector = VillageDirector.current()
	var seen_at: Vector3 = Vector3.INF
	var there: bool = false
	for id: StringName in members.keys():
		var m: Member = members[id]
		if not Game.npc(id).alive:
			members.erase(id)
			continue
		if m.delay_s > 0.0:
			m.delay_s -= delta
			continue
		var scheduled: bool = director != null and director.people().has(id)
		if scheduled:
			director.turn_out(id)
		var mood: VillageMood = watch.mood_of(id)
		if mood == null or not mood.actor.is_alive() or (scheduled and not director.is_out(id)):
			continue
		if mood.reaction != R.MUSTER and mood.reaction != R.FIGHT and mood.actor.body == CombatActor.Body.LIVE:
			_join(mood)
		if knows_culprit and mood.actor.perception.sees_target:
			seen_at = mood.actor.perception.last_known
		there = there or _flat(mood.actor.global_position, known_at) <= watch.tuning.muster_wait_m + SEARCH_WITHIN_M
	if seen_at != Vector3.INF:
		known_at = seen_at
		_quiet_s = 0.0
		_search_s = 0.0
	else:
		_quiet_s += delta
		if there:
			_search_s += delta
	_arrange_s -= delta
	if _arrange_s <= 0.0:
		_arrange_s = ARRANGE_S
		if director != null:
			_call_the_watch()
		_fill_the_fight(player)
		_arrange_the_waiting()
	if _search_s >= watch.tuning.muster_search_s or _quiet_s >= watch.tuning.muster_max_s:
		finish()


## The alarm: strokes of the church bell, close upon each other.
func _ring(delta: float) -> void:
	if bell_left <= 0:
		return
	_bell_s -= delta
	if _bell_s <= 0.0:
		_bell_s = watch.tuning.muster_bell_gap_s
		bell_left -= 1
		var audio: AudioTuning = load(AUDIO_TUNING) as AudioTuning
		Audio.play_cue(BELL_CUE, audio.bell_position)


func _join(mood: VillageMood) -> void:
	mood.gather_left_s = 0.0
	if knows_culprit:
		mood.actor.perception.alert_to(known_at)
	mood.begin(R.MUSTER)


## The state ends: everybody goes back to their round or their bed.
func finish() -> void:
	if not active:
		return
	active = false
	_ended_h = Clock.absolute_hours()
	bell_left = 0
	var director: VillageDirector = VillageDirector.current()
	for id: StringName in members:
		var mood: VillageMood = watch.mood_of(id)
		if mood != null:
			if mood.is_fighting():
				mood.stop_fight()
			elif mood.reaction == R.MUSTER:
				mood.actor.perception.suspicion = 0.0
				mood.end(watch.tuning.stare_again_s)
		if director != null:
			director.let_go(id)
	members.clear()
	Log.info(&"ai", &"watch_musters_over", {"hour": Clock.now_hours()})


# --- the fight ----------------------------------------------------------------------------------------------------------

## The watchmen fighting now, but for `but`.
func fighters(but: VillageMood = null) -> Array[VillageMood]:
	var out: Array[VillageMood] = []
	for id: StringName in watch.moods:
		var m: VillageMood = watch.moods[id]
		if m != but and m.is_watch and m.is_fighting() and is_instance_valid(m.actor) and m.actor.is_alive():
			out.append(m)
	return out


## True while the level's cap on those who fight holds: mustered, and for `muster_window_h` after it ends (the watch has not
## forgotten: who comes back at once does not meet all of them).
func capped() -> bool:
	return active or Clock.absolute_hours() - _ended_h < watch.tuning.muster_window_h


## Whether this one may go to blows now: always, but for a watchman while capped with every place taken.
func may_fight(mood: VillageMood) -> bool:
	return not mood.is_watch or not capped() or fighters(mood).size() < Difficulty.now().muster_at_once


## A watchman is struck, so the watch knows who it is and where (shot from out of sight too), and he fights back: with every
## place taken, the one farthest from the player gives theirs up.
func struck(mood: VillageMood) -> void:
	var by: Node3D = mood.actor.target()
	if active and mood.is_watch and by != null:
		knows_culprit = true
		known_at = by.global_position
		_quiet_s = 0.0
		_search_s = 0.0
	if not may_fight(mood):
		var out: Array[VillageMood] = _by_distance(fighters(mood), mood.actor.target())
		var farthest: VillageMood = out.back()
		farthest.stand_down()


func _fill_the_fight(player: Node3D) -> void:
	var cap: int = Difficulty.now().muster_at_once
	var at_it: Array[VillageMood] = _by_distance(fighters(), player)
	while at_it.size() > cap:                        # the fight was on before the muster, or the level was changed
		var last: VillageMood = at_it.pop_back()
		last.stand_down()
	if not knows_culprit or at_it.size() >= cap:
		return
	var waiting: Array[VillageMood] = []
	for id: StringName in members:
		var m: VillageMood = watch.mood_of(id)
		if m != null and m.reaction == R.MUSTER and m.actor.body == CombatActor.Body.LIVE and m.actor.perception.sees_target \
				and _flat(m.actor.global_position, player.global_position) <= watch.tuning.muster_engage_m:
			waiting.append(m)
	var room: int = cap - at_it.size()
	for m: VillageMood in _by_distance(waiting, player):
		if room <= 0:
			return
		m.begin(R.FIGHT)
		room -= 1


func _by_distance(list: Array[VillageMood], to: Node3D) -> Array[VillageMood]:
	if to != null:
		list.sort_custom(func(a: VillageMood, b: VillageMood) -> bool:
			return a.actor.global_position.distance_squared_to(to.global_position) < b.actor.global_position.distance_squared_to(to.global_position))
	return list


# --- those who wait -------------------------------------------------------------------------------------------------------

## Their places: spread over an arc on the side they stand on, in the order they stand, so that none crosses another.
func _arrange_the_waiting() -> void:
	var waiting: Array[Vector2] = []             # bearing from the player, member
	var ids: Array[StringName] = members.keys()
	var mean: Vector3 = Vector3.ZERO
	for i: int in range(ids.size()):
		var mood: VillageMood = watch.mood_of(ids[i])
		if mood != null and mood.reaction == R.MUSTER:
			var from: Vector3 = mood.actor.global_position - known_at
			from.y = 0.0
			mean += from.normalized()
			waiting.append(Vector2(atan2(from.x, from.z), i))
	if waiting.is_empty():
		return
	if mean.length() > 0.2 and (_side_at == Vector3.INF or _flat(_side_at, known_at) > SIDE_HOLD_M):
		_side = atan2(mean.x, mean.z)
		_side_at = known_at
	for k: int in range(waiting.size()):
		waiting[k].x = wrapf(waiting[k].x - _side, -PI, PI)
	waiting.sort()
	var places: Array[float] = VillageRules.wait_bearings(waiting.size(), _side, deg_to_rad(watch.tuning.muster_arc_deg))
	for k: int in range(waiting.size()):
		members[ids[int(waiting[k].y)]].bearing = places[k]


## One tick of a watchman who is mustered and not fighting (VillageMood.tick).
func step(mood: VillageMood, delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	var a: CombatActor = mood.actor
	var m: Member = members.get(a.actor_id)
	if m == null:
		_hold_back(mood, delta, player)
		return
	var at: Vector3 = a.global_position
	var bearing: float = m.bearing
	if is_nan(bearing):
		bearing = atan2(at.x - known_at.x, at.z - known_at.z)
	var goal: Vector3 = known_at + Vector3(sin(bearing), 0.0, cos(bearing)) * t.muster_wait_m
	var pressed: bool = player != null and _flat(at, player.global_position) < t.muster_keep_m
	if pressed:                                 # out of the way: straight back from the player
		var away: Vector3 = at - player.global_position
		away.y = 0.0
		goal = at + away.normalized() * 2.0
		m.hold_s = 0.0
	if a.nav != null and a._nav_has_map():
		goal = NavigationServer3D.map_get_closest_point(a.nav.get_navigation_map(), goal)
	m.goal = goal
	var left: float = _flat(at, goal)
	if m.hold_s > 0.0:
		m.hold_s -= delta
		_look(mood, a, delta)
		return
	var run: bool = left > RUN_FROM_M
	if mood.walk_to(goal, ARRIVE_M, a.archetype.run_speed if run else a.archetype.walk_speed, delta):
		m.best_m = INF
		m.still_s = 0.0
		_look(mood, a, delta)
		return
	if left < m.best_m - STALL_M or left > m.best_m + 2.0:
		m.best_m = left
		m.still_s = 0.0
		return
	m.still_s += delta
	if m.still_s >= STALL_S:                    # somebody or something is in the way: here will do for now
		m.still_s = 0.0
		m.best_m = INF
		m.hold_s = HOLD_S


## Refused a place with no muster of theirs to wait in (it is over): they stand at the waiting distance, on the side they are
## on, and step in when a place falls free. The player gone or lost, or the cap over: back to their day.
func _hold_back(mood: VillageMood, delta: float, player: Node3D) -> void:
	var t: VillageTuning = watch.tuning
	var a: CombatActor = mood.actor
	mood.lost_s = 0.0 if a.perception.sees_target else mood.lost_s + delta
	var d: float = INF if player == null else _flat(a.global_position, player.global_position)
	if not capped() or d > t.lose_m or mood.lost_s >= t.fight_max_s or Game.state.player.wound_points >= 9:
		a.perception.suspicion = 0.0
		mood.end(t.stare_again_s)
		return
	if a.perception.sees_target and d <= t.muster_engage_m and may_fight(mood):
		mood.begin(R.FIGHT)
		return
	var from: Vector3 = a.global_position - player.global_position
	from.y = 0.0
	var goal: Vector3 = player.global_position + from.normalized() * t.muster_wait_m
	if a.nav != null and a._nav_has_map():
		goal = NavigationServer3D.map_get_closest_point(a.nav.get_navigation_map(), goal)
	if d >= t.muster_keep_m and d <= t.muster_wait_m + ARRIVE_M:     # near enough: stand, do not shuffle after every step
		a.turn_toward(player.global_position, delta)
		a.play(&"idle")
	elif mood.walk_to(goal, ARRIVE_M, a.archetype.walk_speed, delta):
		a.turn_toward(player.global_position, delta)


## Faces where the player is or was; with no sight of them for a while, looks about.
func _look(mood: VillageMood, a: CombatActor, delta: float) -> void:
	var toward: Vector3 = known_at
	if _quiet_s > LOOK_TURN_S:
		var turn: float = float(int(_quiet_s / LOOK_TURN_S) * 2 + String(a.actor_id).hash() % 7) * 1.9
		toward = a.global_position + Vector3(sin(turn), 0.0, cos(turn))
	a.turn_toward(toward, delta)
	a.play(&"idle")


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
