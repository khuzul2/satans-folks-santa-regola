class_name VillageWatch
extends Node3D
## The village as one that notices (M3-05, M3-18): gives every person their VillageMood, keeps the bodies as evidence until
## somebody comes upon them (at the latest at Prime), books the deeds nobody else books, passes on what was seen, and locks
## doors by day when the Status is low. Made with the valley and freed with it; it owns the WitnessService.

const DEED_VIOLENCE: StringName = &"deed_violence"
const DEED_TRESPASS: StringName = &"deed_trespass"
const DEED_BLOODY: StringName = &"deed_seen_bloody"
const DEED_BODY: StringName = &"deed_body_found"
const FEAR_FLAG: StringName = &"village_fear"
const LOCKED_FLAG: String = "locked_by_day:"
const HIDING_FLAG: String = "village_hiding:"      # marks the stay-home flags that are ours, so that a load can clear them
## Marks a home this has unlocked for the day, to be locked at dusk. Kept among the doors: they outlive a run, as the door's state does.
const UNLOCKED_MARK: String = "unlocked_by_day:"
const HOME_PREFIX: String = "plc_home_"
const ATTACH_S: float = 0.25
const EYE_M: float = 1.6
const BODY_M: float = 0.3


## Somebody who lives, in the body or not.
class Person:
	var id: StringName
	var position: Vector3
	var body: CombatActor = null
	var indoors: bool = false
	var asleep: bool = false
	var candled: bool = false          # asleep under the Candle of Small Hours: deaf as well


var tuning: VillageTuning
var detection: DetectionTuning
var witness: WitnessService
var muster: VillageMuster                              # P3-140: the watch called out after a massacre
var moods: Dictionary[StringName, VillageMood] = {}

var _violence: Dictionary[StringName, float] = {}     # victim -> seconds until it is booked
var _violence_at: Dictionary[StringName, Vector3] = {}
var _violence_seen: Dictionary[StringName, int] = {}
var _booked: Dictionary[String, int] = {}             # deed and subject -> the in-game hour it was last tried
var _gone: Dictionary[StringName, float] = {}         # found bodies still lying -> seconds left
var _hiding: Dictionary[StringName, float] = {}       # fled indoors -> seconds of staying in left, once they are in
var _on_the_way: Dictionary[StringName, float] = {}   # ...and seconds since they set out
var _now_s: float = 0.0                              # since the valley was made
var _cried_s: Array[float] = []                      # when somebody last cried out
var cries_made: int = 0                              # voices raised since the valley was made
var _told_s: float = -INF                            # when the watch was last told by somebody who ran to it
var _intrusion_s: float = 0.0                        # how long somebody has walked about in a house where people sleep
var _attach_s: float = 0.0
var _find_s: float = 0.0
var _doors_s: float = 0.0
var _laid_out: bool = false
var _door_cache: Dictionary[StringName, Door] = {}


static func make(world: Node) -> VillageWatch:
	var v: VillageWatch = VillageWatch.new()
	v.name = "VillageWatch"
	world.add_child(v)
	return v


func _init() -> void:
	tuning = load(VillageTuning.PATH) as VillageTuning
	detection = load(CombatActor.DETECTION_PATH) as DetectionTuning
	muster = VillageMuster.new(self)


func _ready() -> void:
	witness = WitnessService.new()
	witness.name = "WitnessService"
	witness.watch = self
	add_child(witness)
	var places: PlaceLoader = PlaceLoader.current(get_tree())
	if places != null:
		WashSpot.place_all(places)
		BrewBench.place_all(places)
	Bus.actor_died.connect(_on_actor_died)
	Bus.bell_rang.connect(_on_bell)
	for key: StringName in Game.state.run.flags.keys():    # saved in the middle of a fright: it is over
		if String(key).begins_with(HIDING_FLAG):
			_come_out(StringName(String(key).trim_prefix(HIDING_FLAG)))


## Somebody who has fled goes indoors and stays there for a while: the director walks them through their door, as for anybody who
## keeps to the house. False where they have no house of their own to go to (no director, no schedule, or story keeps them in).
func hide_at_home(id: StringName) -> bool:
	if VillageDirector.current() == null or not VillageDirector.current().people().has(id):
		return false
	var flag: StringName = ScheduleRules.stay_home_flag(id)
	if Game.state.run.flags.has(flag) and not _hiding.has(id):
		return false
	Game.set_flag(flag)
	Game.set_flag(StringName(HIDING_FLAG + String(id)))
	_hiding[id] = tuning.hide_s
	_on_the_way[id] = 0.0
	return true


