class_name VillageRavens
extends VillageCritters
## The ravens of the village (P3-168), made by VillageDirector with VillageRavensTuning.present. By day they sit on the roofs and
## the carcass frames, walk and eat on open ground and fly between; they watch the player with their heads, go up when somebody
## comes near or something violent happens, and gather at the dead who lie out of doors. At night they sit in a row on the church.
## Where they are is not saved: after a load or a set clock they are where the hour wants them. Looks and sound only.

enum Do { SIT, GROUND, TAKEOFF, FLY, LAND }
enum Place { ROOF, FRAME, GROUND, ROW, CORPSE }

const IDLE: StringName = &"Idle"
const RUFFLE: StringName = &"Ruffle"
const PREEN: StringName = &"Preen"
const EAT: StringName = &"Eat"
const CALL: StringName = &"Call"
const WALK: StringName = &"Walk"
const HOP: StringName = &"Hop"
const FLY: StringName = &"Fly"
const GLIDE: StringName = &"Glide"
const TAKEOFF: StringName = &"TakeOff"
const LAND: StringName = &"Land"
const LOOPED: Array[StringName] = [IDLE, WALK, FLY, GLIDE]
const SENSE_TICKS: int = 6
const CHECK_TICKS: int = 60
const EYE_UP_M: float = 0.3
const MOST_CORPSES: int = 8
const TRIES: int = 6
const ROOF_UP_M: float = 8.0             # a body with something this close over it lies indoors
const SHORT_M: float = 2.5               # nearer than this on the ground is walked, not flown
const MIDDEN: String = "res://scenes/world/props/dressing/midden.tscn"


class Raven:
	var bird: CritterBird
	var index: int = 0
	var active: bool = false
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var does: Do = Do.SIT
	var place: Place = Place.ROOF
	var rail: int = -1
	var point: int = -1
	var act: StringName = &""
	var act_s: float = 0.0
	var stay_s: float = 0.0
	var t: float = 0.0                        # into a hop, a take-off, a landing
	var from: Vector3 = Vector3.ZERO          # of a hop
	var to: Vector3 = Vector3.ZERO            # of a hop, a walk, a flight
	var from_yaw: float = 0.0
	var to_yaw: float = 0.0
	var to_place: Place = Place.ROOF
	var to_rail: int = -1
	var to_point: int = -1
	var flight: CritterFlight
	var gone_m: float = 0.0
	var speed: float = 0.0
	var cruise: float = 0.0
	var land_from: float = 0.0
	var roll: float = 0.0
	var glide_s: float = 0.0
	var gliding: bool = false
	var scare_at: int = -1
	var circle: bool = false
	var threat: Vector3 = Vector3.ZERO
	var row_s: float = -1.0                   # to setting off for the church, or from it
	var roosts: bool = false
	var corpse: int = -1
	var back_s: float = 0.0
	var look_to: Vector2 = Vector2.ZERO
	var look_s: float = 0.0
	var call_s: float = -1.0
	var since_s: float = 0.0                  # not yet worked (far off)
	var sensed_tick: int = 0


class Corpse:
	var id: int = 0                           # the body's instance; 0: free
	var at: Vector3 = Vector3.ZERO
	var due_s: float = 0.0
	var want: int = 0


var tuning: VillageRavensTuning
var perches: CritterPerches
var ravens: Array[Raven] = []
var claims: PackedVector3Array = PackedVector3Array()     # where each is, or is bound; INF: none
var corpses: Array[Corpse] = []
var ready_to_go: bool = false
var flights: int = 0
var calls: int = 0

var _ground: FlockGround
var _frames: Array[Node3D] = []
var _middens: PackedVector3Array = PackedVector3Array()
var _square: Vector3 = Vector3.ZERO
var _row: PackedInt32Array = PackedInt32Array()           # by raven: the point of the church's ridge
var _pending: PackedInt32Array = PackedInt32Array()       # by raven: scare_at, for the others to keep clear of
var _planned_tick: int = -1
var _call_in_s: float = 0.0
var _roosting: bool = false
var _player_was: Vector3 = Vector3.INF
var _player_mps: float = 0.0
var _folk: PackedVector3Array = PackedVector3Array()      # who has a body, looked up now and then
var _folk_walks: PackedByteArray = PackedByteArray()


func _init(p_director: VillageDirector, p_tuning: VillageRavensTuning) -> void:
	super(p_director, &"ravens")
	name = "VillageRavens"
	tuning = p_tuning


func _ready() -> void:
	super()
	perches = CritterPerches.load_default()
	_ground = FlockGround.new(self, load(VillageFlockTuning.PATH) as VillageFlockTuning)
	_ground.mesh_needed = false
	var n: int = tuning.count + tuning.extra
	claims.resize(n)
	claims.fill(Vector3.INF)
	_pending.resize(n)
	_pending.fill(-1)
	for i: int in range(n):
		var r: Raven = Raven.new()
		r.index = i
		r.bird = CritterBird.new(tuning.scene, LOOPED)
		r.bird.name = "Raven%d" % i
		r.bird.visible = false
		r.flight = CritterFlight.new()
		add_child(r.bird)
		ravens.append(r)
	for i: int in range(MOST_CORPSES):
		corpses.append(Corpse.new())
	_call_in_s = _between(tuning.call_every_s)
	var square: Transform3D = perches.frames_of_places.get("poi_square", Transform3D.IDENTITY)
	_square = square.origin
	_find_middens()
	_set_row()


