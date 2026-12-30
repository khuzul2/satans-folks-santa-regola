class_name CarterMare
extends Node3D
## The carter's mare. Made by VillageDirector with CarterMareTuning.present, a child of it. On the carter's yard hours she stands on
## her spot by the inn over a little hay (which only comes and goes where the player does not look); when his day takes him away she follows him as on a rope, along the way he has walked,
## always heading first and walking on (never sideways). She is only there when he is (a body of his), and never appears or goes in
## view (VillageDirector.unseen). With him dead she stands where she is; after a load, on her spot, day and night.
## She cannot die in this version: a blow or a shot makes her flinch and snort, and takes nothing from her.
## The node stays at the origin; `_body` is what moves, and is out of the world while she is not there.

enum Clip { IDLE, LOOK, EAT, SNORT, HIT, WALK }

const CLIPS: Array[StringName] = [&"Idle", &"Idle_Look", &"Eat", &"Snort", &"Hit", &"Walk"]
const LOOPED: Array[Clip] = [Clip.IDLE, Clip.LOOK, Clip.EAT, Clip.WALK]
const TRAIL_CAP: int = 512
const CHECK_TICKS: int = 10
const SENSE_TICKS: int = 6
const JUMP_HOURS: float = 0.1
const MOVING_MPS: float = 0.03
const FLOOR_UP_M: float = 1.0
const FLOOR_DOWN_M: float = 2.0
const Y_MPS: float = 1.5                    # she follows the height of the way this fast
const ON_SPOT_M: float = 0.6                # the hay is there while she is this near her spot
const TURN_DONE_RAD: float = 0.03
const SEED_STEP_M: float = 0.5

static var _current: CarterMare = null

var director: VillageDirector
var tuning: CarterMareTuning
var shown: bool = false
var at: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var speed: float = 0.0                      # m/s along her heading
var clip: Clip = Clip.IDLE
var spot: Vector3 = Vector3.INF             # INF until the poi is in the world
var spot_yaw: float = 0.0
var hits: int = 0                           # blows met
var alarms: int = 0                         # frights of any kind

var _body: Node3D
var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _head_zone: HitZone
var _head_bone: int = -1
var _hay: Node3D
var _placed: bool = false                   # `at` is hers: set down once, kept while she is put away
var _walking: bool = false
var _dead_owner: bool = false
var _clip_left_s: float = 0.0
var _near_cd_s: float = 0.0
var _alarm_cd_s: float = 0.0
var _wary_s: float = 0.0
var _fresh_ticks: int = 0
var _tick_n: int = 0
var _last_hours: float = -1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
# the owner's way: a ring of points with the metres walked up to each
var _way: PackedVector3Array = PackedVector3Array()
var _way_m: PackedFloat64Array = PackedFloat64Array()
var _first: int = 0
var _count: int = 0
var _next: int = 0                          # the point of it she is coming to (counted from _first)


func _init(p_director: VillageDirector, p_tuning: CarterMareTuning) -> void:
	name = "CarterMare"
	director = p_director
	tuning = p_tuning
	_rng.seed = hash("%d:carter_mare" % Game.state.valley.world_seed)
	_way.resize(TRAIL_CAP)
	_way_m.resize(TRAIL_CAP)


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
	if Bus.actor_damaged.is_connected(_on_damaged):
		Bus.actor_damaged.disconnect(_on_damaged)
		Bus.actor_died.disconnect(_on_died)
		Bus.deed_committed.disconnect(_on_deed)


func _ready() -> void:
	Bus.actor_damaged.connect(_on_damaged)
	Bus.actor_died.connect(_on_died)
	Bus.deed_committed.connect(_on_deed)
	_fresh_ticks = _fresh()
	_build()


func _fresh() -> int:
	return ceili(tuning.fresh_s * float(Engine.physics_ticks_per_second))


# --- building -------------------------------------------------------------------------------------------------------------

