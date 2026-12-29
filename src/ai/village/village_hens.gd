class_name VillageHens
extends VillageCritters
## The village's hens (P3-168), made by VillageDirector with VillageHensTuning.present: a few to every coop of the dressing. By
## day they potter about it on free ground, give way to whoever walks at them and run from the player, a runner or violence; at
## dusk they walk home and are gone at the coop's door, at first light they come out of it. They only come and go at that door or
## where nobody looks, except after a load or a set clock. Blows and shots pass them by. Looks only.

enum Do { STAND, WALK, PECK, SCRATCH, BACK, PREEN, SETTLE, ROOST, RISE, FLEE, INSIDE }

const IDLE: StringName = &"Idle"
const WALK: StringName = &"Walk"
const RUN: StringName = &"Run"
const FLUTTER: StringName = &"Flutter"
const PECK: StringName = &"Peck"
const SCRATCH: StringName = &"Scratch"
const PREEN: StringName = &"Preen"
const ROOST: StringName = &"Roost"
const SETTLE: StringName = &"Settle"
const LOOPED: Array[StringName] = [IDLE, WALK, RUN, FLUTTER, ROOST]
const SENSE_TICKS: int = 10
const TRIES: int = 8
const RETRY_S: float = 0.5
const NEAR_TICKS: int = 60
const LINE_STEP_M: float = 0.02                 # fine: a way past the coop's corner is no way
const SIDE_M: float = 0.03                      # this much free to both sides of the way home
const LOOK_CELLS: int = 14                      # a hen looks this far along its way home
const FIRST_MAP_USEC: int = 4000                # a tick, while the village is new (behind the fade)...
const MAP_USEC: int = 100                       # ...and later, for a yard whose ground was not there
const FIRST_TICKS: int = 180
const MAPS_MOST: int = 30                       # with ground still missing after this many tries, what there is will do
const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const DOORSTEP_M: float = 0.7
const BLOCKED_IN_M: float = 0.45               # a hen held up this near its door has come to it
const SHORT_RUN_M: float = 1.2                  # a run shorter than this is looked past while others may do
const FLEE_TURNS: int = 3                       # one running is turned aside this often before it stops
const NEAR_M: float = 12.0                            # people this near a coop are minded by its hens
const COOP: String = "res://scenes/world/props/dressing/hen_coop.tscn"


class Coop:
	var frame: Transform3D = Transform3D.IDENTITY     # x, z; the height is the ground's
	var back: Transform3D = Transform3D.IDENTITY
	var door: Vector3 = Vector3.ZERO
	var near: Array[VillageDirector.Person] = []      # who has a body about this yard, looked up now and then
	var corner: Vector2 = Vector2.ZERO                # of the mapped square (x, z), `wide` cells each way
	var wide: int = 0
	var back_to: PackedInt32Array = PackedInt32Array()    # per cell the next one towards the door; -1: not reached
	var queue: PackedInt32Array = PackedInt32Array()
	var read: int = 0
	var mapped: bool = false
	var gaps: bool = false                            # some ground was not there yet while mapping
	var maps: int = 0


class Hen:
	var bird: CritterBird
	var index: int = 0
	var coop: Coop
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var does: Do = Do.INSIDE
	var left_s: float = 0.0
	var target: Vector3 = Vector3.ZERO
	var speed: float = 0.0
	var pecks: int = 0
	var flee_s: float = 0.0
	var scare_s: float = -1.0                 # to running off
	var threat: Vector3 = Vector3.ZERO
	var home_s: float = -1.0                  # to setting off home, or to coming out
	var homing: bool = false
	var homing_s: float = 0.0
	var fresh: bool = false                   # to be set down about the yard, not out of the door
	var since_s: float = 0.0
	var sensed_tick: int = 0
	var turned: int = 0                       # ways given up in this fright


var tuning: VillageHensTuning
var coops: Array[Coop] = []
var hens: Array[Hen] = []
var ready_to_go: bool = false

var _ground: FlockGround
var _night: bool = false


func _init(p_director: VillageDirector, p_tuning: VillageHensTuning) -> void:
	super(p_director, &"hens")
	name = "VillageHens"
	tuning = p_tuning


