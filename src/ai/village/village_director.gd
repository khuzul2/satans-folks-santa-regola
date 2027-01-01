class_name VillageDirector
extends Node3D
## The people of the village and their day (M3-06, M3-09; studio/village/plan.md). A node of the valley, made by GameMain and freed with it.
## Where everybody is at any hour is the pure rule (ScheduleRules) over the schedules, the places and the baked routes; this gives a body to
## those who are out of doors and near enough, walks it where the rule says, and takes it in and out through its door.
## The calm ones farther off are light (VillageLight): moved along their way here, their own tick asleep.
## Who has no body: the dead, those indoors, those too far away. Who digs or mourns at a grave is held by BurialDirector.

const GROUP: StringName = &"village_director"
const ROUTES_PATH: String = "res://content/world/village_routes.res"
const PLACE_PREFIX: String = "plc_"
const BODY_LIMIT: int = 24                  # architecture.md 7: full actors, everybody's
const ALL_BODIES: int = 96                  # ...and bodies, the light ones with them (plan-66: 66 souls)
const IDLE_EVERY: int = 6                   # the day of who has no body, or a light one, is read every sixth tick, in turns
const FULL_M: float = 40.0                  # nearer: animated every tick
const REDUCED_TICKS: int = 4                # farther: every fourth (15 Hz)
const BODY_M: float = 120.0                 # out of doors and this near: a body
const DROP_M: float = 135.0                 # ...taken away beyond this
const FOG_M: float = 90.0                   # beyond this nothing is seen to appear or go
const NEVER_UNSEEN_M: float = 6.0
const CATCH_UP_MAX: float = 1.4             # the walk clip's limit
const CATCH_UP_PER_M: float = 0.25          # extra speed for every metre behind
const SQUEEZE_BEHIND_M: float = 1.2
const CARROT_M: float = 0.7
const CARROT_LATE_M: float = 0.8           # ...and up to this much further for one that is behind (somebody stood in its way as it set out)
const CARROT_NEAR_DOOR_M: float = 0.25      # by an open leaf the way is followed closely: no cutting the corner through it
const BY_DOOR_M: float = 2.4
const AT_M: float = 0.35
const CHILD_WAITS_M: float = 0.65        # ...and a child who has stopped there goes on when it is this far ahead (below CARROT_M)
const DOOR_PAST_M: float = 1.5              # how far past the door plane one stands before it is shut
const IN_M: float = 0.25
const DOOR_CLEAR_M: float = 1.75            # out of the reach of the swinging leaf, from the hinge
const DOOR_PATIENCE_S: float = 20.0
const LEAF_CLEAR_M: float = 0.32            # a body keeps its middle this far off a door leaf
const LEAF_STEP_M: float = 0.8              # how far ahead one looks for a leaf on the move
const LEAF_PAST_M: float = 0.3              # beyond the leaf's end (and its clearance) on the way round it
const JUST_LEFT_M: float = 5.0
const SET_APART_M: float = 0.8
const SET_APART: Array[float] = [0.0, -0.9, 0.9, -1.8, 1.8, -2.7, 2.7]
const SPOT_R_MIN: float = 0.75
const SPOT_R_MAX: float = 1.6
const UNDER_CANDLE_FLAG: String = "under_candle:"  # RunState.flags: the dawn day of the candle that took this person
const DOOR_LEAD_S: float = 4.0              # somebody indoors gets up this long before the hour, so as to be on the way at it
const JUMP_HOURS: float = 0.1               # the clock moved more than this in one tick: set, not passed
const LATE_EVERY: int = 15                  # whether anybody still looks at who was left where they were then (Person.late)
const SPEED_SPREAD: float = 0.06
const ERRAND: StringName = &"regola"        # the activity of one more leg that is no part of anybody's day (the Regola)
const ERRAND_PREFIX: String = "plc_errand_"
const ERRAND_STEP_M: float = 1.5            # no two points of an errand's way are farther apart, as in the baked routes
const ERRAND_REACH_M: float = 0.6           # a mesh path that ends farther than this from where it should is no path
const ERRAND_AT_M: float = 1.2              # this near the spot one has come
const ERRAND_STAND_M: float = 0.05          # ...and walks on to this near: 0.2 m short on both sides, two neighbours would stand in each other
const VERTEX_M: float = 0.3                 # a route's point this near a place's `outside` is that point
const SIGHT_UP_M: Array[float] = [1.6, 0.9]  # the head and the middle of who may be seen
const SPOT_CLEAR_R: float = 0.36
const SPOT_GAP_M: float = 0.8               # between two who stand at one place
const SPOT_FLOOR_M: float = 0.4
const SPOT_RINGS: Array[float] = [1.0, 0.65, 1.4, 1.8, 2.2, 2.6, 3.0, 0.0]
const SPOT_PER_RING: int = 16
const SPOT_SHARED_M: float = 11.0           # two places this near may want the same floor
const NEIGHBOUR_M: float = 4.5              # who stands this near at some hour should not wear the same body
const NEIGHBOUR_STEP_H: float = 0.25
const SAME_ROOF_WEIGHT: float = 1000.0      # two of one house in the very same look...
const SAME_WORK_WEIGHT: float = 100.0       # ...of one place of work...
const NEAR_WEIGHT: float = 10.0             # ...or a quarter of an hour side by side
const SAME_FACE_SHARE: float = 0.02         # the same face in another dye costs this share of it
const DRESS_PASSES: int = 4
const OFF_WORK: Array[StringName] = [&"sleep", &"eat", &"rest", &"pray", &"talk", &"drink"]
const NO_FOLDED_ARMS: Array[StringName] = [&"en_villager_film", &"en_folk_baker", &"en_folk_carter", &"en_folk_hunter", &"en_child_b3"]
const SIT_HIP_M: float = 0.54               # the pelvis of Sitting_Idle over the floor, on the library's legs
const TOGETHER_S: float = 10.0              # set out this near in time from one place: one beside the other
const TOGETHER_WEIGHT: float = 12.0         # ...which counts as much as this many quarter hours standing near
const START_SPREAD_S: float = 4.0
const SET_OUT_GAP_S: float = 1.2            # two who leave one place set out this far apart in time: some 1.5 m on the way
const DOOR_IN_M: float = 0.6                # this far past the front wall one is inside...
const ROOM_M: float = 4.5                   # ...and this near the common room's middle, in it
const SIT_DOWN_S: float = 1.3                # the length of Sitting_Enter
const STAND_UP_S: float = 1.0                # ...and of Sitting_Exit
const DOOR_LOST_M: float = 5.0               # farther than this from the door in hand, the going in or out is over
const STEP_BACK_M: float = DOOR_CLEAR_M + 0.25   # from the hinge: who waits for a held leaf goes no farther than this
const PLAYER_AT_DOOR_M: float = 2.2         # from the hinge: the player this near is at the door

enum Phase { OUT, EXIT_OPEN, EXIT_STEP, ENTER_OPEN, ENTER_STEP, ENTER_SHUT, WAIT_IN }

const ACTS: Dictionary[StringName, Array] = {
	&"draw": [&"act_reach", &"act_pick", &"idle"],
	&"market": [&"act_talk", &"act_arms", &"act_reach"],
	&"talk": [&"act_talk", &"act_arms"],
	&"eat": [&"act_talk", &"idle"],
	&"drink": [&"act_talk", &"act_arms", &"idle"],
	&"field": [&"act_harvest", &"act_plant", &"act_water"],
	&"garden": [&"act_plant", &"act_water"],
	&"forge": [&"act_fix", &"act_reach"],
	&"bake": [&"act_reach", &"act_pick", &"idle"],
	&"work": [&"act_reach", &"idle"],
	&"pray": [&"act_pray"],
	&"watch": [&"act_arms", &"idle"],
	&"watch_night": [&"act_lantern"],
}
const ACT_CLIPS: Dictionary[StringName, StringName] = {
	&"act_talk": &"Idle_Talking", &"act_arms": &"Idle_FoldArms", &"act_harvest": &"Farm_Harvest", &"act_plant": &"Farm_PlantSeed",
	&"act_water": &"Farm_Watering", &"act_fix": &"Fixing_Kneeling", &"act_pray": &"Kneel_Pray", &"act_reach": &"Interact",
	&"act_pick": &"PickUp_Table", &"act_lantern": &"Idle_Lantern",
	&"act_sit_down": &"Sitting_Enter", &"act_sit": &"Sitting_Idle", &"act_sit_talk": &"Sitting_Talking", &"act_sit_up": &"Sitting_Exit",
}


## One person of the roster.
class Person:
	var id: StringName
	var def: ActorDef                       # a copy of the content's: what the body wears in the village
	var arch: ArchetypeDef
	var watch: bool = false
	var day: Array[ScheduleRules.Leg] = []
	var speed: float = 1.3
	var home: StringName = &""
	var flag: StringName = &""
	var slot: PlaceSlot
	var from_id: StringName = &""           # the leg in hand
	var to_id: StringName = &""
	var broke_off: StringName = &""         # the door at which going in or out was left off, the body still inside
	var way: PackedVector3Array = PackedVector3Array()
	var way_m: float = 0.0
	var walked_m: float = 0.0               # how far along `way` the body has come
	var out_m: float = 0.0                  # where the way comes out of the house it starts in
	var in_m: float = 0.0                   # where it reaches the door of the house it ends in; else its length
	var look: int = 0                       # which look (VillageLooks.all_looks; a child: VillageLooks.child_look)
	var wear: VillageLooks.Look             # the film body (and dye, of a grown one); null: the content's own body
	var stride: float = 1.0                 # the body's legs as a share of the library's: it covers that much ground a step
	var height: float = 1.0                 # ...and its height as a share of the villager body's
	var old: bool = false
	var spot: int = 0                       # which standing spot of the destination
	var body: CombatActor
	var brain: VillagerBrain
	var phase: Phase = Phase.OUT
	var phase_s: float = 0.0
	var door: StringName = &""              # the door in hand
	var inside: Vector3 = Vector3.ZERO
	var gate: StringName = &""              # a door on the way that was opened in passing
	var dead: bool = false
	var away: bool = false                  # gone from the village for a while: no body
	var held: bool = false                  # BurialDirector moves the body itself
	var placed: bool = false                # false: the body is to be set where the rule says
	var late: bool = false                  # the clock was set while they were in view: put where they belong once they are not
	var stagger_s: float = 0.0
	var frozen_s: float = 0.0               # animation time not yet given to a far body
	var leaf_s: float = 0.0                 # how long a door leaf has held them up
	var seat: int = -1                      # the seat in hand, from the moment of stepping over the bench until standing again
	var to_bench: bool = false              # walking from the middle of the room to it
	var sat_s: float = 0.0                  # how far down: 0 standing behind the bench, SIT_DOWN_S seated
	var light: bool = false                 # VillageLight has the body; walked_m is then where on the way it is
	var slept_tick: int = 0                 # when it last took it
	var aside: Vector3 = Vector3.ZERO       # ...and how far off the way it has stepped for somebody
	var behind: bool = false                # ...and is so close behind one who goes the same way that it waits a little
	var full_until: int = 0                 # tick
	var near: bool = false
	var aimed: bool = false
	var door_near: bool = false
	var slow_reason: bool = false
	var interrupted: bool = false           # something else had the body: the way is taken up where it is when that ends
	var turned_out: bool = false            # called out by the muster (P3-140): leaves the house, and has a body however far
	var bound: bool = false                 # full because what they are doing needs it, whatever the limit
	var wishes: bool = false                # ...or full if the limit has room: they mind something
	var free: bool = false                  # light and off their way: moved by their brain, not along it
	var hidden: bool = false
	var move_s: float = 0.0
	var read_tick: int = 0                  # when `slot` was read
	var pose_s: float = 0.0
	var sense_s: float = 0.0
	var younger: bool = false               # one of the youngest grown of their house
	var child: bool = false
	var age: int = 0
	var pace: float = 1.3                   # m/s of the leg in hand: `speed`, or a child's run
	var runs: Dictionary[StringName, float] = {}     # "from>to" -> m/s of the legs a child runs
	var schedule: ScheduleDef               # an older child's day as written
	var own_home: StringName = &""          # where a child was born; `home` is where they live now
	var own_speed: float = 1.3
	var with_parent: bool = false           # a little one at their parent's side...
	var beside: int = 0                     # ...who has this spot of...
	var beside_place: StringName = &""      # ...this place
	var errand: ScheduleRules.Leg           # not null: one more leg, to a spot set at runtime, in place of the day until dismissed


static var _current: VillageDirector = null

## Set before entering the tree to use other places and routes than the content's (tests).
var places_override: Dictionary[StringName, PlaceDef] = {}
var routes: Resource = null
var player: Node3D = null
var body_limit: int = ALL_BODIES            # bodies of all actors together
var full_limit: int = BODY_LIMIT            # ...of which this many may be full (a blow or a door makes anybody full)
var levels: VillageLight
var children: VillageChildren
var nursing: VillageInfants               # who carries an infant, and the cradles
var flock: VillageFlock                     # the goats and sheep, or null (VillageFlockTuning.flock_present)
var mare: CarterMare                        # the carter's horse, or null (CarterMareTuning.present)
var ravens: VillageRavens                   # the ravens of the roofs, or null (VillageRavensTuning.present)
var hens: VillageHens                       # the hens round the coops, or null (VillageHensTuning.present)
var dogs: VillageDogs                       # the dogs of three houses, or null (VillageDogsTuning.present)