func _loud_m() -> float:
	return tuning.loud_m


func _violent_deeds() -> Array[StringName]:
	return tuning.violent_deeds


func _between(range_of: Vector2) -> float:
	return _rng.randf_range(range_of.x, range_of.y)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_middens() -> void:
	var data: Dictionary = HearthSmoke.read(DressingField.DATA_PATH)
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	for entry: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = entry
		var poi: String = JsonUtil.get_string(group, "poi")
		var frame: Transform3D = perches.frames_of_places.get(poi, Transform3D.IDENTITY)
		for item: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = item
			var mesh: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			if JsonUtil.get_string(mesh, "path") == MIDDEN:
				_middens.append(frame * Vector3(JsonUtil.to_float(a[1]), 0.0, JsonUtil.to_float(a[2])))


## Every raven's own place in the row on the church, from the middle of its ridge outwards.
func _set_row() -> void:
	var rail: CritterPerches.Rail = perches.church_rail()
	if rail == null:
		return
	var apart: int = 1
	while apart < rail.points.size() - 1 and rail.points[apart].distance_to(rail.points[0]) < tuning.row_m:
		apart += 1
	_row.resize(ravens.size())
	var middle: int = rail.points.size() >> 1
	for i: int in range(ravens.size()):
		var k: int = (i + 1) >> 1
		_row[i] = clampi(middle + (k if i % 2 == 1 else -k) * apart, 0, rail.points.size() - 1)


func _row_rail() -> int:
	for i: int in range(perches.rails.size()):
		if perches.rails[i].kind == "church":
			return i
	return -1


# --- the tick --------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_tick_n += 1
	_time += delta
	var jumped: bool = _clock_jumped()
	if jumped:
		ready_to_go = false
	if not ready_to_go:
		if PlaceLoader.current(get_tree()) == null:
			return
		_arrange()
	_ground.begin_tick()
	_find_eye()
	_track_player(delta)
	_roosting = CritterRules.between(Clock.now_hours(), tuning.roost_from_h, tuning.roost_till_h)
	if _tick_n % CHECK_TICKS == 0:
		_check_numbers()
		_find_frames()
		_find_corpses()
		_send_to_corpses()
	if _tick_n % (SENSE_TICKS * 2) == 0:
		_find_folk()
	_call(delta)
	for r: Raven in ravens:
		if not r.active:
			continue
		r.since_s += delta
		if r.scare_at >= 0 and _tick_n >= r.scare_at and _planned_tick != _tick_n:
			_go_up(r)
		var flying: bool = r.does >= Do.TAKEOFF
		if not (_due(r.index, r.at, flying) or (flying and (_tick_n + r.index) % 2 == 0)):
			continue
		var dt: float = r.since_s
		r.since_s = 0.0
		_step(r, dt)
		_show(r)
		if r.bird.visible:
			var pose: bool = _poses(r.bird, r.at)
			if pose:
				r.bird.posed_tick = _tick_n
			r.bird.tick(dt, pose)
	_spent(t0)


func _find_folk() -> void:
	_folk.clear()
	_folk_walks.clear()
	for p: VillageDirector.Person in director._people:
		if p.body != null and is_instance_valid(p.body) and not p.dead and not p.body.is_dead():
			_folk.append(p.body.global_position)
			_folk_walks.append(1 if _walking(p) else 0)


func _track_player(delta: float) -> void:
	if director.player == null:
		return
	var p: Vector3 = director.player.global_position
	_player_mps = _flat(p, _player_was) / delta if _player_was != Vector3.INF and delta > 0.0 else 0.0
	_player_was = p


func _show(r: Raven) -> void:
	var most: float = GONE_M if r.does == Do.GROUND else SKY_GONE_M
	var on: bool = r.at.distance_squared_to(_eye) < most * most
	if on != r.bird.visible:
		r.bird.visible = on


## Everybody where the hour wants them, at once.
func _arrange() -> void:
	ready_to_go = true
	_find_eye()
	_find_frames()
	_roosting = CritterRules.between(Clock.now_hours(), tuning.roost_from_h, tuning.roost_till_h)
	for c: Corpse in corpses:
		c.id = 0
	claims.fill(Vector3.INF)
	_pending.fill(-1)
	var n: int = _number()
	for r: Raven in ravens:
		r.active = r.index < n
		r.bird.visible = false
		r.corpse = -1
		r.scare_at = -1
		r.row_s = -1.0
		r.call_s = -1.0
		r.roosts = _roosting
		r.since_s = 0.0
		if not r.active:
			continue
		if not (_roosting and _aim_row(r)) and not _aim(r, false):
			r.active = false
			continue
		_settle(r)
		r.stay_s = _rng.randf_range(0.0, tuning.stay_s.y)
		r.bird.offset(_rng.randf_range(0.0, 5.0))
		_show(r)
		r.bird.tick(0.0, true)