func _ready() -> void:
	super()
	var yard: VillageFlockTuning = (load(VillageFlockTuning.PATH) as VillageFlockTuning).duplicate() as VillageFlockTuning
	yard.cell_m = tuning.cell_m
	yard.clear_radius_m = tuning.clear_m
	_ground = FlockGround.new(self, yard)
	_ground.mesh_needed = false
	_ground.body_up_m = tuning.body_up_m
	_ground.use_drum(tuning.body_tall_m)
	_find_coops()
	for coop: Coop in coops:
		for k: int in range(_rng.randi_range(tuning.per_coop.x, tuning.per_coop.y)):
			var h: Hen = Hen.new()
			h.index = hens.size()
			h.coop = coop
			h.bird = CritterBird.new(tuning.scene, LOOPED)
			h.bird.name = "Hen%d" % h.index
			h.bird.visible = false
			add_child(h.bird)
			hens.append(h)


func _find_coops() -> void:
	var data: Dictionary = HearthSmoke.read(DressingField.DATA_PATH)
	var places: CritterPerches = CritterPerches.load_default()
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	for entry: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = entry
		var poi: String = JsonUtil.get_string(group, "poi")
		var frame: Transform3D = places.frames_of_places.get(poi, Transform3D.IDENTITY)
		for item: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = item
			var mesh: Dictionary = meshes[roundi(JsonUtil.to_float(a[0]))]
			if JsonUtil.get_string(mesh, "path") != COOP:
				continue
			var coop: Coop = Coop.new()
			var at: Vector3 = frame * Vector3(JsonUtil.to_float(a[1]), 0.0, JsonUtil.to_float(a[2]))
			coop.frame = Transform3D(frame.basis * Basis(Vector3.UP, deg_to_rad(JsonUtil.to_float(a[4]))), Vector3(at.x, 0.0, at.z))
			coop.back = coop.frame.affine_inverse()
			coop.door = coop.frame * Vector3(tuning.door_local.x, 0.0, tuning.door_local.y)
			coop.door.y = HeightField.shared().height_at(coop.door.x, coop.door.z)
			var cells: int = ceili(tuning.flee_most_m / tuning.cell_m) + 1
			coop.wide = cells * 2
			coop.corner = Vector2(floorf(at.x / tuning.cell_m) - float(cells), floorf(at.z / tuning.cell_m) - float(cells)) * tuning.cell_m
			coop.back_to.resize(coop.wide * coop.wide)
			coop.back_to.fill(-1)
			coops.append(coop)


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
	_ground.begin_tick()
	if _clock_jumped():
		ready_to_go = false
	_night = CritterRules.between(Clock.now_hours(), tuning.home_from_h, tuning.out_from_h)
	if not ready_to_go:
		if PlaceLoader.current(get_tree()) == null:
			return
		ready_to_go = true
		for h: Hen in hens:
			_reset(h)
	_map_yards(FIRST_MAP_USEC if _tick_n < FIRST_TICKS else MAP_USEC)
	_find_eye()
	_find_near()
	for h: Hen in hens:
		h.since_s += delta
		if not _due(h.index, h.at if h.does != Do.INSIDE else h.coop.door, h.does == Do.FLEE or h.scare_s >= 0.0):
			continue
		var dt: float = h.since_s
		h.since_s = 0.0
		_step(h, dt)
		var on: bool = h.does != Do.INSIDE and h.at.distance_squared_to(_eye) < GONE_M * GONE_M
		if on != h.bird.visible:
			h.bird.visible = on
		if on:
			var pose: bool = _poses(h.bird, h.at)
			if pose:
				h.bird.posed_tick = _tick_n
			h.bird.tick(dt, pose)
	_spent(t0)


## One coop a turn: who is about its yard.
func _find_near() -> void:
	if _tick_n % NEAR_TICKS >= coops.size():
		return
	var coop: Coop = coops[_tick_n % NEAR_TICKS]
	coop.near.clear()
	for p: VillageDirector.Person in director._people:
		if p.body != null and is_instance_valid(p.body) and not p.dead and _flat(p.body.global_position, coop.frame.origin) < NEAR_M:
			coop.near.append(p)