var last_usec: int = 0
var max_usec: int = 0
var made_total: int = 0

var _places: Dictionary[StringName, PlaceDef] = {}
var _at: Dictionary[StringName, Vector3] = {}            # where the way to a place ends: its spot, or in front of its door
var _ways: Dictionary[StringName, PackedVector3Array] = {}
var _people: Array[Person] = []
var looks: VillageLooks = VillageLooks.load_default()
var _by_id: Dictionary[StringName, Person] = {}
var _doors: Dictionary[StringName, Door] = {}
var _door_users: Dictionary[StringName, int] = {}
var _to_shut: Dictionary[StringName, bool] = {}          # doors left open because the player was there
var _doors_sought: bool = false
var _house_doors: Dictionary[StringName, bool] = {}
var _making: Person = null
var _door_outside: Dictionary[StringName, Vector3] = {}   # a spot on the street side of a door, from its places
var _spot_cache: Dictionary[StringName, PackedVector3Array] = {}
var _opener: Node3D = null                              # stands outside a door so that the leaf swings into the house
var _last_hours: float = -1.0
var _resync: bool = true
var _tick_n: int = 0
var _open_doors: PackedVector3Array = PackedVector3Array()   # hinges of the doors that stand open, read once a tick
var _burial_order: Array[Person] = []
var _village: VillageTuning = load(VillageTuning.PATH) as VillageTuning


static func current() -> VillageDirector:
	return _current


static func make(p_stage: Node3D, p_player: Node3D) -> VillageDirector:
	var d: VillageDirector = VillageDirector.new()
	d.name = "VillageDirector"
	d.player = p_player
	p_stage.add_child(d)
	return d


func _enter_tree() -> void:
	add_to_group(GROUP)
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
	if Bus.actor_died.is_connected(_on_actor_died):
		Bus.actor_died.disconnect(_on_actor_died)
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)


func _ready() -> void:
	Bus.actor_died.connect(_on_actor_died)
	Bus.noise_made.connect(_on_noise)
	levels = VillageLight.new(self)
	children = VillageChildren.new(self, _village)
	nursing = VillageInfants.new(self, _village)
	_opener = Node3D.new()
	_opener.name = "DoorOpener"
	add_child(_opener)
	var flock_tuning: VillageFlockTuning = load(VillageFlockTuning.PATH) as VillageFlockTuning
	if flock_tuning.flock_present:
		flock = VillageFlock.new(self, flock_tuning)       # before the roster: it has a say in the herders' days
	_load_places()
	_load_roster()
	if flock != null:
		add_child(flock)
	var mare_tuning: CarterMareTuning = load(CarterMareTuning.PATH) as CarterMareTuning
	if mare_tuning.present and _by_id.has(mare_tuning.owner_id):
		mare = CarterMare.new(self, mare_tuning)
		add_child(mare)
	var raven_tuning: VillageRavensTuning = load(VillageRavensTuning.PATH) as VillageRavensTuning
	if raven_tuning.present:
		ravens = VillageRavens.new(self, raven_tuning)
		add_child(ravens)
	var hen_tuning: VillageHensTuning = load(VillageHensTuning.PATH) as VillageHensTuning
	if hen_tuning.present:
		hens = VillageHens.new(self, hen_tuning)
		add_child(hens)
	var dog_tuning: VillageDogsTuning = load(VillageDogsTuning.PATH) as VillageDogsTuning
	if dog_tuning.present:
		dogs = VillageDogs.new(self, dog_tuning)
		add_child(dogs)
	_prewarm()


# --- the interface (M3-05) -----------------------------------------------------------------------------------------

## Everybody of the village who is alive.
func people() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Person in _people:
		if not p.dead:
			out.append(p.id)
	return out


func body_of(id: StringName) -> CombatActor:
	var p: Person = _person(id)
	return p.body if p != null and is_instance_valid(p.body) and p != _making else null


func slot_of(id: StringName) -> PlaceSlot:
	var p: Person = _person(id)
	return p.slot if p != null and not p.dead else null


func position_of(id: StringName) -> Vector3:
	var p: Person = _person(id)
	if p == null:
		return Vector3.ZERO
	if body_of(id) != null:
		return p.body.global_position
	return rule_position(id)


## Where the rule has this person now, whatever the body does.
func rule_position(id: StringName) -> Vector3:
	var p: Person = _person(id)
	if p == null or p.slot == null:
		return Vector3.ZERO
	if p.slot.from_place != p.slot.to_place:
		return ScheduleRules.point_along(p.way, p.slot.progress * p.way_m)
	var place: PlaceDef = _places.get(p.slot.to_place)
	if place == null:
		return Vector3.ZERO
	if _wants_seat(p):
		return _seat_at(p.spot, false)
	return place.position if place.indoors else _spot(p, place)


func is_indoors(id: StringName) -> bool:
	var p: Person = _person(id)
	if p == null or p.dead or p.slot == null or body_of(id) != null:
		return false
	return p.away or _standing_indoors(p)


func is_asleep(id: StringName) -> bool:
	return is_indoors(id) and slot_of(id).activity == ScheduleRules.ACTIVITY_SLEEP


## True for who is of the watch.
func is_watch(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and p.watch


## True while their day has them on watch duty, at the post or on the way to it.
func on_watch(id: StringName) -> bool:
	var p: Person = _person(id)
	if p == null or p.dead or p.slot == null:
		return false
	if p.slot.from_place == p.slot.to_place:
		return p.slot.activity == &"watch"
	for leg: ScheduleRules.Leg in p.day:
		if leg.from_place == p.slot.from_place and leg.to_place == p.slot.to_place:
			return leg.activity == &"watch"
	return false


## One more leg for this person, from where they are to `spot`, walked like any other (summon = the Regola). The way is found
## on the navigation mesh now: no route is baked for it. It begins inside their house with the door, as any leg does. With
## `arrived` they are there already (a load). Who has far to go to be there `within_s` seconds walks briskly, as far as the walk
## clip goes. False while they are going through a door: ask again.
func summon(id: StringName, spot: Vector3, facing: float, arrived: bool = false, within_s: float = 0.0) -> bool:
	var p: Person = _person(id)
	if p == null or p.dead or p.slot == null or (p.body != null and (p.phase != Phase.OUT or p.broke_off != &"" or p.gate != &"")):
		return false
	_unseat(p)
	var to_id: StringName = StringName(ERRAND_PREFIX + String(id))
	_places[to_id] = _errand_place(to_id, spot, facing)
	var from_id: StringName = p.slot.to_place
	var from: PlaceDef = _places.get(from_id)
	var way: PackedVector3Array = PackedVector3Array()
	if p.body == null and from != null and _standing_indoors(p) and _has_door(from):
		way = PackedVector3Array([from.position, _inside_of(from), from.outside])
		way.append_array(_mesh_way(from.outside, spot))
	else:
		var start: Vector3 = position_of(id)
		from_id = StringName(ERRAND_PREFIX + "from_" + String(id))
		var door: Door = _doors.get(from.door_id) if from != null and from.door_id != &"" else null
		if door != null and _behind(start, door, _inside_of(from), from.position):      # in a room: out by its door
			way = _mesh_way(start, _inside_of(from))
			way.append(from.outside)
			way.append_array(_mesh_way(from.outside, spot))
		else:
			way = _mesh_way(start, spot)
		_places[from_id] = _errand_place(from_id, start, 0.0)
	var leg: ScheduleRules.Leg = ScheduleRules.Leg.new()
	leg.from_place = from_id
	leg.to_place = to_id
	leg.activity = ERRAND
	var pace: float = p.speed if within_s <= 0.0 else clampf(_length(way) / within_s, p.speed, p.speed * CATCH_UP_MAX)
	p.runs[StringName("%s>%s" % [from_id, to_id])] = pace
	leg.travel_s = maxf(_length(way) / pace, 0.1)
	var now_s: float = ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning)
	leg.depart_s = fposmod(now_s - (leg.travel_s + 1.0 if arrived else 0.0), Clock.tuning.cycle_real_s)
	p.errand = leg
	_ways[StringName("%s>%s" % [from_id, to_id])] = way
	p.from_id = &""
	p.to_id = &""
	if arrived:
		p.placed = false
	_read_rule(p, now_s)
	return true


## Back to their day from wherever the errand has them.
func dismiss(id: StringName) -> void:
	var p: Person = _person(id)
	if p == null or p.errand == null:
		return
	_ways.erase(StringName("%s>%s" % [p.errand.from_place, p.errand.to_place]))
	p.runs.erase(StringName("%s>%s" % [p.errand.from_place, p.errand.to_place]))
	var from_id: StringName = p.errand.from_place
	var to_id: StringName = p.errand.to_place
	p.errand = null
	p.from_id = &""
	p.to_id = &""
	_read_rule(p, ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning))
	_places.erase(to_id)
	if String(from_id).begins_with(ERRAND_PREFIX):
		_places.erase(from_id)


## The yaw to stand with at the errand's spot.
func face_summoned(id: StringName, facing: float) -> void:
	var p: Person = _person(id)
	if p != null and p.errand != null and _places.has(p.errand.to_place):
		_places[p.errand.to_place].facing = facing


func is_summoned(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and p.errand != null


## True when somebody who was summoned stands where they were called to (with no body: the rule has them there).
func has_come(id: StringName) -> bool:
	var p: Person = _person(id)
	if p == null or p.errand == null or p.slot == null or p.slot.from_place != p.slot.to_place:
		return false
	var at: PlaceDef = _places.get(p.errand.to_place)
	return at != null and (body_of(id) == null or _flat(p.body.global_position, at.position) <= ERRAND_AT_M)


func _errand_place(id: StringName, at: Vector3, facing: float) -> PlaceDef:
	var place: PlaceDef = PlaceDef.new()
	place.id = id
	place.position = at
	place.outside = at
	place.facing = facing
	return place


## The walk from `from` to `to` over the navigation mesh, set on the ground as a baked route is; the two points in a straight
## line where the mesh does not get there.
func _mesh_way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var query: NavigationPathQueryParameters3D = NavigationPathQueryParameters3D.new()
	query.map = get_world_3d().navigation_map
	query.start_position = from
	query.target_position = to
	query.path_search_max_polygons = 0        # a long way through the woods is not cut off half way
	var result: NavigationPathQueryResult3D = NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	var points: PackedVector3Array = result.path
	if points.size() < 2 or _flat(points[points.size() - 1], to) > ERRAND_REACH_M:
		return PackedVector3Array([from, to])
	points[0] = from
	points[points.size() - 1] = to
	points = _round_pits(points)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var out: PackedVector3Array = PackedVector3Array([from])
	for i: int in range(1, points.size()):
		var steps: int = maxi(1, ceili(_flat(points[i - 1], points[i]) / ERRAND_STEP_M))
		for k: int in range(1, steps + 1):
			var at: Vector3 = points[i - 1].lerp(points[i], float(k) / float(steps))
			var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 1.0, Layers.WORLD)
			var hit: Dictionary = space.intersect_ray(down)
			if not hit.is_empty():
				var floor_point: Vector3 = hit["position"]
				at.y = floor_point.y
			out.append(at)
	return out


## Nobody is walked over an open grave: round it.
func _round_pits(points: PackedVector3Array) -> PackedVector3Array:
	if PitCuts.open_rects.is_empty():
		return points
	var flat: PackedVector2Array = PackedVector2Array()
	for at: Vector3 in points:
		flat.append(Vector2(at.x, at.z))
	var round: PackedVector2Array = BurialRules.around(flat, PitCuts.open_rects)
	if round.size() == flat.size():
		return points
	var out: PackedVector3Array = PackedVector3Array()
	var y: float = points[0].y
	var k: int = 0
	for at: Vector2 in round:
		if k < flat.size() and at == flat[k]:
			y = points[k].y
			k += 1
		out.append(Vector3(at.x, y, at.y))
	return out


## True while this person is in the village: they have a body, or their day has them somewhere in it (not out of it).
func in_village(id: StringName) -> bool:
	var p: Person = _person(id)
	if p == null or p.dead or p.away:
		return false
	if body_of(id) != null:
		return true
	if p.slot == null:
		return false
	for place_id: StringName in [p.slot.from_place, p.slot.to_place]:      # without a body, on the road out of the village or in: not in it
		var place: PlaceDef = _places.get(place_id)
		if place == null or (place.indoors and not _has_door(place)):
			return false
	return true


## Called out (P3-140): somebody indoors gets a body inside their door and walks out through it; somebody out of doors with no
## body gets one however far they are. Never in view. They then stand until something else takes them.
func turn_out(id: StringName) -> void:
	var p: Person = _person(id)
	if p != null and not p.dead and not under_candle(id):
		p.turned_out = true


