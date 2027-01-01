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
var opening: OpeningDirector            # null in tests and captures: the saved flag alone decides
var stage: Node3D                       # where the wolf and its signs are put
var ground: MicletGround
var wolf: GreyWolf
var signs: WolfSigns
var mist: MistBank
var was_seen: bool = false
var _body: GreyWolf                     # the one wolf, made with the director and stood again each time
var last_reason: StringName = MicletRules.LEAVE_NONE
var spot_at: Vector3 = Vector3.ZERO     # where the last one appeared

var _timer: Timer
var _spots: PackedVector2Array = PackedVector2Array()
var _spots_key: Array[int] = []
var _ways: PackedVector2Array = PackedVector2Array()
var _cursor: int = 0
var _making_key: Array[int] = []
var _spots_rng: RandomNumberGenerator
var _index: int = 0                     # the next candidate of the pass under way (ways, then spots)
var _best: Array = [Vector3.INF, -INF]
var _checked_ways: int = 0
var _checked_spots: int = 0
var _searching: bool = false
var _talking: bool = false
var _howl_key: Array[int] = []
var _howls: int = 0
var _rest_s: float = 0.0
var _life_s: float = 0.0
var _view_s: float = 0.0
var _watched_s: float = 0.0
var _patience_s: float = 8.0
var _seen_distance: float = 0.0
var _lit_before: bool = false
var _lit_for_s: float = -1.0
var _shot: bool = false
var _ranged: PlayerRanged
var _asked_s: float = 0.0               # a rite has called: it looks now, near `_asked_at`, whatever the night had planned
var _asked_at: Vector3 = Vector3.ZERO
var _asked_weight: float = 0.0
var _called: bool = false               # from the rite's call until the wolf it called has gone, or the call ran out
var _called_places: PackedVector3Array = PackedVector3Array()    # x = degrees off his look, y = unused, z = metres
var _called_i: int = 0
var _called_view: Vector3 = Vector3.ZERO  # where he looked as the pass began, on the ground


static func current(tree: SceneTree) -> MicletDirector:
	return tree.get_first_node_in_group(GROUP) as MicletDirector


static func make(p_stage: Node3D, p_player: Player, p_opening: OpeningDirector = null) -> MicletDirector:
	var d: MicletDirector = MicletDirector.new()
	d.name = "MicletDirector"
	d.stage = p_stage
	d.player = p_player
	d.opening = p_opening
	p_stage.add_child(d)
	return d


func _ready() -> void:
	add_to_group(GROUP)
	_body = GreyWolf.make(tuning)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer = Timer.new()
	_timer.wait_time = LOOK_S
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.timeout.connect(_look)
	add_child(_timer)
	_timer.start()
	set_physics_process(false)
	Bus.dialogue_started.connect(_on_talk.bind(true))
	Bus.dialogue_ended.connect(_on_talk.bind(false))


func _on_talk(_npc_id: StringName, talking: bool) -> void:
	_talking = talking


func _look() -> void:
	if wolf == null and player != null and player.is_inside_tree():
		step(LOOK_S, player_view())


func _physics_process(delta: float) -> void:
	if (wolf != null or _searching) and player != null:
		step(delta, player_view())


## Draws the wolf, its mist and a print once in a tiny off-screen viewport while the game loads, so that the first
## sighting compiles nothing.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, host.get_tree().root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.2, 4.0)
	port.add_child(cam)
	cam.current = true
	var p_tuning: MicletTuning = load(MicletTuning.PATH) as MicletTuning
	port.add_child(GreyWolf.make(p_tuning))
	var flat: MicletGround = MicletGround.new()
	var bank: MistBank = MistBank.make(port, flat, Vector3.ZERO, cam.position, p_tuning)
	bank.set_strength(0.5)
	var signs_warm: WolfSigns = WolfSigns.make(port, flat, Vector3.ZERO, Vector3(0.0, 0.0, 1.0), Vector3.BACK)
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	signs_warm.add_child(floor_mesh)
	for i: int in range(4):
		await host.get_tree().process_frame
	port.queue_free()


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


