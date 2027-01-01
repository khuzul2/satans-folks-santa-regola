class_name Rites
extends RefCounted
## Rituals in the running game (game-design.md 9.3, studio/craft/plan.md): what is known, what a finished or a spoiled one does.
## Statics over Game.state. Numbers: content/rules/rites.tres (RiteTuning).

const SMALL_HOURS: StringName = &"rit_small_hours"
const DEED_FIRST: StringName = &"deed_ritual_first"
const DEED_NEW: StringName = &"deed_ritual_new"
const DEED_REPEAT: StringName = &"deed_ritual_repeat"
const HOME_PREFIX: String = "plc_home_"
const POI_PREFIX: String = "poi_"
const DOOR_PREFIX: String = "door_"
const DOOR_SUFFIX: String = "_front"
const RNG_STREAM: StringName = &"rite"
## The demon's place is looked for in this order: behind first, then round; at the set distance, then nearer and farther.
const DEMON_TURNS_DEG: Array[float] = [0.0, 30.0, -30.0, 60.0, -60.0, 100.0, -100.0, 140.0, -140.0, 180.0]
const DEMON_SHARES: Array[float] = [1.0, 0.75, 1.3]
## RunState.flags: the day after the one whose evening used a mandrake, so that it stands again from then on.
const MANDRAKE_FLAG: StringName = &"mandrake_back_day"
## RunState.flags: the day plus one of the last harvest: one root a night, wherever it has gone since.
const HARVEST_FLAG: StringName = &"mandrake_pulled_day"
## RunState.flags of the hush (game-design.md 9.3): the day plus one on which it began, at which real second since 05:00, and the day
## plus one on which its rite was over.
const HUSH_DAY_FLAG: StringName = &"rite_hush_day"
const HUSH_FROM_FLAG: StringName = &"rite_hush_from"
const HUSH_OVER_FLAG: StringName = &"rite_hush_over_day"

static var _tuning: RiteTuning


static func tuning() -> RiteTuning:
	if _tuning == null:
		_tuning = load(RiteTuning.PATH) as RiteTuning
	return _tuning


## Whether the player is near enough that what stands at the crossroads is looked after at every tick.
static func player_near(thing: Node3D) -> bool:
	var player: Node3D = thing.get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	return player != null and player.global_position.distance_to(thing.global_position) <= tuning().refresh_near_m


## Whether the player has the whole formula.
static func knows(ritual_id: StringName) -> bool:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null:
		return false
	for half: StringName in def.formula_halves:
		if not Game.state.run.formula_halves.has(half):
			return false
	return true


## The formula is read: all its halves are the player's.
static func learn(ritual_id: StringName) -> void:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null:
		return
	for half: StringName in def.formula_halves:
		if not Game.state.run.formula_halves.has(half):
			Game.state.run.formula_halves.append(half)


static func in_hours(hour: float) -> bool:
	var t: RiteTuning = tuning()
	return hour >= t.hours_from or hour < t.hours_to


static func carries(ritual_id: StringName) -> bool:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null:
		return false
	for item: StringName in def.ingredients:
		if not Game.has_item(item, def.ingredients[item]):
			return false
	return true


## Text key of why the rite cannot be begun now, empty when it can.
static func begin_refusal(ritual_id: StringName) -> StringName:
	if not knows(ritual_id):
		return &"RITE_SAY_UNKNOWN"
	if Soul.shadow() < Content.ritual(ritual_id).min_shadow:
		return &"RITE_SAY_NOT_YET"
	if not in_hours(Clock.now_hours()):
		return &"RITE_SAY_DAY"
	if not carries(ritual_id):
		return &"RITE_SAY_LACKING"
	return &""