## Back to their day: they walk to where it says, home and to bed if it says so.
func let_go(id: StringName) -> void:
	var p: Person = _person(id)
	if p == null:
		return
	if p.turned_out and is_instance_valid(p.body) and p.slot != null and p.way.size() > 1:
		p.walked_m = _nearest_m(p, p.body.global_position, _due_m(p))     # they ran elsewhere: on from here, not from where they were called
	p.turned_out = false


## How far along their way the point nearest to `at` lies, out of doors and no farther than `end`.
func _nearest_m(p: Person, at: Vector3, end: float) -> float:
	var m: float = minf(p.out_m, end)
	var best_m: float = m
	var best: float = INF
	while true:
		var d: float = _flat(ScheduleRules.point_along(p.way, m), at)
		if d <= best + 0.05:                   # a way that doubles back: the later of the two
			best = d
			best_m = m
		if m >= end:
			break
		m = minf(m + 0.5, end)
	return best_m


## A body that is out of doors goes on from the point of its way nearest to it, no farther than `end_m` (one that ran off, or
## was sent home and out again): nobody walks back to where the way broke off, or to its start. One ahead of the rule waits there.
func _take_up(p: Person, end_m: float) -> void:
	if p.placed and is_instance_valid(p.body) and p != _making and p.phase == Phase.OUT and p.broke_off == &"" \
			and p.way.size() > 1 and p.walked_m < p.in_m - 0.01:
		p.walked_m = _nearest_m(p, p.body.global_position, end_m)