## Where the hour wants them: indoors by night, else somewhere about the coop (found once the ground is there).
func _reset(h: Hen) -> void:
	h.does = Do.INSIDE
	h.bird.visible = false
	h.scare_s = -1.0
	h.homing = false
	h.fresh = not _night
	h.home_s = -1.0 if _night else 0.0
	h.at = Vector3.INF


func _come_out(h: Hen, at: Vector3, yaw: float) -> void:
	h.at = at
	h.yaw = yaw
	h.bird.position = at
	h.bird.rotation.y = yaw
	h.homing = false
	h.home_s = -1.0
	_rest(h, 0.1)


# --- free ground ------------------------------------------------------------------------------------------------------------

## Whether `at` lies in the coop's own box.
func in_coop(coop: Coop, at: Vector3) -> bool:
	var local: Vector3 = coop.back * at
	return absf(local.x) < tuning.box_half.x and local.z > tuning.box_from_z and local.z < tuning.box_half.y


## The floor at `at` where a hen may stand; INF where not, NAN where the world is not there yet. (A hen asks about a step or
## two at a time and each cell only once: no budget.)
func _floor(coop: Coop, at: Vector3) -> float:
	if in_coop(coop, at):
		return INF
	var y: float = _ground.height(at, true)
	if not is_finite(y):
		return y
	var terrain: float = HeightField.shared().height_at(at.x, at.z)
	return terrain if absf(y - terrain) < 0.15 else y


## Whether no other hen and nobody stands where `h` would at `at` (coming no nearer is allowed).
func _room(h: Hen, at: Vector3) -> bool:
	for o: Hen in hens:
		if o != h and o.does != Do.INSIDE and o.coop == h.coop:
			var d: float = _flat(at, o.at)
			if d < tuning.room_m and (h.at == Vector3.INF or d <= _flat(h.at, o.at)):
				return false
	for p: VillageDirector.Person in h.coop.near:
		if is_instance_valid(p.body) and not p.dead and not p.body.is_dead():
			var d: float = _flat(at, p.body.global_position)
			if d < tuning.person_m and (h.at == Vector3.INF or d <= _flat(h.at, p.body.global_position)):
				return false
	if director.player != null:
		var d: float = _flat(at, director.player.global_position)
		if d < tuning.person_m and (h.at == Vector3.INF or d <= _flat(h.at, director.player.global_position)):
			return false
	return true


## A free spot about the coop, or INF.
func _spot(h: Hen) -> Vector3:
	var middle: Vector3 = h.coop.frame.origin
	for i: int in range(TRIES):
		var turn: float = _rng.randf() * TAU
		var at: Vector3 = middle + Vector3(cos(turn), 0.0, sin(turn)) * _between(tuning.range_m)
		var y: float = _floor(h.coop, at)
		if is_finite(y) and reaches(h.coop, at) and _room(h, Vector3(at.x, y, at.z)):
			return Vector3(at.x, y, at.z)
	return Vector3.INF


# --- what a hen does ---------------------------------------------------------------------------------------------------------

func _rest(h: Hen, seconds: float) -> void:
	h.does = Do.STAND
	h.left_s = seconds
	h.bird.play(IDLE, 1.0, 0.2)


func _go(h: Hen, to: Vector3, speed: float) -> void:
	h.does = Do.WALK
	h.target = to
	h.speed = speed
	h.left_s = _flat(h.at, to) / speed + 4.0


func _clip(h: Hen, does: Do, n: StringName) -> void:
	h.does = does
	h.bird.play(n, 1.0, 0.15)
	h.left_s = h.bird.length_of(n)


