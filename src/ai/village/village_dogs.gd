class_name VillageDogs
extends VillageCritters
## The dogs of the village (P3-168), made by VillageDirector with VillageDogsTuning.present: one of each coat, each with a house.
## By day they lie beside its door or go a round of the village over free ground, sniffing and sitting; they look at who comes
## near, greet, stand stiff and growl at a bloodied player, and run from violence. At night they sleep by the door, wake to
## somebody coming near and bark, and now and then one barks at the woods. They never push anybody and have no physics body;
## blows and shots pass them by. Where they are is not saved: after a load or a set clock they are where the hour wants them.

enum Mode { REST, ROUND, HOME, GREET, WARN, FLEE, ALARM, WOODS, MEET, ASIDE }
enum Pose { STAND, DOWN, SIT }
enum Stage { NONE, LIFT, GROWL, BARK, RUN, CALM }
enum Kind { WELL, FRAME, MIDDEN, CORNER, LOOK }

const IDLE: StringName = &"Idle"
const IDLE_LOOK: StringName = &"Idle_Look"
const SNIFF: StringName = &"Sniff"
const SNIFF_WALK: StringName = &"Sniff_Walk"
const WALK: StringName = &"Walk"
const TROT: StringName = &"Trot"
const RUN: StringName = &"Run"
const LIE_DOWN: StringName = &"LieDown"
const LIE: StringName = &"Lie"
const SLEEP: StringName = &"Sleep"
const GET_UP: StringName = &"GetUp"
const SIT_DOWN: StringName = &"SitDown"
const SIT: StringName = &"Sit"
const SIT_UP: StringName = &"SitUp"
const BARK: StringName = &"Bark"
const GROWL: StringName = &"Growl"
const SHAKE: StringName = &"Shake"
const LOOPED: Array[StringName] = [IDLE, IDLE_LOOK, SNIFF, SNIFF_WALK, WALK, TROT, RUN, LIE, SLEEP, SIT, BARK, GROWL]
const SOURCE: StringName = &"village_dog"       # of the alarm's noise: no dog or bird takes it for violence
const MIDDEN: String = "res://scenes/world/props/dressing/midden.tscn"
const SENSE_TICKS: int = 8
const MID_M: float = 18.0
const MID_TICKS: int = 4
const FOLK_TICKS: int = 30
const FOLK_M: float = 12.0
const CLOSE_M: float = 4.0                   # who is this near a dog may stand in its way before the next look about
const STEP_S: float = 0.07                   # going is worked in steps no longer than this
const EYE_UP_M: float = 0.55
const ARRIVE_M: float = 0.12
const NOSE_R: float = 0.1
const NOSE_UP_M: float = 0.3                 # a muzzle carried low
const BACK_OUT_S: float = 0.5                # backwards, where it can turn neither way
const FACING: float = 0.12
const AIM_M: float = 1.4                     # it steers for its way this far ahead, as far as it can see open ground
const AVOID_M: float = 0.3                   # a new way keeps this much farther from who stands about than a step must
const AIM_STEPS: int = 4
const PLAN_USEC: int = 120                  # of one dog's way, a tick...
const PLAN_STEPS: int = 10                   # ...or this much of it, on a slow computer...
const PLAN_MOST_USEC: int = 400              # ...but no longer than this...
const FLEE_USEC: int = 600                   # ...more for one that is running off
const FLEE_TRIES: int = 3
const GUIDE_FROM_M: float = 3.0              # a longer way is guided by the walking mesh...
const GUIDE_REACH_M: float = 1.0             # ...when that leads this near the place
const PASS: float = 0.75                     # of the distance kept to somebody, for a step that leads past their side
const HEADWAY_M: float = 0.4
const HEADWAY_S: float = 3.0
const HELD_S: float = 1.0
const DEFLECT: Array[float] = [0.0, 0.4, -0.4, 0.9, -0.9, 1.5, -1.5]
const ASIDE_TURN: Array[float] = [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4]
const STEP_UP_M: float = 0.25
const STEEP: float = 1.0                           # ground that rises more than this for each metre is a wall to them (people: the same 45 degrees)
const BANK: float = 0.43                           # and on ground steeper than this they go, but do not stand about
const ROOF_M: float = 3.5
const FEET_M: float = 0.26                   # from its middle to its fore and hind feet
const LEAN_MOST: float = 0.75                 # up the steepest bank they climb
const LEAN_RATE: float = 10.0


class Dog:
	var bird: CritterDog
	var index: int = 0
	var home: Vector3 = Vector3.ZERO
	var home_yaw: float = 0.0
	var door: StringName = &""
	var placed: bool = false
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var speed: float = 0.0
	var slope: float = 0.0                   # radians its body leans with the ground, nose up
	var laid_at: Vector3 = Vector3.INF       # where and how the ground was last asked
	var laid_yaw: float = INF
	var laid: float = 0.0
	var mode: Mode = Mode.REST
	var stage: Stage = Stage.NONE
	var pose: Pose = Pose.DOWN
	var next_pose: Pose = Pose.DOWN
	var trans_s: float = 0.0                 # to the end of getting up, lying down, sitting, shaking
	var mode_s: float = 0.0                  # in this mode
	var stage_s: float = 0.0
	var left_s: float = 0.0                  # of what it does just now
	var path: PackedVector3Array = PackedVector3Array()
	var path_i: int = 0
	var aim_i: int = 0                       # the point of it steered for, looked for every AIM_STEPS
	var aim_wait: int = 0
	var path_m: PackedFloat32Array = PackedFloat32Array()     # to the end from each point; empty: not measured
	var plan: DogWay                         # the way still being found; `path` is then only its end
	var flee_tries: int = 0
	var spin: float = 0.0                    # turning on the spot the long way round: which way
	var backing_s: float = 0.0               # out of a corner
	var target: Vector3 = Vector3.ZERO
	var gait: DogRules.Gait = DogRules.Gait.WALK
	var top: float = 0.0                     # the speed of this leg
	var nosing: bool = false
	var best_m: float = INF
	var stall_s: float = 0.0
	var retries: int = 0
	var arrived: bool = false
	var stops_left: int = 0
	var stop: Kind = Kind.LOOK
	var tries: int = 0                       # places thought over for this stop
	var claim_yaw: float = INF               # how to stand there
	var resume: Mode = Mode.HOME             # after a greeting, a meeting, a step aside
	var threat: Vector3 = Vector3.ZERO
	var greet_cd_s: float = 0.0
	var meet_cd_s: float = 0.0
	var wake_cd_s: float = 0.0
	var other: int = -1                      # whom it met
	# barking
	var bout_left: int = 0
	var bouts_left: int = 0                  # of a bark at the woods or after a flight: barks left in all
	var mouth_k: int = 0
	var mouths: int = 0                      # of this bout
	var bark_t: float = 0.0
	var pause_s: float = 0.0
	var wake_s: float = 0.0                  # since it woke
	# head
	var look: float = 0.0
	var look_at: Vector3 = Vector3.INF
	var since_s: float = 0.0
	var sensed_tick: int = 0
	var close: Array[VillageDirector.Person] = []


var tuning: VillageDogsTuning
var dogs: Array[Dog] = []
var ready_to_go: bool = false
var barks: int = 0
var bouts: int = 0
var growls: int = 0
var arrivals: int = 0                        # at a stop
var given_up: int = 0                        # ...and ways that led nowhere
var lost_home: int = 0                       # of those, the way home
var claims: PackedVector3Array = PackedVector3Array()     # where each is bound or lies; INF: none

