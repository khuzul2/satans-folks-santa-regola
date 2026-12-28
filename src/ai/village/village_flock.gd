class_name VillageFlock
extends Node3D
## The goats and sheep of the village (game-design.md 3; studio/village/plan-children.md, "Animals"): one flock with one brain, made by
## VillageDirector with VillageFlockTuning.flock_present and a child of it. Where the flock's ground is at any hour is the pure rule
## (FlockRules) over the herders' day; each animal grazes, steps on, looks up, lies, walks and runs round it. With the player far off
## there are no bodies and the rule alone places them. A fright bunches them and drives them off, then they halt, look back and are
## gathered. They can be struck and killed (game-design.md 6); who is dead stays dead (ValleyState.dead_npcs, by the animal's id).

enum Act { GRAZE, STEP, LOOK, LIE, WALK, RUN, DEAD }
enum Fright { NONE, FLEE, HALT, GATHER }
enum Posture { STAND, SINK, LIE, RISE }

const DEED_VIOLENCE: StringName = &"deed_violence"
const ID_PREFIX: String = "flock_"
const RULE_TICKS: int = 6
const FAR_TICKS: int = 30
const FRIGHT_TICKS: int = 6
const JUMP_HOURS: float = 0.1
const SNAP_REACH_M: float = 6.0
const STEP_UP_M: float = 0.5
const AHEAD_M: float = 0.3               # free ground this far past a step: the head stays out of fences
const TURNS_DEG: Array[float] = [0.0, 35.0, -35.0, 70.0, 110.0, -70.0, -110.0]     # to the side it went round the last thing first: else it treads to and fro before it
const ARRIVE_M: float = 0.35
const WAYPOINT_M: float = 0.4
const NO_HEADWAY_M: float = 0.25
const MAP_STILL_TICKS: int = 10          # the navigation map unchanged this long before the first animal is set down
const STEP_HEADWAY: float = 0.5           # of the way a grazing step should cover in `stuck_s`: less, and it is given up
const STUCK_FAR_M: float = 1.0
const STUCK_GIVE_UP: int = 4
const PATH_FROM_M: float = 2.5        # a way longer than this is taken by the navigation mesh...
const PATH_AGAIN_M: float = 2.0      # ...and asked anew when its end has moved this far
const DEATH_POSE_S: float = 2.4
const HIT_S: float = 0.7
const MOVING_MPS: float = 0.05
const GAIT_HOLD: float = 1.1             # a going clip is kept this far past the speed where the next one takes over
const STIR_PUSH: float = 0.5             # one lying gets up when somebody comes this close
const DEATH_DOWN_FROM: float = 0.65      # one struck dead lying down takes the death clip from this far in
const POST_STEP_M: float = 3.5           # a herder's next place is at most this far off (a light body walks no farther)
const POST_EVERY_S: float = 1.0
const TURN_BACK_S: float = 5.0
const REPLAN_M: float = 3.0              # one who drives them on has moved this far: a new way out
const LOOK_AGAIN_S: float = 0.5          # who saw a blow is looked for no oftener than this, per animal (fire strikes every tick)
const STILL_MPS: float = 0.3             # an enemy slower than this stands
const WALKERS_M: float = 16.0            # villagers this near the flock's middle are stepped aside for


## One goat or sheep.
class Animal:
	var id: StringName
	var index: int = 0
	var species: FlockSpecies
	var scene: PackedScene               # its coat and horns
	var posture: Posture = Posture.STAND
	var posture_s: float = 0.0           # clip seconds left of lying down or getting up
	var bleat_s: float = 0.0
	var gait: StringName = &""           # the going clip's role, while it goes
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var health: float = 0.0
	var dead: bool = false
	var act: Act = Act.GRAZE
	var act_s: float = 0.0
	var target: Vector3 = Vector3.ZERO
	var speed: float = 0.0               # wanted
	var moved_mps: float = 0.0           # gone
	var push: Vector3 = Vector3.ZERO
	var face: float = INF                # yaw to stand with
	var path: PackedVector3Array = PackedVector3Array()
	var path_i: int = 0
	var stuck_s: float = 0.0
	var side: float = 1.0                    # 1 or -1: which way it last went round something
	var stuck_from: Vector3 = Vector3.ZERO
	var stuck_n: int = 0
	var hit_s: float = 0.0
	var dead_s: float = 0.0
	var turned_s: float = 0.0            # a herder has turned this stray back
	var looked_tick: int = -1000         # when a witness was last looked for
	var anim_s: float = 0.0
	var placed: bool = false
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var body: FlockBeast


## Where a herder stands next at the field.
class Post:
	var at: Vector3 = Vector3.INF
	var left_s: float = 0.0
	var rest: bool = false


var director: VillageDirector
var tuning: VillageFlockTuning
var ground: FlockGround
var animals: Array[Animal] = []
var rule: FlockRules.State = FlockRules.State.new()
var anchor: Vector3 = Vector3.ZERO           # the middle of the flock's ground now
var present: bool = false                    # bodies and going; false: the rule places them
var fright: Fright = Fright.NONE

var flights: int = 0                         # ways of escape planned
var witness_searches: int = 0                # times somebody was looked for who saw an animal hurt
var relocations: int = 0                     # an animal that found no way was set down nearer (out of view)
var last_usec: int = 0
var max_usec: int = 0

