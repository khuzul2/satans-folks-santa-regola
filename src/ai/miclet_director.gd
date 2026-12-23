class_name MicletDirector
extends Node
## Baron Miclet's haunting (architecture.md 7; game-design.md 8.7). This slice (MOOD-14) has Shadow 1 and 2: the grey wolf
## seen far off at night, which only watches and goes. It is no CombatActor: nothing about it is in combat, a wave, a deed
## or a witness count, and it has no body to hit. A timer looks for a place four times a second; only while a wolf stands
## does anything run each tick.

signal appeared(wolf: GreyWolf)
signal seen(wolf: GreyWolf)
signal leaving(wolf: GreyWolf, reason: StringName)
signal gone

const GROUP: StringName = &"miclet_director"
const LOOK_S: float = 0.25

var tuning: MicletTuning = load(MicletTuning.PATH) as MicletTuning
var player: Player
var stage: Node3D                       # where the wolf and its signs are put
var ground: MicletGround
var wolf: GreyWolf
var signs: WolfSigns
var mist: MistBank
var was_seen: bool = false
var last_reason: StringName = MicletRules.LEAVE_NONE
var spot_at: Vector3 = Vector3.ZERO     # where the last one appeared

var _timer: Timer
var _spots: PackedVector2Array = PackedVector2Array()
var _spots_key: Array[int] = []
var _ways: PackedVector2Array = PackedVector2Array()
var _cursor: int = 0
var _rest_s: float = 0.0
var _life_s: float = 0.0
var _view_s: float = 0.0
var _watched_s: float = 0.0
var _patience_s: float = 8.0
var _seen_distance: float = 0.0
var _distance: float = -1.0
var _closing: float = 0.0
var _lit_before: bool = false
var _lit_for_s: float = -1.0
var _shot: bool = false
var _ranged: PlayerRanged


static func current(tree: SceneTree) -> MicletDirector:
	return tree.get_first_node_in_group(GROUP) as MicletDirector


static func make(p_stage: Node3D, p_player: Player) -> MicletDirector:
	var d: MicletDirector = MicletDirector.new()
	d.name = "MicletDirector"
	d.stage = p_stage
	d.player = p_player
	p_stage.add_child(d)
	return d


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer = Timer.new()
	_timer.wait_time = LOOK_S
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.timeout.connect(_look)
	add_child(_timer)
	_timer.start()
	set_physics_process(false)


func _look() -> void:
	if wolf == null and player != null and player.is_inside_tree():
		step(LOOK_S, player_view())


func _physics_process(delta: float) -> void:
	if wolf != null and player != null:
		step(delta, player_view())


## The player as the haunting sees them now.
func player_view() -> MicletView:
	var v: MicletView = MicletView.new()
	var cam: Camera3D = player.camera
	v.eye = cam.global_transform
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	v.tan_v = tan(deg_to_rad(cam.fov) * 0.5)
	v.tan_h = v.tan_v * size.x / maxf(size.y, 1.0)
	v.screen_h_px = size.y
	v.lantern_lit = player.carries_lit_light()
	v.blocked = _blocked()
	if player.combat != null and player.combat.ranged != null and player.combat.ranged != _ranged:
		_ranged = player.combat.ranged
		_ranged.shot.connect(_on_shot)
	return v


## Indoors, during a night ambush, or while the clock is held (the Dream, loading).
func _blocked() -> bool:
	if Clock.is_held():
		return true
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	if weather != null and weather.is_indoors():
		return true
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done():
			return true
	return false


func _on_shot(_spec_id: StringName, _speed: float, _damage: float) -> void:
	_shot = wolf != null


func _exit_tree() -> void:
	if ground != null:
		ground.finish()


## One moment of the haunting. The game calls it from the timer and, while the wolf stands, from the physics tick.
func step(delta: float, view: MicletView) -> void:
	_rest_s = maxf(_rest_s - delta, 0.0)
	if wolf == null:
		_try_appear(view)
	else:
		_tick_wolf(delta, view)


func _weather_ok() -> bool:
	return tuning.weathers.has(int(Game.state.time.weather))