var _body: PhysicsShapeQueryParameters3D
var _rises: Dictionary[Vector2i, float] = {}   # by cell of the ground, what _rise found
var _doorways: PackedVector3Array = PackedVector3Array()
var _spots_of: Array[Vector3] = []           # carcass frames, middens and the well: what is sniffed at
var _kinds_of: Array[Kind] = []
var _square: Vector3 = Vector3.ZERO
var _folk: Array[VillageDirector.Person] = []
var _night: bool = false
var _woods_s: float = 0.0
var _player_was: Vector3 = Vector3.INF
var _player_vel: Vector3 = Vector3.ZERO
var _armed_was: bool = false
var _armed_seen: bool = false
var _near_ray: PhysicsRayQueryParameters3D
var _nose: PhysicsShapeQueryParameters3D


func _init(p_director: VillageDirector, p_tuning: VillageDogsTuning) -> void:
	super(p_director, &"dogs")
	name = "VillageDogs"
	tuning = p_tuning


func _ready() -> void:
	super()
	var drum: CylinderShape3D = CylinderShape3D.new()
	drum.radius = tuning.clear_m
	drum.height = tuning.body_tall_m
	_body = PhysicsShapeQueryParameters3D.new()
	_body.shape = drum
	_body.collision_mask = Layers.WORLD | Layers.DOOR
	_near_ray = PhysicsRayQueryParameters3D.new()
	_near_ray.collision_mask = Layers.WORLD
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = NOSE_R
	_nose = PhysicsShapeQueryParameters3D.new()
	_nose.shape = ball
	_nose.collision_mask = Layers.WORLD | Layers.DOOR
	var n: int = mini(mini(tuning.scenes.size(), tuning.home_spots.size()), mini(tuning.home_doors.size(), tuning.home_yaws_deg.size()))
	claims.resize(n)
	claims.fill(Vector3.INF)
	for i: int in range(n):
		var d: Dog = Dog.new()
		d.index = i
		d.door = tuning.home_doors[i]
		d.home = Vector3(tuning.home_spots[i].x, 0.0, tuning.home_spots[i].y)
		d.home_yaw = deg_to_rad(tuning.home_yaws_deg[i])
		d.bird = CritterDog.new(tuning.scenes[i], LOOPED)
		d.bird.name = "Dog%d" % i
		d.bird.visible = false
		add_child(d.bird)
		dogs.append(d)
	_woods_s = _between(tuning.woods_every_s)


func _loud_m() -> float:
	return tuning.loud_m


func _violent_deeds() -> Array[StringName]:
	return tuning.violent_deeds


func _between(range_of: Vector2) -> float:
	return _rng.randf_range(range_of.x, range_of.y)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- the tick --------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_tick_n += 1
	_time += delta
	if _clock_jumped():
		ready_to_go = false
	_night = CritterRules.between(Clock.now_hours(), tuning.night_from_h, tuning.night_till_h)
	if not ready_to_go and not _arrange():
		return
	_find_eye()
	_track_player(delta)
	if _tick_n % FOLK_TICKS == 0:
		_find_folk()
	_mind_woods(delta)
	for d: Dog in dogs:
		d.since_s += delta
		var out: bool = d.at.distance_squared_to(_eye) < GONE_M * GONE_M
		if not _worked(d):
			continue
		var dt: float = d.since_s
		d.since_s = 0.0
		_step(d, dt)
		_lie_of_land(d, dt)
		if out != d.bird.visible:
			d.bird.visible = out
		var pose: bool = out and _poses(d.bird, d.at)
		if pose:
			d.bird.posed_tick = _tick_n
		d.bird.tick(dt, pose)
	_spent(t0)


## Fore and hind feet on a slope: the body leans with it, a little late.
func _lie_of_land(d: Dog, dt: float) -> void:
	if d.at.distance_squared_to(d.laid_at) > 0.0025 or absf(angle_difference(d.yaw, d.laid_yaw)) > 0.05:
		d.laid_at = d.at
		d.laid_yaw = d.yaw
		var fwd: Vector3 = CritterRules.forward(d.yaw) * FEET_M
		var land: HeightField = HeightField.shared()
		d.laid = atan2(land.height_at(d.at.x + fwd.x, d.at.z + fwd.z) - land.height_at(d.at.x - fwd.x, d.at.z - fwd.z), 2.0 * FEET_M)
		d.laid = clampf(d.laid, -LEAN_MOST, LEAN_MOST)
	d.slope = lerpf(d.slope, d.laid, 1.0 - exp(-LEAN_RATE * dt))
	d.bird.transform = Transform3D(Basis(Vector3.UP, d.yaw) * Basis(Vector3.RIGHT, d.slope), d.at)


## As the hens (VillageCritters._due), thirty times a second and every tick only running; and fifteen times beyond MID_M.
func _worked(d: Dog) -> bool:
	var far: float = d.at.distance_squared_to(_eye)
	if far > MID_M * MID_M and far < FAR_M * FAR_M:
		return (_tick_n + d.index) % MID_TICKS == 0
	return _due(d.index, d.at, d.speed > tuning.run_from_mps)


## Everybody where the hour wants them: at home, lying. False while the world is not there.
func _arrange() -> bool:
	if PlaceLoader.current(get_tree()) == null:
		return false
	var floors: PackedFloat32Array = PackedFloat32Array()
	for d: Dog in dogs:
		var y: float = _solid_floor(d.home)
		if not is_finite(y):
			return false
		floors.append(y)
	_find_spots()
	ready_to_go = true
	_find_doors()
	_rises.clear()
	_find_eye()
	claims.fill(Vector3.INF)
	_armed_seen = false
	_player_was = Vector3.INF
	for d: Dog in dogs:
		d.home.y = floors[d.index]
		d.at = d.home
		d.yaw = d.home_yaw
		d.speed = 0.0
		d.pose = Pose.DOWN
		d.next_pose = Pose.DOWN
		d.trans_s = 0.0
		d.stage = Stage.NONE
		d.mode = Mode.REST
		d.mode_s = 0.0
		d.look = 0.0
		d.look_at = Vector3.INF
		d.greet_cd_s = 0.0
		d.meet_cd_s = 0.0
		d.wake_cd_s = 0.0
		d.since_s = 0.0
		d.placed = true
		d.left_s = _rng.randf_range(5.0, tuning.rest_s.y)
		claims[d.index] = d.home
		d.bird.position = d.at
		d.bird.rotation.y = d.yaw
		d.bird.turn_head(Vector2.ZERO, false)
		d.bird.visible = d.at.distance_squared_to(_eye) < GONE_M * GONE_M
		d.bird.snap(SLEEP if _night else LIE)
		d.bird.offset(_rng.randf_range(0.0, 5.0))
	return true


## The middle of every doorway of the valley. (Looked for by itself: the director looks once, and it must not be too early.)
func _find_doors() -> void:
	_doorways.clear()
	var valley: Node = director.get_parent()
	for n: Node in get_tree().get_nodes_in_group(Door.GROUP):
		var door: Door = n as Door
		if door != null and valley.is_ancestor_of(door):
			var along: Vector3 = Basis(Vector3.UP, door.global_rotation.y - (door.rotation.y - door._base_yaw)).x
			_doorways.append(door.global_position + along * director._width(door) * 0.5)