## Which deed this performance is (game-design.md 10): the first rite of the run, another one, or one done again.
static func deed_for(ritual_id: StringName) -> StringName:
	var counts: Dictionary[String, int] = Game.state.run.deed_counts
	var any: bool = false
	for key: String in counts:
		if key.begins_with(String(DEED_FIRST) + ":"):
			any = true
	if not any:
		return DEED_FIRST
	if counts.has("%s:%s" % [DEED_FIRST, ritual_id]) or counts.has("%s:%s" % [DEED_NEW, ritual_id]):
		return DEED_REPEAT
	return DEED_NEW


## The rite has taken hold: the first digging of the mandrake, or the first scratching of the ring. Once a night; asked again it
## changes nothing.
static func begin_hush() -> void:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	if flags.get(HUSH_DAY_FLAG, 0) == Clock.day() + 1:
		return
	flags[HUSH_DAY_FLAG] = Clock.day() + 1
	flags[HUSH_FROM_FLAG] = roundi(_night_s())


## Something in the dark lets the rite be finished: no new ambush begins, a tell waits, and the wolves that are not yet biting
## stand off and circle. Until the rite is done or spoiled, or `hush_s` have passed.
static func is_hushed() -> bool:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	var today: int = Clock.day() + 1
	var from_s: int = flags.get(HUSH_FROM_FLAG, 0)
	return flags.get(HUSH_DAY_FLAG, 0) == today and flags.get(HUSH_OVER_FLAG, 0) != today and _night_s() - float(from_s) < tuning().hush_s


## Real seconds since 05:00.
static func _night_s() -> float:
	return ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning)


static func _end_hush() -> void:
	Game.state.run.flags[HUSH_OVER_FLAG] = Clock.day() + 1


## The rite is finished at `at`; `house` is the chosen home (R1).
static func complete(ritual_id: StringName, house: StringName, at: Vector3) -> void:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null or not carries(ritual_id):
		return
	for item: StringName in def.ingredients:
		Game.take_item(item, def.ingredients[item])
	var run: RunState = Game.state.run
	if def.ingredients.has(tuning().mandrake_item):
		run.flags[MANDRAKE_FLAG] = Clock.day() + 1
	Soul.commit_deed(deed_for(ritual_id), at, _witnesses(at), ritual_id)
	if ritual_id == SMALL_HOURS and house != &"":
		run.sleeping_house = house
		run.sleeping_until = float(Clock.day() + 1) * 24.0      # absolute hours count from 05:00: the next dawn
	_end_hush()
	Journal.note_rite(true, house)
	_follows(ritual_id, true, at)


## The rite is spoiled at `at`.
static func botch(ritual_id: StringName, at: Vector3) -> void:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null:
		return
	var t: RiteTuning = tuning()
	var demon: bool = Soul.shadow() >= t.demon_from_shadow       # before anything is booked or raised
	if not t.botch_keeps_things:
		for item: StringName in def.ingredients:
			Game.take_item(item, def.ingredients[item])
	Soul.grant_random_mark()
	if demon:
		spawn_demon(at)
	_end_hush()
	Journal.note_rite(false, ritual_id)
	_follows(ritual_id, false, at)


## R1: whether the household of this home (plc_home_...) sleeps under the candle now. Homes behind one door are one house.
static func is_house_asleep(place_id: StringName) -> bool:
	var run: RunState = Game.state.run
	if place_id == &"" or run.sleeping_house == &"" or Clock.absolute_hours() >= run.sleeping_until:
		return false
	return run.sleeping_house == place_id or _same_door(run.sleeping_house, place_id)


## Whether this door leads into the house that sleeps: its lock is a simple one for the night.
static func door_asleep(door_id: StringName) -> bool:
	var run: RunState = Game.state.run
	if run.sleeping_house == &"" or Clock.absolute_hours() >= run.sleeping_until or not Content.has_def(run.sleeping_house):
		return false
	var place: PlaceDef = Content.get_def(run.sleeping_house) as PlaceDef
	return place != null and place.door_id == door_id