func _build() -> void:
	_body = Node3D.new()
	_body.name = "Mare"
	add_child(_body)
	_model = tuning.scene.instantiate() as Node3D
	_body.add_child(_model)
	RainCover.leave_out(_model)
	var players: Array[Node] = _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for c: Clip in LOOPED:
			if _anim.has_animation(CLIPS[c]):
				_anim.get_animation(CLIPS[c]).loop_mode = Animation.LOOP_LINEAR
	var skeletons: Array[Node] = _model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0] as Skeleton3D
		_head_bone = _skeleton.find_bone(tuning.head_bone)
	var solid: AnimatableBody3D = AnimatableBody3D.new()
	solid.name = "Solid"
	solid.sync_to_physics = false
	solid.collision_layer = Layers.BODY                    # the player walks into her; villagers go round (push_on)
	solid.collision_mask = 0
	_box(solid, tuning.chest_size, tuning.chest_at)
	_box(solid, tuning.neck_size, tuning.neck_at)
	_body.add_child(solid)
	var torso: CapsuleShape3D = CapsuleShape3D.new()
	torso.radius = tuning.torso_radius
	torso.height = tuning.torso_length
	_zone(Enums.BodyPart.TORSO, torso, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), tuning.torso_at))
	var leg: CapsuleShape3D = CapsuleShape3D.new()
	leg.radius = tuning.leg_radius
	leg.height = tuning.leg_length
	_zone(Enums.BodyPart.LEG_L, leg, Transform3D(Basis.IDENTITY, tuning.front_legs_at))
	_zone(Enums.BodyPart.LEG_R, leg, Transform3D(Basis.IDENTITY, tuning.hind_legs_at))
	var head: SphereShape3D = SphereShape3D.new()
	head.radius = tuning.head_radius
	_head_zone = _zone(Enums.BodyPart.HEAD, head, Transform3D(Basis.IDENTITY, tuning.head_at))
	_hay = tuning.hay_scene.instantiate() as Node3D
	_hay.name = "Hay"
	_hay.scale = Vector3.ONE * tuning.hay_scale
	_hay.visible = false
	add_child(_hay)
	_body.visible = false
	_body.process_mode = Node.PROCESS_MODE_DISABLED        # takes its solid and zones out of the physics


func _box(solid: AnimatableBody3D, size: Vector3, pos: Vector3) -> void:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	holder.position = pos
	solid.add_child(holder)


func _zone(part: Enums.BodyPart, shape: Shape3D, pose: Transform3D) -> HitZone:
	var zone: HitZone = HitZone.new()
	zone.part = part
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	zone.add_child(holder)
	zone.transform = pose
	_body.add_child(zone)
	return zone


func _find_spot() -> void:
	var loader: PlaceLoader = PlaceLoader.current(get_tree())
	var poi: Node3D = loader.place(tuning.spot_poi) if loader != null else null
	if poi == null or not poi.is_inside_tree():
		return
	var p: Vector3 = poi.global_transform * Vector3(tuning.spot_local.x, 0.0, tuning.spot_local.y)
	var ground: float = HeightField.shared().height_at(p.x, p.z)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(p.x, ground + FLOOR_UP_M, p.z), Vector3(p.x, ground - FLOOR_DOWN_M, p.z), Layers.WORLD)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var point: Vector3 = hit["position"]
		ground = point.y
	spot = Vector3(p.x, ground, p.z)
	var forward: Vector3 = -poi.global_transform.basis.z
	spot_yaw = atan2(-forward.x, -forward.z) + deg_to_rad(tuning.spot_yaw_deg)
	var mouth: Vector3 = spot + _forward(spot_yaw) * tuning.hay_forward_m
	mouth.y = HeightField.shared().height_at(mouth.x, mouth.z)
	_hay.global_position = mouth
	_hay.rotation.y = spot_yaw


# --- the tick --------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_tick_n += 1
	_fresh_ticks = maxi(_fresh_ticks - 1, 0)
	var hours: float = Clock.absolute_hours()
	var jumped: bool = _last_hours >= 0.0 and (hours < _last_hours - 0.001 or hours - _last_hours > JUMP_HOURS)
	_last_hours = hours
	if jumped:
		_fresh_ticks = _fresh()
		_clear_way()
		if shown and not _dead_owner and director.unseen(at):
			_show(false)
		if not _dead_owner:
			_placed = false
	if jumped or _tick_n % CHECK_TICKS == 0:
		_check_presence()
	if not shown:
		return
	if _tick_n % SENSE_TICKS == 0:
		_mind_hay()
	_near_cd_s = maxf(_near_cd_s - delta, 0.0)
	_alarm_cd_s = maxf(_alarm_cd_s - delta, 0.0)
	_wary_s = maxf(_wary_s - delta, 0.0)
	_clip_left_s -= delta
	if _tick_n % SENSE_TICKS == 0:
		_sense()
	_go(delta)
	_pose(delta)