func _come_out(id: StringName) -> void:
	Game.set_flag(ScheduleRules.stay_home_flag(id), false)
	Game.set_flag(StringName(HIDING_FLAG + String(id)), false)
	_hiding.erase(id)
	_on_the_way.erase(id)


func _exit_tree() -> void:
	if Bus.actor_died.is_connected(_on_actor_died):
		Bus.actor_died.disconnect(_on_actor_died)
	if Bus.bell_rang.is_connected(_on_bell):
		Bus.bell_rang.disconnect(_on_bell)


func _physics_process(delta: float) -> void:
	if not _laid_out:
		_laid_out = true
		lay_out_bodies()
	_now_s += delta
	_attach_s -= delta
	if _attach_s <= 0.0:
		_attach_s = ATTACH_S
		attach_all()
	for id: StringName in moods.keys():
		var m: VillageMood = moods[id]
		if not is_instance_valid(m.actor) or not m.actor.is_alive():
			moods.erase(id)
		elif m.is_fighting():
			m.tick_fight(delta)
	for id: StringName in _violence.keys():
		_violence[id] -= delta
		if _violence[id] <= 0.0:
			_book_violence(id)
	_find_s -= delta
	if _find_s <= 0.0:
		_find_s = tuning.find_every_s
		_look_for_bodies()
		_cool_the_absent()
		_pass_on()
		_wake_the_sleepers()
		muster.check()
	muster.tick(delta)
	_clear_bodies(delta)
	for id: StringName in _hiding.keys():
		_on_the_way[id] += delta
		var director: VillageDirector = VillageDirector.current()
		if director == null or director.is_indoors(id):
			_hiding[id] -= delta
		if _hiding[id] <= 0.0 or _on_the_way[id] >= tuning.hide_give_up_s:
			_come_out(id)
	_doors_s -= delta
	if _doors_s <= 0.0:
		_doors_s = tuning.doors_every_s
		keep_doors()


## Every body of the village whose brain takes a mood gets one.
func attach_all() -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if not a.civil or not a.is_alive() or a.brain == null or not (&"mood" in a.brain) or a.brain.get(&"mood") != null:
			continue
		var m: VillageMood = moods[a.actor_id] if moods.has(a.actor_id) and moods[a.actor_id].actor == a else VillageMood.new(a, self)
		moods[a.actor_id] = m
		a.brain.set(&"mood", m)


func mood_of(id: StringName) -> VillageMood:
	return moods[id] if moods.has(id) and is_instance_valid(moods[id].actor) else null


# --- who is there ----------------------------------------------------------------------------------------------

## Everybody of the village who lives: with a body, and as far as the director knows of them, without.
func persons() -> Array[Person]:
	var out: Array[Person] = []
	var seen: Dictionary[StringName, bool] = {}
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if not a.is_alive() or a.dormant or not (a.civil or a.is_in_group(BurialDirector.MOURNER_GROUP)
				or (a.staged and a.actor_def.id == &"en_villager" and not a.in_wave)):   # a Mob's own are nobody's witnesses
			continue
		var p: Person = Person.new()
		p.id = a.actor_id
		p.position = a.global_position
		p.body = a
		out.append(p)
		seen[a.actor_id] = true
	var director: VillageDirector = VillageDirector.current()
	if director != null:
		for id: StringName in director.people():
			if seen.has(id) or not Game.npc(id).alive:
				continue
			var p: Person = Person.new()
			p.id = id
			p.position = director.position_of(id)
			p.indoors = director.is_indoors(id)
			p.asleep = director.is_asleep(id)
			p.candled = director.under_candle(id)
			out.append(p)
	return out


## Their definition: the body's where they have one.
func def_of(id: StringName) -> ActorDef:
	var mood: VillageMood = mood_of(id)
	return mood.actor.actor_def if mood != null else ChildRules.def_of(id)