func _find_spots() -> void:
	_spots_of.clear()
	_kinds_of.clear()
	var perches: CritterPerches = CritterPerches.load_default()
	_square = perches.frames_of_places.get("poi_square", Transform3D.IDENTITY).origin
	var well: PlaceDef = director.place_def(&"plc_well")
	if well != null:
		_spots_of.append(well.position + Vector3(0.0, 0.0, -2.2))
		_kinds_of.append(Kind.WELL)
	var loader: PlaceLoader = PlaceLoader.current(get_tree())
	var square: Node3D = loader.place(&"poi_square") if loader != null else null
	var hides: Node = square.find_child("HideFrames", true, false) if square != null else null
	if hides != null:
		for child: Node in hides.get_children():
			var frame: Node3D = child as Node3D
			if frame != null and frame.visible:
				_spots_of.append(frame.global_position)
				_kinds_of.append(Kind.FRAME)
	var data: Dictionary = HearthSmoke.read(DressingField.DATA_PATH)
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	for entry: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = entry
		var frame_of: Transform3D = perches.frames_of_places.get(JsonUtil.get_string(group, "poi"), Transform3D.IDENTITY)
		for item: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = item
			var mesh: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			if JsonUtil.get_string(mesh, "path") == MIDDEN:
				_spots_of.append(frame_of * Vector3(JsonUtil.to_float(a[1]), 0.0, JsonUtil.to_float(a[2])))
				_kinds_of.append(Kind.MIDDEN)


func _find_folk() -> void:
	_folk.clear()
	for p: VillageDirector.Person in director._people:
		if p.body == null or not is_instance_valid(p.body) or p.dead or p.body.is_dead():
			continue
		for d: Dog in dogs:
			if _flat(p.body.global_position, d.at) < FOLK_M:
				_folk.append(p)
				break
	for d: Dog in dogs:
		d.close.clear()
		for p: VillageDirector.Person in _folk:
			if _flat(p.body.global_position, d.at) < CLOSE_M:
				d.close.append(p)


func _track_player(delta: float) -> void:
	if director.player == null:
		return
	var at: Vector3 = director.player.global_position
	_player_vel = (at - _player_was) / delta if _player_was != Vector3.INF and delta > 0.0 else Vector3.ZERO
	_player_vel.y = 0.0
	if _player_vel.length() > 30.0:
		_player_vel = Vector3.ZERO                   # set somewhere else, not run
	_player_was = at
	var player: Player = _player()
	var armed: bool = player != null and player.combat != null and player.combat.drawn_weapon() != null
	if armed and not _armed_was and _armed_seen:
		for d: Dog in dogs:
			if _flat(at, d.at) < tuning.draw_m:
				_flee(d, at)
	_armed_was = armed
	_armed_seen = true


# --- free ground ------------------------------------------------------------------------------------------------------------

## The floor under a place beside a door, INF while there is none.
func _solid_floor(at: Vector3) -> float:
	var terrain: float = HeightField.shared().height_at(at.x, at.z)
	_near_ray.from = Vector3(at.x, terrain + 1.0, at.z)
	_near_ray.to = Vector3(at.x, terrain - 2.0, at.z)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_near_ray)
	if hit.is_empty():
		return INF
	var point: Vector3 = hit["position"]
	return point.y


func _by_door(at: Vector3, reach: float) -> bool:
	for p: Vector3 in _doorways:
		if absf(p.x - at.x) < reach and absf(p.z - at.z) < reach and _flat(p, at) < reach and absf(p.y - at.y) < 2.0:
			return true
	return false


## The floor where a dog may be, INF where not, NAN where the world is not there yet.
func _floor(at: Vector3) -> float:
	var rise: float = _rise(at)
	return rise + HeightField.shared().height_at(at.x, at.z) if is_finite(rise) else rise


## How far that floor lies above the land. Each cell of the ground is asked once, when a dog first thinks of it: one ray down
## (what it meets well above the terrain is the top of something), whether anything solid is at its body, and one ray up for
## a roof. The land itself is no obstacle, however it slopes, until it is too steep to climb.
func _rise(at: Vector3) -> float:
	var cell: Vector2i = Vector2i(floori(at.x / tuning.cell_m), floori(at.z / tuning.cell_m))
	if _rises.has(cell):
		return _rises[cell]
	var x: float = (float(cell.x) + 0.5) * tuning.cell_m
	var z: float = (float(cell.y) + 0.5) * tuning.cell_m
	var terrain: float = HeightField.shared().height_at(x, z)
	_near_ray.from = Vector3(x, terrain + 1.2, z)
	_near_ray.to = Vector3(x, terrain - 1.5, z)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(_near_ray)
	if hit.is_empty():
		return NAN
	var point: Vector3 = hit["position"]
	var rise: float = point.y - terrain
	if rise > STEP_UP_M or _slope(Vector3(x, 0.0, z)) > STEEP or _by_door(point, tuning.sill_m):
		rise = INF
	else:
		_body.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * tuning.body_up_m)
		_near_ray.from = point + Vector3.UP * tuning.body_up_m
		_near_ray.to = point + Vector3.UP * ROOF_M          # indoors is no place for them, open door or not
		if _in_something(space) or not space.intersect_ray(_near_ray).is_empty():
			rise = INF
	_rises[cell] = rise
	return rise


## Whether the drum of its body, where it was put, is in anything but the land.
func _in_something(space: PhysicsDirectSpaceState3D) -> bool:
	for hit: Dictionary in space.intersect_shape(_body, 16):
		var body: RID = hit["rid"]
		var shape: int = hit["shape"]
		if PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(body, shape)) != PhysicsServer3D.SHAPE_HEIGHTMAP:
			return true
	return false


## How steeply the land rises there, whichever way: 1 is 45 degrees.
func _slope(at: Vector3) -> float:
	var land: HeightField = HeightField.shared()
	return Vector2(land.height_at(at.x + 0.2, at.z) - land.height_at(at.x - 0.2, at.z),
			land.height_at(at.x, at.z + 0.2) - land.height_at(at.x, at.z - 0.2)).length() / 0.4


## Whether a dog heading `yaw` may stand at `at`: its middle and its nose.
func _free(at: Vector3, yaw: float) -> bool:
	var y: float = _floor(at)
	return is_finite(y) and _slope(at) < BANK and absf(_floor(at + CritterRules.forward(yaw) * tuning.nose_m) - y) < STEP_UP_M \
			and not _nose_in(at, yaw)                          # not nose first into a bank


## Whether the nose of a dog at `at` heading `yaw` would be in something solid, or beyond something thin like a fence.
func _nose_in(at: Vector3, yaw: float) -> bool:
	for share: float in [1.0, 0.75]:
		var nose: Vector3 = at + CritterRules.forward(yaw) * tuning.nose_m * share
		if is_finite(_rise(nose)):
			continue                               # nothing anywhere near
		nose.y = at.y
		if _touches(nose):
			return true
	return false


## Whether something solid is at `at`, low above the ground there.
func _touches(at: Vector3) -> bool:
	_nose.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, maxf(at.y, HeightField.shared().height_at(at.x, at.z)) + NOSE_UP_M, at.z))
	return not get_world_3d().direct_space_state.intersect_shape(_nose, 1).is_empty()