func _try_appear(view: MicletView) -> void:
	if view.blocked or _rest_s > 0.0 or not _weather_ok():
		return
	var shadow: int = Soul.shadow()
	var seed_value: int = Game.state.valley.world_seed
	var run: int = Game.state.valley.run_number
	var day: int = Game.state.time.day
	if not MicletRules.may_appear(Game.state.miclet, shadow, seed_value, run, day, Game.state.time.hour, tuning):
		return
	var slot: int = MicletRules.seen_tonight(Game.state.miclet, run, day)
	var key: Array[int] = [seed_value, run, day, slot]
	if key != _spots_key:
		_spots_key = key
		_spots = MicletRules.spots(seed_value, run, day, slot, tuning)
		_ways = MicletRules.way_spots(seed_value, run, day, slot, tuning)
		_cursor = 0
	var spot: Vector3 = find_spot(view)
	if spot != Vector3.INF:
		var rng: RandomNumberGenerator = MicletRules.seeded(seed_value, run, day, slot, "manner")
		place(spot, view, -1.0 if rng.randf() < 0.5 else 1.0, rng.randf_range(tuning.patience_min_s, tuning.patience_max_s))


## The world queries, made at the first need: reading the plants is a one-off cost that a run without sightings never pays.
func _need_ground() -> void:
	if ground == null:
		ground = MicletGround.make(stage.get_world_3d())
		ground.read_cover_async()


## A seeded place that is far enough, roughly ahead of the player, in plain sight and with open air behind it for the bank of
## mist: the deepest and highest of the places beside the ways, else of the next few off them; INF if none yet.
func find_spot(view: MicletView) -> Vector3:
	_need_ground()
	if not ground.cover_ready():
		return Vector3.INF
	var best: Array = [Vector3.INF, -INF]
	for s: Vector2 in _ways:
		_judge(view, s, best)
	if best[0] != Vector3.INF:
		return best[0]
	var checks: int = 0
	var i: int = 0
	while i < _spots.size() and checks < tuning.spot_checks:
		if _judge(view, _spots[(_cursor + i) % _spots.size()], best):
			checks += 1
		i += 1
	_cursor = (_cursor + i) % maxi(_spots.size(), 1)
	return best[0]


## Scores the place `s` into `best` ([feet, score]); true if it was near and ahead enough to be looked at.
func _judge(view: MicletView, s: Vector2, best: Array) -> bool:
	var eye: Vector3 = view.eye.origin
	var d: float = s.distance_to(Vector2(eye.x, eye.z))
	if d < tuning.spawn_min_m or d > tuning.spawn_max_m:
		return false
	var feet: Vector3 = Vector3(s.x, ground.ground_y(s.x, s.y), s.y)
	if view.bearing_to(feet) > deg_to_rad(tuning.view_max_deg):
		return false
	if not ground.visible(eye, feet):
		return true
	var depth: float = ground.depth_behind(eye, feet, tuning.backdrop_max_m)
	if depth < tuning.backdrop_m:
		return true
	var score: float = depth + tuning.rise_weight * (feet.y - ground.ground_y(eye.x, eye.z))
	var best_score: float = best[1]
	if score <= best_score or not ground.standable(feet, tuning.slope_max_deg):
		return true
	var across: Vector3 = Vector3(eye.z - feet.z, 0.0, feet.x - eye.x).normalized() * tuning.flank_m
	if ground.visible(eye, feet + across) and ground.visible(eye, feet - across):
		best[0] = feet
		best[1] = score
	return true


## Stands the wolf at `feet`, side on to the player (the side is `side`: -1 or 1), with its bank of mist behind it and one
## howl from far past it. Also used by captures and the console.
func place(feet: Vector3, view: MicletView, side: float = 1.0, patience_s: float = 9.0) -> GreyWolf:
	dismiss()
	_need_ground()
	if signs != null:
		signs.queue_free()
		signs = null
	wolf = GreyWolf.make(tuning)
	stage.add_child(wolf)
	wolf.global_position = feet
	var to: Vector3 = view.eye.origin - feet
	wolf.rotation.y = atan2(-to.x, -to.z) + side * PI * 0.5
	mist = MistBank.make(stage, ground, feet, view.eye.origin, tuning)
	Audio.play_at(tuning.howl_cue, feet - Vector3(to.x, 0.0, to.z).normalized() * tuning.howl_beyond_m + Vector3.UP)
	spot_at = feet
	was_seen = false
	last_reason = MicletRules.LEAVE_NONE
	_patience_s = patience_s
	_life_s = 0.0
	_view_s = 0.0
	_watched_s = 0.0
	_distance = -1.0
	_closing = 0.0
	_lit_before = view.lantern_lit
	_lit_for_s = -1.0
	_shot = false
	wolf.pose(0.0, view)
	set_physics_process(true)
	_timer.stop()
	appeared.emit(wolf)
	return wolf