func _owner_dead() -> bool:
	return Game.state.valley.dead_npcs.has(tuning.owner_id) or not Game.npc(tuning.owner_id).alive


## Whether the owner's day has them in the yard.
func _at_yard(p: VillageDirector.Person) -> bool:
	return p == null or p.slot == null or (p.slot.from_place == tuning.yard_place and p.slot.to_place == tuning.yard_place)


func _player_m(from: Vector3) -> float:
	return 0.0 if director.player == null else _flat(director.player.global_position, from)


## Shows her, or puts her away: never in plain view.
func _check_presence() -> void:
	if spot == Vector3.INF:
		_find_spot()
		if spot == Vector3.INF:
			return
	_dead_owner = _owner_dead()
	var p: VillageDirector.Person = director._person(tuning.owner_id)
	if shown:
		if _dead_owner:
			if _player_m(at) > tuning.drop_m:
				_show(false)
		elif director.body_of(tuning.owner_id) == null and (director.unseen(at) or _player_m(at) > tuning.drop_m):
			_show(false)
			_placed = false
			_clear_way()
		return
	var fresh: bool = _fresh_ticks > 0
	if _dead_owner:
		var there: Vector3 = at if _placed else spot
		if _player_m(there) > tuning.appear_m or not (fresh or director.unseen(there)):
			return
		if not _placed:
			_set_down(spot, spot_yaw)
		_show(true)
		return
	if p == null or p.slot == null or director.body_of(tuning.owner_id) == null:
		return
	if _at_yard(p) or p.way.size() < 2:
		if fresh or director.unseen(spot):
			_set_down(spot, spot_yaw)
			_show(true)
		return
	_set_behind(p, fresh)


## On the owner's way, a rope's length behind them.
func _set_behind(p: VillageDirector.Person, fresh: bool) -> void:
	var back: float = maxf(p.walked_m - tuning.gap_m, 0.0)
	var there: Vector3 = ScheduleRules.point_along(p.way, back)
	if not (fresh or director.unseen(there)):
		return
	var ahead: Vector3 = ScheduleRules.point_along(p.way, back + 1.0) - there
	_set_down(there, atan2(-ahead.x, -ahead.z))
	_clear_way()
	var m: float = back
	while m < p.walked_m:
		_remember(ScheduleRules.point_along(p.way, m))
		m += SEED_STEP_M
	var body: CombatActor = director.body_of(tuning.owner_id)
	if body != null:
		_remember(body.global_position)
	_show(true)


func _set_down(pos: Vector3, heading: float) -> void:
	at = pos
	yaw = heading
	speed = 0.0
	_walking = false
	_placed = true
	_body.global_position = at
	_body.rotation.y = yaw
	_lean()


func _show(on: bool) -> void:
	if on == shown:
		return
	shown = on
	_body.visible = on
	_body.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if on:
		_wary_s = 0.0
		_play(Clip.IDLE, _rng.randf_range(tuning.idle_s.x, tuning.idle_s.y))
		_clip_left_s = _rng.randf_range(0.0, tuning.idle_s.y)
		_anim_advance(_rng.randf_range(0.0, 2.0))
	_mind_hay()


## The hay is there while she stands on her spot; it comes and goes only where the player does not look.
func _mind_hay() -> void:
	var there: bool = shown and _flat(at, spot) < ON_SPOT_M
	if there != _hay.visible and director.unseen(_hay.global_position):
		_hay.visible = there


# --- the owner's way ------------------------------------------------------------------------------------------------------

func _slot_i(i: int) -> int:
	return (_first + i) % TRAIL_CAP


func _clear_way() -> void:
	_first = 0
	_count = 0
	_next = 0