## Indoors, during a night ambush or any other fight, in a talk, or while the clock is held (the Dream, loading).
func _blocked() -> bool:
	if Clock.is_held() or _talking:
		return true
	if player != null and player.wounds != null and player.wounds.in_combat():
		return true
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	if weather != null and weather.is_indoors():
		return true
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		# a wave still in its tell is no fight: it does not keep away what a rite has called
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done() \
				and not (_called and wave.phase == WaveDirector.Phase.TELL):
			return true
	var packs: WolfPacks = WolfPacks.current(get_tree())
	if packs == null:
		return false
	return packs.has_bodies() if not _called else packs.has_body_within(tuning.called_pack_near_m)


func _on_shot(_spec_id: StringName, _speed: float, _damage: float) -> void:
	_shot = wolf != null


func _exit_tree() -> void:
	if ground != null:
		ground.finish()


func _notification(what: int) -> void:
	# the body is out of the tree while nothing is seen: it goes with the director
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_body) and not _body.is_inside_tree():
		_body.free()


## A rite was held at `at` (CR-3): for `for_s` it looks for a place at once, the nearer the rite the better (by `near_weight`
## per metre), not waiting for the night's own hour, chance or weather. The Baron must still be there to stand.
func ask_to_stand(at: Vector3, for_s: float, near_weight: float) -> void:
	_asked_at = at
	_asked_s = for_s
	_asked_weight = near_weight
	_called = true
	_called_places.clear()
	_need_ground()
	_rest_s = 0.0
	_stop_search()
	_start_pass()


func is_asked() -> bool:
	return _asked_s > 0.0


## One moment of the haunting. The game calls it from the timer and, while the wolf stands, from the physics tick.
func step(delta: float, view: MicletView) -> void:
	_rest_s = maxf(_rest_s - delta, 0.0)
	_asked_s = maxf(_asked_s - delta, 0.0)
	if wolf == null and _asked_s <= 0.0:
		_called = false
	if wolf == null:
		_try_appear(view)
	else:
		_tick_wolf(delta, view)


func _weather_ok() -> bool:
	return tuning.weathers.has(int(Game.state.time.weather))


func _try_appear(view: MicletView) -> void:
	var asked: bool = _asked_s > 0.0
	if view.blocked or _rest_s > 0.0 or (not asked and not _weather_ok()) or SkyHunt.is_passing_in(get_tree()):     # no howl over the hunt in the sky
		_stop_search()
		return
	if opening != null and opening.stage == OpeningDirector.Stage.DONE:
		Game.state.miclet.opening_over = true
	var shadow: int = Soul.shadow()
	var seed_value: int = Game.state.valley.world_seed
	var run: int = Game.state.valley.run_number
	var day: int = Game.state.time.day
	var state: MicletState = Game.state.miclet
	var may: bool = state.opening_over and state.present and not state.dead and state.driven_off_until <= Clock.absolute_hours() \
			if asked else MicletRules.may_appear(state, shadow, seed_value, run, day, Game.state.time.hour, tuning)
	if not may:
		_stop_search()
		return
	if asked:
		_try_called(view)
		return
	var slot: int = MicletRules.seen_tonight(Game.state.miclet, run, day)
	var key: Array[int] = [seed_value, run, day, slot]
	if key != _spots_key:
		_prepare(key)
		return
	var spot: Vector3 = find_spot(view)
	if spot != Vector3.INF:
		var rng: RandomNumberGenerator = MicletRules.seeded(seed_value, run, day, slot, "manner")
		place(spot, view, -1.0 if rng.randf() < 0.5 else 1.0, rng.randf_range(tuning.patience_min_s, tuning.patience_max_s))