## Whether somebody stands in the way of a step from `from` to `to`.
func _crowded(d: Dog, from: Vector3, to: Vector3) -> bool:
	var fwd: Vector3 = to + CritterRules.forward(d.yaw) * tuning.nose_m
	var was: Vector3 = from + CritterRules.forward(d.yaw) * tuning.nose_m
	for p: VillageDirector.Person in d.close:
		if is_instance_valid(p.body) and _in_way(p.body.global_position, from, to, was, fwd):
			return true
	if director.player != null and _in_way(director.player.global_position, from, to, was, fwd):
		return true
	for o: Dog in dogs:
		if o != d and _in_way(o.at, from, to, was, fwd):
			return true
	return false


## A step that leads past somebody's side may come a little nearer, else a dog among standing people could take none at all.
func _in_way(who: Vector3, from: Vector3, to: Vector3, was: Vector3, fwd: Vector3) -> bool:
	return _runs_into(_flat(from, who), _flat(to, who), _flat(from, to), tuning.person_m) \
			or _runs_into(_flat(was, who), _flat(fwd, who), _flat(was, fwd), tuning.person_m * 0.7)


static func _runs_into(before: float, after: float, step: float, keep: float) -> bool:
	if after >= keep or after >= before:
		return false
	var towards: float = clampf((before - after) / maxf(step, 0.0001), 0.0, 1.0)
	return before * before * (1.0 - towards * towards) < keep * keep * PASS * PASS     # how near it leads past them, going on


# --- going ------------------------------------------------------------------------------------------------------------------

func _set_out(d: Dog, to: Vector3, speed: float) -> void:
	d.target = to
	d.path = PackedVector3Array([to])
	d.path_m.clear()
	d.path_i = 0
	var guide: PackedVector3Array = PackedVector3Array()
	var map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) != 0 and _flat(d.at, to) > GUIDE_FROM_M:
		guide = NavigationServer3D.map_get_path(map, d.at, to, true)
		if not guide.is_empty() and _flat(guide[guide.size() - 1], to) > GUIDE_REACH_M:
			guide = PackedVector3Array()
	d.plan = DogWay.new(d.at, to, guide, _walkable, _standing_about(d), tuning.person_m + AVOID_M)
	d.top = speed
	d.nosing = false
	d.arrived = false
	d.best_m = INF
	d.stall_s = 0.0
	d.retries = 0
	d.backing_s = 0.0
	claims[d.index] = to


## Straight there, a few steps.
func _set_out_straight(d: Dog, to: Vector3, speed: float) -> void:
	_set_out(d, to, speed)
	d.plan = null


func _walkable(at: Vector3) -> bool:
	return is_finite(_rise(at))


func _standing_about(d: Dog) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for p: VillageDirector.Person in _folk:
		if is_instance_valid(p.body):
			out.append(p.body.global_position)
	if director.player != null:
		out.append(director.player.global_position)
	for o: Dog in dogs:
		if o != d:
			out.append(o.at)
	return out


func _go_home(d: Dog) -> void:
	_enter(d, Mode.HOME)
	_set_out(d, d.home, tuning.trot_mps if _rng.randf() < tuning.trot_chance else tuning.walk_mps)


func _enter(d: Dog, mode: Mode) -> void:
	d.mode = mode
	d.mode_s = 0.0
	d.stage = Stage.NONE
	d.stage_s = 0.0
	d.path = PackedVector3Array()
	d.plan = null
	d.arrived = false
	d.left_s = 0.0


## Gets the dog into `pose`, one transition after another; true once it is there.
func _posture(d: Dog, pose: Pose) -> bool:
	if d.trans_s > 0.0:
		return false
	if d.pose == pose:
		return true
	var clip: StringName
	if d.pose == Pose.DOWN:
		clip = GET_UP
		d.next_pose = Pose.STAND
	elif d.pose == Pose.SIT:
		clip = SIT_UP
		d.next_pose = Pose.STAND
	elif pose == Pose.DOWN:
		clip = LIE_DOWN
		d.next_pose = Pose.DOWN
	else:
		clip = SIT_DOWN
		d.next_pose = Pose.SIT
	d.speed = 0.0
	_one_shot(d, clip)
	return false


func _one_shot(d: Dog, clip: StringName) -> void:
	d.bird.clip = &""
	d.bird.play(clip, 1.0, 0.2)
	d.trans_s = d.bird.length_of(clip)


func _stand_clip(d: Dog, clip: StringName) -> void:
	d.speed = 0.0
	d.bird.play(clip, 1.0, 0.3)


## Turns towards `yaw` on the spot with small steps; true once it faces that way (or cannot turn). It goes round the other way
## where its nose would meet something.
func _face(d: Dog, yaw: float, dt: float, idle: StringName) -> bool:
	var off: float = angle_difference(d.yaw, yaw)
	if absf(off) < FACING:
		d.spin = 0.0
		_stand_clip(d, idle)
		return true
	var step: float = minf(deg_to_rad(tuning.spot_turn_deg_s) * dt, absf(off))
	var way: float = d.spin if d.spin != 0.0 else signf(off)
	var turned: float = d.yaw + step * way
	if not _nose_in(d.at, d.yaw) and _nose_in(d.at, turned):
		turned = d.yaw - step * way
		if d.spin != 0.0 or _nose_in(d.at, turned):
			d.spin = 0.0
			_stand_clip(d, idle)
			return true
		d.spin = -way                                  # the long way round, and no turning back
	d.yaw = turned
	d.speed = 0.0
	d.bird.rotation.y = d.yaw
	d.bird.play(WALK, tuning.spot_clip_rate, 0.2)
	return false


## Turns on the spot towards its way; with its nose in a corner, where it can turn neither way, it goes backwards a little first.
func _face_way(d: Dog, heading: float, dt: float) -> void:
	if _face(d, heading, dt, IDLE) and absf(angle_difference(d.yaw, heading)) >= FACING:
		d.backing_s = BACK_OUT_S


## Goes on along the way. Sets d.arrived at its end; returns false when it gets nowhere.
func _go(d: Dog, dt: float) -> bool:
	if d.plan != null:
		_stand_clip(d, IDLE)
		if d.mode == Mode.FLEE:
			d.plan.work(FLEE_USEC)
		else:
			d.plan.work(PLAN_USEC, PLAN_STEPS, PLAN_MOST_USEC)
		if not d.plan.done:
			return true
		d.path = d.plan.points
		d.path_m.clear()
		d.path_i = 0
		d.plan = null
		return not d.path.is_empty()
	while dt > 0.0 and not d.arrived and d.plan == null:      # (a new way may be begun on the way)
		var step: float = minf(dt, STEP_S)
		dt -= step
		if not _go_step(d, step):
			return false
	return true