var _folds: Array[StringName] = []
var _way: PackedVector3Array = PackedVector3Array()
var _way_m: float = 0.0
var _fright_s: float = 0.0
var _threat: Vector3 = Vector3.ZERO              # where the last fright came from (they look back at it)
var _planned: Vector3 = Vector3.ZERO             # ...and where it was when the flight was planned
var _flee_to: Vector3 = Vector3.ZERO
var _posts: Dictionary[StringName, Post] = {}
var _walkers: Array[CombatActor] = []         # villagers on their way through, near the flock
var _map_ready: bool = false              # the navigation map has been still once
var _map_id: int = 0
var _map_still_n: int = 0
var _post_s: float = 0.0
var _violence: Dictionary[StringName, float] = {}
var _violence_at: Dictionary[StringName, Vector3] = {}
var _violence_seen: Dictionary[StringName, int] = {}
var _tick_n: int = 0
var _last_hours: float = -1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _shooter: PlayerRanged = null
var _path_asked: int = -1                  # the tick a way was last asked for: one a tick


func _init(p_director: VillageDirector, p_tuning: VillageFlockTuning) -> void:
	name = "VillageFlock"
	director = p_director
	tuning = p_tuning
	ground = FlockGround.new(self, tuning)
	var world_seed: int = Game.state.valley.world_seed
	_rng.seed = hash("%d:flock" % world_seed)
	for species: FlockSpecies in tuning.species:
		var deal: Array[PackedScene] = coats(species, world_seed)
		for n: int in range(species.count):
			var a: Animal = Animal.new()
			a.scene = deal[n]
			a.id = StringName("%s%s_%d" % [ID_PREFIX, species.id, n + 1])
			a.index = animals.size()
			a.species = species
			a.health = species.health
			a.dead = Game.state.valley.dead_npcs.has(a.id)
			a.act = Act.DEAD if a.dead else Act.GRAZE
			a.rng.seed = hash("%d:%s" % [world_seed, a.id])
			a.yaw = a.rng.randf_range(-PI, PI)
			animals.append(a)


## Which scene each animal of `species` wears: the species' list, gone through as often as needed and shuffled by the valley's seed.
static func coats(species: FlockSpecies, world_seed: int) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for n: int in range(species.count):
		out.append(species.scenes[n % species.scenes.size()])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("%d:coats:%s" % [world_seed, species.id])
	for n: int in range(out.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, n)
		var held: PackedScene = out[n]
		out[n] = out[other]
		out[other] = held
	return out


func _ready() -> void:
	Bus.noise_made.connect(_on_noise)
	for id: StringName in director._places:
		if String(id).begins_with(tuning.fold_prefix):
			_folds.append(id)
	_folds.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))


func _exit_tree() -> void:
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)


func living() -> Array[Animal]:
	return animals.filter(func(a: Animal) -> bool: return not a.dead)


func animal_of(id: StringName) -> Animal:
	for a: Animal in animals:
		if a.id == id:
			return a
	return null


# --- the herders ---------------------------------------------------------------------------------------------------------

## The second herder sets out a little after the first on the ways of the flock, so that it goes between them.
## VillageChildren asks this whenever it makes an older child's day.
func lag(p: VillageDirector.Person) -> void:
	var herding: Array[String] = []
	for kid: VillageDirector.Person in director.children.kids:
		for e: ScheduleEntry in kid.schedule.entries:
			if e.activity == tuning.herd_activity:
				herding.append(String(kid.id))
				break
	herding.sort()
	if herding.size() < 2 or String(p.id) != herding[1]:
		return
	for leg: ScheduleRules.Leg in p.day:
		if String(leg.from_place).begins_with(tuning.place_prefix) and String(leg.to_place).begins_with(tuning.place_prefix) \
				and leg.from_place != leg.to_place:
			leg.depart_s += tuning.rear_lag_s
	director.children._push_on(p.day, 0)


## The rule at `now_s` (seconds since 05:00) over the days alone, whatever anybody is doing.
func rule_at(now_s: float, hour: float) -> FlockRules.State:
	var slots: Dictionary[StringName, PlaceSlot] = {}
	for p: VillageDirector.Person in director.children.kids:
		if not p.dead and Game.state.run.flags.get(p.flag, 0) != 1:
			slots[p.id] = ScheduleRules.slot_at(p.day, now_s, Clock.tuning.cycle_real_s)
	return FlockRules.state(slots, _folds, hour, tuning)


func _read_rule() -> void:
	var slots: Dictionary[StringName, PlaceSlot] = {}
	for p: VillageDirector.Person in director.children.kids:
		if not p.dead and p.slot != null:
			slots[p.id] = p.slot
	rule = FlockRules.state(slots, _folds, Clock.now_hours(), tuning)
	if rule.mode == FlockRules.Mode.DRIVE:
		_way = director._way(rule.from, rule.to)
		_way_m = director._length(_way)
		anchor = ScheduleRules.point_along(_way, maxf(rule.progress * _way_m - tuning.lead_gap_m - tuning.column_gap_m * 4.5, 0.0))
		return
	anchor = _middle_of(rule.places)


func _middle_of(places: Array[StringName]) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var n: int = 0
	for id: StringName in places:
		var place: PlaceDef = director._places.get(id)
		if place != null:
			sum += place.position
			n += 1
	return sum / float(n) if n > 0 else anchor


## Where a herder at the field stands now instead of their place's spot; INF for anybody else.
func post_of(id: StringName, place_id: StringName) -> Vector3:
	var post: Post = _posts.get(id)
	if post == null or not rule.places.has(place_id):
		return Vector3.INF
	return post.at


func is_herding(id: StringName, place_id: StringName) -> bool:
	return rule.mode == FlockRules.Mode.GRAZE and rule.herders.has(id) and rule.places.has(place_id)


## Acts of a herder at a post: standing or resting.
func herder_acts(id: StringName) -> Array[StringName]:
	var post: Post = _posts.get(id)
	return tuning.rest_acts if post != null and post.rest else tuning.stand_acts