func _remember(p: Vector3) -> void:
	var walked: float = 0.0
	if _count > 0:
		var last: int = _slot_i(_count - 1)
		walked = _way_m[last] + _flat(_way[last], p)
	if _count == TRAIL_CAP:
		_first = _slot_i(1)
		_count -= 1
		_next = maxi(_next - 1, 0)
	var i: int = _slot_i(_count)
	_way[i] = p
	_way_m[i] = walked
	_count += 1


func _record(body: CombatActor) -> void:
	var p: Vector3 = body.global_position
	if _count == 0:
		_remember(p)
		return
	var step: float = _flat(_way[_slot_i(_count - 1)], p)
	if step > tuning.break_m:
		_clear_way()
		_remember(p)
	elif step >= tuning.step_m:
		_remember(p)


## The point of the way nearest to her is where she joins it: no walking back to where the owner happened to start.
func _join_way() -> void:
	var best: float = INF
	for i: int in range(_count):
		var d: float = _flat(at, _way[_slot_i(i)])
		if d < best:
			best = d
			_next = i


func _follow_way() -> void:
	while _next + 1 < _count and (_flat(at, _way[_slot_i(_next + 1)]) <= _flat(at, _way[_slot_i(_next)])
			or _flat(at, _way[_slot_i(_next)]) < tuning.step_m):
		_next += 1


## Metres along the way from her to the owner.
func way_left() -> float:
	if _count == 0:
		return 0.0
	var i: int = _slot_i(mini(_next, _count - 1))
	return _flat(at, _way[i]) + _way_m[_slot_i(_count - 1)] - _way_m[i]


func _aim_on_way() -> Vector3:
	for k: int in range(_next, _count):
		var p: Vector3 = _way[_slot_i(k)]
		if _flat(at, p) >= tuning.lookahead_m:
			return p
	return _way[_slot_i(_count - 1)]


# --- going ----------------------------------------------------------------------------------------------------------------

## Where she heads, how fast she would walk there and whether she walks at all.
func _go(delta: float) -> void:
	var want: float = 0.0
	var aim: Vector3 = at
	var rest_yaw: float = INF
	if not _dead_owner:
		var p: VillageDirector.Person = director._person(tuning.owner_id)
		var body: CombatActor = director.body_of(tuning.owner_id)
		var yard: bool = _at_yard(p)
		var spot_m: float = _flat(at, spot)
		if yard and spot_m <= tuning.arrive_m:
			_walking = false
			_clear_way()
			rest_yaw = spot_yaw
		elif body != null and body.is_inside_tree():
			_record(body)
			if not yard and not _walking:
				_join_way()
			_follow_way()
			if yard and (spot_m <= tuning.approach_m or _count == 0):
				var forward: Vector3 = _forward(spot_yaw)
				var behind: float = absf(forward.dot(spot - at))
				aim = spot - forward * clampf(behind * 0.5, 0.0, tuning.entry_m)
				_walking = true
				want = clampf(spot_m * tuning.speed_per_m, tuning.min_mps, tuning.walk_clip_mps)
			else:
				var left: float = way_left() - tuning.gap_m
				if left > tuning.start_m:
					_walking = true
				elif left <= 0.0:
					_walking = false
				if _walking:
					aim = _aim_on_way()
					want = clampf(left * tuning.speed_per_m, tuning.min_mps, tuning.max_mps)
				var to_owner: Vector3 = body.global_position - at
				to_owner.y = 0.0
				if to_owner.length() < tuning.near_owner_m and to_owner.dot(_forward(yaw)) > 0.0:
					want = 0.0
				if way_left() > tuning.lost_m and p != null and p.way.size() > 1 and director.unseen(at):
					_set_behind(p, false)
					return
		else:
			_walking = false
	if _clip_left_s > 0.0 and clip == Clip.HIT:
		want = 0.0
	if want > 0.0 and director.player != null:
		var to_player: Vector3 = director.player.global_position - at
		to_player.y = 0.0
		if to_player.length() < tuning.player_stop_m and to_player.normalized().dot(_forward(yaw)) > 0.5:
			want = 0.0
	_step(delta, aim, want, rest_yaw)