func _tick_wolf(delta: float, view: MicletView) -> void:
	var eye: Vector3 = view.eye.origin
	var feet: Vector3 = wolf.global_position
	var distance: float = Vector2(feet.x - eye.x, feet.z - eye.z).length()
	if delta > 0.0 and _distance >= 0.0:
		var rate: float = (_distance - distance) / delta
		_closing = maxf(rate, lerpf(_closing, rate, clampf(delta * 3.0, 0.0, 1.0)))
	_distance = distance
	_life_s += delta
	if mist != null:
		mist.set_strength(maxf(mist.strength, _life_s / maxf(tuning.mist_in_s, 0.01)))
	var in_view: bool = view.sees(feet + Vector3(0.0, 0.6, 0.0))
	if distance < tuning.floor_m or view.blocked:
		if distance < tuning.floor_m:
			last_reason = MicletRules.LEAVE_FLOOR
		_end()
		return
	if wolf.is_leaving():
		_move_leaving(delta, view, in_view)
		return
	if in_view and wolf.faded() < 0.5 and ground.visible(eye, feet):
		_view_s += delta
		_watched_s += delta
		if not was_seen and _view_s >= tuning.seen_after_s:
			was_seen = true
			_seen_distance = distance
			MicletRules.record(Game.state.miclet, Soul.shadow(), Game.state.valley.run_number, Game.state.time.day)
			seen.emit(wolf)
		if _view_s >= tuning.notice_after_s:
			wolf.notice()
	if view.lantern_lit and not _lit_before:
		_lit_for_s = 0.0
	elif not view.lantern_lit:
		_lit_for_s = -1.0
	elif _lit_for_s >= 0.0:
		_lit_for_s += delta
	_lit_before = view.lantern_lit
	var reason: StringName = MicletRules.leave_reason(distance, _closing, (_seen_distance - distance) if was_seen else 0.0,
			_lit_for_s, _shot, _watched_s if was_seen else 0.0, _patience_s, tuning)
	if reason == MicletRules.LEAVE_NONE and not was_seen and _life_s >= tuning.unseen_life_s and not in_view:
		reason = MicletRules.LEAVE_FAR
	if reason != MicletRules.LEAVE_NONE:
		send_away(reason, view)
		if not in_view:
			_end()                      # nobody looks: there is nothing to play
		return
	wolf.pose(delta, view)


## It turns its head away, turns its back and walks off into the mist.
func send_away(reason: StringName, view: MicletView) -> void:
	if wolf == null or wolf.is_leaving():
		return
	last_reason = reason
	var away: Vector3 = wolf.global_position - view.eye.origin
	wolf.leave(atan2(-away.x, -away.z))
	if was_seen:
		_leave_tracks(away)
	leaving.emit(wolf, reason)


func _move_leaving(delta: float, view: MicletView, in_view: bool) -> void:
	if wolf.left_s() > tuning.turn_s:
		var next: Vector3 = wolf.global_position - wolf.global_basis.z * tuning.leave_speed * delta
		next.y = ground.ground_y(next.x, next.z)
		wolf.global_position = next
	wolf.pose(delta, view)
	if wolf.left_s() >= MicletRules.leave_s(tuning) or not in_view:
		_end()


## Paw prints where it stood and along the way it took.
func _leave_tracks(away: Vector3) -> void:
	if signs != null:
		signs.queue_free()
	signs = WolfSigns.make(stage, ground, spot_at, wolf.global_position, Vector3(away.x, 0.0, away.z).normalized())


## The wolf is out of the world, and the haunting rests.
func _end() -> void:
	var was: bool = was_seen
	dismiss()
	_rest_s = tuning.rest_after_s if was else tuning.retry_unseen_s
	gone.emit()


## Takes the wolf away without booking anything; its mist thins out behind it.
func dismiss() -> void:
	if mist != null:
		if is_instance_valid(mist):
			mist.release()
		mist = null
	if wolf != null:
		wolf.queue_free()
		wolf = null
	set_physics_process(false)
	if _timer != null and _timer.is_inside_tree():
		_timer.start()