func nearest_watch(from: CombatActor) -> CombatActor:
	var best: CombatActor = null
	for id: StringName in moods:
		var m: VillageMood = moods[id]
		if not m.is_watch or not is_instance_valid(m.actor) or m.actor == from or not m.actor.is_alive():
			continue
		if best == null or from.global_position.distance_squared_to(m.actor.global_position) < from.global_position.distance_squared_to(best.global_position):
			best = m.actor
	return best


# --- a crowd ------------------------------------------------------------------------------------------------------

## A cry of `at` heard, unless enough have just cried out (the others act without a sound).
func cry(at: Vector3) -> void:
	if not VillageRules.may_cry(_cried_s, _now_s, tuning):
		return
	cries_made += 1
	_cried_s.append(_now_s)
	if _cried_s.size() > tuning.cries_max:
		_cried_s.remove_at(0)
	Audio.play_cue(VillageMood.CUE_CRY, at)


## What `who` does in place of `next` when the others are doing it already (VillageRules.in_a_crowd).
func in_a_crowd(who: VillageMood, next: VillageRules.Reaction, distance: float,
		fear: VillageRules.Reaction = VillageRules.Reaction.NONE) -> VillageRules.Reaction:
	if next != VillageRules.Reaction.CALL_WATCH:
		return next                             # nobody to count
	var callers: int = 0
	for id: StringName in moods:
		var m: VillageMood = moods[id]
		if m != who and not m.is_watch and m.reaction == VillageRules.Reaction.CALL_WATCH:
			callers += 1
	return VillageRules.in_a_crowd(next, callers, _now_s - _told_s, distance, tuning, fear)


func gathered() -> int:
	var n: int = 0
	for id: StringName in moods:
		if moods[id].gather_left_s > 0.0:
			n += 1
	return n


# --- deeds -----------------------------------------------------------------------------------------------------

## Somebody looks at the player and minds what they see (suspicion from 40).
func noticed(flags: int) -> void:
	var phase: Enums.Phase = Clock.phase()
	if (flags & DetectionRules.G_BLOODY) != 0 and (phase == Enums.Phase.DAY or phase == Enums.Phase.DAWN):
		_book_once_an_hour(DEED_BLOODY, &"")
	if (flags & DetectionRules.G_TRESPASSING) != 0:
		var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
		var place: StringName = VillageGuilt.trespassed(player.global_position, tuning) if player != null else &""
		if place != &"":
			_book_once_an_hour(DEED_TRESPASS, place)


func _book_once_an_hour(deed: StringName, subject: StringName) -> void:
	var key: String = "%s:%s" % [deed, subject]
	var hour: int = floori(Clock.absolute_hours())
	if _booked.has(key) and _booked[key] == hour:
		return
	_booked[key] = hour
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	Soul.commit_deed(deed, player.global_position if player != null else Vector3.ZERO, 1, subject)


## The player struck one of the village. Booked once they are left alone and live; a death is booked as murder instead.
func violence(victim: CombatActor) -> void:
	var id: StringName = victim.actor_id
	var first: bool = not _violence.has(id)
	_violence[id] = tuning.violence_settle_s
	_violence_at[id] = victim.global_position
	var seers: Array[StringName] = witness.witnesses(victim.global_position, Enums.WitnessKind.SIGHT, id)
	var before: int = _violence_seen[id] if _violence_seen.has(id) else 0
	_violence_seen[id] = maxi(before, seers.size() + 1)      # the one struck saw it
	if first:
		_remember(seers, StringName(VillageRules.FACT_VIOLENCE + String(id)))
	_alarm(seers, victim.global_position, id)


## The player hurt or killed one of the flock and `seers` saw it: they take it as a blow (the watch in sight comes), and tell of it.
## Not a killing: no body to find, nothing that counts for a muster. The deed is booked by the flock.
func beast_struck(id: StringName, at: Vector3, seers: Array[StringName]) -> void:
	_remember(seers, StringName(VillageRules.FACT_VIOLENCE + String(id)))
	_alarm(seers, at, id)


## Books at once what is still waiting to be left alone (the game is being left: it must be in the save).
func settle_now() -> void:
	for id: StringName in _violence.keys():
		_book_violence(id)
	var director: VillageDirector = VillageDirector.current()
	if director != null and director.flock != null:
		director.flock.settle_now()