func _mind_herders(delta: float) -> void:
	_post_s -= delta
	if _post_s > 0.0:
		return
	_post_s = POST_EVERY_S
	if not present or rule.mode != FlockRules.Mode.GRAZE:
		_posts.clear()
		return
	var middle: Vector3 = _flock_middle()
	var stray: Animal = null
	for a: Animal in animals:
		if not a.dead and a.turned_s <= 0.0 and _flat(a.at, anchor) > tuning.stray_m \
				and (stray == null or _flat(a.at, anchor) > _flat(stray.at, anchor)):
			stray = a
	for i: int in range(rule.herders.size()):
		var id: StringName = rule.herders[i]
		var p: VillageDirector.Person = director._person(id)
		if p == null or p.slot == null or p.slot.from_place != p.slot.to_place or p.slot.activity != tuning.herd_activity \
				or not rule.places.has(p.slot.to_place):
			_posts.erase(id)
			continue
		var post: Post = _posts.get(id)
		if post == null:
			post = Post.new()
			post.left_s = _rng.randf_range(tuning.post_s.x, tuning.post_s.y)
			_posts[id] = post
		post.left_s -= POST_EVERY_S
		var from: Vector3 = director.position_of(id)
		var want: Vector3 = Vector3.INF
		var start: Vector3 = _setting_out(p, from)
		if start != Vector3.INF:
			want = start                                     # the drive is due: back to where its way begins
			post.rest = false
		elif stray != null and _flat(from, stray.at) < tuning.stray_m * 2.0:
			want = stray.at + _level(stray.at - anchor).normalized() * 1.2      # round to the far side of it
			stray.turned_s = TURN_BACK_S
			stray = null
			post.rest = false
		elif post.left_s <= 0.0:
			post.rest = _rng.randf() < tuning.rest_chance
			if not post.rest:
				var bearing: float = _rng.randf_range(-PI * 0.5, PI * 0.5) + PI * float(i)
				want = middle + Vector3(cos(bearing), 0.0, sin(bearing)) * tuning.herd_ring_m
		else:
			continue
		if start == Vector3.INF:
			post.left_s = _rng.randf_range(tuning.post_s.x, tuning.post_s.y)
		if want != Vector3.INF:
			var step: Vector3 = from + _level(want - from).limit_length(POST_STEP_M)
			var floor_y: float = ground.height(step, true)
			if is_finite(floor_y):
				post.at = Vector3(step.x, floor_y, step.z)


## Where the way of `p`'s next drive begins, once it is time to be heading there from `from`; INF before that. The rule has a herder
## set out from their place: one who is still round the far side of the flock would start the drive late and trail behind it.
func _setting_out(p: VillageDirector.Person, from: Vector3) -> Vector3:
	var now_s: float = ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning)
	for leg: ScheduleRules.Leg in p.day:
		if leg.from_place != p.slot.to_place or leg.to_place == leg.from_place or not String(leg.to_place).begins_with(tuning.place_prefix):
			continue
		var way: PackedVector3Array = director._way(leg.from_place, leg.to_place)
		if way.is_empty():
			continue
		if fposmod(leg.depart_s - now_s, Clock.tuning.cycle_real_s) <= _flat(from, way[0]) / maxf(p.pace, 0.1) + tuning.set_out_s:
			return way[0]
	return Vector3.INF


func _flock_middle() -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var n: int = 0
	for a: Animal in animals:
		if not a.dead:
			sum += a.at
			n += 1
	return sum / float(n) if n > 0 else anchor


# --- the tick ------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if director._people.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	_tick_n += 1
	ground.begin_tick()
	var hours: float = Clock.absolute_hours()
	var jumped: bool = _last_hours < 0.0 or hours < _last_hours - 0.001 or hours - _last_hours > JUMP_HOURS
	_last_hours = hours
	if jumped or _tick_n % (RULE_TICKS if present else FAR_TICKS) == 0:
		_read_rule()
		_decide_presence()
		if jumped:
			fright = Fright.NONE
			for a: Animal in animals:
				a.placed = false
				if a.body != null and not a.dead and director.unseen(a.at):
					a.body.queue_free()                  # set down anew where the hour has them
					a.body = null
		if not present or jumped:
			_place_by_rule()                            # those with no body; a body is set down anew where it may be
	for id: StringName in _violence.keys():
		_violence[id] -= delta
		if _violence[id] <= 0.0:
			_book(id)
	_hook_shooter()
	if present:
		_watch_map()
		if _tick_n % FRIGHT_TICKS == 0:
			_look_out()
			_find_walkers()
		_pass_fright(delta)
		_mind_herders(delta)
		var from: Vector3 = director.player.global_position if director.player != null else anchor
		var made: bool = false
		for a: Animal in animals:
			if a.body == null:
				if a.dead and a.at == Vector3.ZERO:
					continue                              # dead before this valley was loaded: nothing lies anywhere
				if not made:                              # one body a tick, or one try at it
					made = true
					_make_body(a)
				continue
			_step(a, delta, _flat(from, a.at) > tuning.far_m)
	elif not _posts.is_empty():
		_posts.clear()
	last_usec = Time.get_ticks_usec() - t0
	max_usec = maxi(max_usec, last_usec)


func _decide_presence() -> void:
	var d: float = INF
	if director.player == null:
		d = 0.0
	else:
		var from: Vector3 = director.player.global_position
		d = _flat(from, anchor)
		if present:
			for a: Animal in living():
				d = minf(d, _flat(from, a.at))
	if not present:
		present = d <= tuning.body_m
	elif d > tuning.drop_m:
		present = false
		fright = Fright.NONE
		for a: Animal in animals:
			a.placed = false
			if a.body != null and not a.dead:             # the dead lie where they fell
				a.body.queue_free()
				a.body = null