func _go_step(d: Dog, dt: float) -> bool:
	if d.backing_s > 0.0:
		d.backing_s -= dt
		if d.backing_s > 0.0 and _back(d, dt):
			return true
		d.backing_s = 0.0
		d.speed = 0.0
	var n: int = d.path.size()
	while d.path_i < n - 1 and (_flat(d.at, d.path[d.path_i]) < 0.3
			or (_flat(d.at, d.path[d.path_i + 1]) <= _flat(d.at, d.path[d.path_i]) and _open(d.at, d.path[d.path_i + 1]))):
		d.path_i += 1
	d.aim_wait -= 1
	if d.aim_wait <= 0 or d.aim_i < d.path_i or d.aim_i >= n or d.speed < 0.1:
		d.aim_wait = AIM_STEPS
		d.aim_i = d.path_i
		# held up, it keeps to the way itself, which leads round people where the straight line does not
		while d.stall_s < HELD_S and d.aim_i < n - 1 and _flat(d.at, d.path[d.aim_i + 1]) < AIM_M and _open(d.at, d.path[d.aim_i + 1]):
			d.aim_i += 1
	var aim_i: int = d.aim_i
	var aim: Vector3 = d.path[aim_i]
	if d.path_m.size() != n:
		_measure(d)
	var left: float = _flat(d.at, d.path[d.path_i]) + d.path_m[d.path_i]
	var heading: float = CritterRules.yaw_to(d.at, aim)
	var off: float = angle_difference(d.yaw, heading)
	if _flat(d.at, d.target) < ARRIVE_M or (left < ARRIVE_M * 3.0 and (absf(off) > 1.2 or d.stall_s > HELD_S)):
		d.arrived = true
		d.speed = 0.0
		return true
	if left < d.best_m - HEADWAY_M:
		d.best_m = left
		d.stall_s = 0.0
	d.stall_s += dt
	if d.stall_s > HEADWAY_S:                               # somebody in the way, most likely: round them
		d.retries += 1
		if d.retries > 2:
			return false
		var retries: int = d.retries
		_set_out(d, d.target, d.top)
		d.retries = retries
		d.speed = 0.0
		return true
	if d.speed < 0.1 and absf(off) > deg_to_rad(tuning.spot_turn_off_deg):
		_face_way(d, heading, dt)
		return true
	var accel: float = d.top / tuning.start_s
	var want: float = DogRules.approach_speed(d.top, left, off, accel, tuning.sniff_walk_mps * 0.5)
	d.speed = move_toward(d.speed, want, accel * dt)
	var radius: float = tuning.turn_radius_m * maxf(d.speed / tuning.trot_mps, 0.6)
	var rate: float = DogRules.turn_rate(d.speed, radius, deg_to_rad(tuning.turn_least_deg_s)) * dt
	var clear_here: bool = is_finite(_rise(d.at))
	var held: bool = d.stall_s > HELD_S * 2.0
	for sharper: float in [1.0, 2.5]:                      # a tighter turn before stopping
		var yaw: float = rotate_toward(d.yaw, heading, rate * sharper)
		var next: Vector3 = d.at + CritterRules.forward(yaw) * d.speed * dt
		var y: float = _floor(next)
		# held up a while, it cuts the corner of a cell: its way is over free ground
		if not is_finite(y) and (clear_here and not held or _touches(next) and not _touches(d.at)) \
				or _nose_in(next, yaw) or _crowded(d, d.at, next):
			continue
		d.yaw = yaw
		var land: HeightField = HeightField.shared()       # up and down with the land, over a shut cell too, and onto a step
		next.y = d.at.y + land.height_at(next.x, next.z) - land.height_at(d.at.x, d.at.z)
		if is_finite(y):
			next.y = move_toward(next.y, y, 2.0 * dt)
		d.at = next
		d.bird.transform = Transform3D(Basis(Vector3.UP, yaw), next)
		_gait_clip(d)
		return true
	# no step there: stand, and go on turning towards the way
	d.speed = 0.0
	_face_way(d, heading, dt)
	return true


## The metres of the way from each of its points to its end.
func _measure(d: Dog) -> void:
	d.path_m.resize(d.path.size())
	var m: float = 0.0
	for i: int in range(d.path.size() - 1, -1, -1):
		if i < d.path.size() - 1:
			m += _flat(d.path[i], d.path[i + 1])
		d.path_m[i] = m


## Whether the straight line to `to` is open ground.
func _open(from: Vector3, to: Vector3) -> bool:
	var steps: int = ceili(_flat(from, to) / tuning.cell_m)
	for i: int in range(1, steps + 1):
		if not is_finite(_rise(from.lerp(to, float(i) / float(steps)))):
			return false
	return true


func _gait_clip(d: Dog) -> void:
	if d.nosing and d.speed <= tuning.sniff_walk_mps + 0.05:
		d.bird.play(SNIFF_WALK, DogRules.clip_rate(d.speed, tuning.sniff_clip_mps), 0.25)
		return
	d.gait = DogRules.gait_for(d.speed, d.gait, tuning)
	match d.gait:
		DogRules.Gait.RUN:
			d.bird.play(RUN, DogRules.clip_rate(d.speed, tuning.run_clip_mps), 0.15)
		DogRules.Gait.TROT:
			d.bird.play(TROT, DogRules.clip_rate(d.speed, tuning.trot_clip_mps), 0.15)
		_:
			d.bird.play(WALK, DogRules.clip_rate(d.speed, tuning.walk_clip_mps), 0.2)


## One step backwards, facing what it backs from. False when something is behind.
func _back(d: Dog, dt: float) -> bool:
	var next: Vector3 = d.at - CritterRules.forward(d.yaw) * tuning.back_mps * dt
	var y: float = _floor(next)
	var rump: Vector3 = next - CritterRules.forward(d.yaw) * tuning.nose_m
	if not is_finite(y) or not is_finite(_floor(rump)) or _crowded(d, d.at, next):
		return false
	next.y = y
	d.at = next
	d.speed = tuning.back_mps
	d.bird.position = next
	d.bird.play(WALK, -DogRules.clip_rate(tuning.back_mps, tuning.walk_clip_mps), 0.2)
	return true


# --- what a dog does ----------------------------------------------------------------------------------------------------------

func _step(d: Dog, dt: float) -> void:
	d.mode_s += dt
	d.greet_cd_s -= dt
	d.meet_cd_s -= dt
	d.wake_cd_s -= dt
	if d.mode == Mode.ALARM:
		d.wake_s += dt
	if d.trans_s > 0.0:
		d.trans_s -= dt
		if d.trans_s <= 0.0:
			d.trans_s = 0.0
			var rose: bool = d.pose == Pose.DOWN and d.next_pose == Pose.STAND and d.bird.clip == GET_UP
			d.pose = d.next_pose
			if rose and not _night and d.mode == Mode.ROUND and _rng.randf() < tuning.shake_chance:
				_one_shot(d, SHAKE)
	elif _tick_n - d.sensed_tick >= SENSE_TICKS:
		d.sensed_tick = _tick_n
		_sense(d)
	_watch(d, dt)
	if d.trans_s > 0.0:
		return
	match d.mode:
		Mode.REST:
			_do_rest(d, dt)
		Mode.ROUND:
			_do_round(d, dt)
		Mode.HOME:
			_do_home(d, dt)
		Mode.GREET:
			_do_greet(d, dt)
		Mode.WARN:
			_do_warn(d, dt)
		Mode.FLEE:
			_do_flee(d, dt)
		Mode.ALARM:
			_do_alarm(d, dt)
		Mode.WOODS:
			_do_woods(d, dt)
		Mode.MEET:
			_do_meet(d, dt)
		Mode.ASIDE:
			_do_aside(d, dt)


func _do_rest(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.DOWN):
		return
	d.left_s -= dt
	var lying: StringName = d.bird.clip
	if lying != LIE and lying != SLEEP:
		d.bird.play(SLEEP if _night else LIE, 1.0, 0.4)
	elif _night:
		if d.look_at == Vector3.INF:
			d.bird.play(SLEEP, 1.0, 1.5)
	elif lying == SLEEP and d.look_at != Vector3.INF:
		d.bird.play(LIE, 1.0, 1.5)
	elif lying == LIE and d.mode_s > tuning.sleep_after_s and d.look_at == Vector3.INF and _rng.randf() < tuning.sleep_chance * dt / 10.0:
		d.bird.play(SLEEP, 1.0, 1.5)
	if not _night and d.left_s <= 0.0:
		_enter(d, Mode.ROUND)
		d.stops_left = _rng.randi_range(tuning.stops.x, tuning.stops.y)
		d.tries = 0