func _book_violence(id: StringName) -> void:
	_violence.erase(id)
	if Game.npc(id).alive:
		Soul.commit_deed(DEED_VIOLENCE, _violence_at[id], _violence_seen[id], id)
	_violence_at.erase(id)
	_violence_seen.erase(id)


func _remember(who: Array[StringName], fact: StringName) -> void:
	for id: StringName in who:
		var npc: NpcState = Game.npc(id)
		if not npc.knows.has(fact):
			npc.knows.append(fact)


func _alarm(seers: Array[StringName], at: Vector3, victim: StringName) -> void:
	for id: StringName in witness.noticers(at, Enums.WitnessKind.SIGHT, victim):
		var small: VillageMood = mood_of(id)
		if small != null and not seers.has(id) and small.actor.is_child():
			small.saw_crime()
	for id: StringName in witness.noticers(at, Enums.WitnessKind.SOUND, victim):
		var m: VillageMood = mood_of(id)
		if m != null and not seers.has(id):
			m.heard(at)
	for id: StringName in seers:
		var m: VillageMood = mood_of(id)
		if m != null:
			m.saw_crime()


# --- bodies ----------------------------------------------------------------------------------------------------

func _on_actor_died(actor_id: StringName, killer_id: StringName, witnesses: int) -> void:
	if not VillageRules.of_the_village(actor_id):
		return
	_violence.erase(actor_id)
	var body: CombatActor = _corpse(actor_id)
	if body == null:
		return
	moods.erase(actor_id)
	body.add_to_group(CombatActor.KEPT_CORPSE_GROUP)        # not taken by the corpse limit before somebody has seen it
	var e: Evidence = Evidence.new()
	e.kind = Enums.EvidenceKind.BODY
	e.position = body.global_position
	e.subject_id = actor_id
	e.created_at = Clock.absolute_hours()
	e.points_to_player = 1.0 if killer_id == &"player" and witnesses > 0 else 0.0
	e.exterior = not (killer_id == &"player" and IndoorZone.player_is_indoors())
	Game.add_evidence(e)
	if killer_id == &"player":
		var seers: Array[StringName] = witness.last_seers.duplicate()
		_remember(seers, StringName(VillageRules.FACT_MURDER + String(actor_id)))
		_remember(seers, VillageRules.SAW_KILLING)
		_alarm(seers, e.position, actor_id)
		if body.of_ambush != WaveDirector.TYPE_MOB:          # the Mob's dead call no watch out (game-design.md 8.8)
			muster.died(actor_id, e.position, not seers.is_empty())


func _corpse(id: StringName) -> CombatActor:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a.actor_id == id and a.is_dead() and not a.is_queued_for_deletion():
			return a
	return null


func unfound() -> Array[Evidence]:
	var out: Array[Evidence] = []
	for e: Evidence in Game.state.world.evidence:
		if e.kind == Enums.EvidenceKind.BODY and not e.found:
			out.append(e)
	return out


## The bodies nobody has found lie where they fell when the valley is built again (a load, back from the yard): the same
## person, dead already, nothing booked anew.
func lay_out_bodies() -> void:
	for e: Evidence in unfound():
		if not VillageRules.of_the_village(e.subject_id) or Game.npc(e.subject_id).alive or _corpse(e.subject_id) != null:
			continue
		var at: Vector3 = e.position + Vector3.UP * 0.05
		var director: VillageDirector = VillageDirector.current()
		var body: CombatActor = director.remake_body(e.subject_id, at) if director != null else null
		if body == null:
			body = _stand_in(e.subject_id, at)
		if body == null:
			continue
		body.add_to_group(CombatActor.KEPT_CORPSE_GROUP)
		body.lie_dead()
		get_tree().call_group(WeaponSpots.GROUP, &"offer_dead", body)


## A body for somebody who is not of the director's roster (a mourner).
func _stand_in(id: StringName, at: Vector3) -> CombatActor:
	var base: StringName = StringName(String(id).get_slice("#", 0))
	if not Content.has_def(base):
		return null
	var def: ActorDef = Content.actor(base).duplicate() as ActorDef
	def.weapon_id = &""
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.actor_def = def
	get_parent().add_child(a)
	a.global_position = at
	return a


## Suspicion fades for who has no body as it does for who has.
func _cool_the_absent() -> void:
	for id: StringName in Game.state.npcs:
		var npc: NpcState = Game.state.npcs[id]
		if npc.suspicion > 0.0 and mood_of(id) == null:
			npc.suspicion = DetectionRules.suspicion_after_decay(npc.suspicion, tuning.find_every_s, false, detection)