## Where the rule alone has animal `a`: in a column behind the herder ahead, else spread round the flock's ground.
func rule_position(a: Animal) -> Vector3:
	var p: Vector3
	var head: float = rule.progress * _way_m - tuning.lead_gap_m - tuning.column_gap_m * float(a.index)
	if rule.mode == FlockRules.Mode.DRIVE and head > 0.0:
		p = _column(a, head)
	else:
		var from: Vector3 = _middle_of([rule.from]) if rule.mode == FlockRules.Mode.DRIVE else anchor
		p = from + FlockRules.spread(a.index, tuning.rule_spread_m)
	p.y = HeightField.shared().height_at(p.x, p.z)
	return p


func _column(a: Animal, along_m: float) -> Vector3:
	var p: Vector3 = ScheduleRules.point_along(_way, along_m)
	var ahead: Vector3 = _level(ScheduleRules.point_along(_way, along_m + 0.5) - p).normalized()
	var side: float = tuning.column_side_m * float(a.index % 3 - 1)
	return p + Vector3(-ahead.z, 0.0, ahead.x) * side


func _place_by_rule() -> void:
	for a: Animal in animals:
		if a.dead or a.body != null:
			continue
		a.at = rule_position(a)
		a.act = Act.LIE if rule.mode == FlockRules.Mode.NIGHT else Act.GRAZE


func _make_body(a: Animal) -> void:
	if not a.placed:
		if not a.dead:
			if not _map_ready:
				return
			var want: Vector3 = rule_position(a)
			var at: Vector3 = ground.nearest(want, SNAP_REACH_M)
			if at == Vector3.INF:
				return                                    # the ground is not there yet
			a.at = at
			a.act = Act.LIE if rule.mode == FlockRules.Mode.NIGHT else Act.GRAZE
			a.act_s = a.rng.randf_range(0.0, tuning.graze_s.y)
		a.placed = true
		a.path = PackedVector3Array()
		a.stuck_from = a.at
		a.target = a.at
	a.body = FlockBeast.make(self, a)
	add_child(a.body)
	a.body.global_position = a.at
	a.body.rotation.y = a.yaw
	a.posture = Posture.LIE if a.act == Act.LIE else Posture.STAND
	a.moved_mps = 0.0
	a.gait = &""
	a.body.lean()
	if a.dead:
		a.body.lie_dead()
	else:
		a.body.play(&"lie" if a.act == Act.LIE else &"graze")
		a.body.lower(a.species.lie_sink_m if a.act == Act.LIE else 0.0)
		a.body.pose(a.rng.randf_range(0.0, 2.0))           # never two in step


## The map is put together over some ticks after the chunks are in: an animal set down in between would take ground that is on it
## for blocked, and could land metres from its place in a pocket.
func _watch_map() -> void:
	if _map_ready:
		return
	var id: int = NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)
	_map_still_n = _map_still_n + 1 if id != 0 and id == _map_id else 0
	_map_id = id
	_map_ready = _map_still_n >= MAP_STILL_TICKS


func _step(a: Animal, delta: float, far: bool) -> void:
	if a.dead:
		if a.dead_s > 0.0:
			a.dead_s -= delta
			a.body.pose(delta)
		return
	a.hit_s = maxf(a.hit_s - delta, 0.0)
	a.turned_s = maxf(a.turned_s - delta, 0.0)
	a.act_s -= delta
	a.bleat_s = maxf(a.bleat_s - delta, 0.0)
	var turn: int = _tick_n + a.index
	if turn % tuning.think_ticks == 0:
		_think(a)
	_mind_posture(a, delta)
	var every: int = 2 if far else 1
	if turn % every == 0:
		_move(a, delta * float(every))
	a.anim_s += delta
	if turn % (tuning.anim_far_ticks if far else tuning.anim_near_ticks) == 0:
		_pose(a)


## Lying down and getting up are clips of their own: nobody goes a step before it stands.
func _mind_posture(a: Animal, delta: float) -> void:
	if a.posture == Posture.LIE and a.push.length() > STIR_PUSH and a.act == Act.LIE:
		a.act = Act.LOOK                                  # somebody is upon it
		a.act_s = a.rng.randf_range(tuning.look_s.x, tuning.look_s.y)
	var down: bool = a.act == Act.LIE and a.speed <= 0.0 and fright == Fright.NONE
	var rate: float = a.species.rise_rate_fright if fright == Fright.FLEE else 1.0
	match a.posture:
		Posture.STAND:
			if down and a.moved_mps <= MOVING_MPS:
				a.posture = Posture.SINK
				a.posture_s = a.body.clip_length(&"lie_down")
				a.body.play_from(&"lie_down", 0.0)
		Posture.SINK:
			a.posture_s -= delta
			if not down:
				var gone: float = 1.0 - maxf(a.posture_s, 0.0) / maxf(a.body.clip_length(&"lie_down"), 0.01)
				var up: float = a.body.clip_length(&"get_up")
				a.posture = Posture.RISE
				a.posture_s = up * gone
				a.body.play_from(&"get_up", up - a.posture_s, rate)
			elif a.posture_s <= 0.0:
				a.posture = Posture.LIE
		Posture.LIE:
			if not down:
				a.posture = Posture.RISE
				a.posture_s = a.body.clip_length(&"get_up")
				a.body.play_from(&"get_up", 0.0, rate)
		Posture.RISE:
			a.posture_s -= delta * rate
			if a.posture_s <= 0.0:
				a.posture = Posture.STAND


