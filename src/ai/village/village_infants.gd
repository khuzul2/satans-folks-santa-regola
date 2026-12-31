class_name VillageInfants
extends RefCounted
## The infants' days (studio/village/plan-children.md, "Infants"), for VillageDirector. An infant is no actor: it is in its
## mother's arms or in the cradle at home, never both. The mother is a grown woman of its house, worked out per valley. She
## takes it up only at home and only to stand by her door at midday and of an evening (the one way of `build_days`). She takes it
## nowhere while the player has a weapon drawn near or anybody is alarmed; when either comes she goes home with it, and while she
## has it nothing can hurt her. It goes into or out of the cradle only while the player cannot see the cradle. A mother who dies is followed by
## nobody: the infant stays in its cradle, in the care of who `VillageChildren.parent_of` names. Nothing of it is saved.
## The arms (InfantInArms) and the cradle (Cradle) are scenes of their own; where a file is not there, the days run without the picture.

const ARMS_PATH: String = "res://scenes/props/village/infant_in_arms.tscn"
const CRADLE_PATH: String = "res://scenes/props/village/cradle.tscn"
const CRADLE_INFANT: String = "Infant"                  # the cradle's marker of the infant
const CARRY: Array[StringName] = [&"rest", &"talk", &"pray"]   # no work that wants both hands, no table, no market
const SPELL: StringName = &"rest"
const CALM_EVERY: int = 15
## Points of the cradle (in its own space) one of which must be in sight for it to count as seen: the infant and its four corners.
const CRADLE_SIGHT: Array[Vector3] = [Vector3(0.0, 0.35, 0.0), Vector3(-0.2, 0.45, -0.35), Vector3(0.2, 0.45, -0.35),
		Vector3(-0.2, 0.45, 0.35), Vector3(0.2, 0.45, 0.35)]

static var arms_override: PackedScene = null            # tests' stand-ins
static var cradle_override: PackedScene = null


class Mother:
	var id: StringName
	var infant: StringName
	var held: bool = false
	var calm: bool = true
	var day: Array[ScheduleRules.Leg] = []              # her day with the doorstep spells in it: used while she has the infant
	var door: StringName = &""                          # the place by her door
	var arms: Node3D = null
	var cradle: Node3D = null


var director: VillageDirector
var mothers: Dictionary[StringName, Mother] = {}        # by the mother's id
var _by_infant: Dictionary[StringName, Mother] = {}
var _homes: Dictionary[StringName, StringName] = {}     # infant -> its home place
var _cradles: Dictionary[StringName, Node3D] = {}       # infant -> its cradle
var _cradles_made: bool = false
var _tuning: VillageTuning


func _init(p_director: VillageDirector, tuning: VillageTuning) -> void:
	director = p_director
	_tuning = tuning


# --- who --------------------------------------------------------------------------------------------------------------

## The mother of each infant: of the grown women of the house, dead or living (she does not change when somebody dies), one
## neither old nor among the youngest grown before those, then who has the most of a day to have a child beside her. Nobody who
## could be the object of Lust. A house with no woman: none, and the infant stays in its cradle.
func pick_mothers() -> void:
	var ids: Array = director.children.infants.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for id: StringName in ids:
		var home: StringName = director.children.infants[id].home
		_homes[id] = home
		var best: VillageDirector.Person = null
		var best_rank: float = -INF
		for p: VillageDirector.Person in director._people:
			if p.child or p.watch or mothers.has(p.id) or VillageChildren.house_of(p.home) != VillageChildren.house_of(home) \
					or director.looks.sex_of(p.id) != "f" or p.def.can_lust:
				continue
			var rank: float = director.children._score(p) - (100000.0 if p.old else 0.0) - (10000.0 if p.younger else 0.0) \
					+ (20000.0 if not _with_spells(p, StringName(VillageChildren.DOOR_PREFIX + VillageChildren.house_of(home))).is_empty() else 0.0)
			if rank > best_rank or (rank == best_rank and String(p.id) < String(best.id)):
				best = p
				best_rank = rank
		if best != null:
			var mother: Mother = Mother.new()
			mother.id = best.id
			mother.infant = id
			mother.door = StringName(VillageChildren.DOOR_PREFIX + VillageChildren.house_of(home))
			mothers[best.id] = mother
			_by_infant[id] = mother