func _number() -> int:
	return tuning.count + (tuning.extra if Soul.shadow() >= tuning.extra_shadow else 0)


## The crows gather: the extra ones come where nobody looks.
func _check_numbers() -> void:
	var n: int = _number()
	for r: Raven in ravens:
		var want: bool = r.index < n
		if want == r.active:
			continue
		if not want:
			if director.unseen(r.at):
				r.active = false
				r.bird.visible = false
				claims[r.index] = Vector3.INF
			continue
		r.corpse = -1
		r.scare_at = -1
		r.roosts = _roosting
		if (_roosting and _aim_row(r)) or _aim(r, false):
			if director.unseen(r.to):
				r.active = true
				_settle(r)
			else:
				claims[r.index] = Vector3.INF


# --- where to --------------------------------------------------------------------------------------------------------------

## Sets r.to to a free place of its choice and claims it. `roof_only`: up, out of harm's way.
func _aim(r: Raven, roof_only: bool) -> bool:
	var gathering: bool = Soul.shadow() >= tuning.extra_shadow and director.player != null
	var k: float = _rng.randf() * (tuning.roof_weight + tuning.ground_weight + tuning.frame_weight)
	if not roof_only and k >= tuning.roof_weight:
		if k < tuning.roof_weight + tuning.ground_weight:
			if _aim_ground(r, gathering):
				return true
		elif _aim_frame(r):
			return true
	return _aim_roof(r, gathering)


func _claim(r: Raven, at: Vector3, yaw: float, place: Place, rail: int, point: int) -> bool:
	if not CritterRules.has_room(at, claims, r.index, tuning.room_m):
		return false
	claims[r.index] = at
	r.to = at
	r.to_yaw = yaw
	r.to_place = place
	r.to_rail = rail
	r.to_point = point
	return true


func _aim_roof(r: Raven, gathering: bool) -> bool:
	var best_rail: int = -1
	var best_point: int = -1
	var best: float = INF
	var tries: int = 0
	while tries < TRIES * 4 and not perches.rails.is_empty():
		tries += 1
		var i: int = _rng.randi_range(0, perches.rails.size() - 1)
		var rail: CritterPerches.Rail = perches.rails[i]
		var k: int = _rng.randi_range(0, rail.points.size() - 1)
		var at: Vector3 = rail.points[k]
		if not CritterRules.has_room(at, claims, r.index, tuning.room_m):
			continue
		# under the gathering Shadow the nearest to the player of those tried; else the first, unless it is the threat's own
		var score: float = _flat(at, director.player.global_position) if gathering else 0.0
		if r.circle and _flat(at, r.threat) < tuning.circle_m * 2.0:
			score += 1000.0
		if score < best:
			best = score
			best_rail = i
			best_point = k
		if best == 0.0 or (tries >= TRIES * 2 and best_rail >= 0):
			break
	if best_rail < 0:
		return false
	var chosen: CritterPerches.Rail = perches.rails[best_rail]
	var yaw: float = chosen.across + (PI if _rng.randf() < 0.5 else 0.0)
	return _claim(r, chosen.points[best_point], yaw, Place.ROOF, best_rail, best_point)


func _aim_row(r: Raven) -> bool:
	var i: int = _row_rail()
	if i < 0 or _row.is_empty():
		return false
	var rail: CritterPerches.Rail = perches.rails[i]
	# they all look the same way, down over the village
	var yaw: float = rail.across
	if CritterRules.forward(yaw).dot(_square - rail.points[0]) < 0.0:
		yaw += PI
	var at: Vector3 = rail.points[_row[r.index]]
	claims[r.index] = Vector3.INF
	return _claim(r, at, yaw, Place.ROW, i, _row[r.index])


func _find_frames() -> void:
	_frames.clear()
	var loader: PlaceLoader = PlaceLoader.current(get_tree())
	var square: Node3D = loader.place(&"poi_square") if loader != null else null
	if square == null:
		return
	var hides: Node = square.find_child("HideFrames", true, false)
	if hides == null:
		return
	for child: Node in hides.get_children():
		var frame: Node3D = child as Node3D
		if frame != null and frame.visible:
			_frames.append(frame)


func _aim_frame(r: Raven) -> bool:
	if _frames.is_empty():
		return false
	var frame: Node3D = _frames[_rng.randi_range(0, _frames.size() - 1)]
	var kind: String = frame.scene_file_path.get_file().get_basename()
	if not perches.frames.has(kind):
		return false
	var points: PackedVector3Array = perches.frames[kind]
	var at: Vector3 = frame.global_transform * points[_rng.randi_range(0, points.size() - 1)]
	var forward: Vector3 = frame.global_transform.basis.z
	var yaw: float = atan2(-forward.x, -forward.z) + (PI if _rng.randf() < 0.5 else 0.0)
	return _claim(r, at, yaw, Place.FRAME, -1, -1)