## What a rite calls stands at once at the tree line before him: once his head is up (the work's state is over), the places in
## the sector he looks at are gone through, a few a tick, and the one with trees behind it and nearest his look takes it. A pass
## that finds none begins again with where he looks then.
func _try_called(view: MicletView) -> void:
	if (player != null and player.state_id == PlayerFsm.Id.RITUAL) or not ground.cover_ready():
		_stop_search()
		return
	_start_search()
	if _called_places.is_empty():
		var look: Vector3 = -view.eye.basis.z
		_called_view = Vector3(look.x, 0.0, look.z).normalized()
		var deg: float = -tuning.called_view_deg
		while deg <= tuning.called_view_deg:
			var far_m: float = tuning.called_min_m
			while far_m <= tuning.called_max_m:
				_called_places.append(Vector3(deg, 0.0, far_m))
				far_m += tuning.called_step_m
			deg += tuning.called_turn_step_deg
		_called_i = 0
		_best = [Vector3.INF, -INF]
	var until: int = Time.get_ticks_usec() + int(tuning.search_budget_ms * 1000.0 * 4.0)
	while _called_i < _called_places.size() and Time.get_ticks_usec() < until:
		_judge_called(view, _called_places[_called_i])
		_called_i += 1
	if _called_i < _called_places.size():
		return
	var spot: Vector3 = _best[0]
	_called_places.clear()
	if spot == Vector3.INF or view.bearing_to(spot) > deg_to_rad(tuning.called_view_deg + tuning.called_turn_step_deg):
		return
	var slot: int = MicletRules.seen_tonight(Game.state.miclet, Game.state.valley.run_number, Game.state.time.day)
	var rng: RandomNumberGenerator = MicletRules.seeded(Game.state.valley.world_seed, Game.state.valley.run_number, Game.state.time.day, slot, "manner")
	place(spot, view, -1.0 if rng.randf() < 0.5 else 1.0, rng.randf_range(tuning.patience_min_s, tuning.patience_max_s))


func _judge_called(view: MicletView, at: Vector3) -> void:
	var eye: Vector3 = view.eye.origin
	var dir: Vector3 = _called_view.rotated(Vector3.UP, deg_to_rad(at.x))
	var feet: Vector3 = Vector3(eye.x + dir.x * at.z, 0.0, eye.z + dir.z * at.z)
	if Vector2(feet.x, feet.z).length() < tuning.village_keepout_m:
		return
	feet.y = ground.ground_y(feet.x, feet.z)
	if not ground.visible(eye, feet):
		return
	var depth: float = ground.depth_behind(eye, feet, tuning.backdrop_max_m)
	# the tree line: something dark stands behind it, with room enough for its mist; open ground only if there is no other
	var trees: bool = depth >= tuning.backdrop_m and depth < tuning.backdrop_max_m
	var score: float = (tuning.backdrop_max_m if trees else minf(depth, tuning.backdrop_m)) - absf(at.x) * tuning.called_off_weight \
			- _asked_weight * Vector2(feet.x - _asked_at.x, feet.z - _asked_at.z).length()
	var best_score: float = _best[1]
	if score > best_score and ground.standable(feet, tuning.slope_max_deg):
		_best[0] = feet
		_best[1] = score


## The two lists of places for one sighting are made a piece per tick: each is work enough for one.
func _prepare(key: Array[int]) -> void:
	_need_ground()
	_start_search()
	if key != _making_key:
		_making_key = key
		_ways = MicletRules.way_spots(key[0], key[1], key[2], key[3], tuning)
		_spots = PackedVector2Array()
		_spots_rng = MicletRules.seeded(key[0], key[1], key[2], key[3], "spots")
		return
	var before: int = _spots.size()
	MicletRules.add_spots(_spots, _spots_rng, tuning.spots_per_tick, tuning)
	if _spots.size() >= tuning.spot_count or _spots.size() == before:
		_spots_key = key
		_cursor = 0
		_start_pass()


## The world queries, made at the first need: reading the plants is a one-off cost that a run without sightings never pays.
func _need_ground() -> void:
	if ground == null:
		ground = MicletGround.make(stage.get_world_3d())
		ground.read_cover_async()


## A seeded place that is far enough, roughly ahead of the player, in plain sight and with open air behind it for the bank of
## mist: the deepest and highest of the places looked at beside the ways, else of some off them. The look is spread over
## the ticks, stopping each time after search_budget_ms; INF until a pass has found one.
func find_spot(view: MicletView) -> Vector3:
	_need_ground()
	if not ground.cover_ready():
		return Vector3.INF
	_start_search()
	var until: int = Time.get_ticks_usec() + int(tuning.search_budget_ms * 1000.0)
	var ways: int = _ways.size()
	while Time.get_ticks_usec() < until:
		if _index < ways and _checked_ways >= tuning.way_checks:
			_index = ways
		if _index == ways and _best[0] != Vector3.INF or _index >= ways + _spots.size() or _checked_spots >= tuning.spot_checks:
			return _end_pass(view)
		if _index < ways:
			if _judge(view, _ways[_index], _best):
				_checked_ways += 1
		elif _judge(view, _spots[(_cursor + _index - ways) % _spots.size()], _best):
			_checked_spots += 1
		_index += 1
	return Vector3.INF