## Her written day, and with it the steps to her door.
func build_days() -> void:
	for id: StringName in mothers:
		var p: VillageDirector.Person = director._person(id)
		mothers[id].day = p.day.duplicate()
		mothers[id].day.append_array(_with_spells(p, mothers[id].door))


## The ways to her door and back, wherever the day has her at home long enough by daylight.
func _with_spells(p: VillageDirector.Person, door: StringName) -> Array[ScheduleRules.Leg]:
	var out: Array[ScheduleRules.Leg] = []
	if not director._places.has(door):
		return out
	var cycle: float = Clock.tuning.cycle_real_s
	var from_s: float = ClockRules.seconds_of_hour(_tuning.infant_out_from_hour, Clock.tuning)
	var to_s: float = ClockRules.seconds_of_hour(_tuning.infant_out_to_hour, Clock.tuning)
	var out_walk: float = director.children._walk_s(p.home, door, p.speed)
	var back_walk: float = director.children._walk_s(door, p.home, p.speed)
	for i: int in range(p.day.size()):
		var leg: ScheduleRules.Leg = p.day[i]
		if leg.to_place != p.home or leg.activity == ScheduleRules.ACTIVITY_SLEEP:
			continue
		var arrive: float = fposmod(leg.depart_s + leg.travel_s, cycle)
		var next: float = arrive + fposmod(p.day[(i + 1) % p.day.size()].depart_s - arrive, cycle)
		var out_s: float = maxf(arrive + _tuning.infant_margin_s, from_s)
		var back_s: float = minf(minf(next - _tuning.infant_margin_s, to_s) - back_walk, out_s + out_walk + _tuning.infant_stand_s)
		if back_s - out_s - out_walk < _tuning.infant_margin_s:
			continue
		out.append(director.children._leg(p.home, door, SPELL, out_s, p.speed))
		out.append(director.children._leg(door, p.home, SPELL, back_s, p.speed))
	return out


## The mother of this infant, or &"" (who may be dead).
func mother_of(infant: StringName) -> StringName:
	var mother: Mother = _by_infant.get(infant)
	return mother.id if mother != null else &""


func carries(id: StringName) -> bool:
	var mother: Mother = mothers.get(id)
	return mother != null and mother.held


## True while this infant is in somebody's arms; else it lies in its cradle.
func is_held(infant: StringName) -> bool:
	var mother: Mother = _by_infant.get(infant)
	return mother != null and mother.held


func cradle_of(infant: StringName) -> Node3D:
	return _cradles.get(infant)


# --- the day ------------------------------------------------------------------------------------------------------------

func day_of(p: VillageDirector.Person) -> Array[ScheduleRules.Leg]:
	var mother: Mother = mothers.get(p.id)
	return mother.day if mother != null and mother.held else p.day


## True while she has the infant and may not be out with it: something is wrong, or her day would take it where it cannot go.
func keeps_home(p: VillageDirector.Person, now_s: float) -> bool:
	var mother: Mother = mothers.get(p.id)
	if mother == null or not mother.held:
		return false
	return not mother.calm or not _may_go(p, mother, now_s + VillageDirector.DOOR_LEAD_S)


func stands_by_door(p: VillageDirector.Person, place: StringName) -> bool:
	var mother: Mother = mothers.get(p.id)
	return mother != null and mother.door == place


func died(id: StringName) -> void:
	var mother: Mother = mothers.get(id)
	if mother != null and mother.held:
		_put_down(mother, director._person(id))