## A place for the next stop: one is thought over a tick.
func _pick_stop(d: Dog) -> void:
	d.tries += 1
	var turn: float = _rng.randf() * TAU
	var out: Vector3 = Vector3(cos(turn), 0.0, sin(turn))
	var kind: Kind = Kind.LOOK
	var at: Vector3
	var face: float = INF
	var k: float = _rng.randf()
	if k < 0.45 and not _spots_of.is_empty():
		var near: PackedInt32Array = PackedInt32Array()
		for i: int in range(_spots_of.size()):
			if _flat(_spots_of[i], d.home) < tuning.round_m:
				near.append(i)
		if near.is_empty():
			return
		var i_of: int = near[_rng.randi_range(0, near.size() - 1)]
		kind = _kinds_of[i_of]
		at = _spots_of[i_of] + out * _rng.randf_range(0.8, 1.6)
		face = CritterRules.yaw_to(at, _spots_of[i_of])
	else:
		var from: Vector3 = d.home if _rng.randf() < 0.5 else d.at
		at = from + out * _rng.randf_range(4.0, 22.0)
		at.y = HeightField.shared().height_at(at.x, at.z)
		if k < 0.8:
			var wall: Vector3 = _wall_near(at)
			if wall == Vector3.INF:
				return
			kind = Kind.CORNER
			var away: Vector3 = at - wall
			away.y = 0.0
			at = wall + away.normalized() * (tuning.nose_m + 0.3)
			face = CritterRules.yaw_to(at, wall)
	if _flat(at, d.home) > tuning.round_m or _flat(at, d.at) < 2.0 or _flat(at, _square) > 120.0:
		return
	var y: float = _floor(at)
	if not is_finite(y):
		return
	at.y = y
	if _by_door(at, tuning.stop_door_m) or not CritterRules.has_room(at, claims, d.index, tuning.stop_room_m):
		return
	if face == INF:
		face = turn
	if not _free(at, face):
		return
	d.stop = kind
	d.claim_yaw = face if kind != Kind.LOOK else INF
	d.tries = 0
	var trot: bool = _rng.randf() < tuning.trot_chance
	_set_out(d, at, tuning.trot_mps if trot else tuning.walk_mps)
	if not trot and _flat(at, d.at) < tuning.sniff_walk_m and (kind == Kind.CORNER or kind == Kind.MIDDEN):
		d.nosing = true
		d.top = tuning.sniff_walk_mps


## Something solid about knee high within 1.5 m of `at`: a wall, a post, a corner.
func _wall_near(at: Vector3) -> Vector3:
	var turn: float = _rng.randf() * TAU
	for i: int in range(4):
		var a: float = turn + float(i) * PI * 0.5
		_near_ray.from = at + Vector3.UP * tuning.body_up_m
		_near_ray.to = _near_ray.from + Vector3(cos(a), 0.0, sin(a)) * 1.5
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_near_ray)
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			return Vector3(point.x, at.y, point.z)
	return Vector3.INF


func _do_round(d: Dog, dt: float) -> void:
	if _night:
		_go_home(d)
		return
	if d.path.is_empty():
		if d.stops_left <= 0 or d.tries > 60:
			_go_home(d)
			return
		if not _posture(d, Pose.STAND):
			return
		_stand_clip(d, IDLE)
		_pick_stop(d)
		return
	if not d.arrived:
		if not _posture(d, Pose.STAND):
			return
		if not _go(d, dt):
			given_up += 1
			d.path = PackedVector3Array()           # given up: another place
			d.stops_left -= 1
		elif d.arrived:
			arrivals += 1
			var span: Vector2 = tuning.sniff_s
			if d.stop == Kind.LOOK:
				span = tuning.sit_s if _rng.randf() < 0.7 else tuning.look_about_s
			d.left_s = _between(span)
		return
	if d.claim_yaw != INF and d.pose == Pose.STAND:
		if not _face(d, d.claim_yaw, dt, IDLE):
			return
		d.claim_yaw = INF
	d.left_s -= dt
	if d.left_s <= 0.0:
		if _posture(d, Pose.STAND):
			d.stops_left -= 1
			d.path = PackedVector3Array()
			d.tries = 0
		return
	if d.stop == Kind.LOOK:
		if d.left_s > 3.0 and _posture(d, Pose.SIT):
			d.bird.play(SIT, 1.0, 0.3)
		elif d.pose == Pose.STAND:
			_stand_clip(d, IDLE_LOOK)
	else:
		_stand_clip(d, SNIFF)