func _step(h: Hen, dt: float) -> void:
	if h.does == Do.INSIDE:
		_wait_inside(h, dt)
		return
	if h.scare_s >= 0.0:
		h.scare_s -= dt
		if h.scare_s < 0.0:
			_run_off(h)
	elif _tick_n - h.sensed_tick >= SENSE_TICKS:
		h.sensed_tick = _tick_n
		_sense(h)
	_mind_night(h, dt)
	h.left_s -= dt
	match h.does:
		Do.WALK:
			_step_walk(h, dt)
		Do.FLEE:
			_step_flee(h, dt)
		Do.BACK:
			_step_back(h, dt)
		Do.PECK:
			if h.left_s <= 0.0:
				h.pecks -= 1
				if h.pecks > 0:
					h.bird.clip = &""
					_clip(h, Do.PECK, PECK)
				else:
					_rest(h, _between(tuning.idle_s))
		Do.SCRATCH:
			if h.left_s <= 0.0:
				h.does = Do.BACK
				h.target = h.at - CritterRules.forward(h.yaw) * tuning.back_m
				h.left_s = tuning.back_m / tuning.walk_mps + 0.5
		Do.PREEN:
			if h.left_s <= 0.0:
				_rest(h, _between(tuning.idle_s))
		Do.SETTLE:
			if h.left_s <= 0.0:
				h.does = Do.ROOST
				h.left_s = _between(tuning.sit_s)
				h.bird.play(ROOST, 1.0, 0.2)
		Do.ROOST:
			if h.left_s <= 0.0 or h.homing:
				h.does = Do.RISE
				h.bird.play(SETTLE, -1.0, 0.2)
				h.left_s = h.bird.length_of(SETTLE)
		Do.RISE:
			if h.left_s <= 0.0:
				_rest(h, _between(tuning.idle_s))
		Do.STAND:
			if h.homing:
				_step_home(h)
			elif h.left_s <= 0.0:
				_choose(h)


func _choose(h: Hen) -> void:
	if _flat(h.at, h.coop.door) < DOORSTEP_M:          # not to stand in the others' way out
		var off: Vector3 = _spot(h)
		if off != Vector3.INF and _flat(off, h.coop.door) >= DOORSTEP_M and _clear(h.coop, h.at, off):
			_go(h, off, tuning.walk_mps)
			return
	var k: float = _rng.randf()
	if k < tuning.peck_chance:
		h.pecks = _rng.randi_range(tuning.pecks.x, tuning.pecks.y)
		_clip(h, Do.PECK, PECK)
		return
	k -= tuning.peck_chance
	if k < tuning.scratch_chance:
		_clip(h, Do.SCRATCH, SCRATCH)
		return
	k -= tuning.scratch_chance
	if k < tuning.preen_chance:
		_clip(h, Do.PREEN, PREEN)
		return
	k -= tuning.preen_chance
	if k < tuning.sit_chance:
		_clip(h, Do.SETTLE, SETTLE)
		return
	if _flat(h.at, h.coop.frame.origin) > tuning.range_m.y:
		var back: Vector3 = _spot(h)
		if back != Vector3.INF:
			_go(h, back, tuning.walk_mps)
			return
	for i: int in range(TRIES):
		var turn: float = h.yaw + _rng.randf_range(-2.0, 2.0)
		var to: Vector3 = h.at + CritterRules.forward(turn) * _between(tuning.walk_m)
		if _flat(to, h.coop.frame.origin) < tuning.range_m.y and _clear(h.coop, h.at, to) and _room(h, to):
			_go(h, to, tuning.walk_mps)
			return
	_rest(h, _between(tuning.idle_s))


## One step of `signed_m` along the heading (below 0: backwards), if the ground there is free.
func _advance(h: Hen, signed_m: float) -> bool:
	var next: Vector3 = h.at + CritterRules.forward(h.yaw) * signed_m
	var y: float = _floor(h.coop, next)
	if not is_finite(y) or not _room(h, next):
		return false
	next.y = y
	h.at = next
	h.bird.position = next
	return true


## Turns towards `to`; true while it must still step round on the spot.
func _turn(h: Hen, to: Vector3, dt: float, rate: float) -> bool:
	var want: float = CritterRules.yaw_to(h.at, to)
	var off: float = absf(angle_difference(h.yaw, want))
	h.yaw = rotate_toward(h.yaw, want, rate * dt)
	h.bird.rotation.y = h.yaw
	return off > 0.4


func _step_walk(h: Hen, dt: float) -> void:
	var left: float = _flat(h.at, h.target)
	# (Only the door itself is reached from a little way off: short of a corner on the way there, the leg after it is still shut.)
	if left < (tuning.at_door_m if h.homing and h.target == h.coop.door else 0.05) or h.left_s <= 0.0:
		_arrived(h)
		return
	var rate: float = deg_to_rad(tuning.turn_deg_s) * (2.0 if h.speed >= tuning.give_way_mps else 1.0)
	if _turn(h, h.target, dt, rate):
		h.bird.play(WALK, rate * tuning.turn_arm_m / tuning.walk_clip_mps)
		return
	h.bird.play(WALK, h.speed / tuning.walk_clip_mps)
	if not _advance(h, minf(h.speed * dt, left)):
		if h.homing and _flat(h.at, h.coop.door) < BLOCKED_IN_M:
			_go_in(h)
			return
		_rest(h, _rng.randf_range(0.2, 1.0))