## The floor under `at` where a raven may stand, INF where not (or not yet known).
func _floor(at: Vector3, now: bool) -> float:
	var y: float = _ground.height(at, now)
	if not is_finite(y):
		return INF
	var terrain: float = HeightField.shared().height_at(at.x, at.z)
	return terrain if absf(y - terrain) < 0.15 else y


func _aim_ground(r: Raven, gathering: bool) -> bool:
	for i: int in range(TRIES):
		var at: Vector3
		var turn: float = _rng.randf() * TAU
		var k: float = _rng.randf()
		if gathering:
			var d: float = _between(tuning.near_player_m)
			at = director.player.global_position + Vector3(cos(turn), 0.0, sin(turn)) * d
		elif k < 0.4 and not _frames.is_empty():
			at = _frames[_rng.randi_range(0, _frames.size() - 1)].global_position \
					+ Vector3(cos(turn), 0.0, sin(turn)) * _rng.randf_range(0.8, tuning.area_spread_m)
		elif k < 0.7 and not _middens.is_empty():
			at = _middens[_rng.randi_range(0, _middens.size() - 1)] \
					+ Vector3(cos(turn), 0.0, sin(turn)) * _rng.randf_range(0.3, tuning.area_spread_m)
		else:
			at = _square + Vector3(cos(turn), 0.0, sin(turn)) * _between(tuning.square_ring_m)
		if perches.roof_over(at, tuning.clear_of_roof_m) > -INF or _person_near(at, tuning.clear_of_people_m) \
				or _player_near(at, tuning.shy_running_m):
			continue
		var y: float = _floor(at, true)
		if not is_finite(y):
			continue
		at.y = y
		if _claim(r, at, _rng.randf_range(-PI, PI), Place.GROUND, -1, -1):
			return true
	return false


func _person_near(at: Vector3, reach: float) -> bool:
	for p: Vector3 in _folk:
		if _flat(p, at) < reach:
			return true
	return false


func _player_near(at: Vector3, reach: float) -> bool:
	return director.player != null and _flat(director.player.global_position, at) < reach


## Sets `r` down at the place it aimed at.
func _settle(r: Raven) -> void:
	r.at = r.to
	r.yaw = r.to_yaw
	r.place = r.to_place
	r.rail = r.to_rail
	r.point = r.to_point
	r.does = Do.GROUND if r.to_place == Place.GROUND or r.to_place == Place.CORPSE else Do.SIT
	r.stay_s = _between(tuning.stay_s)
	r.roll = 0.0
	r.circle = false
	r.bird.position = r.at
	r.bird.rotation = Vector3(0.0, r.yaw, 0.0)
	_start(r, IDLE, _between(tuning.idle_s))


# --- going up and across ----------------------------------------------------------------------------------------------------

## Flies to r.to.
func _fly(r: Raven) -> void:
	var flying: bool = r.does >= Do.TAKEOFF
	var circle_r: float = 0.0
	var circle: Vector3 = Vector3.ZERO
	var turns: float = 0.0
	var over: float = tuning.over_m
	if r.circle:
		circle = r.threat
		circle_r = tuning.circle_m * _rng.randf_range(0.8, 1.25)
		turns = _between(tuning.circle_turns)
		over = tuning.circle_up_m
	r.flight.draw(r.at, r.yaw, r.to, r.to_yaw, over, circle, circle_r, turns)
	if flying:
		r.flight.lift(perches, HeightField.shared())      # in the air there is no waiting
	_planned_tick = _tick_n
	flights += 1
	r.gone_m = 0.0
	r.cruise = _between(tuning.fly_mps)
	r.call_s = -1.0
	r.look_to = Vector2.ZERO
	r.bird.turn_head(Vector2.ZERO, false)
	r.gliding = false
	r.glide_s = _between(tuning.flap_s)
	if flying:
		r.does = Do.FLY
		r.bird.play(FLY)
	else:
		r.does = Do.TAKEOFF
		r.t = 0.0
		r.speed = 0.0
		r.act = TAKEOFF
		r.bird.play(TAKEOFF, 1.0, 0.08)


## A scare's time has come.
func _go_up(r: Raven) -> void:
	r.scare_at = -1
	_pending[r.index] = -1
	claims[r.index] = Vector3.INF
	if _roosting and r.roosts:
		if not _aim_row(r):
			return
	elif not _aim(r, true):
		claims[r.index] = r.at
		return
	_fly(r)


func _scare(r: Raven, after_s: float, circle: bool, threat: Vector3) -> void:
	if r.scare_at >= 0:
		return
	var from: int = maxi(roundi(after_s * float(Engine.physics_ticks_per_second)), 1)
	r.scare_at = CritterRules.scare_tick(_tick_n, from, _pending)
	_pending[r.index] = r.scare_at
	r.circle = circle
	r.threat = threat
	if r.corpse >= 0:
		r.back_s = _between(tuning.corpse_back_s)