func _do_home(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	if not d.arrived:
		if d.path.is_empty():
			_set_out(d, d.home, tuning.walk_mps)
		if not _go(d, dt):
			given_up += 1
			lost_home += 1
			if director.unseen(d.at) and director.unseen(d.home):
				d.at = d.home
				d.bird.position = d.at
				d.arrived = true
			else:
				d.path = PackedVector3Array()
		return
	if _face(d, d.home_yaw, dt, IDLE):
		_enter(d, Mode.REST)
		claims[d.index] = d.home
		d.left_s = _between(tuning.rest_s)


func _do_greet(d: Dog, _dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	var to: Vector3 = director.player.global_position if director.player != null else d.at
	if _face(d, CritterRules.yaw_to(d.at, to), _dt, SNIFF if d.mode_s < tuning.greet_s * 0.6 else IDLE):
		pass
	if d.mode_s >= tuning.greet_s or _flat(to, d.at) > tuning.greet_m * 1.5:
		d.greet_cd_s = tuning.greet_again_s
		_resume(d)


## Back to what was broken off.
func _resume(d: Dog) -> void:
	var was: Mode = d.resume
	if was == Mode.REST:
		if _flat(d.at, d.home) < 0.3:
			_enter(d, Mode.REST)
			d.left_s = _between(tuning.rest_s)
		else:
			_go_home(d)
		return
	if was == Mode.ROUND and not _night:
		var path: PackedVector3Array = d.path if d.mode == Mode.MEET else PackedVector3Array()    # met on the way: on it goes
		var plan: DogWay = d.plan if d.mode == Mode.MEET else null
		_enter(d, Mode.ROUND)
		d.path = path
		d.plan = plan
		d.tries = 0
		return
	_go_home(d)


func _break_off(d: Dog, mode: Mode) -> void:
	d.resume = d.mode if d.mode == Mode.REST or d.mode == Mode.ROUND or d.mode == Mode.HOME else d.resume
	_enter(d, mode)
	d.speed = 0.0


func _do_warn(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	var player: Node3D = director.player
	var far: float = INF if player == null else _flat(player.global_position, d.at)
	var bloody: bool = Game.state.player.blood > tuning.blood_min
	if far > tuning.stare_m + 1.0 or not bloody or _night:
		_go_home(d)
		return
	var yaw: float = CritterRules.yaw_to(d.at, player.global_position)
	if far < tuning.back_off_m or d.stage == Stage.RUN:
		if d.stage != Stage.RUN:
			d.stage = Stage.RUN
			d.stage_s = tuning.back_m / tuning.back_mps
		d.stage_s -= dt
		if d.stage_s <= 0.0 or not _back(d, dt):
			if far < tuning.back_off_m + 0.3:
				if not _step_aside(d, player.global_position):     # something behind it: off to a side
					_go_home(d)
			else:
				d.stage = Stage.NONE
		else:
			claims[d.index] = d.at
		return
	if _face(d, yaw, dt, GROWL):
		if d.stage != Stage.GROWL:
			d.stage = Stage.GROWL
			growls += 1                              # no sound: there is no dog's growl among the cues


# --- flight ---------------------------------------------------------------------------------------------------------------------

func _flee(d: Dog, threat: Vector3) -> void:
	if not ready_to_go or d.mode == Mode.FLEE:
		return
	d.threat = threat
	if _night:
		d.wake_cd_s = tuning.wake_again_s         # it has said what it had to
	_enter(d, Mode.FLEE)
	d.speed = 0.0
	d.flee_tries = 0
	_flee_aim(d)
	d.bouts_left = _rng.randi_range(tuning.flee_barks.x, tuning.flee_barks.y)


## Home when that is away from it, else off the other way.
func _flee_aim(d: Dog) -> void:
	if d.flee_tries == 0 and _flat(d.home, d.threat) > _flat(d.at, d.threat) + 5.0 and _flat(d.home, d.at) < tuning.flee_m:
		_set_out(d, d.home, tuning.run_mps)
		return
	var away: float = CritterRules.yaw_to(d.threat, d.at)
	for i: int in range(12):
		var at: Vector3 = d.at + CritterRules.forward(away + _rng.randf_range(-1.0, 1.0)) * tuning.flee_m * (1.0 - 0.07 * float(i))
		at.y = HeightField.shared().height_at(at.x, at.z)
		var y: float = _floor(at)
		if not is_finite(y) or _slope(at) > BANK or _by_door(at, tuning.stop_door_m) or not CritterRules.has_room(at, claims, d.index, tuning.stop_room_m):
			continue
		at.y = y
		_set_out(d, at, tuning.run_mps)
		return
	_set_out(d, d.home, tuning.run_mps)


func _do_flee(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	match d.stage:
		Stage.NONE:
			var going: bool = _go(d, dt)
			if not going and d.flee_tries < FLEE_TRIES:
				d.flee_tries += 1
				_flee_aim(d)
			elif not going or d.arrived:
				d.stage = Stage.GROWL
				d.speed = 0.0
		Stage.GROWL:                                          # turns round to what frightened it
			if _face(d, CritterRules.yaw_to(d.at, d.threat), dt, IDLE):
				d.stage = Stage.BARK
				_start_bout(d, d.bouts_left)
		Stage.BARK:
			if _bark(d, dt):
				d.stage = Stage.CALM
				d.stage_s = tuning.calm_s
		_:
			_stand_clip(d, IDLE_LOOK)
			d.stage_s -= dt
			if d.stage_s <= 0.0:
				_go_home(d)


# --- barking -------------------------------------------------------------------------------------------------------------------

func _start_bout(d: Dog, mouths: int) -> void:
	d.mouths = mouths
	d.mouth_k = 0
	d.bark_t = 0.0
	d.bird.clip = &""
	d.bird.play(BARK, 1.0, 0.1)
	bouts += 1


## One bout: a sound with every opening of the mouth. True when it is over.
func _bark(d: Dog, dt: float) -> bool:
	d.bark_t += dt
	var loop_s: float = d.bird.length_of(BARK)
	if d.mouth_k < d.mouths:
		if d.bark_t >= DogRules.mouth_s(d.mouth_k, tuning.mouth_at_s, loop_s):
			d.mouth_k += 1
			barks += 1
			Audio.play_at(tuning.bark_cue, d.at + CritterRules.forward(d.yaw) * tuning.nose_m + Vector3.UP * EYE_UP_M)
			if Audio.ambience != null:
				Audio.ambience.near_dog_s = tuning.hush_far_s
		return false
	if d.bark_t < DogRules.mouth_s(d.mouths - 1, tuning.mouth_at_s, loop_s) + 0.35:
		return false
	d.bird.play(IDLE, 1.0, 0.25)
	return true


# --- the night -----------------------------------------------------------------------------------------------------------------

func _wake(d: Dog) -> void:
	_enter(d, Mode.ALARM)
	d.stage = Stage.LIFT
	d.stage_s = tuning.lift_s
	d.wake_s = 0.0
	d.bird.play(LIE, 1.0, 0.4)


func _lie_down_again(d: Dog) -> void:
	d.wake_cd_s = tuning.wake_again_s
	if _flat(d.at, d.home) < 0.3:
		_enter(d, Mode.HOME)
		d.arrived = true
		d.path = PackedVector3Array([d.home])
	else:
		_go_home(d)


func _do_alarm(d: Dog, dt: float) -> void:
	var player: Node3D = director.player
	var far: float = INF if player == null else _flat(player.global_position, d.at)
	if not _night or (d.stage > Stage.GROWL and not DogRules.keeps_barking(far, d.wake_s, tuning)):
		_lie_down_again(d)
		return
	if d.stage == Stage.LIFT:
		d.stage_s -= dt
		if d.stage_s <= 0.0:
			d.stage = Stage.GROWL
			d.stage_s = tuning.growl_s
		return
	if not _posture(d, Pose.STAND):
		return
	var yaw: float = d.yaw if player == null else CritterRules.yaw_to(d.at, player.global_position)
	match d.stage:
		Stage.GROWL:
			_face(d, yaw, dt, GROWL)
			if d.bird.clip == GROWL:
				d.stage_s -= dt
				if d.stage_s <= 0.0:
					_alarm_bout(d)
			elif d.wake_s > tuning.bark_most_s:
				_lie_down_again(d)
		Stage.BARK:
			if _bark(d, dt):
				d.stage = Stage.CALM
				d.stage_s = _between(tuning.bout_rest_s)
		_:
			_face(d, yaw, dt, IDLE)
			d.stage_s -= dt
			if d.stage_s <= 0.0:
				_alarm_bout(d)


func _alarm_bout(d: Dog) -> void:
	d.stage = Stage.BARK
	_start_bout(d, _rng.randi_range(tuning.bout.x, tuning.bout.y))
	var noise: float = DogRules.alarm_noise(tuning)
	if noise > 0.0:
		Bus.noise_made.emit(d.at, noise, SOURCE)


## A rite at `at` (CR-3): every dog within `within_m` howls; one that lay stands up and barks at it. Returns how many.
func howl(at: Vector3, within_m: float, cue: StringName) -> int:
	var n: int = 0
	for d: Dog in dogs:
		if _flat(at, d.at) > within_m:
			continue
		n += 1
		Audio.play_at(cue, d.at + Vector3.UP * EYE_UP_M)
		if d.mode == Mode.REST and d.trans_s <= 0.0:
			_enter(d, Mode.WOODS)
			d.bouts_left = _rng.randi_range(tuning.woods_barks.x, tuning.woods_barks.y)
	return n


## Once in a long while, one dog of the village stands up and barks at the woods.
func _mind_woods(delta: float) -> void:
	if not _night:
		return
	_woods_s -= delta
	if _woods_s > 0.0:
		return
	_woods_s = _between(tuning.woods_every_s)
	var from: int = _rng.randi_range(0, maxi(dogs.size() - 1, 0))
	for i: int in range(dogs.size()):
		var d: Dog = dogs[(from + i) % dogs.size()]
		if d.mode == Mode.REST and d.trans_s <= 0.0:
			_enter(d, Mode.WOODS)
			d.bouts_left = _rng.randi_range(tuning.woods_barks.x, tuning.woods_barks.y)
			return


func _do_woods(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	match d.stage:
		Stage.NONE:                                            # the woods lie outward from the square
			if _face(d, CritterRules.yaw_to(_square, d.at), dt, IDLE):
				d.stage = Stage.BARK
				_start_bout(d, d.bouts_left)
		Stage.BARK:
			if _bark(d, dt):
				d.stage = Stage.CALM
				d.stage_s = _between(tuning.look_about_s)
		_:
			_stand_clip(d, IDLE)
			d.stage_s -= dt
			if d.stage_s <= 0.0:
				_enter(d, Mode.HOME)
				d.arrived = true
				d.path = PackedVector3Array([d.home])
				if _flat(d.at, d.home) > 0.3:
					_go_home(d)


# --- meeting and giving way --------------------------------------------------------------------------------------------------

func _do_meet(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	_stand_clip(d, IDLE)
	d.left_s -= dt
	if d.mode_s > dt and d.left_s <= 0.0:
		d.other = -1
		_resume(d)


func _meet(d: Dog, o: Dog) -> void:
	var seconds: float = _between(tuning.meet_s)
	for pair: Array in [[d, o], [o, d]]:
		var a: Dog = pair[0]
		var b: Dog = pair[1]
		var target: Vector3 = a.target
		var path: PackedVector3Array = a.path
		var path_i: int = a.path_i
		var plan: DogWay = a.plan
		_break_off(a, Mode.MEET)
		a.plan = plan
		a.target = target
		a.path = path
		a.path_i = path_i
		a.left_s = seconds
		a.other = b.index
		a.meet_cd_s = tuning.meet_again_s


func _do_aside(d: Dog, dt: float) -> void:
	if not _posture(d, Pose.STAND):
		return
	if d.path.is_empty() or d.arrived or d.mode_s > 5.0 or not _go(d, dt):
		_resume(d)


## Steps out of the way of somebody at `from`; false when there is nowhere to.
func _step_aside(d: Dog, from: Vector3) -> bool:
	var away: float = CritterRules.yaw_to(from, d.at)
	for turn: float in ASIDE_TURN:
		var to: Vector3 = d.at + CritterRules.forward(away + turn) * tuning.aside_m
		to.y = HeightField.shared().height_at(to.x, to.z)
		var y: float = _floor(to)
		if not is_finite(y) or not _free(to, away + turn) or not is_finite(_floor(d.at.lerp(to, 0.5))):
			continue
		to.y = y
		_break_off(d, Mode.ASIDE)
		_set_out_straight(d, to, tuning.walk_mps)
		return true
	return false


# --- what a dog notices -------------------------------------------------------------------------------------------------------

func _sense(d: Dog) -> void:
	if d.mode == Mode.FLEE:
		return
	var player: Player = _player()
	var there: bool = director.player != null
	var at: Vector3 = director.player.global_position if there else Vector3.INF
	var far: float = _flat(at, d.at) if there else INF
	if there and far < tuning.charge_m and _player_vel.length() > tuning.charge_mps \
			and _player_vel.normalized().dot((d.at - at).normalized()) > 0.75:
		_flee(d, at)
		return
	if d.mode == Mode.ALARM:
		return
	var react: DogRules.React = DogRules.React.NONE
	if there:
		react = DogRules.react(_night, far, player != null and player.crouched, Game.state.player.blood > tuning.blood_min,
				d.wake_cd_s <= 0.0, tuning)
	match react:
		DogRules.React.WAKE:
			_wake(d)
			return
		DogRules.React.STARE, DogRules.React.BACK_OFF:
			if d.mode != Mode.WARN and d.mode != Mode.HOME and d.mode != Mode.ASIDE:
				_break_off(d, Mode.WARN)
				return
			if d.mode == Mode.HOME and react == DogRules.React.BACK_OFF:
				_step_aside_if_standing(d, at)
		DogRules.React.GREET:
			if d.greet_cd_s <= 0.0 and (d.mode == Mode.REST or d.mode == Mode.ROUND or d.mode == Mode.HOME):
				_break_off(d, Mode.GREET)
				return
	if _night or d.mode == Mode.WARN or d.mode == Mode.ASIDE or d.pose == Pose.DOWN and d.mode == Mode.REST and far > tuning.person_m:
		pass
	elif there and far < tuning.person_m and (d.path.is_empty() or d.arrived or d.mode == Mode.GREET):
		_step_aside(d, at)
		return
	if d.path.is_empty() or d.arrived:
		for p: VillageDirector.Person in _folk:
			if is_instance_valid(p.body) and _walking(p) and _flat(p.body.global_position, d.at) < tuning.aside_person_m \
					and d.mode != Mode.ASIDE:
				_step_aside(d, p.body.global_position)
				return
	if (d.mode == Mode.ROUND or d.mode == Mode.HOME) and d.meet_cd_s <= 0.0 and not d.path.is_empty() and not d.arrived:
		for o: Dog in dogs:
			if o != d and o.meet_cd_s <= 0.0 and (o.mode == Mode.ROUND or o.mode == Mode.HOME) and o.trans_s <= 0.0 \
					and o.pose == Pose.STAND and _flat(o.at, d.at) < tuning.meet_m:
				_meet(d, o)
				return


func _step_aside_if_standing(d: Dog, from: Vector3) -> void:
	if d.path.is_empty() or d.arrived:
		_step_aside(d, from)


## Whom it looks at, and the head on its way there.
func _watch(d: Dog, dt: float) -> void:
	d.look_at = Vector3.INF
	var lying: bool = d.pose == Pose.DOWN
	var asleep: bool = _night and lying and d.mode == Mode.REST
	if not asleep and director.player != null and _flat(director.player.global_position, d.at) < tuning.look_m:
		d.look_at = director.player.global_position
	elif not asleep and d.mode == Mode.MEET and d.other >= 0:
		d.look_at = dogs[d.other].at
	elif not _night and (lying or d.pose == Pose.SIT):
		var nearest: float = tuning.look_m * 0.5
		for p: VillageDirector.Person in _folk:
			if is_instance_valid(p.body):
				var far: float = _flat(p.body.global_position, d.at)
				if far < nearest:
					nearest = far
					d.look_at = p.body.global_position
	var want: float = 0.0
	var clip: StringName = d.bird.clip
	if d.look_at != Vector3.INF and d.speed < tuning.trot_mps and clip != BARK and clip != SHAKE and clip != SNIFF:
		var limit: float = deg_to_rad(tuning.look_deg)
		var off: float = angle_difference(d.yaw, CritterRules.yaw_to(d.at, d.look_at))
		if absf(off) < deg_to_rad(150.0):
			want = clampf(off, -limit, limit)
	var rate: float = minf(deg_to_rad(tuning.look_deg_s), absf(want - d.look) * 6.0 + 0.05)
	d.look = move_toward(d.look, want, rate * dt)
	d.bird.turn_head(Vector2(d.look, 0.0), absf(d.look) > 0.001)


func _violence(at: Vector3) -> void:
	for d: Dog in dogs:
		if _flat(at, d.at) < tuning.violence_m:
			_flee(d, at)


func _on_noise(at: Vector3, radius: float, source_id: StringName) -> void:
	if source_id != SOURCE:
		super(at, radius, source_id)