# --- what an animal is about ---------------------------------------------------------------------------------------------

func _think(a: Animal) -> void:
	a.push = _push_off(a)
	a.face = INF
	if fright == Fright.FLEE:
		_think_flight(a)
		return
	if fright == Fright.HALT:
		if _flat(a.at, _flee_to) > tuning.apart_m * 3.0:
			_think_flight(a)                             # the stragglers come up with the others first
			return
		a.act = Act.LOOK
		a.speed = 0.0
		a.face = _yaw_to(a.at, _threat)
		return
	if rule.mode == FlockRules.Mode.DRIVE:
		_think_drive(a)
		return
	var fold: bool = rule.mode != FlockRules.Mode.GRAZE
	var roam: float = a.species.roam_m * (tuning.fold_roam if fold else 1.0)
	var off: float = _flat(a.at, anchor)
	var back: bool = off > roam * 1.5 or (a.turned_s > 0.0 and off > roam) \
			or (fright == Fright.GATHER and off > roam) or (rule.mode == FlockRules.Mode.NIGHT and off > roam)
	if back:
		if a.act != Act.WALK and a.act != Act.RUN:
			a.act = Act.WALK
			a.target = _spot_near(a, anchor, roam * 0.7)
		if _flat(a.target, anchor) > roam:
			a.target = _spot_near(a, anchor, roam * 0.7)
		a.speed = a.species.run_mps * 0.6 if off > roam * 3.0 else a.species.walk_mps
		return
	if a.act == Act.WALK or a.act == Act.RUN or a.act == Act.STEP:
		if _flat(a.at, a.target) > ARRIVE_M and (a.act != Act.STEP or a.act_s > 0.0):
			a.speed = a.species.step_mps if a.act == Act.STEP else a.species.walk_mps
			return
		a.act_s = 0.0
	elif a.act == Act.LIE and rule.mode == FlockRules.Mode.NIGHT:
		a.speed = 0.0
		if a.act_s <= 0.0:                               # in the morning not all at once
			a.act_s = a.rng.randf_range(tuning.night_stir_s.x, tuning.night_stir_s.y)
		return
	if a.act_s > 0.0 and not (rule.mode == FlockRules.Mode.NIGHT and a.act != Act.LIE):
		a.speed = 0.0
		return
	_choose(a, roam)


## The next thing, for one that is where it should be.
func _choose(a: Animal, roam: float) -> void:
	a.speed = 0.0
	a.path = PackedVector3Array()
	if rule.mode == FlockRules.Mode.NIGHT:
		a.act = Act.LIE
		return
	var k: float = a.rng.randf()
	var before: Act = a.act
	if before == Act.GRAZE and k < tuning.lie_chance:
		a.act = Act.LIE
		a.act_s = a.rng.randf_range(tuning.lie_s.x, tuning.lie_s.y)
	elif before == Act.GRAZE and k < tuning.lie_chance + tuning.look_chance:
		a.act = Act.LOOK
		a.act_s = a.rng.randf_range(tuning.look_s.x, tuning.look_s.y)
	elif before == Act.GRAZE:
		a.act = Act.STEP
		a.target = _spot_near(a, anchor, roam)
		a.act_s = tuning.step_m / maxf(a.species.step_mps, 0.01)
		a.speed = a.species.step_mps
		a.stuck_s = 0.0                                   # headway is measured over this step
		a.stuck_from = a.at
	else:
		a.act = Act.GRAZE
		a.act_s = a.rng.randf_range(tuning.graze_s.x, tuning.graze_s.y)
	if (a.act == Act.LOOK or a.act == Act.GRAZE) and a.rng.randf() < tuning.bleat_chance:
		a.bleat_s = a.body.clip_length(&"bleat")


## As one: who is far behind runs harder, who is ahead eases off.
func _think_flight(a: Animal) -> void:
	a.act = Act.RUN
	a.target = _flee_to + FlockRules.spread(a.index, tuning.apart_m * 0.8)
	var d: float = _flat(a.at, a.target)
	a.speed = a.species.run_mps * clampf(d / maxf(_flat(_flock_middle(), _flee_to), 1.0), 0.6, 1.25)
	if d < 1.0:
		a.speed = 0.0
		a.face = _yaw_to(a.at, _threat)


func _think_drive(a: Animal) -> void:
	var head: float = rule.progress * _way_m - tuning.lead_gap_m - tuning.column_gap_m * float(a.index)
	if head <= 0.0:
		a.speed = 0.0
		a.act = Act.LOOK
		return
	a.target = _column(a, minf(head + 0.6, _way_m))
	var d: float = _flat(a.at, a.target)
	a.act = Act.WALK
	if d < ARRIVE_M:
		a.speed = 0.0
		return
	a.speed = a.species.run_mps * 0.6 if d > 3.0 else clampf(d * 1.5, a.species.step_mps, a.species.walk_mps * 1.6)


## A spot to go to within `roam` of `middle`: goats like it higher, sheep near the others.
func _spot_near(a: Animal, middle: Vector3, roam: float) -> Vector3:
	var flock_at: Vector3 = _flock_middle()
	var best: Vector3 = middle
	var best_score: float = -INF
	for i: int in range(4):
		var bearing: float = a.rng.randf_range(-PI, PI)
		var at: Vector3 = middle + Vector3(cos(bearing), 0.0, sin(bearing)) * roam * sqrt(a.rng.randf())
		if not ground.stands(at):
			continue
		var score: float = a.rng.randf() + a.species.climb * (HeightField.shared().height_at(at.x, at.z) - middle.y) \
				- a.species.bunch * _flat(at, flock_at) - _flat(at, a.at) * 0.1
		if score > best_score:
			best_score = score
			best = at
	return best