func _violence(at: Vector3) -> void:
	if not ready_to_go:
		return
	for r: Raven in ravens:
		if r.active and _flat(at, r.at) < tuning.violence_m and not (r.does >= Do.TAKEOFF and r.circle):
			_scare(r, _rng.randf_range(0.0, tuning.follow_s.y), true, at)


## One on the ground looks about for who comes.
func _sense(r: Raven) -> void:
	var up: bool = false
	var threat: Vector3 = r.at
	var player: Player = _player()
	if director.player != null:
		var d: float = _flat(director.player.global_position, r.at)
		var shy: float = tuning.shy_crouched_m if player != null and player.crouched else tuning.shy_m
		var running: bool = _player_mps > tuning.run_mps or (player != null and player.is_sprinting())
		if d < shy or (running and d < tuning.shy_running_m):
			up = true
			threat = director.player.global_position
	if not up:
		for i: int in range(_folk.size()):
			if _folk_walks[i] == 1 and _flat(_folk[i], r.at) < tuning.shy_walker_m:
				up = true
				threat = _folk[i]
				break
	if not up:
		return
	_scare(r, 0.0, false, threat)
	for o: Raven in ravens:
		if o != r and o.active and o.does == Do.GROUND and o.at.distance_to(r.at) < tuning.follow_m:
			_scare(o, _between(tuning.follow_s), false, threat)


# --- one raven's tick --------------------------------------------------------------------------------------------------------

func _step(r: Raven, dt: float) -> void:
	if r.does >= Do.TAKEOFF:
		_step_flight(r, dt)
		return
	if r.does == Do.GROUND and r.scare_at < 0 and _tick_n - r.sensed_tick >= SENSE_TICKS:
		r.sensed_tick = _tick_n
		_sense(r)
	_mind_night(r, dt)
	if r.does >= Do.TAKEOFF:
		return
	_watch(r, dt)
	r.act_s -= dt
	if r.call_s >= 0.0:
		r.call_s -= dt
		if r.call_s < 0.0:
			calls += 1
			Audio.play_at(tuning.call_cue, r.at + Vector3.UP * EYE_UP_M)
	if r.act == HOP:
		_step_hop(r, dt)
		return
	if r.act == WALK:
		_step_walk(r, dt)
		return
	if r.roosts:
		return
	if r.corpse >= 0:
		_attend(r, dt)
		return
	r.stay_s -= dt
	if r.stay_s <= 0.0 and r.scare_at < 0 and r.act == IDLE and _planned_tick != _tick_n:
		_move_on(r)
		return
	if r.act_s <= 0.0:
		_choose(r)


## To the church at dusk, one after the other; off it at first light.
func _mind_night(r: Raven, dt: float) -> void:
	if r.roosts == _roosting:
		r.row_s = -1.0
		return
	if r.row_s < 0.0:
		r.row_s = _rng.randf_range(0.0, tuning.go_over_s if _roosting else tuning.leave_over_s)
		return
	r.row_s = maxf(r.row_s - dt, 0.0)
	if r.row_s > 0.0 or r.scare_at >= 0 or _planned_tick == _tick_n:
		return
	r.row_s = -1.0
	r.roosts = _roosting
	claims[r.index] = Vector3.INF
	r.corpse = -1
	r.circle = false
	if _roosting:
		if _aim_row(r):
			_fly(r)
	elif _aim(r, false):
		_fly(r)


func _move_on(r: Raven) -> void:
	var held: Vector3 = claims[r.index]
	claims[r.index] = Vector3.INF
	if not _aim(r, false):
		claims[r.index] = held
		r.stay_s = _between(tuning.stay_s)
		return
	if r.does == Do.GROUND and r.to_place == Place.GROUND and r.to.distance_to(r.at) < SHORT_M:
		r.stay_s = _between(tuning.stay_s)
		_start(r, WALK, 0.0)
		return
	_fly(r)


func _start(r: Raven, act: StringName, seconds: float) -> void:
	if act == IDLE and not r.roosts and not _may(r, IDLE):
		act = PREEN if _may(r, PREEN) else RUFFLE
		seconds = 0.0
	r.act = act
	r.act_s = seconds if seconds > 0.0 else r.bird.length_of(act)
	r.bird.play(act)


## Whether one more may do `act`: not all of them at once, and few preen or ruffle together.
func _may(r: Raven, act: StringName) -> bool:
	var same: int = 0
	var others: int = 0
	for o: Raven in ravens:
		if o != r and o.active:
			others += 1
			if o.act == act and o.does < Do.TAKEOFF:
				same += 1
	if act == PREEN or act == RUFFLE:
		return same < tuning.same_at_once
	return others == 0 or same < others