## She only ever goes the way she faces: turning at a limited rate, slower the farther off her heading the way lies.
func _step(delta: float, aim: Vector3, want: float, rest_yaw: float) -> void:
	var turned: float = 0.0
	var rate: float = deg_to_rad(tuning.turn_rate_deg)
	if want > 0.0:
		var to: Vector3 = aim - at
		var heading: float = atan2(-to.x, -to.z)
		var off: float = absf(angle_difference(yaw, heading))
		want = maxf(want * maxf(cos(off), 0.0), tuning.turn_creep_mps)
		var new_yaw: float = rotate_toward(yaw, heading, rate * delta)
		turned = angle_difference(yaw, new_yaw)
		yaw = new_yaw
	elif rest_yaw != INF and absf(angle_difference(yaw, rest_yaw)) > TURN_DONE_RAD and not (_clip_left_s > 0.0 and clip == Clip.HIT):
		var new_rest: float = rotate_toward(yaw, rest_yaw, rate * 0.5 * delta)
		turned = angle_difference(yaw, new_rest)
		yaw = new_rest
	speed = move_toward(speed, want, tuning.accel_mps2 * delta * (1.0 if want > speed else 2.0))
	var moved: bool = speed > MOVING_MPS
	if moved:
		at += _forward(yaw) * speed * delta
		var ground: float = HeightField.shared().height_at(at.x, at.z)
		if _count > 0:
			ground = maxf(ground, _way[_slot_i(mini(_next, _count - 1))].y)
		elif spot != Vector3.INF and _flat(at, spot) < ON_SPOT_M * 2.0:
			ground = spot.y
		at.y = move_toward(at.y, ground, Y_MPS * delta)
	if moved or turned != 0.0:
		_body.global_position = at
		_body.rotation.y = yaw
		_lean()
	# walking, the clip goes at her speed; turning on the spot, at the speed of the hooves round her middle
	var stepping: float = speed if moved else absf(turned) / delta * tuning.turn_arm_m
	if clip == Clip.HIT and _clip_left_s > 0.0:
		return
	if stepping > MOVING_MPS:
		if clip != Clip.WALK:
			_play(Clip.WALK, 0.0)
		_anim.speed_scale = stepping / tuning.walk_clip_mps
	elif clip == Clip.WALK or _clip_left_s <= 0.0:
		_choose()


func _forward(heading: float) -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func _lean() -> void:
	var field: HeightField = HeightField.shared()
	var ahead: Vector3 = _forward(yaw) * tuning.tilt_span_m * 0.5
	var side: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw)) * tuning.tilt_span_m * 0.5
	var pitch: float = atan((field.height_at(at.x + ahead.x, at.z + ahead.z) - field.height_at(at.x - ahead.x, at.z - ahead.z)) / tuning.tilt_span_m)
	var roll: float = atan((field.height_at(at.x + side.x, at.z + side.z) - field.height_at(at.x - side.x, at.z - side.z)) / tuning.tilt_span_m)
	var most: float = deg_to_rad(tuning.tilt_most_deg)
	_model.rotation.x = clampf(pitch, -most, most)
	_model.rotation.z = clampf(roll, -most, most)


# --- clips ----------------------------------------------------------------------------------------------------------------

func _play(next: Clip, seconds: float) -> void:
	clip = next
	_clip_left_s = seconds
	if _anim == null or not _anim.has_animation(CLIPS[next]):
		return
	_anim.speed_scale = 1.0
	_anim.play(CLIPS[next], tuning.blend_s)
	if next == Clip.HIT or next == Clip.SNORT:
		_clip_left_s = _anim.get_animation(CLIPS[next]).length


## The next thing while standing.
func _choose() -> void:
	if _wary_s > 0.0:
		_play(Clip.LOOK, _wary_s)
		return
	if clip == Clip.IDLE:
		var k: float = _rng.randf()
		if k < tuning.snort_chance:
			_play(Clip.SNORT, 0.0)
			_snort_sound()
			return
		k -= tuning.snort_chance
		if k < tuning.look_chance:
			_play(Clip.LOOK, _rng.randf_range(tuning.look_s.x, tuning.look_s.y))
			return
		if k - tuning.look_chance < tuning.eat_chance and _hay.visible and _flat(at, spot) < ON_SPOT_M:
			_play(Clip.EAT, _rng.randf_range(tuning.eat_s.x, tuning.eat_s.y))
			return
	_play(Clip.IDLE, _rng.randf_range(tuning.idle_s.x, tuning.idle_s.y))