func _find_walkers() -> void:
	_walkers.clear()
	var middle: Vector3 = _flock_middle()
	for p: VillageDirector.Person in director._people:
		if p.body != null and p.body.is_inside_tree() and not rule.herders.has(p.id) and _flat(p.body.global_position, middle) < WALKERS_M \
				and p.body.horizontal_speed() > STILL_MPS:
			_walkers.append(p.body)


## Away from whoever is too near: the others, the player, the herders and whoever walks through.
func _push_off(a: Animal) -> Vector3:
	var out: Vector3 = Vector3.ZERO
	for other: Animal in animals:
		if other != a and not other.dead:
			out += _away(a.at, other.at, tuning.apart_m, a.index)
	if director.player != null:
		out += _away(a.at, director.player.global_position, tuning.player_apart_m, a.index) * 2.0
	for id: StringName in rule.herders:
		var body: CombatActor = director.body_of(id)
		if body != null and body.is_inside_tree():
			out += _away(a.at, body.global_position, tuning.player_apart_m, a.index)
	for body: CombatActor in _walkers:
		if is_instance_valid(body) and body.is_inside_tree():
			out += _away(a.at, body.global_position, tuning.player_apart_m, a.index)
	return out.limit_length(1.0)


func _away(at: Vector3, from: Vector3, apart: float, index: int) -> Vector3:
	var d: Vector3 = _level(at - from)
	var l: float = d.length()
	if l >= apart:
		return Vector3.ZERO
	if l < 0.01:
		return Vector3(cos(float(index) * 2.4), 0.0, sin(float(index) * 2.4))
	return d / l * (apart - l) / apart


# --- going ---------------------------------------------------------------------------------------------------------------

func _move(a: Animal, dt: float) -> void:
	var goal: Vector3 = a.target
	if a.speed > 0.0 and fright == Fright.NONE and _path_asked != _tick_n and _flat(a.at, goal) > PATH_FROM_M \
			and (a.path.is_empty() or _flat(a.path[a.path.size() - 1], goal) > PATH_AGAIN_M) and not _straight(a.at, goal):
		_ask_way(a)
	while a.path_i < a.path.size() and _flat(a.at, a.path[a.path_i]) < WAYPOINT_M:
		a.path_i += 1
	if a.path_i < a.path.size():
		goal = a.path[a.path_i]
	if a.posture != Posture.STAND:
		a.moved_mps = 0.0
		a.stuck_s = 0.0
		a.stuck_from = a.at
		return
	var wish: Vector3 = Vector3.ZERO
	var to: Vector3 = _level(goal - a.at)
	if a.speed > 0.0 and to.length() > 0.05:
		wish = to.normalized() * minf(a.speed, to.length() / dt)
	# standing animals only give way when they are properly crowded
	if wish != Vector3.ZERO or a.push.length() > 0.25:
		# a light brush only bends a slow step: at a walker's strength it would stop one that grazes its way forward
		wish += a.push * (a.species.walk_mps if a.push.length() > 0.25 else minf(a.speed, a.species.walk_mps))
	a.moved_mps = 0.0
	var want_yaw: float = a.face
	if wish.length_squared() > 0.0025:
		want_yaw = atan2(-wish.x, -wish.z)
		if absf(angle_difference(a.yaw, want_yaw)) > PI * 0.5:
			wish *= 0.35                                   # turning on the spot more than sliding sideways
		_walk(a, wish * dt)
		a.moved_mps = a.moved_mps / dt
	if want_yaw != INF and absf(angle_difference(a.yaw, want_yaw)) > 0.02:
		a.yaw = rotate_toward(a.yaw, want_yaw, deg_to_rad(tuning.turn_rate_deg) * dt)
		a.body.rotation.y = a.yaw
	_mind_stuck(a, dt)


## One step, round what is in the way (or not at all).
func _walk(a: Animal, step: Vector3) -> void:
	var here_free: bool = ground.stands(a.at)
	for turn: float in TURNS_DEG:
		var s: Vector3 = step.rotated(Vector3.UP, deg_to_rad(turn * a.side))
		var to: Vector3 = a.at + s
		var floor_y: float = ground.height(to)
		if not is_finite(floor_y):
			if not (is_inf(floor_y) and not here_free):    # one who stands where none should may walk out of it
				continue
			floor_y = HeightField.shared().height_at(to.x, to.z)
		elif not ground.stands(to + s.normalized() * AHEAD_M) or absf(floor_y - a.at.y) > STEP_UP_M:
			continue
		if turn < -36.0:
			a.side = -a.side
		a.moved_mps = s.length()                           # metres here; the caller divides
		a.at = Vector3(to.x, maxf(floor_y, HeightField.shared().height_at(to.x, to.z)), to.z)
		a.body.global_position = a.at
		return


func _mind_stuck(a: Animal, dt: float) -> void:
	a.stuck_s += dt
	if a.stuck_s < tuning.stuck_s:
		return
	a.stuck_s = 0.0
	var headway: float = _flat(a.at, a.stuck_from)
	a.stuck_from = a.at
	if a.act == Act.STEP:
		# a grazing step held up by the others: it grazes where it is, and does not tread to and fro till the step's time is over
		if a.speed > 0.0 and headway < a.species.step_mps * tuning.stuck_s * STEP_HEADWAY:
			a.act = Act.GRAZE
			a.act_s = a.rng.randf_range(tuning.graze_s.x, tuning.graze_s.y)
			a.speed = 0.0
		a.stuck_n = 0
		return
	if a.speed <= 0.0 or headway > NO_HEADWAY_M or _flat(a.at, a.target) < STUCK_FAR_M:
		a.stuck_n = 0
		return
	a.stuck_n += 1
	_ask_way(a)
	if a.stuck_n >= STUCK_GIVE_UP:
		if director.unseen(a.at):
			var at: Vector3 = ground.nearest(a.target, SNAP_REACH_M)
			if at != Vector3.INF:
				relocations += 1
				a.at = at
				a.body.global_position = at
				a.stuck_n = 0
				a.path = PackedVector3Array()
		else:
			a.target = _spot_near(a, anchor, a.species.roam_m)