## True when this person, in the body, is at rest enough to be spoken to: at no door, not half on a bench, not called away.
func may_talk(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and not p.dead and not is_called_away(id) and p.phase == Phase.OUT and p.broke_off == &"" and p.gate == &"" \
			and (p.seat < 0 or p.sat_s >= SIT_DOWN_S)


## True while a burial or the muster wants this person, and while somebody holds their body (at a grave).
func is_called_away(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and (p.away or p.turned_out or p.held)


## True when this person stands out of doors in the body, at no door.
func is_out(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and not p.dead and body_of(id) != null and p.phase == Phase.OUT and p.broke_off == &""


## A place of the village by its id, or null.
func place_def(id: StringName) -> PlaceDef:
	return _places.get(id)


## Where somebody lives, or null (M3-05: whither they flee).
func home_of(id: StringName) -> PlaceDef:
	var p: Person = _person(id)
	return _places.get(p.home) if p != null else null


## The living grown person a child (or an infant) is with: of their house, else of the nearest household of kin; &"" for none.
func parent_of(id: StringName) -> StringName:
	return children.parent_of(id)


## The living infants: no body and no brain, only where they are kept and whose they are (`parent_of`).
func infants() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in children.infants:
		if Game.npc(id).alive and not Game.state.valley.dead_npcs.has(id):
			out.append(id)
	return out


func infant_home(id: StringName) -> PlaceDef:
	var infant: VillageChildren.Infant = children.infants.get(id)
	return _places.get(infant.home) if infant != null else null


## True while this person has an infant in their arms.
func carries(id: StringName) -> bool:
	return nursing.carries(id)


## The hook for the flock (VillageFlock): the children who are out with it now, or on their way to or from the fields.
func herders() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Person in children.kids:
		if not p.dead and p.slot != null and String(p.slot.to_place).begins_with("plc_flock_"):
			out.append(p.id)
	return out


## The door with this `door_id`, or null.
func door_of(door_id: StringName) -> Door:
	return _doors.get(door_id)


## True while the body is moved by the director and its own tick sleeps.
func is_light(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and p.light and is_instance_valid(p.body)


## True while this person is going in or out of a house.
func at_door(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and p.phase != Phase.OUT and p.phase != Phase.WAIT_IN


## True while the player stands in the house this door leads into.
func player_in_house(door_id: StringName) -> bool:
	var door: Door = _doors.get(door_id)
	if player == null or door == null:
		return false
	for place: PlaceDef in _places.values():
		if place.indoors and place.door_id == door_id:
			return _behind(player.global_position, door, _inside_of(place), place.position)
	return false


## A dead person's body again, after a load: in the world, not yet laid down (VillageWatch does that). Null for who is not
## of the roster, lives, or has a body.
func remake_body(id: StringName, at: Vector3) -> CombatActor:
	var p: Person = _person(id)
	if p == null or not p.dead or is_instance_valid(p.body):
		return null
	var a: CombatActor = _new_body(p)
	a.finish_build()
	a.global_position = at
	a.wake()
	p.body = a
	return a


# --- loading ---------------------------------------------------------------------------------------------------------

func _load_places() -> void:
	_places = places_override.duplicate()
	if _places.is_empty():
		for res: Resource in Content.all_of(PlaceDef):
			var p: PlaceDef = res as PlaceDef
			if String(p.id).begins_with(PLACE_PREFIX):
				_places[p.id] = p
	for id: StringName in _places:
		var place: PlaceDef = _places[id]
		if place.door_id != &"" and place.outside.distance_to(place.position) > 0.1:
			_door_outside[place.door_id] = place.outside
			if place.indoors:
				_house_doors[place.door_id] = true
		_at[id] = place.outside if place.indoors else place.position
	if routes == null and places_override.is_empty() and ResourceLoader.exists(ROUTES_PATH):
		routes = load(ROUTES_PATH)


func _load_roster() -> void:
	if _places.is_empty():
		return                                  # a world without places has no village
	var world_seed: int = Game.state.valley.world_seed
	var villagers: Array[Person] = []
	var defs: Array[ActorDef] = []
	var kin: Array[ActorDef] = []                  # the children: they keep their house, age and day in every valley
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		var id: String = String(def.id)
		if (id.begins_with("amb_") or id.begins_with("npc_")) and def.schedule_id != &"" and Content.has_def(def.schedule_id):
			if def.age_group != Enums.AgeGroup.CHILD:
				defs.append(def)
			elif _village.children_present and def.infant:
				children.add_infant(def)
			elif _village.children_present:
				kin.append(def)
	# by name: the content's own order is that of the names in memory, which changes with what else is loaded
	var by_name: Callable = func(a: ActorDef, b: ActorDef) -> bool: return String(a.id) < String(b.id)
	defs.sort_custom(by_name)
	kin.sort_custom(by_name)
	var days: Dictionary[StringName, StringName] = _days_of(defs, world_seed)
	for def: ActorDef in defs:
		var p: Person = _make_person(def, Content.schedule(days[def.id]), world_seed)
		p.dead = not Game.npc(def.id).alive or Game.state.valley.dead_npcs.has(def.id)
		_people.append(p)
		_by_id[p.id] = p
		if String(p.id).begins_with("amb_") and not p.watch:
			villagers.append(p)
	_dress(world_seed)                             # before the departures are spaced: the body sets the pace
	_space_departures()
	for def: ActorDef in kin:
		var p: Person = _make_person(def, Content.schedule(def.schedule_id), world_seed)
		p.dead = not Game.npc(def.id).alive or Game.state.valley.dead_npcs.has(def.id)
		_people.append(p)
		_by_id[p.id] = p
		children.kids.append(p)
	children.deal_dyes(world_seed)
	nursing.pick_mothers()
	children.refresh()
	nursing.build_days()
	var order: RandomNumberGenerator = _own_rng(world_seed, &"burial")
	while not villagers.is_empty():
		var k: int = order.randi_range(0, villagers.size() - 1)
		_burial_order.append(villagers[k])
		villagers.remove_at(k)


## Whose day is whose in this valley: those of one roof share theirs out anew by the valley's seed (the grown among themselves, the
## youngest grown among themselves, watchmen with watchmen), so families live together in every valley. The named keep their own.
func _days_of(defs: Array[ActorDef], world_seed: int) -> Dictionary[StringName, StringName]:
	var out: Dictionary[StringName, StringName] = {}
	var groups: Dictionary[StringName, Array] = {}
	for def: ActorDef in defs:
		out[def.id] = def.schedule_id
		if String(def.id).begins_with("amb_"):
			var schedule: ScheduleDef = Content.schedule(def.schedule_id)
			var key: StringName = StringName("%s|%s|%s" % [ScheduleRules.home_place(schedule), def.combat_profile, _younger_day(schedule)])
			if not groups.has(key):
				groups[key] = []
			groups[key].append(def)
	for key: StringName in groups:
		var rng: RandomNumberGenerator = _own_rng(world_seed, key)
		var left: Array[StringName] = []
		for def: ActorDef in groups[key]:
			left.append(def.schedule_id)
		for def: ActorDef in groups[key]:
			var k: int = rng.randi_range(0, left.size() - 1)
			out[def.id] = left[k]
			left.remove_at(k)
	return out


func _younger_day(schedule: ScheduleDef) -> bool:
	for entry: ScheduleEntry in schedule.entries:
		var v: VillageEntry = entry as VillageEntry
		if v != null and v.younger:
			return true
	return false


## Nobody sets out on the heels of another who leaves the same place: in the order of the clock each waits until the one before is
## SET_OUT_GAP_S on the way (their own later legs never set out before they arrive).
func _space_departures() -> void:
	var cycle: float = Clock.tuning.cycle_real_s
	var from: Dictionary[StringName, Array] = {}       # place -> [depart_s, index of the person, index of the leg]
	for i: int in range(_people.size()):
		for k: int in range(_people[i].day.size()):
			var leg: ScheduleRules.Leg = _people[i].day[k]
			if leg.travel_s <= 0.0:
				continue
			if not from.has(leg.from_place):
				from[leg.from_place] = []
			from[leg.from_place].append(Vector3(leg.depart_s, i, k))
	for place: StringName in from:
		var list: Array = from[place]
		list.sort()
		var last: float = -INF
		for entry: Vector3 in list:
			var day: Array[ScheduleRules.Leg] = _people[int(entry.y)].day
			var leg: ScheduleRules.Leg = day[int(entry.z)]
			var at: float = maxf(leg.depart_s, last + SET_OUT_GAP_S)
			if at > leg.depart_s:
				leg.depart_s = fposmod(at, cycle)
				_push_after(day, int(entry.z))
			last = at


## A leg put later must not run into the ones after it.
func _push_after(day: Array[ScheduleRules.Leg], from: int) -> void:
	var n: int = day.size()
	var cycle: float = Clock.tuning.cycle_real_s
	for step: int in range(1, n):
		var prev: ScheduleRules.Leg = day[(from + step - 1) % n]
		var next: ScheduleRules.Leg = day[(from + step) % n]
		var gap: float = fposmod(next.depart_s - prev.depart_s, cycle)
		if gap >= prev.travel_s and gap < cycle * (1.0 - ScheduleRules.EARLY_SHARE):
			return
		next.depart_s = fposmod(prev.depart_s + prev.travel_s, cycle)


## Bodies for the grown: sex and stage of life fix the family of faces and dyes, the valley's seed deals them out so that two of one
## house or place of work, or who stand or walk together, are not the same face in the same dye where the wardrobe allows it. Those with a
## body of their own (the priest, the smith, the watch...) keep it. Then each walks at the pace of their legs.
func _dress(world_seed: int) -> void:
	var near: Dictionary[int, float] = _near_each_other()
	var options: Array[Array] = []
	var order: Array[int] = []
	var rng: RandomNumberGenerator = _own_rng(world_seed, &"bodies")
	var work: Array[Dictionary] = []
	for i: int in range(_people.size()):
		options.append(looks.looks_for(_people[i].id))
		order.insert(rng.randi_range(0, order.size()), i)
		work.append(_work_places(_people[i]))
	var weight: Dictionary[int, float] = {}
	for i: int in range(_people.size()):
		for k: int in range(_people.size()):
			if i == k:
				continue
			var w: float = near.get(mini(i, k) * 1000 + maxi(i, k), 0.0) * NEAR_WEIGHT
			if _people[i].home == _people[k].home:
				w += SAME_ROOF_WEIGHT
			for place: StringName in work[i]:
				if work[k].has(place):
					w += SAME_WORK_WEIGHT
					break
			weight[i * 1000 + k] = w
	# who has the fewest to choose from first
	var turns: Array[int] = []
	for size: int in range(1, looks.all_looks().size() + 1):
		for i: int in order:
			if options[i].size() == size:
				turns.append(i)
	var used: Dictionary[StringName, int] = {}
	for turn: int in range(DRESS_PASSES):
		for i: int in turns:
			var p: Person = _people[i]
			if p.wear != null:
				used[p.wear.key()] -= 1
				used[p.wear.body] -= 1
			var best: VillageLooks.Look = null
			var best_cost: float = INF
			var first: int = rng.randi_range(0, maxi(options[i].size() - 1, 0))
			for n: int in range(options[i].size()):
				var look: VillageLooks.Look = options[i][(first + n) % options[i].size()]
				var cost: float = used.get(look.key(), 0) * 1.0 + used.get(look.body, 0) * 0.3
				for k: int in range(_people.size()):
					var other: VillageLooks.Look = _people[k].wear
					if k != i and other != null and other.body == look.body:
						cost += weight[i * 1000 + k] * (1.0 if other.dye == look.dye else SAME_FACE_SHARE)
				if cost < best_cost:
					best_cost = cost
					best = look
			p.wear = best
			if best != null:
				used[best.key()] = used.get(best.key(), 0) + 1
				used[best.body] = used.get(best.body, 0) + 1
	for p: Person in _people:
		if p.wear != null:
			_fit_body(p)


## An archetype (its own copy) for a body of this look: no other models, and reach of step and height of eyes as its size has them. Running
## and fighting speeds stay as they are (CombatActor.stride quickens the steps of the run).
static func fit_archetype(arch: ArchetypeDef, body: StringName) -> void:
	var size: Vector2 = VillageLooks.size_of(body)
	var height: float = size.y / VillageLooks.HEAD_REF_M
	arch.models = [] as Array[PackedScene]
	arch.model_candidates = [] as Array[String]
	arch.walk_speed *= size.x
	arch.eye_height *= height
	arch.body_height *= height
	var gaits: Dictionary[StringName, float] = {}
	for gait: StringName in arch.gait_speeds:
		gaits[gait] = arch.gait_speeds[gait] * size.x
	arch.gait_speeds = gaits


## Who goes home late hurries: the legs to `home` that set out from `from_hour` on are walked at `brisk` m/s (the same clip, quicker steps),
## so that short legs are in bed by the hour as long ones are. Changes those legs and gives them back.
static func hurry_home(day: Array[ScheduleRules.Leg], home: StringName, brisk: float, from_hour: float, places: Dictionary[StringName, Vector3],
		baked: Resource) -> Array[ScheduleRules.Leg]:
	var out: Array[ScheduleRules.Leg] = []
	var from_s: float = ClockRules.seconds_of_hour(from_hour, Clock.tuning)
	var cycle: float = Clock.tuning.cycle_real_s
	var late_s: float = fposmod(ClockRules.seconds_of_hour(Clock.tuning.day_phase_start_hour, Clock.tuning) - from_s, cycle)
	for leg: ScheduleRules.Leg in day:
		if leg.to_place == home and leg.from_place != home and leg.travel_s > 0.0 and fposmod(leg.depart_s - from_s, cycle) < late_s:
			leg.travel_s = ScheduleRules.walk_length(leg.from_place, leg.to_place, places, baked) / brisk
			out.append(leg)
	return out


## i * 1000 + k (i < k) -> quarter hours two spend near each other out of doors, and the times they set out together.
func _near_each_other() -> Dictionary[int, float]:
	var near: Dictionary[int, float] = {}
	var hour: float = 0.0
	while hour < 24.0:
		var now_s: float = ClockRules.seconds_of_hour(hour, Clock.tuning)
		var stands: Array[Vector3] = []
		for p: Person in _people:
			var slot: PlaceSlot = ScheduleRules.slot_at(p.day, now_s, Clock.tuning.cycle_real_s)
			var place: PlaceDef = _places.get(slot.to_place)
			var out_of_doors: bool = slot.from_place == slot.to_place and place != null and not place.indoors
			stands.append(place.position if out_of_doors else Vector3.INF)
		for i: int in range(stands.size()):
			for k: int in range(i + 1, stands.size()):
				if stands[i] != Vector3.INF and stands[k] != Vector3.INF and stands[i].distance_to(stands[k]) < NEIGHBOUR_M:
					near[i * 1000 + k] = near.get(i * 1000 + k, 0.0) + 1.0
		hour += NEIGHBOUR_STEP_H
	for i: int in range(_people.size()):
		for k: int in range(i + 1, _people.size()):
			near[i * 1000 + k] = near.get(i * 1000 + k, 0.0) + TOGETHER_WEIGHT * _set_out_together(_people[i], _people[k])
	return near


## The places a person works at, as a set.
func _work_places(p: Person) -> Dictionary:
	var out: Dictionary = {}
	for entry: ScheduleEntry in p.schedule.entries:
		if not OFF_WORK.has(entry.activity) and not String(entry.place_id).begins_with("plc_home"):
			out[entry.place_id] = true
	return out


## Scene, pace and size of a dressed person: a shorter body covers less ground a step, so it walks slower at the same rate of steps (the
## old slower still), and in a run it takes quicker steps (CombatActor.stride) at the same speed.
func _fit_body(p: Person) -> void:
	var size: Vector2 = VillageLooks.size_of(p.wear.body)
	p.stride = size.x
	p.height = size.y / VillageLooks.HEAD_REF_M
	p.old = looks.family_of(p.id).ends_with("_old")
	p.look = p.wear.index
	p.def.scene = p.wear.scene()
	var brisk: float = p.speed                              # the library's legs at this person's spread
	fit_archetype(p.arch, p.wear.body)
	p.speed *= p.stride * (_village.old_pace if p.old else 1.0)
	p.pace = p.speed
	p.own_speed = p.speed
	p.day = ScheduleRules.legs(p.schedule, _at, p.speed, Clock.tuning, routes)
	for leg: ScheduleRules.Leg in hurry_home(p.day, p.home, brisk, _village.hurry_from_hour, _at, routes):
		p.runs[StringName("%s>%s" % [leg.from_place, leg.to_place])] = brisk


## How often two set out from one place at the same time: they walk side by side.
func _set_out_together(a: Person, b: Person) -> float:
	var times: float = 0.0
	for leg: ScheduleRules.Leg in a.day:
		for other: ScheduleRules.Leg in b.day:
			if leg.travel_s > 0.0 and leg.from_place == other.from_place \
					and absf(leg.depart_s - other.depart_s) < TOGETHER_S:
				times += 1.0
	return times


## Which look somebody wears: two with one number look alike (-1: the watch, who all wear the one body).
func look_of(id: StringName) -> int:
	var p: Person = _person(id)
	return -1 if p == null or p.watch else p.look


## Takes the body of one who stands out of doors into another's hands (BurialDirector): the village neither walks nor drops it
## until `release`. Null while there is none, or they are at a door.
func hold(id: StringName) -> CombatActor:
	var p: Person = _person(id)
	if p == null or p.dead or body_of(id) == null or p.phase != Phase.OUT or p.broke_off != &"" or p.brain.provoked:
		return null
	_unseat(p)
	if p.light:
		levels.wake(p)
	p.held = true
	p.bound = true
	p.brain.goal = Vector3.INF
	p.brain.acts = []
	p.body.staged = true
	p.body.holds_place = true
	p.body.seated = true                     # not moved by physics: whoever holds it places it
	p.body.velocity = Vector3.ZERO
	return p.body


func release(id: StringName) -> void:
	var p: Person = _person(id)
	if p == null or not p.held:
		return
	p.held = false
	p.bound = false
	if is_instance_valid(p.body) and not p.body.is_dead():
		p.body.staged = false
		p.body.holds_place = false
		p.body.seated = false
		p.body._last_floor = Vector3.INF
	p.interrupted = true


func is_grown(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and not p.child


## The home place of somebody.
func house_of(id: StringName) -> StringName:
	var p: Person = _person(id)
	return p.home if p != null else &""


## True for the mother of a living infant.
func has_infant(id: StringName) -> bool:
	for infant: StringName in infants():
		if nursing.mother_of(infant) == id:
			return true
	return false


## The body and dye of a grown person, or null.
func wear_of(id: StringName) -> VillageLooks.Look:
	var p: Person = _person(id)
	return p.wear if p != null else null


## Who of the village stands at a burial (the first `count` of the living in the valley's own order): BurialDirector's mourners.
func mourner_ids(count: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Person in _burial_order:
		if out.size() < count and not p.dead:
			out.append(p.id)
	return out


func _own_rng(world_seed: int, what: StringName) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()      # its own: no saved stream is drawn from
	rng.seed = hash("%d:%s" % [world_seed, what])
	return rng


func _make_person(def: ActorDef, schedule: ScheduleDef, world_seed: int) -> Person:
	var rng: RandomNumberGenerator = _own_rng(world_seed, def.id)
	var spread: float = rng.randf_range(-SPEED_SPREAD, SPEED_SPREAD)
	var p: Person = Person.new()
	p.id = def.id
	p.watch = def.combat_profile == &"en_watchman"
	p.def = def.duplicate() as ActorDef
	var base: ArchetypeDef = Content.get_def(&"arch_watchman" if p.watch else &"arch_villager") as ArchetypeDef
	p.arch = base.duplicate() as ArchetypeDef
	var clips: Dictionary[StringName, StringName] = base.clips.duplicate()
	clips.merge(ACT_CLIPS)
	clips.merge(VillageMood.CLIPS)         # M3-05: the gestures of a reaction
	clips.merge(BurialCrew.CLIPS)          # digging and mourning (plan-graves)
	p.arch.clips = clips
	p.child = def.age_group == Enums.AgeGroup.CHILD
	p.age = def.age_years
	p.younger = _younger_day(schedule)
	if p.child:
		_dress_child(p)
	p.speed = p.arch.walk_speed * (_village.child_haste if p.child else 1.0) * (1.0 + spread)
	p.pace = p.speed
	p.own_speed = p.speed
	p.stagger_s = rng.randf_range(0.0, START_SPREAD_S)
	p.home = ScheduleRules.home_place(schedule)
	p.flag = ScheduleRules.stay_home_flag(def.id)
	p.day = ScheduleRules.legs(schedule, _at, p.speed, Clock.tuning, routes)
	p.own_home = p.home
	p.schedule = schedule
	return p


## A child's own body by sex and age, and pace and size with it (before the pace and the day are worked out).
func _dress_child(p: Person) -> void:
	p.wear = looks.child_look(p.id, VillageChildren.band_of(p.age))
	assert(p.wear != null, "%s has no sex in village_looks.tres" % p.id)
	p.look = p.wear.index
	p.def.scene = p.wear.scene()
	p.stride = children.size_archetype(p.arch, p.wear.body, p.age)
	p.height = VillageLooks.size_of(p.wear.body).y / VillageLooks.HEAD_REF_M * children.scale_of(p.age)


## The doors of the valley, looked for once: the places' scenes stay loaded as long as the valley.
func _find_doors() -> void:
	_doors_sought = true
	_doors.clear()
	var root: Node = get_parent()
	for n: Node in root.find_children("*", "AnimatableBody3D", true, false):
		var door: Door = n as Door
		if door != null:
			_doors[door.door_id] = door
			if door.door_id == _village.wide_door:
				door.open_deg = _village.wide_door_deg


## What the first body of each kind costs (its clips are made then, its model and textures read) is paid while the valley loads.
func _prewarm() -> void:
	var made: Dictionary[String, bool] = {}
	for p: Person in _people:
		var kind: String = "%s %s %s" % [p.watch, p.wear.body if p.wear != null else &"", p.wear.dye if p.wear != null else &""]
		if p.dead or made.has(kind):
			continue
		made[kind] = true
		var a: CombatActor = _new_body(p)
		a.finish_build()
		remove_child(a)
		a.queue_free()


## A body for this person, out of the world until `wake`.
func _new_body(p: Person) -> CombatActor:
	var a: CombatActor = p.def.scene.instantiate() as CombatActor
	a.fixed_id = p.id
	a.civil = true
	a.actor_def = p.def
	a.archetype = p.arch
	a.variant = 0
	a.dormant = true
	a.visible = false
	a.process_mode = Node.PROCESS_MODE_DISABLED
	if p.wear != null:
		dress_body(a, p.wear)
		a.stride = 1.0 if p.child else p.stride       # a child's run is already slowed to its legs
	if p.child:
		children.fit(a, p.age)
	TalkSpot.fit(a)
	add_child(a)
	return a


## Puts a look's dye on a body of its scene and fits capsule and navigation to its height, before it enters the tree.
static func dress_body(a: CombatActor, look: VillageLooks.Look) -> void:
	VillageLooks.dye(a.get_node("Model"), look.material())
	var height: float = VillageLooks.size_of(look.body).y / VillageLooks.HEAD_REF_M
	var shape: CollisionShape3D = a.get_node("Body") as CollisionShape3D
	var capsule: CapsuleShape3D = shape.shape.duplicate() as CapsuleShape3D
	capsule.height *= height
	shape.shape = capsule
	shape.position.y *= height
	var agent: NavigationAgent3D = a.get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if agent != null:
		agent.height *= height


# --- the tick ----------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _people.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	_tick_n += 1
	if not _doors_sought:
		_find_doors()
	var hours: float = Clock.absolute_hours()
	if _last_hours < 0.0 or hours < _last_hours - 0.001 or hours - _last_hours > JUMP_HOURS:
		_resync = true
		for p: Person in _people:
			p.placed = false
	_last_hours = hours
	var now_s: float = ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning)
	_open_doors.clear()
	for id: StringName in _doors:
		if _doors[id].is_open():
			_open_doors.append(_doors[id].global_position)
	for id: StringName in _to_shut.keys():
		var left: Door = _doors.get(id)
		if left == null or not _player_holds(id, left):
			_to_shut.erase(id)
			_close_behind(id, left)
	nursing.tick(delta, _tick_n, now_s, _resync)
	for i: int in range(_people.size()):
		var p: Person = _people[i]
		if not p.dead and (_resync or p.slot == null or (p.body != null and not p.light) or (_tick_n + i) % IDLE_EVERY == 0):
			_read_rule(p, now_s)
	levels.begin_tick(delta, _tick_n, _people)
	for i: int in range(_people.size()):
		_drive(_people[i], delta, i)
	_build_step()
	nursing.show_them()
	_resync = false
	last_usec = Time.get_ticks_usec() - t0
	max_usec = maxi(max_usec, last_usec)


func _read_rule(p: Person, now_s: float) -> void:
	p.read_tick = _tick_n
	var was: PlaceSlot = p.slot
	var was_inside: bool = _still_in_the_house(p)
	if p.errand != null:
		var one: Array[ScheduleRules.Leg] = [p.errand]
		p.slot = ScheduleRules.slot_at(one, now_s, Clock.tuning.cycle_real_s)
		p.with_parent = false
	elif Game.state.run.flags.get(p.flag, 0) == 1 or nursing.keeps_home(p, now_s):
		p.slot = _kept_home(p)
		p.with_parent = false
	else:
		var day: Array[ScheduleRules.Leg] = nursing.day_of(p)
		p.slot = ScheduleRules.slot_at(day, now_s, Clock.tuning.cycle_real_s)
		if _standing_indoors(p):
			var soon: PlaceSlot = ScheduleRules.slot_at(day, now_s + DOOR_LEAD_S, Clock.tuning.cycle_real_s)
			if soon.from_place == soon.to_place and soon.to_place != p.slot.to_place:
				soon.from_place = p.slot.to_place  # a way shorter than the lead: already arrived by then, so it is setting out
				soon.activity = ScheduleRules.ACTIVITY_WALK
			if soon.from_place != soon.to_place:
				soon.progress = 0.0
				p.slot = soon
		if p.child:
			children.mind(p)
			# a parent kept at home keeps the little one too; and in an evil time nobody under age is out without a grown person
			var grown: Person = _person(children.parent_of(p.id))
			if (p.with_parent and grown != null and Game.state.run.flags.get(grown.flag, 0) == 1) \
					or (not p.with_parent and p.age < _village.child_alone_age and Soul.shadow() >= _village.child_shadow):
				p.slot = _kept_home(p)
				p.with_parent = false
	if Rites.is_house_asleep(p.home):
		_under_the_candle(p, was_inside)
	p.pace = p.runs.get(StringName("%s>%s" % [p.slot.from_place, p.slot.to_place]), p.speed)
	var walking: bool = p.slot.from_place != p.slot.to_place
	if walking:
		if p.slot.from_place != p.from_id or p.slot.to_place != p.to_id:
			p.from_id = p.slot.from_place
			p.to_id = p.slot.to_place
			p.way = _way(p.slot.from_place, p.slot.to_place)
			p.way_m = _length(p.way)
			_trim(p)
			p.walked_m = p.out_m
			p.spot = _free_spot(p)
			# a leg that sets out as usual has only just begun; after being kept at home the body may be anywhere along it
			_take_up(p, p.in_m if was != null and was.activity == ScheduleRules.ACTIVITY_STAY_HOME else _due_m(p))
	elif p.to_id != p.slot.to_place:
		p.from_id = p.slot.from_place          # set down there with no walk (a load, a flag)
		p.to_id = p.slot.to_place
		p.way = PackedVector3Array()
		p.way_m = 0.0
		p.out_m = 0.0
		p.in_m = 0.0
		p.walked_m = 0.0
		p.spot = _free_spot(p)


## R1 (studio/craft/plan.md): whoever of the sleeping house is at home while the candle burns sleeps there until dawn, whatever
## their day says. Who is out goes on with it, and sleeps once it has brought them home.
func _under_the_candle(p: Person, was_inside: bool) -> void:
	var key: StringName = StringName(UNDER_CANDLE_FLAG + String(p.id))
	if not _caught(p):
		var due_home: bool = p.slot.from_place == p.home and p.slot.to_place == p.home
		if not due_home and not was_inside:
			return
		Game.state.run.flags[key] = _candle_dawn()        # in the save: a load finds them asleep, whatever the hour of their day
	p.slot = _kept_home(p)
	p.slot.activity = ScheduleRules.ACTIVITY_SLEEP
	p.with_parent = false
	p.turned_out = false


## In the house with no body to be seen: at home, or setting out and not yet through the door. Asked of the slot in hand.
func _still_in_the_house(p: Person) -> bool:
	if p.slot == null or p.slot.from_place != p.home or (p.body != null and p != _making):
		return false
	return p.slot.to_place == p.home or p.slot.progress * p.way_m < p.out_m


func _caught(p: Person) -> bool:
	return Game.state.run.flags.get(StringName(UNDER_CANDLE_FLAG + String(p.id)), -1) == _candle_dawn()


## The day whose dawn ends the candle that burns: a mark of an earlier one says nothing.
func _candle_dawn() -> int:
	return int(Game.state.run.sleeping_until / 24.0)


## Asleep under the Candle of Small Hours, indoors: they wake to nothing, see and hear nothing and cannot be called out.
func under_candle(id: StringName) -> bool:
	var p: Person = _person(id)
	return p != null and Rites.is_house_asleep(p.home) and _caught(p) and is_indoors(id)


func _kept_home(p: Person) -> PlaceSlot:
	var slot: PlaceSlot = PlaceSlot.new()
	slot.from_place = p.home
	slot.to_place = p.home
	slot.activity = ScheduleRules.ACTIVITY_STAY_HOME
	return slot


func _way(from_id: StringName, to_id: StringName) -> PackedVector3Array:
	var key: StringName = StringName("%s>%s" % [from_id, to_id])
	if not _ways.has(key):
		_ways[key] = ScheduleRules.walk_points(from_id, to_id, _at, routes)
	return _ways[key]


## A way starts and ends inside its houses. Bodies walk it only between the doorsteps: in and out goes through the door.
func _trim(p: Person) -> void:
	p.out_m = 0.0
	p.in_m = p.way_m
	var from: PlaceDef = _places.get(p.slot.from_place)
	var to: PlaceDef = _places.get(p.slot.to_place)
	if from != null and to != null and from.indoors and to.indoors and from.door_id == to.door_id:
		return
	var run: float = 0.0
	var found_out: bool = false
	for i: int in range(p.way.size()):
		if i > 0:
			run += p.way[i - 1].distance_to(p.way[i])
		if not found_out and from != null and from.indoors and _flat(p.way[i], from.outside) < VERTEX_M:
			p.out_m = run
			found_out = true
		if to != null and to.indoors and _flat(p.way[i], to.outside) < VERTEX_M:
			p.in_m = run


## How far along its way a body should be now: where the rule is, but not inside a house.
func _due_m(p: Person) -> float:
	if p.slot.from_place == p.slot.to_place:
		return p.in_m
	return clampf(p.slot.progress * p.way_m, p.out_m, maxf(p.out_m, p.in_m))


## Where a body is put when it is set down: the rule's place, or the doorstep while the rule is still (or already) inside.
func _set_down_at(p: Person, walked_m: float) -> Vector3:
	if p.slot.from_place != p.slot.to_place:
		return ScheduleRules.point_along(p.way, walked_m)
	return _seat_at(p.spot, true) if _wants_seat(p) else rule_position(p.id)     # never set down inside a bench


## Two who left together have the same metres behind them: whoever is set down second goes a step before or behind, never into the
## other (two in one spot push neither way).
func _clear_m(p: Person) -> float:
	var due: float = _due_m(p)
	for off: float in SET_APART:
		var m: float = clampf(due + off, p.out_m, maxf(p.out_m, p.in_m))
		var at: Vector3 = ScheduleRules.point_along(p.way, m)
		var free: bool = true
		for o: Person in _people:
			if o != p and o != _making and is_instance_valid(o.body) and _flat(o.body.global_position, at) < SET_APART_M:
				free = false
				break
		if free:
			return m
	return due


func _length(way: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, way.size()):
		total += way[i - 1].distance_to(way[i])
	return total


func _free_spot(p: Person) -> int:
	if p.with_parent:
		return p.beside
	var taken: Array[int] = []
	for o: Person in _people:
		if o != p and not o.dead and o.slot != null and not o.with_parent and o.slot.to_place == p.slot.to_place:
			taken.append(o.spot)
	var i: int = 0
	while taken.has(i):
		i += 1
	return i


## Where one of several stands at a place.
func _spot(p: Person, place: PlaceDef) -> Vector3:
	if flock != null and p.child:
		var post: Vector3 = flock.post_of(p.id, place.id)
		if post != Vector3.INF:
			return post                                    # a herder moving round the flock
	if nursing.stands_by_door(p, place.id):
		return children.beside(p, place, "nurse")             # beside the spot where a little one plays
	if p.with_parent and p.beside_place == place.id:
		return children.beside(p, place)
	if place.room_for <= 1:
		return place.position
	var spots: PackedVector3Array = _spots(place)
	return spots[p.spot % spots.size()]


## Spots round a place's middle where a body fits and can walk to from it (furniture, walls and fences left out), found once.
func _spots(place: PlaceDef) -> PackedVector3Array:
	if _spot_cache.has(place.id):
		return _spot_cache[place.id]
	_spots_before(place)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var n: int = maxi(place.room_for, 2)
	var r: float = clampf(0.6 / sin(PI / float(n)), SPOT_R_MIN, SPOT_R_MAX)
	var out: PackedVector3Array = PackedVector3Array()
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = SPOT_CLEAR_R
	body.height = 1.1
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = Layers.WORLD | Layers.DOOR | Layers.PIT
	for ring: float in SPOT_RINGS:
		var steps: int = n if is_equal_approx(ring, 1.0) else SPOT_PER_RING
		for i: int in range(steps):
			if out.size() >= n:
				break
			var a: float = place.facing + PI * 0.5 + TAU * float(i) / float(steps)
			var at: Vector3 = place.position + Vector3(sin(a), 0.0, cos(a)) * r * ring
			var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 1.0, Layers.WORLD)
			var floor_hit: Dictionary = space.intersect_ray(down)
			if not floor_hit.is_empty():
				var point: Vector3 = floor_hit["position"]
				if absf(point.y - place.position.y) > SPOT_FLOOR_M:
					continue
				at.y = point.y
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
			if not space.intersect_shape(query, 1).is_empty():
				continue
			if not _fits_from(space, query, place.position, at):
				continue
			var door: Door = _doors.get(place.door_id)
			if door != null and _in_house(place, door) and not _behind(at, door, place.position, place.position):
				continue                              # out through the doorway, or too far from the room's middle
			if door != null and _flat(door.global_position, at) < _width(door) + SPOT_CLEAR_R + 0.15:
				continue                              # in the sweep of the leaf
			var crowded: bool = false
			for other: Vector3 in out:
				crowded = crowded or _flat(other, at) < SPOT_GAP_M
			for id: StringName in _spot_cache:           # ...nor on another place's spot (the inn's floor holds two places)
				for other: Vector3 in _spot_cache[id]:
					crowded = crowded or _flat(other, at) < SPOT_GAP_M
			if _doors.has(_village.seat_door):           # ...nor where one gets on a bench: whoever stood there would bar the way to it
				for seat: int in range(_village.seats.size()):
					crowded = crowded or _flat(_seat_at(seat, true), at) < SPOT_GAP_M
			if not crowded:
				out.append(at)
	if out.is_empty():
		out.append(place.position)
	_spot_cache[place.id] = out
	return out


## Places that share a floor give up spots to each other, so they are filled in one order whoever is asked for first: the roomier
## place first, else by name. (Asked the other way round, the inn's counter took one of the common room's eight.)
func _spots_before(place: PlaceDef) -> void:
	for id: StringName in _places:
		var other: PlaceDef = _places[id]
		if other.room_for > 1 and not _spot_cache.has(id) and _ranks_before(other, place) \
				and _flat(other.position, place.position) < SPOT_SHARED_M:
			_spots(other)


func _ranks_before(a: PlaceDef, b: PlaceDef) -> bool:
	return a.room_for > b.room_for or (a.room_for == b.room_for and String(a.id) < String(b.id))


## A place in a room that people are seen in (the inn's): behind its door, seen from where the door is come to.
func _in_house(place: PlaceDef, door: Door) -> bool:
	if place.indoors or place.outside.distance_to(place.position) < 0.1:
		return false
	var inward: Vector3 = place.position - door.global_position
	var street: Vector3 = place.outside - door.global_position
	return inward.x * street.x + inward.z * street.z < 0.0


## True where a body can walk straight from a place's middle to `at`: its width is swept, a step over the floor.
func _fits_from(space: PhysicsDirectSpaceState3D, body: PhysicsShapeQueryParameters3D, from: Vector3, at: Vector3) -> bool:
	body.transform = Transform3D(Basis.IDENTITY, from + Vector3.UP * 0.95)
	body.motion = at - from
	var fraction: PackedFloat32Array = space.cast_motion(body)
	body.motion = Vector3.ZERO
	return fraction[1] >= 1.0


## The yaw to stand with: talking pairs face each other, a group faces its middle, else as the place says.
func _face(p: Person, place: PlaceDef, at: Vector3) -> float:
	if p.errand != null and place.id == p.errand.to_place:
		return place.facing
	var name: String = String(place.id)
	var other: Vector3 = place.position
	if flock != null and p.child and flock.is_herding(p.id, place.id):
		other = flock.anchor                                # their eyes on the flock
	if name.begins_with("plc_talk_"):
		var partner: StringName = StringName(name.left(-1) + ("b" if name.ends_with("a") else "a"))
		if _places.has(partner):
			other = _places[partner].position
	var d: Vector3 = other - at
	d.y = 0.0
	return place.facing if d.length() < 0.2 else atan2(-d.x, -d.z)


## A house one goes into. A place indoors without a door is beyond the village (`away`).
func _has_door(place: PlaceDef) -> bool:
	return place.indoors and place.door_id != &""


func _standing_indoors(p: Person) -> bool:
	if p.slot.from_place != p.slot.to_place:
		return false
	var place: PlaceDef = _places.get(p.slot.to_place)
	return place != null and place.indoors


# --- the body ------------------------------------------------------------------------------------------------------------

func _drive(p: Person, delta: float, index: int) -> void:
	if p.body != null and not is_instance_valid(p.body):
		p.body = null                           # the corpse limit, or somebody else's clearing
		p.light = false
		p.phase = Phase.OUT
		if _making == p:
			_making = null
	if p.dead or p == _making:
		return
	if p.body != null and p.body.is_dead():
		return
	if p.held and p.body != null:
		_animate(p, delta, index)
		return
	if p.away:
		if p.body != null and unseen(p.body.global_position):
			_drop(p)
		if p.body == null:
			return
	if p.body == null:
		if _resync or (_tick_n + index) % IDLE_EVERY == 0:
			_maybe_make(p)
		return
	if p.light and not p.turned_out and player != null and _flat(player.global_position, p.body.global_position) > DROP_M:
		_drop(p)
		return
	if p.body.health < p.body.health_max:
		Game.npc(p.id).health = p.body.health   # a wound is kept while they have no body
	if p.brain.provoked or p.brain.routine_paused:
		p.interrupted = true
	if p.late and (_tick_n + index) % LATE_EVERY == 0 and p.phase == Phase.OUT:
		if _flat(p.body.global_position, rule_position(p.id)) < AT_M * 2.0:
			p.late = false
		elif _out_of_sight(p.body.global_position):
			p.placed = false
	if levels.step(p, index):
		return
	_animate(p, delta, index)
	if (p.brain.talking or p.brain.heed_left_s > 0.0) and not p.brain.provoked:    # a talk or a word has them; a bench keeps them as they are
		if p.seat >= 0:
			_sit(p, delta)
		p.brain.goal = Vector3.INF
		_lantern(p)
		return
	if p.brain.provoked or (p.brain.mood != null and p.brain.routine_paused):
		_unseat(p)
		_break_off(p)
		p.brain.goal = Vector3.INF
		return
	if p.interrupted:
		p.interrupted = false
		_take_up(p, p.in_m)
	_lantern(p)
	if not p.placed:
		p.late = false
		_snap(p)
		if p.body == null:
			return
	match p.phase:
		Phase.OUT:
			_route(p, delta)
			if p.body != null:
				_mind_leaves(p, delta)
		_:
			_door_phase(p, delta)


func _maybe_make(p: Person) -> void:
	if _making != null or p.away:
		return
	var walking: bool = p.slot.from_place != p.slot.to_place
	var from: PlaceDef = _places.get(p.slot.from_place)
	var called_out: bool = _called_from_house(p)
	var through_door: bool = called_out or (walking and from != null and _has_door(from) and p.slot.progress * p.way_m < p.out_m + JUST_LEFT_M)
	if not called_out and (_standing_indoors(p) or (not walking and not _places.has(p.slot.to_place))):
		p.placed = true
		return
	var at: Vector3 = Vector3.INF if through_door else _set_down_at(p, _due_m(p))
	if through_door:
		at = _inside_of(from)
		if player_in_house(from.door_id) and not unseen(at):
			return                              # they do not appear in front of who is in their house
	if player != null and not p.turned_out and player.global_position.distance_to(at) > BODY_M:
		return
	if not through_door and not _resync and p.placed and not unseen(at):
		return                                  # never appears in view; behind a shut door it may
	if _bodies() >= body_limit:
		return
	var a: CombatActor = _new_body(p)
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	p.body = a
	p.brain = brain
	p.phase = Phase.OUT
	_making = p


func _called_from_house(p: Person) -> bool:
	return p.turned_out and _standing_indoors(p) and _has_door(_places[p.slot.to_place])


## One part of the body in hand a tick, so that no frame is long; then it comes into the world. After a jump of the clock or a load
## (behind a fade) a whole body a tick, so that the village is there when it lifts.
func _build_step() -> void:
	if _making == null:
		return
	if not _making.placed:
		_making.body.finish_build()
	elif _making.body.build_step():
		return
	var p: Person = _making
	_making = null
	var a: CombatActor = p.body
	var walking: bool = p.slot.from_place != p.slot.to_place
	var from: PlaceDef = _places.get(p.slot.from_place)
	var called_out: bool = _called_from_house(p)
	var through_door: bool = called_out or (walking and from != null and _has_door(from) and p.slot.progress * p.way_m < p.out_m + JUST_LEFT_M)
	if (not called_out and _standing_indoors(p)) or (through_door and player_in_house(from.door_id) and not unseen(_inside_of(from))):
		a.queue_free()
		p.body = null
		return
	var walked: float = p.in_m if called_out else (p.out_m if through_door else (_clear_m(p) if walking else p.in_m))
	a.global_position = (_inside_of(from) if through_door else _set_down_at(p, walked)) + Vector3.UP * 0.05
	a.wake()
	made_total += 1
	if Game.npc(p.id).health > 0.0:
		a.health = minf(a.health, Game.npc(p.id).health)
	p.brain.act_stagger_s = p.stagger_s
	p.brain.coming_out = called_out
	p.full_until = _tick_n + 60
	p.placed = true
	p.walked_m = walked
	if through_door:
		p.door = from.door_id
		p.inside = _inside_of(from)
		_use_door(p.door, 1)
		_begin(p, Phase.EXIT_OPEN)
	var place: PlaceDef = _places.get(p.slot.to_place)
	if walking:
		var ahead: Vector3 = ScheduleRules.point_along(p.way, p.walked_m + 1.0) - a.global_position
		a.rotation.y = atan2(-ahead.x, -ahead.z)
	elif place != null:
		a.rotation.y = _face(p, place, a.global_position)
	for z: HitZone in a.zones:
		(z.get_parent() as ZoneMount).sync_zone()


func _bodies() -> int:
	var live: int = 0
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		if (n as CombatActor).body != CombatActor.Body.DEAD:
			live += 1
	return live


func _drop(p: Person) -> void:
	p.light = false
	p.free = false
	p.bound = false
	p.seat = -1
	p.to_bench = false
	var held: StringName = p.door if p.phase != Phase.OUT else &""
	var passed: StringName = p.gate
	p.phase = Phase.OUT
	p.door = &""
	p.gate = &""
	p.broke_off = &""
	if is_instance_valid(p.body):
		remove_child(p.body)
		p.body.queue_free()
	p.body = null
	p.brain = null
	# taken off in a doorway, or past a door opened in passing (the clock was set): neither stays open
	if held != &"":
		_use_door(held, -1)
		var door: Door = _doors.get(held)
		_close_behind(held, door)
	if passed != &"" and not _people.any(func(o: Person) -> bool: return o.gate == passed):
		var opened: Door = _doors.get(passed)
		_close_behind(passed, opened)


## After a jump of the clock: the body is put where the rule says when nobody sees it go or come.
func _snap(p: Person) -> void:
	if not _out_of_sight(p.body.global_position):
		p.placed = true                         # in view: it walks there instead, until nobody looks
		p.late = true
		return
	_unseat(p)
	if _standing_indoors(p):
		_drop(p)
		p.placed = true
		return
	var walked: float = _clear_m(p) if p.slot.from_place != p.slot.to_place else p.in_m
	var at: Vector3 = _set_down_at(p, walked)
	if not _out_of_sight(at):
		p.placed = true
		p.late = true
		return
	if p.phase != Phase.OUT:
		_use_door(p.door, -1)
		var door: Door = _doors.get(p.door)
		_close_behind(p.door, door)
		p.phase = Phase.OUT
		p.door = &""
	p.body.global_position = at + Vector3.UP * 0.05
	p.body.velocity = Vector3.ZERO
	p.body._last_floor = Vector3.INF         # or it takes a lower place for a fall through the floor and puts itself back
	p.walked_m = walked
	p.placed = true


## Walk the way as the rule has it, then take the spot.
func _route(p: Person, delta: float) -> void:
	var a: CombatActor = p.body
	var brain: VillagerBrain = p.brain
	if p.turned_out:
		if p.broke_off != &"":                 # taken off in the doorway: they are still wanted outside
			_leave_again(p)
			if p.phase != Phase.OUT:
				return
		brain.goal = Vector3.INF               # out and waiting to be told where (the muster takes them within the second)
		brain.acts = []
		return
	var walking: bool = p.slot.from_place != p.slot.to_place
	var place: PlaceDef = _places.get(p.slot.to_place)
	if player != null and player.global_position.distance_to(a.global_position) > DROP_M:
		_drop(p)
		return
	if place == null:
		brain.goal = Vector3.INF
		return
	if p.broke_off != &"":
		_resume_at_door(p)
		if p.phase != Phase.OUT:
			return
	if _sit(p, delta):
		return
	var due_m: float = _due_m(p)
	brain.direct = false
	var flat: Vector2 = Vector2(a.global_position.x, a.global_position.z)
	if p.walked_m < p.in_m - 0.01:
		var carrot: Vector3 = ScheduleRules.point_along(p.way, p.walked_m)
		var lead: float = CARROT_NEAR_DOOR_M if _by_open_door(a) else CARROT_M + clampf(due_m - p.walked_m - CARROT_M, 0.0, CARROT_LATE_M)
		while p.walked_m < due_m and flat.distance_to(Vector2(carrot.x, carrot.z)) < lead:
			p.walked_m = minf(p.walked_m + 0.25, due_m)
			carrot = ScheduleRules.point_along(p.way, p.walked_m)
		var behind: float = due_m - p.walked_m
		if behind > SQUEEZE_BEHIND_M:
			brain.squeeze()                        # crowded off their way by people standing about: past them
		brain.goal = carrot
		brain.passing = true
		brain.goal_speed = p.pace * clampf(1.0 + behind * CATCH_UP_PER_M, 1.0, CATCH_UP_MAX)
		if p.child:
			brain.goal_speed = children.calm_speed(p, brain.goal_speed, behind)
		brain.acts = []
		if walking or flat.distance_to(Vector2(carrot.x, carrot.z)) >= lead:
			# a small one who has caught up with the rule lets it get ahead again, instead of stopping every few steps
			var near_m: float = CHILD_WAITS_M if p.child and brain.goal_was_met else AT_M
			brain.goal_was_met = p.walked_m >= due_m and flat.distance_to(Vector2(carrot.x, carrot.z)) < near_m
			if brain.goal_was_met:
				brain.goal = Vector3.INF
			_gate(p)
			return
		p.walked_m = p.in_m
	_gate(p)
	if place.indoors:
		if walking and p.in_m >= p.way_m - 0.01 and flat.distance_to(Vector2(place.outside.x, place.outside.z)) > AT_M * 2.0:
			brain.goal = Vector3.INF               # a way with no doorstep on it (stand-in places): wait for the hour
			return
		if flat.distance_to(Vector2(place.outside.x, place.outside.z)) > AT_M * 2.0:
			brain.goal = place.outside
			brain.passing = false
			brain.goal_speed = p.speed * CATCH_UP_MAX
			return
		if not _has_door(place):
			brain.goal = Vector3.INF               # the edge of the village: there they stay until nobody looks
			brain.acts = []
			if unseen(a.global_position):
				_drop(p)
			return
		p.door = place.door_id
		p.inside = _inside_of(place)
		_use_door(p.door, 1)
		_begin(p, Phase.ENTER_OPEN)
		return
	var spot: Vector3 = _spot(p, place)
	brain.goal = spot
	brain.passing = false
	brain.arrive_m = ERRAND_STAND_M if p.errand != null else VillagerBrain.ARRIVE_M
	var away_m: float = flat.distance_to(Vector2(spot.x, spot.z))
	brain.goal_speed = p.pace * (CATCH_UP_MAX if away_m > 2.0 else 1.0)
	if p.child:
		brain.goal_speed = children.calm_speed(p, brain.goal_speed, away_m)
	brain.face_yaw = _face(p, place, a.global_position)
	brain.acts = _acts(p, place, walking)


## The clips of what one does at this place now; none on the way.
func _acts(p: Person, place: PlaceDef, walking: bool) -> Array[StringName]:
	var activity: StringName = p.slot.activity
	if not walking and nursing.carries(p.id):
		return [&"idle"] as Array[StringName]                 # the arms are full: the hold clips are over it
	if flock != null and p.child and not walking and activity == flock.tuning.herd_activity and flock.is_herding(p.id, place.id):
		return flock.herder_acts(p.id)
	if activity == &"watch" and _night():
		activity = &"watch_night"
	var acts: Array[StringName] = []
	if not walking and p.child:
		acts = children.acts(p, activity)
	elif not walking:
		var listed: Array = ACTS.get(activity, [&"idle"])
		acts.assign(listed)
		if activity == &"talk" and String(place.id).ends_with("b"):
			acts.reverse()                  # one listens while the other talks
	return _arms_free(p, acts)


## Without the folded arms where a thumb would come through the shoulder cape.
func _arms_free(p: Person, acts: Array[StringName]) -> Array[StringName]:
	if p.wear != null and NO_FOLDED_ARMS.has(p.wear.body) and acts.has(&"act_arms"):
		acts.erase(&"act_arms")
		if acts.is_empty():
			acts.append(&"idle")
	return acts


func _night() -> bool:
	var h: float = Clock.now_hours()
	return h >= Clock.tuning.dusk_start_hour or h < Clock.tuning.day_phase_start_hour


func _lantern(p: Person) -> void:
	if not p.watch:
		return
	var flame: OmniLight3D = p.body.get_node_or_null("Model/Armature/Skeleton3D/HipLantern/Hang/Flame") as OmniLight3D
	if flame != null and flame.visible != _night():
		flame.visible = _night()


func _animate(p: Person, delta: float, index: int) -> void:
	var animator: ActorAnimator = p.body.animator
	if animator == null:
		return
	var far: bool = player != null and player.global_position.distance_to(p.body.global_position) > FULL_M and not p.brain.provoked
	var mode: AnimationMixer.AnimationCallbackModeProcess = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if far \
			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if animator.tree.callback_mode_process != mode:
		animator.tree.callback_mode_process = mode
		p.frozen_s = 0.0
	if not far:
		return
	p.frozen_s += delta
	if (_tick_n + index) % REDUCED_TICKS == 0:
		animator.tree.advance(p.frozen_s)
		p.frozen_s = 0.0


# --- the benches ---------------------------------------------------------------------------------------------------

## The seat this person has now, or would take: -1 for none. The first in line at the inn's common room sit, the rest stand.
func seat_of(id: StringName) -> int:
	var p: Person = _person(id)
	return p.seat if p != null else -1


func _wants_seat(p: Person) -> bool:
	return p.slot.from_place == p.slot.to_place and p.slot.to_place == _village.seat_place and p.spot < _village.seats.size() \
			and _village.seat_acts.has(p.slot.activity) and Clock.now_hours() >= _village.seat_from_hour \
			and _doors.has(_village.seat_door)


## Where one sits (`back` false) or stands behind the bench before and after, and the way one faces.
func _seat_at(seat: int, back: bool) -> Vector3:
	var door: Door = _doors[_village.seat_door]
	var house: Node3D = door.get_parent() as Node3D
	var offset: Vector3 = _village.seats[seat] + Vector3(0.0, 0.0, _village.seat_back_m if back else 0.0)
	var at: Vector3 = house.global_transform * (door.position + offset)
	at.y = _places[_village.seat_place].position.y
	return at


func _in_the_room(p: Person) -> bool:
	var house: Node3D = _doors[_village.seat_door].get_parent() as Node3D
	return house.to_local(p.body.global_position).z < -DOOR_IN_M and _flat(p.body.global_position, _places[_village.seat_place].position) < ROOM_M


## True while the bench has this person: walking to it, stepping over, sitting, or getting up.
func _sit(p: Person, delta: float) -> bool:
	var wants: bool = _wants_seat(p)
	p.to_bench = wants and (p.to_bench or _in_the_room(p))     # once on the way to it, the far bench is not "outside the room"
	if p.seat < 0 and not p.to_bench:
		return false                            # still on the way: a bench is walked to from inside the room only
	var a: CombatActor = p.body
	var brain: VillagerBrain = p.brain
	var seat: int = p.seat if p.seat >= 0 else p.spot
	var behind: Vector3 = _seat_at(seat, true)
	brain.passing = false
	brain.direct = false
	brain.goal_speed = p.speed
	brain.face_yaw = (_doors[_village.seat_door].get_parent() as Node3D).global_rotation.y
	if p.seat < 0:
		brain.goal = behind
		brain.acts = []
		if _flat(a.global_position, behind) < AT_M:
			p.seat = seat
			p.sat_s = 0.0
			a.seated = true
		return true
	brain.goal = Vector3.INF
	brain.act_stagger_s = 0.0
	a.rotation.y = rotate_toward(a.rotation.y, brain.face_yaw, delta * 6.0)
	p.sat_s = clampf(p.sat_s + (delta if wants else -delta * SIT_DOWN_S / STAND_UP_S), 0.0, SIT_DOWN_S)
	var down: float = smoothstep(0.0, 1.0, p.sat_s / SIT_DOWN_S)
	# shorter legs would sit that much lower: raised to the bench
	a.global_position = behind.lerp(_seat_at(seat, false), down) + Vector3.UP * (1.0 - p.stride) * SIT_HIP_M * down
	var acts: Array[StringName] = [&"act_sit_down" if wants else &"act_sit_up"]
	if p.sat_s >= SIT_DOWN_S:
		acts.assign([&"act_sit", &"act_sit_talk"] if seat % 2 == 0 else [&"act_sit_talk", &"act_sit"])
	brain.acts = acts
	if p.sat_s <= 0.0 and not wants:
		p.seat = -1
		a.seated = false
	return true


## At once, for a fright or a blow.
func _unseat(p: Person) -> void:
	if p.seat < 0:
		return
	if p.body != null and is_instance_valid(p.body) and not p.body.is_dead():
		p.body.global_position = _seat_at(p.seat, true)
		p.body.seated = false
	p.seat = -1
	p.to_bench = false


# --- doors -----------------------------------------------------------------------------------------------------------

func _begin(p: Person, phase: Phase) -> void:
	p.phase = phase
	p.phase_s = 0.0


func _use_door(id: StringName, by: int) -> void:
	if id != &"":
		var users: int = _door_users.get(id, 0)
		_door_users[id] = maxi(users + by, 0)


## The spot just past the door, seen from in front of it: DOOR_PAST_M beyond the plane of the door.
func _inside_of(place: PlaceDef) -> Vector3:
	var inward: Vector3 = place.position - place.outside
	inward.y = 0.0
	if inward.length() < 0.1:
		return place.outside
	var far: float = inward.length()
	var dir: Vector3 = inward / far
	var door: Door = _doors.get(place.door_id)
	if door != null:
		var to_door: Vector3 = door.global_position - place.outside
		far = maxf(to_door.x * dir.x + to_door.z * dir.z, 0.0) + DOOR_PAST_M
	var at: Vector3 = place.outside + dir * far
	at.y = place.position.y
	return at


## A door swings away from whoever opens it; a house door opens inwards for those who live there, whichever side they stand on, so
## that no leaf stands in the street. The inn's, which people walk through both ways, the village swings outwards and right back to
## the wall: at a right angle, out or in, it stood across their way.
func _open(door: Door, a: CombatActor) -> void:
	if door != null and (door.state() == Enums.DoorState.CLOSED or door.state() == Enums.DoorState.LOCKED):
		var by: Node3D = a
		if door.door_id == _village.wide_door and _door_outside.has(door.door_id):
			_opener.global_position = door.global_position * 2.0 - _door_outside[door.door_id]     # from within: it swings out
			by = _opener
		elif _house_doors.has(door.door_id):
			_opener.global_position = _door_outside[door.door_id]
			by = _opener
		door.interactable.interacted.emit(by)


func _shut(door: Door) -> void:
	if door != null and door.state() == Enums.DoorState.OPEN:
		door.set_state(Enums.DoorState.CLOSED)


## Through the door: in front of it, open, step over, shut and lock behind (or before) oneself.
func _door_phase(p: Person, delta: float) -> void:
	var a: CombatActor = p.body
	var brain: VillagerBrain = p.brain
	if p.phase == Phase.WAIT_IN:
		_wait_in(p)
		return
	var door: Door = _doors.get(p.door)
	if door != null and _flat(a.global_position, door.global_position) > DOOR_LOST_M:
		_break_off(p)                          # they were taken elsewhere: from there it is a walk, not a straight line
		return
	p.phase_s += delta
	brain.acts = []
	brain.passing = false
	brain.direct = true
	brain.goal_speed = p.speed
	var hopeless: bool = p.phase_s > DOOR_PATIENCE_S and unseen(a.global_position)
	match p.phase:
		Phase.EXIT_OPEN:
			brain.goal = Vector3.INF
			if door != null and door.is_blocked() and _flat(a.global_position, door.global_position) < STEP_BACK_M:
				brain.goal = a.global_position + _flat_dir(door.global_position, a.global_position) * 0.5      # out of the leaf's way
			_face_to(brain, a, a.global_position * 2.0 - p.inside if door == null else door.global_position)
			_open(door, a)
			if door == null or door.state() == Enums.DoorState.BROKEN or (door.is_open() and door.is_settled()) or hopeless:
				_begin(p, Phase.EXIT_STEP)
		Phase.EXIT_STEP when p.turned_out:
			# called out of a house, whatever their way: to the spot before the door, and out of the leaf's reach
			var front: Vector3 = _door_outside.get(p.door, a.global_position)
			var reached: bool = _flat(a.global_position, front) < AT_M * 2.0
			var clear: bool = door == null or _flat(a.global_position, door.global_position) > DOOR_CLEAR_M
			brain.goal = front if not reached or door == null else door.global_position + _flat_dir(door.global_position, front) * (DOOR_CLEAR_M + 0.5)
			brain.goal_speed = p.speed * CATCH_UP_MAX
			if (clear and _flat(a.global_position, front) < DOOR_CLEAR_M) or hopeless:
				brain.goal = Vector3.INF
				_leave_door(p, door)
		Phase.EXIT_STEP:
			var from: PlaceDef = _places.get(p.slot.from_place)
			var outside: Vector3 = from.outside if from != null and from.indoors else ScheduleRules.point_along(p.way, 0.0)
			var clear: bool = door == null or _flat(a.global_position, door.global_position) > DOOR_CLEAR_M
			var reached: bool = _flat(a.global_position, outside) < AT_M * 2.0 or p.walked_m > p.out_m
			if not reached:
				brain.goal = outside
				brain.goal_speed = p.speed * CATCH_UP_MAX
			else:
				# Out on the way; the door is shut once the leaf can swing past without meeting anybody.
				p.walked_m = maxf(p.walked_m, p.out_m + 0.01)
				var carrot: Vector3 = ScheduleRules.point_along(p.way, p.walked_m)
				if _flat(a.global_position, carrot) < CARROT_M:
					p.walked_m = minf(p.walked_m + 0.25, maxf(_due_m(p), p.out_m + DOOR_CLEAR_M + 1.0))
				brain.goal = carrot
				brain.passing = true
				brain.goal_speed = p.speed * CATCH_UP_MAX
			if (reached and clear) or hopeless or p.way.size() < 2:
				_leave_door(p, door)
		Phase.ENTER_OPEN:
			brain.goal = Vector3.INF
			if door != null and door.is_blocked() and _flat(a.global_position, door.global_position) < STEP_BACK_M:
				brain.goal = a.global_position + _flat_dir(p.inside, a.global_position) * 0.5      # out of the leaf's way
			_face_to(brain, a, p.inside)
			_open(door, a)
			if door == null or door.state() == Enums.DoorState.BROKEN or (door.is_open() and door.is_settled()) or hopeless:
				_begin(p, Phase.ENTER_STEP)
		Phase.ENTER_STEP:
			brain.goal = p.inside
			if _flat(a.global_position, p.inside) < IN_M or hopeless:
				_begin(p, Phase.ENTER_SHUT)
		Phase.ENTER_SHUT:
			brain.goal = Vector3.INF
			if door != null and door.is_blocked() and _flat(a.global_position, door.global_position) < STEP_BACK_M:
				brain.goal = a.global_position + _flat_dir(door.global_position, a.global_position) * 0.5
			if door != null and _door_users.get(p.door, 0) <= 1 and not _player_holds(p.door, door):
				_shut(door)
			var shut: bool = door == null or door.state() == Enums.DoorState.BROKEN or _door_users.get(p.door, 0) > 1 \
					or player_in_house(p.door) or (not door.is_open() and door.is_settled())
			if shut or hopeless:
				var id: StringName = p.door
				_leave_door(p, door)
				if player_in_house(id) and not unseen(a.global_position):
					p.broke_off = id                   # the player is in there with them: they stay, and are not seen to vanish
					_begin(p, Phase.WAIT_IN)
				else:
					_drop(p)


func _leave_door(p: Person, door: Door) -> void:
	if p.brain != null:
		p.brain.coming_out = false
	_use_door(p.door, -1)
	_close_behind(p.door, door)
	p.phase = Phase.OUT
	p.door = &""


## The last one through shuts the door; while the player is in the house or at it, that waits until they are gone.
func _close_behind(id: StringName, door: Door) -> void:
	if door == null or _door_users.get(id, 0) != 0:
		return
	if _player_holds(id, door) or (door.state() == Enums.DoorState.OPEN and _somebody_in_the_sweep(door)):
		_to_shut[id] = true
		return
	_shut(door)
	if door.locked and door.state() == Enums.DoorState.CLOSED:
		door.set_state(Enums.DoorState.LOCKED)     # a house is left and kept locked (those who live there hold the key)
		var witness: WitnessService = WitnessService.current()
		if witness != null and witness.watch != null:
			witness.watch.keep_door(door.door_id)  # ...but by day the village leaves its homes unlocked


## Somebody stands where the leaf would swing as it shuts: it waits, and nobody is shut through.
func _somebody_in_the_sweep(door: Door) -> bool:
	var hinge: Vector3 = door.global_position
	var open_dir: Vector3 = door.leaf_dir()
	var shut_dir: Vector3 = open_dir.rotated(Vector3.UP, door._base_yaw - door.rotation.y)
	for o: Person in _people:
		if not o.dead and o != _making and is_instance_valid(o.body) and absf(o.body.global_position.y - hinge.y) < 1.5 \
				and _in_sweep(o.body.global_position, hinge, _width(door) + LEAF_CLEAR_M, open_dir, shut_dir):
			return true
	return false


## True while the player is in this house or stands at its door: nobody shuts it, still less locks it, in their face.
func _player_holds(id: StringName, door: Door) -> bool:
	if player == null:
		return false
	var at: Vector3 = player.global_position
	return player_in_house(id) or (_flat(at, door.global_position) < PLAYER_AT_DOOR_M and absf(at.y - door.global_position.y) < 1.5)


## Stayed in the house because the player is in it: gone once that is not so, or out again when the day says.
func _wait_in(p: Person) -> void:
	p.brain.goal = Vector3.INF
	p.brain.acts = []
	if p.turned_out:
		p.phase = Phase.OUT                        # wanted outside: _route takes the door
		return
	var from: PlaceDef = _places.get(p.slot.from_place)
	if p.slot.from_place != p.slot.to_place and from != null and from.indoors and from.door_id == p.broke_off:
		p.phase = Phase.OUT
		_resume_at_door(p)
	elif not player_in_house(p.broke_off) or unseen(p.body.global_position):
		var back: Door = _doors.get(p.broke_off)
		_close_behind(p.broke_off, back)
		_drop(p)


## Something else takes the body in the middle of going in or out: the door is let go. From inside, it is left so that one can get out.
func _break_off(p: Person) -> void:
	if p.phase == Phase.OUT:
		return
	var waiting: bool = p.phase == Phase.WAIT_IN        # its door is let go of already
	var id: StringName = p.broke_off if waiting else p.door
	var door: Door = _doors.get(id)
	var inside: bool = door != null and _behind(p.body.global_position, door, p.inside, p.inside)
	if inside:
		if not waiting:
			_use_door(id, -1)
		_open(door, p.body)
	elif not waiting:
		_leave_door(p, door)
	p.broke_off = id if inside else &""
	p.brain.coming_out = false
	p.phase = Phase.OUT
	p.door = &""


## Back to the routine inside a house: out by the door, or the rest of the way in and the door shut.
func _resume_at_door(p: Person) -> void:
	var id: StringName = p.broke_off
	p.broke_off = &""
	var door: Door = _doors.get(id)
	if door == null or not _behind(p.body.global_position, door, p.inside, p.inside):
		return
	var to: PlaceDef = _places.get(p.slot.to_place)
	var from: PlaceDef = _places.get(p.slot.from_place)
	if to != null and to.indoors and to.door_id == id:
		p.inside = _inside_of(to)
		p.walked_m = p.in_m
		_begin(p, Phase.ENTER_STEP)
	elif from != null and from.indoors and from.door_id == id:
		p.inside = _inside_of(from)
		p.walked_m = p.out_m
		_begin(p, Phase.EXIT_OPEN)
	else:
		return
	p.door = id
	_use_door(id, 1)


## Called out and stopped in the house on the way (something else had the body): out by the door after all.
func _leave_again(p: Person) -> void:
	var id: StringName = p.broke_off
	p.broke_off = &""
	var door: Door = _doors.get(id)
	if door == null or not _behind(p.body.global_position, door, p.inside, p.inside):
		return
	p.door = id
	p.brain.coming_out = true
	_use_door(id, 1)
	_begin(p, Phase.EXIT_OPEN)


## Past the plane of the door, on the side of `inner`, and within a room of `middle`.
func _behind(at: Vector3, door: Door, inner: Vector3, middle: Vector3) -> bool:
	var inward: Vector3 = inner - door.global_position
	var from_door: Vector3 = at - door.global_position
	return from_door.x * inward.x + from_door.z * inward.z > 0.0 and _flat(at, middle) < ROOM_M


func _face_to(brain: VillagerBrain, a: CombatActor, point: Vector3) -> void:
	var d: Vector3 = point - a.global_position
	brain.face_yaw = atan2(-d.x, -d.z)


## Level, from `from` away through `to`.
func _flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d: Vector3 = to - from
	d.y = 0.0
	return d.normalized()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _by_open_door(a: CombatActor) -> bool:
	for hinge: Vector3 in _open_doors:
		if _flat(a.global_position, hinge) < BY_DOOR_M:
			return true
	return false


## A shut door across the way (the inn's): open it, wait, go through, shut it behind. A locked house is nobody's way: the baked routes
## never lead through one.
func _gate(p: Person) -> void:
	var a: CombatActor = p.body
	if p.gate != &"":
		var open: Door = _doors.get(p.gate)
		if open == null or (_flat(a.global_position, open.global_position) > DOOR_CLEAR_M and _nobody_near(open.global_position, p)):
			if open != null:
				_shut(open)
			p.gate = &""
		elif not open.is_settled() and open.is_open() and _flat(a.global_position, open.global_position) > DOOR_CLEAR_M * 0.5:
			p.brain.goal = Vector3.INF
		return
	if p.brain.goal == Vector3.INF:
		return
	var from: Vector2 = Vector2(a.global_position.x, a.global_position.z)
	var ahead: Vector2 = (Vector2(p.brain.goal.x, p.brain.goal.z) - from).limit_length(1.6)
	for id: StringName in _doors:
		var door: Door = _doors[id]
		if absf(door.global_position.x - from.x) > 3.0 or absf(door.global_position.z - from.y) > 3.0 or absf(door.global_position.y - a.global_position.y) > 1.5:
			continue
		if door.locked or (door.state() != Enums.DoorState.CLOSED and door.state() != Enums.DoorState.LOCKED):
			continue
		var tip: Vector3 = door.global_transform * Vector3(_width(door), 0.0, 0.0)
		var hit: Variant = Geometry2D.segment_intersects_segment(from, from + ahead + ahead.normalized() * a.capsule_radius,
				Vector2(door.global_position.x, door.global_position.z), Vector2(tip.x, tip.z))
		if hit != null:
			_open(door, a)
			p.gate = id
			p.brain.goal = Vector3.INF
			return


## Nobody walks through a swinging door leaf: who is in its sweep steps out of it and who would walk into it waits. A wait longer than DOOR_PATIENCE_S is given up (somebody holds the door).
func _mind_leaves(p: Person, delta: float) -> void:
	var a: CombatActor = p.body
	var held: bool = false
	for id: StringName in _doors:
		var door: Door = _doors[id]
		if door.state() == Enums.DoorState.BROKEN or door.is_settled() or p.leaf_s > DOOR_PATIENCE_S:
			continue
		var at: Vector3 = a.global_position
		var hinge: Vector3 = door.global_position
		if absf(hinge.y - at.y) > 1.5 or _flat(at, hinge) > 4.0:
			continue
		var reach: float = _width(door) + LEAF_CLEAR_M
		var now_dir: Vector3 = door.leaf_dir()
		var goal: Vector3 = p.brain.goal
		var to_dir: Vector3 = door.leaf_dir(true)
		# a leaf that somebody stops: whoever stands within its length gets clear of it, or all wait for ever
		if _in_sweep(at, hinge, reach, now_dir, to_dir) or door.is_blocked() and _flat(at, hinge) < reach + LEAF_PAST_M * 0.5:
			_step_to(p, hinge + _flat_dir(hinge, at) * (reach + LEAF_PAST_M))
			held = true
		elif goal != Vector3.INF:
			var step: Vector3 = goal - at
			step.y = 0.0
			step = step.limit_length(LEAF_STEP_M)
			if _in_sweep(at + step, hinge, reach, now_dir, to_dir) or _in_sweep(at + step * 0.5, hinge, reach, now_dir, to_dir):
				p.brain.goal = Vector3.INF
				held = true
	p.leaf_s = p.leaf_s + delta if held else 0.0


## Within the quarter circle a leaf sweeps between `from_dir` and `to_dir`.
func _in_sweep(at: Vector3, hinge: Vector3, reach: float, from_dir: Vector3, to_dir: Vector3) -> bool:
	var d: Vector3 = at - hinge
	d.y = 0.0
	if d.length() > reach or d.length() < 0.01:
		return false
	var whole: float = from_dir.signed_angle_to(to_dir, Vector3.UP)
	var here: float = from_dir.signed_angle_to(d, Vector3.UP)
	var margin: float = asin(clampf(LEAF_CLEAR_M / d.length(), 0.0, 1.0))
	return here * signf(whole) > -margin and here * signf(whole) < absf(whole) + margin


func _step_to(p: Person, to: Vector3) -> void:
	p.brain.goal = to
	p.brain.passing = true                  # or it stops short of the spot, still on the wrong side of the leaf
	p.brain.direct = true
	p.brain.goal_speed = p.speed
	p.brain.acts = []


func _width(door: Door) -> float:
	for c: Node in door.get_children():
		var cs: CollisionShape3D = c as CollisionShape3D
		if cs != null and cs.shape is BoxShape3D:
			return cs.position.x * 2.0
	return 1.1


func _nobody_near(at: Vector3, but: Person) -> bool:
	for o: Person in _people:
		if o != but and o.body != null and o != _making and _flat(o.body.global_position, at) < DOOR_CLEAR_M:
			return false
	return player == null or _flat(player.global_position, at) > DOOR_CLEAR_M


# --- what is seen, the dead, the burial -----------------------------------------------------------------------------

## True when the player cannot see somebody appear or go at `at`: far in the fog, or not looking there.
func unseen(at: Vector3) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam != null else (player.global_position if player != null else Vector3.INF)
	if eye == Vector3.INF:
		return true
	var to: Vector3 = at + Vector3.UP - eye
	var dist: float = Vector2(to.x, to.z).length()
	if dist > FOG_M:
		return true
	if dist < NEVER_UNSEEN_M or cam == null:
		return false
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var half_wide: float = atan(tan(deg_to_rad(cam.fov) * 0.5) * size.x / maxf(size.y, 1.0))
	return (-cam.global_transform.basis.z).angle_to(to.normalized()) > half_wide + asin(clampf(1.2 / dist, 0.0, 1.0)) + deg_to_rad(8.0)


## Unseen, or behind a wall or a shut door. For after a jump of the clock only (a ray or two for each person): who was left in the inn since
## noon has no way home from in there (the mesh ends at the walls), and looked for one for good.
func _out_of_sight(at: Vector3) -> bool:
	if unseen(at):
		return true
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for up: float in SIGHT_UP_M:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, at + Vector3.UP * up, Layers.WORLD | Layers.DOOR)
		if space.intersect_ray(ray).is_empty():
			return false
	return true


func _person(id: StringName) -> Person:
	return _by_id.get(id)


func _on_noise(at: Vector3, radius: float, _source_id: StringName) -> void:
	levels.heard(at, radius, _people)


func _on_actor_died(actor_id: StringName, _killer: StringName, _witnesses: int) -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		if (n as CombatActor).actor_id == actor_id:
			levels.died((n as CombatActor).global_position, _people)
			break
	var p: Person = _person(actor_id)
	if p == null or p.dead:
		return
	p.dead = true                                   # the body stays where it fell; its work stays undone
	nursing.died(actor_id)
	if not p.child:
		children.refresh()                          # a child whose parent is gone is with another
	if p.door != &"":
		_use_door(p.door, -1)
		p.door = &""
	p.phase = Phase.OUT
	if _making == p:
		_making = null
		_drop(p)