func _anim_advance(delta: float) -> void:
	if _anim != null:
		_anim.advance(delta)


func _pose(delta: float) -> void:
	_anim_advance(delta)
	if _head_bone >= 0:
		var to_body: Transform3D = _body.global_transform.affine_inverse() * _skeleton.global_transform
		var moved: Vector3 = to_body * _skeleton.get_bone_global_pose(_head_bone).origin - to_body * _skeleton.get_bone_global_rest(_head_bone).origin
		_head_zone.position = tuning.head_at + moved


# --- what she notices -----------------------------------------------------------------------------------------------------

func _sense() -> void:
	if director.player == null:
		return
	var d: float = _flat(director.player.global_position, at)
	if d < tuning.blood_m and Game.state.player.blood >= tuning.blood_min:
		_alarm()
	if d < tuning.near_m and _near_cd_s <= 0.0 and (clip == Clip.IDLE or clip == Clip.EAT):
		_near_cd_s = tuning.near_again_s
		_play(Clip.LOOK, _rng.randf_range(tuning.look_s.x, tuning.look_s.y))


func _snort_sound() -> void:
	Audio.play_at(tuning.snort_cue, at + Vector3.UP * tuning.snort_up_m)


func _flinch() -> void:
	_play(Clip.HIT, 0.0)
	_wary_s = tuning.wary_s
	_alarm_cd_s = tuning.alarm_again_s
	alarms += 1
	_snort_sound()


## A fright that is no blow: not again while the last is fresh.
func _alarm() -> void:
	if shown and _alarm_cd_s <= 0.0:
		_flinch()


func _near_violence(where: Vector3) -> void:
	if shown and _flat(where, at) < tuning.violence_m:
		_alarm()


func _on_damaged(actor_id: StringName, _hit: HitResult) -> void:
	if shown:
		_near_actor(actor_id)


func _on_died(actor_id: StringName, _killer: StringName, _witnesses: int) -> void:
	if shown:
		_near_actor(actor_id)


func _near_actor(actor_id: StringName) -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == actor_id:
			_near_violence(a.global_position)
			return


func _on_deed(deed: Deed) -> void:
	if tuning.violent_deeds.has(deed.id):
		_near_violence(deed.position)


# --- the receiver of blows (HitZone) --------------------------------------------------------------------------------------

func is_dead() -> bool:
	return false


func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = tuning.health
	d.health_max = tuning.health
	return d


## She cannot die in this version: nothing is taken from her, she flinches and snorts.
func apply_hit(_info: HitInfo, _result: HitResult) -> void:
	hits += 1
	if clip != Clip.HIT or _clip_left_s <= 0.0:
		_flinch()


# --- the crowd ------------------------------------------------------------------------------------------------------------

## A point of her length, `share` 0 (chest) to 1 (rump), for those who make room for her (VillageLight).
func spine_point(share: float) -> Vector3:
	return at - _forward(yaw) * lerpf(tuning.spine_from_z, tuning.spine_to_z, share)


## m/s that turns a walker at `pos` aside from her (CombatActor's separation): off her and along her, so that nobody is held
## head on. Zero with no mare in the world.
static func push_on(pos: Vector3) -> Vector3:
	var mare: CarterMare = _current
	if mare == null or not mare.shown:
		return Vector3.ZERO
	var t: CarterMareTuning = mare.tuning
	var forward: Vector3 = mare._forward(mare.yaw)
	var rel: Vector3 = pos - mare.at
	rel.y = 0.0
	var along: float = clampf(rel.dot(forward), -t.spine_to_z, -t.spine_from_z)
	var away: Vector3 = rel - forward * along
	var d: float = away.length()
	if d >= t.round_m or d < 0.001:
		return Vector3.ZERO
	var out: Vector3 = away / d
	return (out + Vector3(out.z, 0.0, -out.x) * t.round_side) * (t.round_m - d) * t.round_mps_per_m


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