## Whoever's way passes within sight of a body finds it.
func _look_for_bodies() -> void:
	var bodies: Array[Evidence] = unfound()
	if bodies.is_empty():
		return
	var night: bool = Clock.phase() == Enums.Phase.NIGHT or Clock.phase() == Enums.Phase.DUSK
	var people: Array[Person] = persons()
	for e: Evidence in bodies:
		if _corpse(e.subject_id) == null:
			continue                                 # nothing lies there to be seen
		var reach: float = minf(DetectionRules.sight_range(night, LightProbeSampler.sample(e.position, self), false, detection), tuning.find_max_m)
		var finder: Person = null
		var best: float = reach
		for p: Person in people:
			var d: float = p.position.distance_to(e.position)
			if d > best or p.asleep or (p.indoors and e.exterior) or not ChildRules.counts_as_witness(def_of(p.id)):
				continue
			var m: VillageMood = mood_of(p.id)
			if (m != null and m.busy()) or not witness.clear_line(p.position + Vector3.UP * EYE_M, e.position + Vector3.UP * BODY_M):
				continue
			finder = p
			best = d
		if finder != null:
			find(e, finder, people)


func _on_bell(bell: Enums.Bell) -> void:
	if bell != Enums.Bell.PRIME:
		return
	var people: Array[Person] = persons()
	for e: Evidence in unfound():
		var finder: Person = null
		var best: float = INF
		for p: Person in people:
			var d: float = p.position.distance_to(e.position)
			if is_watchman(p.id):
				d -= 10000.0                     # the watch on its morning round, if one lives
			if d < best and ChildRules.counts_as_witness(def_of(p.id)):
				finder = p
				best = d
		if finder != null:
			find(e, finder, people)
	_all_told()


func find(e: Evidence, finder: Person, people: Array[Person]) -> void:
	e.found = true
	Game.state.run.flags[FEAR_FLAG] = fear() + tuning.fear_per_body
	if VillageRules.body_found_books(e.points_to_player):
		Soul.commit_deed(DEED_BODY, e.position, 1, e.subject_id)
	var only: Array[StringName] = [finder.id]
	_remember(only, StringName(VillageRules.FACT_BODY + String(e.subject_id)))
	Log.info(&"ai", &"body_found", {"body": e.subject_id, "finder": finder.id, "hour": Clock.now_hours()})
	var m: VillageMood = mood_of(finder.id)
	if m == null or _corpse(e.subject_id) == null:       # nobody runs to, or gathers round, where nothing lies
		_gone[e.subject_id] = 0.0
		return
	m.found(e.position)
	_gone[e.subject_id] = tuning.gather_s
	var near: Array[Person] = []
	for p: Person in people:
		if p.id != finder.id and p.body != null and not p.asleep and p.position.distance_to(e.position) <= tuning.gather_from_m \
				and mood_of(p.id) != null and mood_of(p.id).gather_left_s <= 0.0:
			near.append(p)
	near.sort_custom(func(a: Person, b: Person) -> bool:
		return a.position.distance_squared_to(e.position) < b.position.distance_squared_to(e.position))
	var wanted: int = mini(near.size(), Rng.stream(&"ai_village").randi_range(tuning.gather_min, tuning.gather_max))
	var count: int = VillageRules.gather_room(gathered(), wanted, tuning)
	for i: int in range(count):
		mood_of(near[i].id).gather(e.position, tuning.gather_s)


func fear() -> int:
	return Game.state.run.flags[FEAR_FLAG] if Game.state.run.flags.has(FEAR_FLAG) else 0


## A found body is taken away once its time is up and nobody is looking. One freed already (corpse limit, a rebuilt valley) is gone.
func _clear_bodies(delta: float) -> void:
	for id: StringName in _gone.keys():
		_gone[id] -= delta
		if _gone[id] > 0.0:
			continue
		var body: CombatActor = _corpse(id)
		if body != null and _seen_by_player(body.global_position):
			continue
		if body != null:
			body.queue_free()
		_gone.erase(id)