func _step_back(h: Hen, dt: float) -> void:
	h.bird.play(WALK, -tuning.walk_mps / tuning.walk_clip_mps)
	var left: float = _flat(h.at, h.target)
	if left < 0.02 or h.left_s <= 0.0 or not _advance(h, -minf(tuning.walk_mps * dt, left)):
		h.pecks = _rng.randi_range(1, 2)
		_clip(h, Do.PECK, PECK)


func _step_flee(h: Hen, dt: float) -> void:
	h.flee_s += dt
	var left: float = _flat(h.at, h.target)
	_turn(h, h.target, dt, deg_to_rad(tuning.turn_deg_s) * 4.0)
	var off: float = absf(angle_difference(h.yaw, CritterRules.yaw_to(h.at, h.target)))
	if h.flee_s < tuning.flutter_s:
		h.bird.play(FLUTTER)
	else:
		h.bird.play(RUN, tuning.flee_mps / tuning.run_clip_mps)
	if off < 1.0 and left > 0.05 and not _advance(h, minf(tuning.flee_mps * dt, left)):
		h.turned += 1
		if h.turned <= FLEE_TURNS:
			_run_off(h)                                       # another way
			return
		left = 0.0
	if left <= 0.05 or h.left_s <= 0.0:
		_rest(h, _between(tuning.calm_s))


func _arrived(h: Hen) -> void:
	if h.homing and _flat(h.at, h.coop.door) <= tuning.at_door_m + 0.05:
		_go_in(h)
		return
	_rest(h, 0.0 if h.homing else _between(tuning.idle_s))


## Whether a hen can walk straight from `from` to `to`. With `wide`, the way must be free to both sides as well: a line that only
## just cuts a corner slips between the points asked for here, and the hen, held there, would choose the same line for ever.
## (Not near the door, which lies close by the coop.)
func _clear(coop: Coop, from: Vector3, to: Vector3, wide: bool = false) -> bool:
	var n: int = ceili(_flat(from, to) / LINE_STEP_M)
	var side: Vector3 = Vector3(from.z - to.z, 0.0, to.x - from.x).normalized() * SIDE_M
	for i: int in range(1, n + 1):
		var at: Vector3 = from.lerp(to, float(i) / float(n))
		if not is_finite(_floor(coop, at)):
			return false
		if wide and _flat(at, coop.door) > BLOCKED_IN_M and not (is_finite(_floor(coop, at + side)) and is_finite(_floor(coop, at - side))):
			return false
	return true


# --- the yard: what can be walked to from the door ---------------------------------------------------------------------------

func _cell_of(coop: Coop, at: Vector3) -> int:
	var x: int = floori((at.x - coop.corner.x) / tuning.cell_m)
	var z: int = floori((at.z - coop.corner.y) / tuning.cell_m)
	return z * coop.wide + x if x >= 0 and z >= 0 and x < coop.wide and z < coop.wide else -1


func _cell_middle(coop: Coop, cell: int) -> Vector3:
	@warning_ignore("integer_division")
	var z: int = cell / coop.wide
	var at: Vector3 = Vector3(coop.corner.x + (float(cell % coop.wide) + 0.5) * tuning.cell_m, 0.0,
			coop.corner.y + (float(z) + 0.5) * tuning.cell_m)
	at.y = HeightField.shared().height_at(at.x, at.z)
	return at


## Whether the yard is mapped and `at` can be walked to from the door.
func reaches(coop: Coop, at: Vector3) -> bool:
	var cell: int = _cell_of(coop, at)
	return coop.mapped and cell >= 0 and coop.back_to[cell] >= 0