func _choose(r: Raven) -> void:
	var k: float = _rng.randf()
	var next: StringName = IDLE
	if r.does == Do.SIT:
		if k < 0.12:
			next = RUFFLE
		elif k < 0.24:
			next = PREEN
		elif k < 0.42 and r.place == Place.ROOF:
			next = HOP
	elif k < 0.3:
		next = WALK
	elif k < 0.55:
		next = EAT
	elif k < 0.65:
		next = HOP
	elif k < 0.72:
		next = PREEN
	if r.act != IDLE and next != WALK and next != HOP and next != EAT:
		next = IDLE                                       # a rest between two doings
	if not _may(r, next):
		next = IDLE if next != IDLE else (PREEN if _may(r, PREEN) else RUFFLE)
	match next:
		HOP:
			if not _hop_aim(r):
				_start(r, IDLE, _between(tuning.idle_s))
		WALK:
			if _walk_aim(r):
				_start(r, WALK, 0.0)
			else:
				_start(r, IDLE, _between(tuning.idle_s))
		IDLE:
			_start(r, IDLE, _between(tuning.idle_s))
		_:
			_start(r, next, 0.0)


func _start_hop(r: Raven, to: Vector3, to_yaw: float) -> void:
	r.from = r.at
	r.from_yaw = r.yaw
	r.to = to
	r.to_yaw = to_yaw
	r.t = 0.0
	claims[r.index] = to
	r.act = HOP
	r.act_s = r.bird.length_of(HOP)
	r.bird.play(HOP, 1.0, 0.05)


## A hop along the ridge, or on the ground.
func _hop_aim(r: Raven) -> bool:
	if r.does == Do.SIT:
		if r.place != Place.ROOF or r.rail < 0:
			return false
		var rail: CritterPerches.Rail = perches.rails[r.rail]
		var k: int = r.point + (1 if _rng.randf() < 0.5 else -1) * _rng.randi_range(1, 2)
		if k < 0 or k >= rail.points.size() or rail.points[k].distance_to(r.at) > 0.6 \
				or not CritterRules.has_room(rail.points[k], claims, r.index, tuning.room_m):
			return false
		r.point = k
		_start_hop(r, rail.points[k], CritterRules.yaw_to(r.at, rail.points[k]))
		return true
	var yaw: float = r.yaw + _rng.randf_range(-1.2, 1.2)
	var to: Vector3 = r.at + CritterRules.forward(yaw) * tuning.hop_m
	var y: float = _floor(to, false)
	if not is_finite(y) or not CritterRules.has_room(to, claims, r.index, tuning.room_m):
		return false
	to.y = y
	_start_hop(r, to, yaw)
	return true


func _step_hop(r: Raven, dt: float) -> void:
	r.t += dt
	var share: float = smoothstep(tuning.hop_air.x, tuning.hop_air.y, r.t)
	r.at = r.from.lerp(r.to, share)
	r.yaw = lerp_angle(r.from_yaw, r.to_yaw, share)
	r.bird.position = r.at
	r.bird.rotation.y = r.yaw
	if r.t >= r.bird.length_of(HOP):
		r.at = r.to
		r.bird.position = r.at
		if r.corpse >= 0 and _rng.randf() < 0.6 and _may(r, RUFFLE):
			_start(r, RUFFLE, 0.0)
		else:
			_start(r, IDLE, _between(tuning.idle_s))


func _walk_aim(r: Raven) -> bool:
	for i: int in range(TRIES):
		var turn: float = r.yaw + _rng.randf_range(-2.2, 2.2)
		var to: Vector3 = r.at + CritterRules.forward(turn) * _between(tuning.walk_m)
		var y: float = _floor(to, false)
		if not is_finite(y) or not CritterRules.has_room(to, claims, r.index, tuning.room_m):
			continue
		to.y = y
		r.to = to
		claims[r.index] = to
		return true
	return false


func _step_walk(r: Raven, dt: float) -> void:
	var left: float = _flat(r.at, r.to)
	var want: float = CritterRules.yaw_to(r.at, r.to)
	var rate: float = deg_to_rad(tuning.turn_deg_s)
	var off: float = absf(angle_difference(r.yaw, want))
	r.yaw = rotate_toward(r.yaw, want, rate * dt)
	r.bird.rotation.y = r.yaw
	r.bird.play(WALK, tuning.walk_mps / tuning.walk_clip_mps)
	if off > 0.35:
		return                                            # steps round on the spot
	var step: float = minf(tuning.walk_mps * dt, left)
	var next: Vector3 = r.at + CritterRules.forward(r.yaw) * step
	var y: float = _floor(next, false)
	var clear: bool = is_finite(y)
	for o: Raven in ravens:
		if o != r and o.active and o.does == Do.GROUND and next.distance_squared_to(o.at) < tuning.room_m * tuning.room_m \
				and next.distance_to(o.at) < r.at.distance_to(o.at):
			clear = false
	if clear:
		next.y = y
		r.at = next
		r.bird.position = next
	if not clear or left - step < 0.04:
		claims[r.index] = r.at
		_start(r, IDLE, _between(tuning.idle_s))