func _seen_by_player(at: Vector3) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to: Vector3 = at - cam.global_position
	return to.length() < 40.0 and not cam.is_position_behind(at) and get_viewport().get_visible_rect().has_point(cam.unproject_position(at))


# --- telling -----------------------------------------------------------------------------------------------------

func is_watchman(id: StringName) -> bool:
	var m: VillageMood = mood_of(id)
	if m != null:
		return m.is_watch
	return Content.has_def(id) and not ChildRules.is_child(Content.actor(id)) and Content.actor(id).combat_profile == VillageRules.WATCH_PROFILE


## Who knows something tells the first watchman or person met.
func _pass_on() -> void:
	var people: Array[Person] = persons()
	for p: Person in people:
		var untold: Array[StringName] = VillageRules.untold(Game.npc(p.id).knows)
		if untold.is_empty() or p.asleep:
			continue
		var hearer: Person = null
		for q: Person in people:
			if q.id == p.id or q.asleep or q.position.distance_to(p.position) > tuning.tell_m or not ChildRules.counts_as_witness(def_of(q.id)):
				continue
			if hearer == null or (is_watchman(q.id) and not is_watchman(hearer.id)):
				hearer = q
		if hearer != null:
			for fact: StringName in untold:
				VillageRules.tell(Game.npc(p.id).knows, Game.npc(hearer.id).knows, fact)


## A fleeing person who got to their refuge: a watchman there hears it (the telling does it), nobody else is needed.
func arrived_fleeing(_mood: VillageMood) -> void:
	_pass_on()


## Somebody has run to a watchman: he hears what they know and goes to see.
func called(who: VillageMood, w: CombatActor) -> void:
	_told_s = _now_s
	for fact: StringName in VillageRules.untold(Game.npc(who.actor.actor_id).knows):
		VillageRules.tell(Game.npc(who.actor.actor_id).knows, Game.npc(w.actor_id).knows, fact)
	var m: VillageMood = mood_of(w.actor_id)
	if m != null:
		m.heard(who.actor.perception.last_known if who.actor.perception.has_last_known else who.actor.global_position)


## At Prime everyone has told: every watchman knows.
func _all_told() -> void:
	var people: Array[Person] = persons()
	for p: Person in people:
		for fact: StringName in VillageRules.untold(Game.npc(p.id).knows):
			for w: Person in people:
				if w.id != p.id and is_watchman(w.id):
					VillageRules.tell(Game.npc(p.id).knows, Game.npc(w.id).knows, fact)


# --- a house broken into ----------------------------------------------------------------------------------------

## Those asleep in a house have no body to see with, but they hear somebody walking about in it: after `wake_s` (not for one who
## creeps) there is a cry, the trespass is booked and the nearest watchman comes to the door.
func _wake_the_sleepers() -> void:
	var director: VillageDirector = VillageDirector.current()
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	var night: bool = Clock.phase() == Enums.Phase.NIGHT or Clock.phase() == Enums.Phase.DUSK
	var place: StringName = VillageGuilt.trespassed(player.global_position, tuning) if player != null and night and not player.crouched else &""
	var sleeper: StringName = &""
	if place != &"" and director != null:
		for id: StringName in director.people():
			var home: PlaceDef = director.home_of(id)
			if home != null and home.id == place and director.is_asleep(id) and ChildRules.counts_as_witness(def_of(id)) \
					and not Rites.is_house_asleep(home.id):
				sleeper = id
				break
	if sleeper == &"":
		_intrusion_s = 0.0
		return
	_intrusion_s += tuning.find_every_s
	var key: String = "wake:%s" % place
	if _intrusion_s < tuning.wake_s or (_booked.has(key) and _booked[key] == Clock.day()):
		return
	_booked[key] = Clock.day()
	var house: PlaceDef = Content.get_def(place) as PlaceDef
	cry(house.position + Vector3.UP * 1.4)
	_book_once_an_hour(DEED_TRESPASS, place)
	var nearest: VillageMood = null
	for id: StringName in moods:
		var m: VillageMood = moods[id]
		if m.is_watch and is_instance_valid(m.actor) and m.actor.is_alive() and (nearest == null \
				or m.actor.global_position.distance_squared_to(house.outside) < nearest.actor.global_position.distance_squared_to(house.outside)):
			nearest = m
	if nearest != null and nearest.actor.global_position.distance_to(house.outside) <= tuning.gather_from_m:
		nearest.gather(house.outside, tuning.gather_s)
	Log.info(&"ai", &"sleepers_woken", {"place": place, "who": sleeper})