## The homes that may be named: somebody of the household lives and is in the village, and the player has been by the house.
static func known_homes() -> Array[StringName]:
	var out: Array[StringName] = []
	var director: VillageDirector = VillageDirector.current()
	if director == null:
		return out
	for id: StringName in director.people():
		var home: PlaceDef = director.home_of(id)
		if home == null or not home.indoors or out.has(home.id) or not director.in_village(id) or not Game.npc(id).alive:
			continue
		if home_seen(home.id, home.door_id):
			out.append(home.id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


static func home_seen(home_id: StringName, door_id: StringName) -> bool:
	var seen: Dictionary[StringName, int] = Game.state.run.places_seen
	var by_name: String = POI_PREFIX + String(home_id).trim_prefix(HOME_PREFIX)
	var by_door: String = POI_PREFIX + String(door_id).trim_prefix(DOOR_PREFIX).trim_suffix(DOOR_SUFFIX)
	return seen.has(StringName(by_name)) or seen.has(StringName(by_door))


static func home_name_key(home_id: StringName) -> StringName:
	return StringName("RITE_HOUSE_" + String(home_id).trim_prefix(HOME_PREFIX).to_upper())


## One lesser demon, unbound, behind the chanter. (The night ambushes may offer a better way to bring it.)
static func spawn_demon(at: Vector3) -> CombatActor:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var player: Player = tree.get_first_node_in_group(GroupNames.PLAYER) as Player
	if player == null:
		return null
	var where: Vector3 = demon_place(player, at)
	return EnemySpawner.spawn(player.get_parent(), tuning().demon_actor, where, true, player.global_position)


## Good ground of the valley (ValleyGround: not a roof, a wall, a thicket or holy ground), behind the chanter if there is
## any there, else round them. Off the valley's ground (the practice yard), straight behind at their own height.
static func demon_place(player: Player, at: Vector3) -> Vector3:
	var back: Vector3 = player.global_transform.basis.z
	back.y = 0.0
	back = back.normalized()
	var far_m: float = tuning().demon_distance_m
	var field: HeightField = HeightField.shared()
	if field != null and absf(at.y - field.height_at(at.x, at.z)) < 2.0:
		var ground: ValleyGround = ValleyGround.new()
		ground.stand_in = player
		var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
		for share: float in DEMON_SHARES:
			for turn_deg: float in DEMON_TURNS_DEG:
				var spot: Vector3 = ground.ground_at(space, at + back.rotated(Vector3.UP, deg_to_rad(turn_deg)) * far_m * share)
				if spot != Vector3.INF:
					return spot
	var where: Vector3 = at + back * far_m
	where.y = at.y
	return where


static func _same_door(a: StringName, b: StringName) -> bool:
	if not Content.has_def(a) or not Content.has_def(b):
		return false
	var one: PlaceDef = Content.get_def(a) as PlaceDef
	var other: PlaceDef = Content.get_def(b) as PlaceDef
	return one != null and other != null and one.door_id != &"" and one.door_id == other.door_id \
			and String(b).begins_with(HOME_PREFIX)


static func _witnesses(at: Vector3) -> int:
	var service: WitnessService = WitnessService.current()
	return service.count(at + Vector3.UP * tuning().witness_eye_m, Enums.WitnessKind.SIGHT) if service != null else 0


## What follows a rite, done or spoiled.
static func _follows(ritual_id: StringName, ok: bool, at: Vector3) -> void:
	var t: RiteTuning = tuning()
	Game.state.run.last_rite = {"id": String(ritual_id), "x": at.x, "y": at.y, "z": at.z, "at": Clock.absolute_hours(), "ok": ok}
	Bus.ritual_finished.emit(ritual_id, ok)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var miclet: MicletDirector = MicletDirector.current(tree)
	if miclet != null and Soul.shadow() <= t.miclet_max_shadow:
		miclet.ask_to_stand(at, t.miclet_ask_s, t.miclet_near_weight)
	var village: VillageDirector = VillageDirector.current()
	if village != null and village.dogs != null:
		village.dogs.howl(at, t.dog_howl_m, t.dog_howl_cue)