## Takes up and lays down, before the day is read.
func tick(_delta: float, tick_n: int, now_s: float, resync: bool) -> void:
	for id: StringName in mothers:
		var mother: Mother = mothers[id]
		var p: VillageDirector.Person = director._person(id)
		if p.dead or not director._places.has(p.home) or p.errand != null:      # called to the well: the infant stays in its cradle
			continue
		if resync or tick_n % CALM_EVERY == 0:
			mother.calm = _calm(p)
		# gone to a burial with it and her body taken away: it would be nowhere
		if mother.held and p.away and p.body == null and _unwatched(mother):
			_put_down(mother, p)
		if p.slot == null and not resync:
			continue
		var at_home: bool = _at_home(p)
		var soon: PlaceSlot = ScheduleRules.slot_at(mother.day, now_s + VillageDirector.DOOR_LEAD_S, Clock.tuning.cycle_real_s)
		var going: bool = soon.to_place != p.home and _may_go(p, mother, now_s + VillageDirector.DOOR_LEAD_S)
		if resync:
			# a load or a jump of the clock, behind its fade: as the day has it, unless somebody is looking at her
			if p.body == null or director.unseen(p.body.global_position):
				var now: PlaceSlot = ScheduleRules.slot_at(mother.day, now_s, Clock.tuning.cycle_real_s)
				# only a step to her door is taken up half way: of any other way nobody can say that it began with the infant
				_set_held(mother, p, mother.calm and not p.away and (now.from_place == mother.door or now.to_place == mother.door))
		elif mother.held:
			if at_home and not (going and mother.calm) and _unwatched(mother):
				_put_down(mother, p)
		elif at_home and going and mother.calm and not p.away and not director.under_candle(id) and not director.player_in_house(director._places[p.home].door_id) \
				and _unwatched(mother):
			_set_held(mother, p, true)


## In her house with no body to be seen, or with one that is not in the world yet.
func _at_home(p: VillageDirector.Person) -> bool:
	if p.slot == null or p.slot.from_place != p.home or p.slot.to_place != p.home:
		return false
	return p.body == null or p == director._making


## The infant can go into or out of the cradle: it is off the screen, or the player is outside and nothing (a shut door or
## shutter, a wall) lets them look in at it. Asked only when everything else says to switch, so the rays cost little.
func _unwatched(mother: Mother) -> bool:
	if mother.cradle == null or director.unseen(mother.cradle.global_position):
		return true
	var mine: PlaceDef = director._places.get(_homes[mother.infant])
	return not director.player_in_house(mine.door_id) and not _in_sight(mother.cradle)


## A clear line from the eye to any point of the cradle, through an open door or window. Bodies do not count: they move.
func _in_sight(cradle: Node3D) -> bool:
	var cam: Camera3D = director.get_viewport().get_camera_3d()
	if cam == null:
		return true
	var space: PhysicsDirectSpaceState3D = director.get_world_3d().direct_space_state
	for local: Vector3 in CRADLE_SIGHT:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, cradle.to_global(local),
				Layers.WORLD | Layers.DOOR)
		if space.intersect_ray(ray).is_empty():
			return true
	return false


## Whether the leg she is on at `at_s` is one the infant may come on: home, or a way from home and back again on which nothing
## is done but what is in CARRY.
func _may_go(p: VillageDirector.Person, mother: Mother, at_s: float) -> bool:
	var slot: PlaceSlot = ScheduleRules.slot_at(mother.day, at_s, Clock.tuning.cycle_real_s)
	if slot.to_place == p.home:
		return true
	var here: StringName = slot.to_place
	var leg: ScheduleRules.Leg = null
	for l: ScheduleRules.Leg in mother.day:
		if l.to_place == here and (slot.from_place == here or l.from_place == slot.from_place) \
				and (leg == null or fposmod(at_s - l.depart_s, Clock.tuning.cycle_real_s) < fposmod(at_s - leg.depart_s, Clock.tuning.cycle_real_s)):
			leg = l
	# the whole way, from where she is to her own door again
	for step: int in range(mother.day.size()):
		if leg == null or not CARRY.has(leg.activity):
			return false
		var next: ScheduleRules.Leg = null
		var wait: float = INF
		for l: ScheduleRules.Leg in mother.day:
			var until: float = fposmod(l.depart_s - leg.depart_s, Clock.tuning.cycle_real_s)
			if l != leg and l.from_place == leg.to_place and until < wait:
				next = l
				wait = until
		if next == null or next.to_place == p.home:
			return next != null
		leg = next
	return false