## The straight way is free ground all along.
func _straight(from: Vector3, to: Vector3) -> bool:
	var line: Vector3 = _level(to - from)
	var steps: int = ceili(line.length() / tuning.cell_m)
	for i: int in range(1, steps + 1):
		if not ground.stands(from + line * (float(i) / float(steps))):
			return false
	return true


func _ask_way(a: Animal) -> void:
	_path_asked = _tick_n
	a.path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, a.at, a.target, true)
	a.path_i = 0


func _pose(a: Animal) -> void:
	var sp: FlockSpecies = a.species
	var sink: float = sp.lie_sink_m if a.posture == Posture.LIE or a.posture == Posture.SINK else 0.0
	match a.posture:
		Posture.LIE:
			a.body.play(&"lie")
		Posture.RISE:
			a.body.play(&"get_up", sp.rise_rate_fright if fright == Fright.FLEE else 1.0)
		Posture.STAND:
			if a.hit_s > 0.0:
				a.body.play(&"hit")
			elif a.moved_mps > MOVING_MPS:
				a.gait = gait_of(sp, a.moved_mps, a.act == Act.STEP, a.gait)
				a.body.play(a.gait, playback(sp, a.gait, a.moved_mps))
			else:
				a.gait = &""
				if a.bleat_s > 0.0:
					a.body.play(&"bleat")
				elif a.act == Act.LOOK:
					a.body.play(&"look")
				elif a.act == Act.GRAZE or a.act == Act.STEP:
					a.body.play(&"graze")
				else:
					a.body.play(&"idle")
	a.body.lower(sink)
	a.body.lean()
	a.body.pose(a.anim_s)
	a.anim_s = 0.0


static func clip_mps(sp: FlockSpecies, role: StringName) -> float:
	match role:
		&"graze_walk":
			return sp.graze_walk_clip_mps
		&"trot":
			return sp.trot_clip_mps
		&"run":
			return sp.run_clip_mps
	return sp.walk_clip_mps


## The going clip for a ground speed: head down for the small steps of grazing, else walk, trot or run, changing over at the
## speed halfway between two clips (by ratio); the gait it is in is held a little past that.
static func gait_of(sp: FlockSpecies, mps: float, grazing: bool, playing: StringName) -> StringName:
	if grazing and mps <= sp.graze_walk_clip_mps * 2.0:
		return &"graze_walk"
	var quick: bool = playing == &"trot" or playing == &"run"
	var trot_from: float = sqrt(sp.walk_clip_mps * sp.trot_clip_mps) * (1.0 / GAIT_HOLD if quick else GAIT_HOLD)
	var run_from: float = sqrt(sp.trot_clip_mps * sp.run_clip_mps) * (1.0 / GAIT_HOLD if playing == &"run" else GAIT_HOLD)
	if mps >= run_from:
		return &"run"
	return &"trot" if mps >= trot_from else &"walk"


## How fast the clip is played so that the hooves hold the ground.
static func playback(sp: FlockSpecies, role: StringName, mps: float) -> float:
	return mps / maxf(clip_mps(sp, role), 0.01)


# --- fright --------------------------------------------------------------------------------------------------------------

## Whether anything frightening is about now.
func _look_out() -> void:
	var player: Player = director.player as Player
	if player != null:
		var at: Vector3 = player.global_position
		var d: float = _nearest_animal_m(at)
		if d < tuning.run_scare_m and Vector2(player.velocity.x, player.velocity.z).length() > tuning.run_speed_mps:
			frighten(at)
		elif d < tuning.torch_scare_m and player.lantern != null and player.lantern.kind == PlayerLantern.KIND_TORCH and player.lantern.lit:
			frighten(at)
	for n: Node in get_tree().get_nodes_in_group(GroupNames.HOSTILE):
		var foe: CombatActor = n as CombatActor
		if foe != null and not foe.is_dead() and _nearest_animal_m(foe.global_position) < tuning.hostile_scare_m \
				and not _holds_off(foe):
			frighten(foe.global_position)
			return


## At the fold (or lying there for the night) they settle again in spite of an enemy that only stands a way off, or has a fence or a
## wall between: else they would run, come back and run again as long as it is there.
func _holds_off(foe: CombatActor) -> bool:
	if rule.mode != FlockRules.Mode.FOLD and rule.mode != FlockRules.Mode.NIGHT:
		return false
	if foe.horizontal_speed() < STILL_MPS and _nearest_animal_m(foe.global_position) > tuning.run_scare_m:
		return true
	var line: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(foe.global_position + Vector3.UP * 0.5,
			_flock_middle() + Vector3.UP * 0.5, Layers.WORLD | Layers.DOOR)
	return not get_world_3d().direct_space_state.intersect_ray(line).is_empty()


func _hook_shooter() -> void:
	if _shooter != null or not director.player is Player:
		return
	_shooter = (director.player as Player).ranged
	if _shooter != null:
		_shooter.shot.connect(_on_shot)


func _on_shot(_spec_id: StringName, _speed: float, _damage: float) -> void:
	var at: Vector3 = director.player.global_position
	if present and _nearest_animal_m(at) < tuning.shot_scare_m:
		frighten(at)