func is_searching() -> bool:
	return _searching


## The pass is over: its best place, if the player has not moved so far that it no longer serves.
func _end_pass(view: MicletView) -> Vector3:
	var spot: Vector3 = _best[0]
	_cursor = (_cursor + maxi(_index - _ways.size(), 0)) % maxi(_spots.size(), 1)
	_start_pass()
	_stop_search()
	if spot == Vector3.INF:
		return spot
	var eye: Vector3 = view.eye.origin
	var d: float = Vector2(spot.x - eye.x, spot.z - eye.z).length()
	if d < tuning.spawn_min_m or d > tuning.spawn_max_m or view.bearing_to(spot) > deg_to_rad(tuning.view_max_deg) or not ground.visible(eye, spot):
		return Vector3.INF
	return spot


func _start_pass() -> void:
	_index = 0
	_best = [Vector3.INF, -INF]
	_checked_ways = 0
	_checked_spots = 0


## While a pass is under way the director looks every tick, not four times a second.
func _start_search() -> void:
	if not _searching:
		_searching = true
		set_physics_process(true)
		if _timer != null:
			_timer.stop()


func _stop_search() -> void:
	if _searching:
		_searching = false
		set_physics_process(wolf != null)
		if wolf == null and _timer != null and _timer.is_inside_tree():
			_timer.start()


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
	if _asked_s > 0.0:
		score -= _asked_weight * Vector2(s.x - _asked_at.x, s.y - _asked_at.z).length()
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
	_searching = false
	_need_ground()
	if signs != null:
		signs.queue_free()
		signs = null
	wolf = _body
	wolf.reset()
	stage.add_child(wolf)
	wolf.global_position = feet
	var to: Vector3 = view.eye.origin - feet
	wolf.rotation.y = atan2(-to.x, -to.z) + side * PI * 0.5
	mist = MistBank.make(stage, ground, feet, view.eye.origin, tuning)
	var howl_key: Array[int] = [MicletRules.night_key(Game.state.valley.run_number, Game.state.time.day), Game.state.miclet.night_count]
	if howl_key != _howl_key:
		_howl_key = howl_key
		_howls = 0
	if _howls < tuning.howls_unseen:
		_howls += 1
		Audio.play_at(tuning.howl_cue, feet - Vector3(to.x, 0.0, to.z).normalized() * tuning.howl_beyond_m + Vector3.UP)
	spot_at = feet
	_asked_s = 0.0
	was_seen = false
	last_reason = MicletRules.LEAVE_NONE
	_patience_s = patience_s
	_life_s = 0.0
	_view_s = 0.0
	_watched_s = 0.0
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
	_life_s += delta
	if mist != null:
		mist.set_strength(maxf(mist.strength, _life_s / maxf(tuning.mist_in_s, 0.01)))
	var in_view: bool = view.sees(feet + Vector3(0.0, 0.6, 0.0))
	if distance < tuning.floor_m or wolf.is_vanishing():
		if not wolf.is_vanishing():
			last_reason = MicletRules.LEAVE_FLOOR
			if was_seen and not wolf.is_leaving():
				_leave_tracks(feet - eye)
			wolf.vanish()
		wolf.pose(delta, view)
		if not in_view or distance < tuning.never_under_m or wolf.faded() >= 1.0:
			_end()
		return
	if view.blocked and not wolf.is_leaving():
		send_away(MicletRules.LEAVE_BLOCKED, view, tuning.hurry_pace)
		if not in_view:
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
	var reason: StringName = MicletRules.leave_reason(distance, (_seen_distance - distance) if was_seen else 0.0,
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
func send_away(reason: StringName, view: MicletView, pace: float = 1.0) -> void:
	if wolf == null or wolf.is_leaving():
		return
	last_reason = reason
	var away: Vector3 = wolf.global_position - view.eye.origin
	wolf.leave(atan2(-away.x, -away.z), pace)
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
	_called = false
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
		if wolf.get_parent() != null:
			wolf.get_parent().remove_child(wolf)
		wolf = null
	set_physics_process(false)
	if _timer != null and _timer.is_inside_tree():
		_timer.start()