## Nothing is wrong: she is not frightened or struck, no muster rings, nobody flees or fights and no enemy is near, the player's
## weapon is away, and it is not so evil a time that the small stay in.
func _calm(p: VillageDirector.Person) -> bool:
	if Soul.shadow() >= _tuning.child_shadow or Game.state.run.flags.get(p.flag, 0) == 1:
		return false
	if p.brain != null and (p.brain.provoked or (p.brain.mood != null and (p.brain.mood as VillageMood).busy())):
		return false
	var home: PlaceDef = director._places.get(p.home)
	var places: Array[Vector3] = [home.outside]
	if is_instance_valid(p.body) and p != director._making:
		places.append(p.body.global_position)
	var player: Player = director.player as Player
	var armed: bool = player != null and player.combat != null and player.combat.drawn_weapon() != null
	var witness: WitnessService = WitnessService.current()
	var watch: VillageWatch = witness.watch if witness != null else null
	if watch != null and watch.muster.active:
		return false
	for at: Vector3 in places:
		if armed and director._flat(player.global_position, at) < _tuning.infant_weapon_m:
			return false
		if watch != null:
			for id: StringName in watch.moods:
				var mood: VillageMood = watch.moods[id]
				if is_instance_valid(mood.actor) and mood.busy() and director._flat(mood.actor.global_position, at) < _tuning.infant_alarm_m:
					return false
		for n: Node in director.get_tree().get_nodes_in_group(GroupNames.HOSTILE):
			var other: CombatActor = n as CombatActor
			if other != null and not other.is_dead() and director._flat(other.global_position, at) < _tuning.infant_alarm_m:
				return false
	return true


func _set_held(mother: Mother, p: VillageDirector.Person, held: bool) -> void:
	if not held:
		_put_down(mother, p)
		return
	mother.held = true
	if mother.cradle != null:
		_show_lying(mother.cradle, false)


## Out of the arms and into the cradle, in one go.
func _put_down(mother: Mother, p: VillageDirector.Person) -> void:
	mother.held = false
	if is_instance_valid(mother.arms):
		mother.arms.get_parent().remove_child(mother.arms)
		mother.arms.queue_free()
	mother.arms = null
	if p != null and is_instance_valid(p.body):
		p.body.infant_held = false
	if mother.cradle != null:
		_show_lying(mother.cradle, true)


# --- the picture ----------------------------------------------------------------------------------------------------------

## After the bodies are made: the infant in the arms of whoever has it. The scene lays its own clips over the body and looks down
## at the child now and then.
func show_them() -> void:
	if not _cradles_made and director._doors_sought:
		_make_cradles()
	for id: StringName in mothers:
		var mother: Mother = mothers[id]
		var p: VillageDirector.Person = director._person(id)
		if not mother.held or not is_instance_valid(p.body) or p == director._making or p.body.is_dead():
			continue
		var a: CombatActor = p.body
		a.infant_held = true
		if not is_instance_valid(mother.arms) or mother.arms.get_parent() != a:
			mother.arms = _instance(arms_override, ARMS_PATH)
			if mother.arms != null:
				_no_touch(mother.arms)
				a.add_child(mother.arms)


func _make_cradles() -> void:
	_cradles_made = true
	for infant: StringName in _homes:
		var home: PlaceDef = director._places.get(_homes[infant])
		var key: StringName = StringName(VillageChildren.house_of(_homes[infant]))
		if home == null or not _tuning.infant_cradles.has(key):
			continue
		var door: Door = director._doors.get(home.door_id)
		if door == null:
			continue
		var cradle: Node3D = _instance(cradle_override, CRADLE_PATH)
		if cradle == null:
			continue
		var house: Node3D = door.get_parent() as Node3D
		_no_touch(cradle)
		director.add_child(cradle)
		cradle.global_transform = house.global_transform * Transform3D(
				Basis(Vector3.UP, deg_to_rad(_tuning.infant_cradle_yaw_deg)), _tuning.infant_cradles[key])
		_cradles[infant] = cradle
		var mother: Mother = _by_infant.get(infant)
		if mother != null:
			mother.cradle = cradle
		_show_lying(cradle, mother == null or not mother.held)


func _instance(stand_in: PackedScene, path: String) -> Node3D:
	var scene: PackedScene = stand_in
	if scene == null and ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _show_lying(cradle: Node3D, lying: bool) -> void:
	var marker: Node3D = cradle.get_node_or_null(CRADLE_INFANT) as Node3D
	if marker != null:
		marker.visible = lying


## No blade, shot, fire or foot finds anything of it.
func _no_touch(root: Node3D) -> void:
	var all: Array[Node] = root.find_children("*", "CollisionObject3D", true, false)
	all.append(root)
	for n: Node in all:
		var body: CollisionObject3D = n as CollisionObject3D
		if body != null:
			body.collision_layer = 0
			body.collision_mask = 0