## The head follows the player in quick small jerks; one that would look farther back turns its body with a hop. While it
## preens, eats or calls, the clip has the head.
func _watch(r: Raven, dt: float) -> void:
	r.look_s -= dt
	var near: bool = director.player != null and (r.act == IDLE or r.act == HOP) \
			and r.at.distance_squared_to(director.player.global_position) < tuning.look_m * tuning.look_m
	if not near:
		r.look_to = Vector2.ZERO
		r.look_s = 0.0
		r.bird.turn_head(Vector2.ZERO, false)
		return
	if r.look_s <= 0.0:
		r.look_s = _between(tuning.look_rest_s)
		var player: Player = _player()
		var eyes: Vector3 = director.player.global_position + Vector3.UP * (player.tuning.eye_height_crouched if player != null and player.crouched else 1.6)
		var look: Vector2 = CritterRules.look_angles(r.at + Vector3.UP * EYE_UP_M, r.yaw, eyes)
		if absf(look.x) > deg_to_rad(tuning.look_side_deg) and r.act == IDLE and not r.roosts and r.scare_at < 0:
			r.look_to = Vector2.ZERO
			_start_hop(r, r.at, r.yaw + look.x)
		else:
			r.look_to = CritterRules.clamp_look(look, deg_to_rad(tuning.look_side_deg), deg_to_rad(tuning.look_down_deg),
					deg_to_rad(tuning.look_up_deg))
	r.bird.turn_head(r.bird.look.move_toward(r.look_to, deg_to_rad(tuning.look_deg_s) * dt), true)


func _step_flight(r: Raven, dt: float) -> void:
	r.t += dt
	var flight: CritterFlight = r.flight
	if r.does == Do.LAND:
		var left: float = CritterRules.landing_left(r.t, tuning.touch_s, r.land_from)
		r.gone_m = flight.length - left
		_pose_in_air(r, dt, clampf(r.t / tuning.touch_s, 0.0, 1.0))
		if r.t >= r.bird.length_of(LAND):
			_settle(r)
		return
	if not flight.lifted and _planned_tick != _tick_n:        # crouching still: the heights are worked out now
		flight.lift(perches, HeightField.shared())
		_planned_tick = _tick_n
	if r.does == Do.TAKEOFF and (r.t < tuning.leap_s or not flight.lifted):
		return
	r.speed = minf(r.speed + tuning.takeoff_accel * dt, r.cruise)
	r.gone_m = minf(r.gone_m + r.speed * dt, flight.length - minf(tuning.land_m, flight.length))
	if flight.length - r.gone_m <= tuning.land_m + 0.001:
		r.does = Do.LAND
		r.act = LAND
		r.t = 0.0
		r.land_from = flight.length - r.gone_m
		r.bird.play(LAND, 1.0, 0.08)
	elif r.does == Do.TAKEOFF and r.t >= r.bird.length_of(TAKEOFF):
		r.does = Do.FLY
		r.act = FLY
		r.bird.play(FLY)
	elif r.does == Do.FLY:
		_beat(r, dt)
	_pose_in_air(r, dt, 0.0)


## Wing beats, with glides where the way goes down or level.
func _beat(r: Raven, dt: float) -> void:
	r.glide_s -= dt
	var climbing: bool = r.flight.at(r.gone_m + 1.0).y - r.flight.at(r.gone_m).y > 0.15
	if r.gliding and (climbing or r.glide_s <= 0.0):
		r.gliding = false
		r.glide_s = _between(tuning.flap_s)
		r.bird.play(FLY)
	elif not r.gliding and not climbing and r.glide_s <= 0.0:
		r.gliding = true
		r.glide_s = _between(tuning.glide_s)
		r.bird.play(GLIDE, 1.0, 0.25)


## Set on its way: heading and slope of the line, leaning into turns; `landed` 0..1 straightens it up for the perch.
func _pose_in_air(r: Raven, dt: float, landed: float) -> void:
	var flight: CritterFlight = r.flight
	var p: Vector3 = flight.at(r.gone_m)
	var ahead: Vector3 = flight.at(r.gone_m + 0.6) - flight.at(r.gone_m - 0.2)
	var was: float = r.yaw
	var level: float = Vector2(ahead.x, ahead.z).length()
	if level > 0.05:
		r.yaw = rotate_toward(r.yaw, atan2(-ahead.x, -ahead.z), 7.0 * dt)
	var pitch: float = clampf(atan2(ahead.y, maxf(level, 0.05)), -deg_to_rad(tuning.pitch_most_deg), deg_to_rad(tuning.pitch_most_deg))
	var roll: float = CritterRules.bank(r.speed, angle_difference(was, r.yaw) / maxf(dt, 0.001), deg_to_rad(tuning.bank_most_deg))
	r.roll = lerpf(r.roll, roll, minf(dt * 6.0, 1.0))
	if landed > 0.0:
		r.yaw = lerp_angle(r.yaw, r.to_yaw, landed * landed)
		r.roll *= 1.0 - landed
		pitch *= 1.0 - landed
	if landed >= 1.0:
		p = r.to
		r.yaw = r.to_yaw
	r.at = p
	r.bird.position = p
	r.bird.rotation = Vector3(pitch, r.yaw, r.roll)