## Maps a little more of one coop's yard: outwards from its door, each free cell noting the one it is reached from.
func _map_yards(budget_usec: int) -> void:
	var until: int = Time.get_ticks_usec() + budget_usec
	for coop: Coop in coops:
		if coop.mapped:
			continue
		if coop.queue.is_empty():
			var first: int = _cell_of(coop, coop.door)
			if not is_finite(_floor(coop, _cell_middle(coop, first))):
				continue                                  # the ground is not there yet, or the door is walled up
			coop.back_to.fill(-1)
			coop.back_to[first] = first
			coop.queue.append(first)
			coop.read = 0
			coop.gaps = false
		while coop.read < coop.queue.size():
			if Time.get_ticks_usec() >= until:
				return
			_map_from(coop, coop.queue[coop.read])
			coop.read += 1
		coop.maps += 1
		coop.mapped = not coop.gaps or coop.maps >= MAPS_MOST
		if not coop.mapped:
			coop.queue.clear()                            # again, when more of the world is there
			return


func _map_from(coop: Coop, cell: int) -> void:
	var x: int = cell % coop.wide
	@warning_ignore("integer_division")
	var z: int = cell / coop.wide
	for step: Vector2i in STEPS:
		var nx: int = x + step.x
		var nz: int = z + step.y
		if nx < 0 or nz < 0 or nx >= coop.wide or nz >= coop.wide:
			continue
		var next: int = nz * coop.wide + nx
		if coop.back_to[next] >= 0:
			continue
		var floor_y: float = _floor(coop, _cell_middle(coop, next))
		if not is_finite(floor_y):
			coop.gaps = coop.gaps or is_nan(floor_y)
			continue
		if step.x != 0 and step.y != 0 and not (is_finite(_floor(coop, _cell_middle(coop, z * coop.wide + nx)))
				and is_finite(_floor(coop, _cell_middle(coop, nz * coop.wide + x)))):
			continue                                      # no squeezing between two corners
		coop.back_to[next] = cell
		coop.queue.append(next)


## The next leg of the way to the door: as far along the mapped way as it can walk straight.
func _step_home(h: Hen) -> void:
	var to: Vector3 = h.coop.door
	if not _clear(h.coop, h.at, to, true):
		var cell: int = _cell_of(h.coop, h.at)
		if cell >= 0 and h.coop.back_to[cell] >= 0:
			to = _cell_middle(h.coop, cell)
			for i: int in range(LOOK_CELLS):
				cell = h.coop.back_to[cell]
				var on: Vector3 = _cell_middle(h.coop, cell)
				if not _clear(h.coop, h.at, on, true):
					break
				to = on
			if _flat(h.at, to) < 0.06:
				to = _cell_middle(h.coop, h.coop.back_to[_cell_of(h.coop, h.at)])
	_go(h, to, tuning.walk_mps * 1.4)


func _mind_night(h: Hen, dt: float) -> void:
	if not _night:
		h.homing = false
		h.home_s = -1.0
		return
	if h.homing:
		h.homing_s += dt
		if (h.homing_s > tuning.lost_s and director.unseen(h.at)) or _flat(h.at, h.coop.door) <= tuning.at_door_m:
			_go_in(h)
		return
	if h.home_s < 0.0:
		h.home_s = _rng.randf_range(0.0, tuning.go_over_s)
		return
	h.home_s -= dt
	if h.home_s <= 0.0:
		h.homing = true
		h.homing_s = 0.0
		if h.does == Do.STAND:
			h.left_s = 0.0


func _go_in(h: Hen) -> void:
	h.does = Do.INSIDE
	h.homing = false
	h.home_s = -1.0
	h.scare_s = -1.0
	h.bird.visible = false
	h.at = Vector3.INF