func _on_noise(at: Vector3, radius: float, _source_id: StringName) -> void:
	if not present or radius < tuning.noise_min_m:
		return
	var reach: float = maxf(tuning.noise_scare_m, minf(radius, tuning.shot_scare_m))
	if _nearest_animal_m(at) < reach:
		frighten(at)


func _nearest_animal_m(at: Vector3) -> float:
	var best: float = INF
	for a: Animal in animals:
		if not a.dead:
			best = minf(best, _flat(a.at, at))
	return best


## Bunch and run from `threat`, all together.
func frighten(threat: Vector3) -> void:
	if not present:
		return
	var fresh: bool = fright != Fright.FLEE or _planned.distance_to(threat) > REPLAN_M
	_threat = threat
	fright = Fright.FLEE
	_fright_s = tuning.flee_s
	if not fresh:
		return
	_planned = threat
	flights += 1
	var middle: Vector3 = _flock_middle()
	var away: Vector3 = _level(middle - threat).normalized()
	if away == Vector3.ZERO:
		away = Vector3.FORWARD
	var best: Vector3 = middle
	var best_score: float = -INF
	for turn: float in TURNS_DEG:
		var want: Vector3 = middle + away.rotated(Vector3.UP, deg_to_rad(turn)) * tuning.flee_m
		if _flat(want, anchor) > tuning.leash_m:
			want = anchor + _level(want - anchor).limit_length(tuning.leash_m)
		var floor_y: float = ground.height(want, true)      # seven asks at most, once a fright
		if not is_finite(floor_y):
			continue
		var at: Vector3 = Vector3(want.x, floor_y, want.z)
		var score: float = _flat(at, threat) - absf(turn) * 0.02
		if score > best_score:
			best_score = score
			best = at
	_flee_to = best
	var way: PackedVector3Array = PackedVector3Array()
	if not _straight(middle, best):
		way = NavigationServer3D.map_get_path(get_world_3d().navigation_map, middle, best, true)
	for a: Animal in animals:
		if not a.dead:
			a.path = way                              # they keep together on one way
			a.path_i = 1
			a.stuck_n = 0
			_think(a)


func _pass_fright(delta: float) -> void:
	if fright == Fright.NONE:
		return
	_fright_s -= delta
	if _fright_s > 0.0:
		return
	match fright:
		Fright.FLEE:
			fright = Fright.HALT
			_fright_s = tuning.halt_s
		Fright.HALT:
			fright = Fright.GATHER
			_fright_s = tuning.gather_s
		_:
			fright = Fright.NONE
	for a: Animal in animals:
		a.act_s = 0.0
		if a.act != Act.DEAD:
			a.act = Act.GRAZE if fright != Fright.HALT else Act.LOOK


# --- blows ---------------------------------------------------------------------------------------------------------------

func hurt(a: Animal, damage: float, attacker: StringName) -> void:
	if a.dead or damage <= 0.0:
		return
	a.health -= damage
	a.hit_s = HIT_S
	var at: Vector3 = a.at
	if attacker == &"player":
		var seen: int = _look_for_witnesses(a)
		var before: int = _violence_seen[a.id] if _violence_seen.has(a.id) else 0
		_violence[a.id] = (load(VillageTuning.PATH) as VillageTuning).violence_settle_s
		_violence_at[a.id] = at
		_violence_seen[a.id] = maxi(before, seen)
	if a.health <= 0.0:
		_kill(a)
	frighten(director.player.global_position if director.player != null else at)


## Who saw it, at most every LOOK_AGAIN_S for one animal. Who did is alarmed as by a blow on one of their own, and remembers it
## as such (VillageWatch.beast_struck): never as a killing, so it counts for no muster.
func _look_for_witnesses(a: Animal) -> int:
	var now: int = Engine.get_physics_frames()
	if now - a.looked_tick < ceili(LOOK_AGAIN_S * float(Engine.physics_ticks_per_second)):
		return 0                                          # the count already held for this victim stands
	a.looked_tick = now
	witness_searches += 1
	var witness: WitnessService = WitnessService.current()
	if witness == null:
		return 0
	var seers: Array[StringName] = witness.witnesses(a.at, Enums.WitnessKind.SIGHT)
	if witness.watch != null:
		witness.watch.beast_struck(a.id, a.at, seers)
	return seers.size()


func _kill(a: Animal) -> void:
	a.dead = true
	a.act = Act.DEAD
	a.health = 0.0
	a.dead_s = DEATH_POSE_S
	Game.state.valley.dead_npcs[a.id] = Clock.day()           # the valley's list of the dead: kept by every save, old ones load as ever
	if a.body != null:
		a.body.lower(0.0)
		a.body.no_more_hits()
		if a.posture == Posture.STAND:
			a.body.play(&"death")
		else:
			a.body.play_from(&"death", a.body.clip_length(&"death") * DEATH_DOWN_FROM)
	if _violence.has(a.id):
		_book(a.id)
	if Saves.service != null:
		Saves.service.request()


func push(a: Animal, by: Vector3) -> void:
	if a.dead or a.body == null:
		return
	var steps: int = ceili(by.length() / 0.1)
	for i: int in range(steps):
		_walk(a, _level(by) / float(steps))
	a.moved_mps = 0.0


## A blow is booked once the animal is left alone, or at once when it dies (deed_violence, once per victim and day).
func _book(id: StringName) -> void:
	Soul.commit_deed(DEED_VIOLENCE, _violence_at[id], _violence_seen[id], id)
	_violence.erase(id)
	_violence_at.erase(id)
	_violence_seen.erase(id)


func settle_now() -> void:
	for id: StringName in _violence.keys():
		_book(id)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