# --- calls ------------------------------------------------------------------------------------------------------------------

func _call(delta: float) -> void:
	if _roosting:
		return
	_call_in_s -= delta
	if _call_in_s > 0.0:
		return
	var from: int = _rng.randi_range(0, ravens.size() - 1)
	for i: int in range(ravens.size()):
		var r: Raven = ravens[(from + i) % ravens.size()]
		if r.active and r.does < Do.TAKEOFF and r.act == IDLE and r.scare_at < 0 and not r.roosts:
			_start(r, CALL, 0.0)
			r.call_s = r.act_s * 0.5
			_call_in_s = _between(tuning.call_every_s)
			return


# --- the dead ---------------------------------------------------------------------------------------------------------------

func _corpse_slot(id: int) -> int:
	for i: int in range(corpses.size()):
		if corpses[i].id == id:
			return i
	return -1


## The dead who lie out of doors.
func _find_corpses() -> void:
	var found: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = node as CombatActor
		if a == null or not a.is_dead() or not a.is_inside_tree() or (tuning.children_left_alone and a.is_child()):
			continue
		var i: int = _corpse_slot(a.get_instance_id())
		if i < 0:
			i = _corpse_slot(0)
			if i < 0 or _indoors(a.global_position):
				continue
			corpses[i].id = a.get_instance_id()
			corpses[i].at = a.global_position
			corpses[i].due_s = _time + _between(tuning.corpse_after_s)
			corpses[i].want = _rng.randi_range(tuning.corpse_ravens.x, tuning.corpse_ravens.y)
		else:
			corpses[i].at = a.global_position
		found |= 1 << i
	for i: int in range(corpses.size()):
		if corpses[i].id != 0 and found & (1 << i) == 0:
			corpses[i].id = 0                             # buried, carried off
			for r: Raven in ravens:
				if r.corpse == i:
					r.corpse = -1
					r.stay_s = _rng.randf_range(1.0, 8.0)


func _indoors(at: Vector3) -> bool:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.UP * ROOF_UP_M, Layers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Those that are due get their ravens, the nearest that have nothing else to do.
func _send_to_corpses() -> void:
	if _roosting:
		return
	for i: int in range(corpses.size()):
		var c: Corpse = corpses[i]
		if c.id == 0 or _time < c.due_s:
			continue
		var has: int = 0
		for r: Raven in ravens:
			if r.active and r.corpse == i:
				has += 1
		while has < c.want:
			var best: Raven = null
			for r: Raven in ravens:
				if r.active and r.corpse < 0 and not r.roosts and (best == null or r.at.distance_squared_to(c.at) < best.at.distance_squared_to(c.at)):
					best = r
			if best == null:
				break
			best.corpse = i
			best.back_s = _rng.randf_range(0.0, 4.0)      # one after the other
			has += 1


func _aim_corpse(r: Raven) -> bool:
	var c: Corpse = corpses[r.corpse]
	for i: int in range(TRIES):
		var turn: float = _rng.randf() * TAU
		var at: Vector3 = c.at + Vector3(cos(turn), 0.0, sin(turn)) * _between(tuning.corpse_ring_m)
		var y: float = _floor(at, true)
		if not is_finite(y):
			continue
		at.y = y
		if _claim(r, at, CritterRules.yaw_to(at, c.at), Place.CORPSE, -1, -1):
			return true
	return false


## By the dead: eats, waits, quarrels; comes back when driven off.
func _attend(r: Raven, dt: float) -> void:
	var c: Corpse = corpses[r.corpse]
	if r.place != Place.CORPSE:
		r.back_s -= dt
		if r.back_s <= 0.0 and r.scare_at < 0 and _planned_tick != _tick_n:
			if _player_near(c.at, tuning.shy_m + tuning.corpse_ring_m.y):
				r.back_s = _between(tuning.corpse_back_s)
			else:
				var held: Vector3 = claims[r.index]
				claims[r.index] = Vector3.INF
				if _aim_corpse(r):
					_fly(r)
				else:
					claims[r.index] = held
					r.back_s = _between(tuning.corpse_back_s)
		elif r.act_s <= 0.0:
			_choose(r)
		return
	if r.act_s > 0.0:
		return
	var k: float = _rng.randf()
	var want: float = CritterRules.yaw_to(r.at, c.at)
	if absf(angle_difference(r.yaw, want)) > 0.6:
		_start_hop(r, r.at, want)
	elif k < 0.5 and _may(r, EAT):
		_start(r, EAT, 0.0)
	elif k < 0.7 and _hop_aim(r):
		pass                                              # a quarrel: a hop and, down again, a ruffle
	elif k < 0.8 and _walk_aim(r):
		_start(r, WALK, 0.0)
	else:
		_start(r, IDLE, _rng.randf_range(0.5, 2.5))