## In the coop, or not yet set down.
func _wait_inside(h: Hen, dt: float) -> void:
	if _night:
		h.home_s = -1.0
		h.fresh = false
		return
	if h.home_s < 0.0:
		h.home_s = _rng.randf_range(0.5, tuning.out_over_s)      # first light: one after the other
		return
	h.home_s = maxf(h.home_s - dt, 0.0)
	if h.home_s > 0.0:
		return
	h.home_s = RETRY_S
	if h.fresh:                                                   # after a load or a set clock: about the yard already
		var spot: Vector3 = _spot(h)
		if spot == Vector3.INF:
			spot = _spot(h)
		if spot != Vector3.INF:
			h.fresh = false
			_come_out(h, spot, _rng.randf_range(-PI, PI))
			h.left_s = _rng.randf_range(0.0, tuning.idle_s.y)
		return
	var door: Vector3 = h.coop.door
	var y: float = _floor(h.coop, door)
	if is_finite(y) and _room(h, Vector3(door.x, y, door.z)):
		var out: Vector3 = door - h.coop.frame.origin
		_come_out(h, Vector3(door.x, y, door.z), atan2(-out.x, -out.z))
		return
	for o: Hen in hens:                                            # whoever stands in the way moves on
		if o.coop != h.coop or o.does == Do.INSIDE or o.does == Do.WALK or o.does == Do.FLEE or _flat(o.at, door) >= DOORSTEP_M:
			continue
		if o.does == Do.ROOST:
			o.left_s = 0.0                                          # up first
		elif o.does != Do.RISE:
			var off: Vector3 = _spot(o)
			if off != Vector3.INF and _flat(off, door) >= DOORSTEP_M and _clear(o.coop, o.at, off):
				_go(o, off, tuning.walk_mps)


# --- what a hen notices -------------------------------------------------------------------------------------------------------

func _scare(h: Hen, threat: Vector3) -> void:
	if h.does == Do.INSIDE or h.does == Do.FLEE or h.scare_s >= 0.0:
		return
	h.scare_s = _rng.randf_range(0.0, 0.35)
	h.threat = threat


## Off, each its own way, but not far from home.
func _run_off(h: Hen) -> void:
	h.scare_s = -1.0
	var middle: Vector3 = h.coop.frame.origin
	var away: float = CritterRules.yaw_to(h.threat, h.at)
	for i: int in range(TRIES * 3):
		var turn: float = away + _rng.randf_range(-1.3, 1.3) * (1.0 if i < TRIES else 2.4)
		var to: Vector3 = h.at + CritterRules.forward(turn) * _between(tuning.flee_m) * (1.0 if i < TRIES else (0.5 if i < TRIES * 2 else 0.25))
		var off: Vector3 = to - middle
		off.y = 0.0
		to = middle + off.limit_length(tuning.flee_most_m)
		var y: float = _floor(h.coop, to)
		if not is_finite(y) or not reaches(h.coop, to) or (i < TRIES * 2 and (_flat(h.at, to) < SHORT_RUN_M
				or _flat(to, h.threat) < _flat(h.at, h.threat) + SHORT_RUN_M * 0.5)) or not _clear(h.coop, h.at, to):
			continue
		if h.does != Do.FLEE:
			h.flee_s = 0.0
			h.turned = 0
		h.does = Do.FLEE
		h.target = Vector3(to.x, y, to.z)
		h.left_s = _flat(h.at, to) / tuning.flee_mps + 1.0
		return


func _sense(h: Hen) -> void:
	var player: Node3D = director.player
	if player != null:
		var at: Vector3 = player.global_position
		if _flat(at, h.at) < tuning.shy_m:
			_scare(h, at)
			return
	for p: VillageDirector.Person in h.coop.near:
		if not is_instance_valid(p.body) or p.dead or p.body.is_dead():
			continue
		var at: Vector3 = p.body.global_position
		var d: float = _flat(at, h.at)
		if d >= tuning.shy_m:
			continue
		if _walking(p) and p.pace > tuning.running_mps:
			_scare(h, at)
			return
		if d < tuning.give_way_m and _walking(p) and h.does != Do.FLEE and not (h.does == Do.WALK and h.speed >= tuning.give_way_mps):
			_give_way(h, at)
			return


## Steps aside from who walks at it.
func _give_way(h: Hen, from: Vector3) -> void:
	var away: float = CritterRules.yaw_to(from, h.at)
	for turn: float in [0.0, 0.9, -0.9, 1.6, -1.6]:
		var to: Vector3 = h.at + CritterRules.forward(away + turn) * 0.8
		if _flat(to, h.coop.frame.origin) < tuning.flee_most_m and is_finite(_floor(h.coop, to)) and _room(h, to):
			_go(h, to, tuning.give_way_mps)
			return


func _violence(at: Vector3) -> void:
	for h: Hen in hens:
		if h.does != Do.INSIDE and _flat(at, h.at) < tuning.violence_m:
			_scare(h, at)