# --- doors -------------------------------------------------------------------------------------------------------

## Status -1 and lower: the houses are locked by day (not the inn, not a door that stands open or is broken). At 0 and
## better the homes people live in are unlocked by day, and locked again at dusk. Special buildings stay as they are.
func keep_doors() -> void:
	var homes: Dictionary[StringName, bool] = _homes()
	for res: Resource in Content.all_of(PlaceDef):
		var id: StringName = (res as PlaceDef).door_id
		if id != &"":
			_keep(id, homes.has(id))


## The same for one door, at once (the director has just locked it behind somebody).
func keep_door(id: StringName) -> void:
	_keep(id, _homes().has(id))


func _keep(id: StringName, home: bool) -> void:
	if tuning.never_locked.any(func(part: String) -> bool: return String(id).contains(part)):
		return
	var lock: bool = VillageRules.locks_by_day(Soul.status(), Clock.phase())
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	var doors: Dictionary[StringName, int] = Game.state.world.doors
	var key: StringName = StringName(LOCKED_FLAG + String(id))
	var mark: StringName = StringName(UNLOCKED_MARK + String(id))
	var state: int = doors.get(id, Enums.DoorState.CLOSED)
	if lock:
		if state == Enums.DoorState.CLOSED:
			if doors.has(mark):
				doors.erase(mark)                   # it is only as it was before the day
			else:
				flags[key] = 1
			_set_door(id, Enums.DoorState.LOCKED)
	elif home and VillageRules.unlocks_by_day(Soul.status(), Clock.phase()) and _may_unlock(id):
		if flags.has(key):
			flags.erase(key)                        # unlocked before the village locked it
			if state == Enums.DoorState.LOCKED:
				_set_door(id, Enums.DoorState.CLOSED)
		elif state == Enums.DoorState.LOCKED:
			doors[mark] = 1
			_set_door(id, Enums.DoorState.CLOSED)
	elif doors.has(mark):
		var director: VillageDirector = VillageDirector.current()
		if state == Enums.DoorState.OPEN or (director != null and director.player_in_house(id)):
			return                                  # locked once it is shut, and never on the player inside
		if state == Enums.DoorState.CLOSED:
			_set_door(id, Enums.DoorState.LOCKED)
		doors.erase(mark)
	elif flags.has(key):
		if state == Enums.DoorState.LOCKED:
			_set_door(id, Enums.DoorState.CLOSED)
		flags.erase(key)


## The front doors of the homes somebody still lives in.
func _homes() -> Dictionary[StringName, bool]:
	var out: Dictionary[StringName, bool] = {}
	var director: VillageDirector = VillageDirector.current()
	if director != null:
		for id: StringName in director.people():
			var home: PlaceDef = director.home_of(id)
			if home != null and home.indoors and home.door_id != &"":
				out[home.door_id] = true
		return out
	for res: Resource in Content.all_of(PlaceDef):
		var place: PlaceDef = res as PlaceDef
		if String(place.id).begins_with(HOME_PREFIX) and place.indoors and place.door_id != &"":
			out[place.door_id] = true
	return out


## An ordinary house door: nothing special, no key, no strong lock.
func _may_unlock(id: StringName) -> bool:
	if tuning.never_unlocked.any(func(part: String) -> bool: return String(id).contains(part)):
		return false
	var door: Door = _door(id)
	return door != null and door.locked and door.key_id == &"" and door.strength == LockRules.Strength.SIMPLE


## The director's door, else one found once in the tree (a search of the whole valley is a quarter of a second).
func _door(id: StringName) -> Door:
	var director: VillageDirector = VillageDirector.current()
	if director != null and director.door_of(id) != null:
		return director.door_of(id)
	if not _door_cache.has(id) or not is_instance_valid(_door_cache[id]):
		_door_cache.clear()
		for n: Node in get_tree().root.find_children("*", "Door", true, false):
			_door_cache[(n as Door).door_id] = n as Door
	return _door_cache.get(id)


func _set_door(id: StringName, state: Enums.DoorState) -> void:
	Game.state.world.doors[id] = state
	var door: Door = _door(id)
	if door != null:
		door.set_state(state)
