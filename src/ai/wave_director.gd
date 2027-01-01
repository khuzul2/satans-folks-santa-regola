class_name WaveDirector
extends Node
## A night ambush (game-design.md 8.8; M2-18, P2-D): a tell (sound, its visual twin and a subtitle line; over its last 10 s a thick mist
## closes in round the player), then a seeded wave of fodder and elites in 2 or 3 bursts out of the mist, at most `alive_max` alive at once.
## Four kinds (AmbushType in content/rules/ambush_tuning.tres): the Struck (moaning), Red Eyes in the Night, the Brigands, the Revived.
## It spawns everything under `arena` (so "Clear the yard" frees it), counts what the fight does (peaks for the bot and the tests)
## and puts the weather back when it is over or when it is freed; the mist thins over 15 s after the last one. Seeded by the `ambush`
## random stream, so one seed is one wave.
##
## Where it happens is `ground` (M3-27): the practice yard (YardGround) unless a setup callable hands in another (ValleyGround). A setup may
## also set `origin`, `tell_length_s` and `size_scale`. `dissolve` ends a wave without a win: no more come, the signs fade, the living walk
## off into the mist (the risen sink) and are freed out of sight; `is_over` then says when nothing is left (the node is the caller's to
## `dismiss`).
##
## Staging API (P3-B). Before the first burst the director runs the type's `pre_stages`, after the fight it runs `post_stages`
## (AmbushStage lists in the AmbushType; empty = one classic tell stage, then the mist thins out). Each stage is a `kind` with a
## length. To add a kind (or replace one), register a handler before the wave begins:
##     WaveDirector.start(arena, player, 1.0, &"my_type", func(d: WaveDirector) -> void:
##         d.register_stage(&"my_kind", enter, tick, exit))
## with enter(stage: AmbushStage), tick(stage: AmbushStage, delta: float, progress: float) and exit(stage: AmbushStage); tick gets
## progress 0..1, the last call before exit has 1.0. A handler reads `mist`, `darkness`, `tell`, `say()` and `set_weather_fog()`.
## Signals `stage_started(kind)` and `stage_finished(kind)` tell the world; `stage_log` keeps (kind, time) for tests.

signal tell_started
signal burst_spawned(index: int, actors: Array[CombatActor])
signal cleared
signal stage_started(kind: StringName)
signal stage_finished(kind: StringName)
signal dissolved(reason: StringName)
signal came                                   # the first body of the first burst stands (a reveal's figure does not count)

enum Phase { IDLE, TELL, BURSTS, FIGHT, DONE }

const GROUP: StringName = &"wave_director"
const SUBTITLE_LAYER: int = 9
const SUBTITLE_SIZE: int = 30
const SUBTITLE_COLOR: Color = Color(0.86, 0.82, 0.72, 0.95)
const SPOT_TRIES: int = 80
const GATE_TRIES: int = 120
const GATE_MIN_SEPARATION_RAD: float = 0.7
const MARK_TURNS: Array[float] = [0.0, 12.0, -12.0, 24.0, -24.0, 36.0, -36.0]    # degrees off its bearing, where a mark may come nearer
const LAMP_MARGIN_M: float = 2.0
const ROUTED_WAIT_S: float = 2.0            # everyone left has run: the wave is over after this long
const BUILD_AFTER_TICKS: int = 4            # LOOK-11: the reveal's figure is begun this long after the dark begins to fall...
const BUILD_STEP_TICKS: int = 2             # ...and each further part of it (CombatActor.build_step, then the rim) this much later
const DISSOLVE_SIGNS_S: float = 2.0          # a tell that is dissolved: its signs fade over this long
const LEAVE_MIN_M: float = 4.0               # one that walks off is not taken away nearer than this, even behind the player's back
const LEAVE_CHECK_TICKS: int = 10
const GATE_RETRY_S: float = 0.5              # no good ground for a burst: it looks again after this long...
const PLAN_TRIES: int = 8                    # before the tell: no gates, it looks again this many times...
const PLAN_PAUSE_TICKS: int = 30             # ...so many ticks apart
const NO_GROUND_S: float = 45.0              # ...and after this long of looking the wave dissolves (it could never be finished)
const FIRST_GRAVE_TRIES: int = 30            # on real ground: after this many the first grave is given up
const ORIGIN_CONE_RAD: float = 0.6           # far gates lie within this of the bearing of `origin`
const SIGHT_MAX_M: float = 45.0
const VIEW_WAIT_S: float = 2.0                # a body whose spot has come into view waits this long for an unseen one, then stays away
const VIEW_TRIES: int = 16                    # other spots tried in a tick meanwhile
const REVEAL_SEARCH_MAX_S: float = 30.0       # a reveal stage that still looks for its spot (a few ticks in fact)
const SPREAD_BUDGET_USEC: int = 3000       # a tick's share of a spread beginning's searches
const BUILD_DEPTH_M: float = 40.0           # where it is built: under the yard (it is hidden and out of the physics space there too)
const TYPE_STRUCK: StringName = &"struck"
const TYPE_RED_EYES: StringName = &"red_eyes"
const TYPE_BRIGANDS: StringName = &"brigands"
const TYPE_REVIVED: StringName = &"revived"
const TYPE_STRAW: StringName = &"straw"             # P3-F
const TYPE_PENITENTS: StringName = &"penitents"
const TYPE_MOB: StringName = &"mob"
const TYPE_SISTERS: StringName = &"sisters"
const TYPES: Array[StringName] = [TYPE_STRUCK, TYPE_RED_EYES, TYPE_BRIGANDS, TYPE_REVIVED, TYPE_STRAW, TYPE_PENITENTS, TYPE_MOB, TYPE_SISTERS]

## Where a search of the ring gates stands (`_ring_search`).
class RingSearch:
	var far_gates: Array[Vector3] = []
	var may_grave: bool = true
	var out: Array[Vector3] = []
	var gi: int = 0                  # the gate under way
	var t: int = -1                  # tries spent on it; -1 = not begun
	var base: float = 0.0
	var lo_m: float = 0.0
	var hi_m: float = 0.0
	var first_grave: bool = false
	var best: Vector3 = Vector3.INF
	var lit_pick: Vector3 = Vector3.INF
	var lost: int = 0


## The search behind `_cluster`, a try at a time.
class ClusterSearch:
	var gate: Vector3
	var count: int = 0
	var out: Array[Vector3] = []
	var t: int = 0                           # tries for the spot in hand


## A burst being placed over several ticks (real ground): first its gate, then a spot for each body.
class BurstJob:
	var index: int = 0
	var planned: bool = true
	var ring: RingSearch                     # null once the gate is chosen
	var cluster: ClusterSearch
	var elites: int = 0
	var fodder: int = 0


## A stranded body's new gate, searched over several ticks.
class RescueJob:
	var actor: CombatActor
	var ring: RingSearch                     # null while the far gate is searched


var has_come: bool = false
var _view_wait_s: float = 0.0
var _burst_job: BurstJob
var _rescue_job: RescueJob
var _reveal_search: AmbushReveal.SpotSearch
var tuning: AmbushTuning
var type: AmbushType
var mist: AmbushMist
var darkness: AmbushDarkness
var reveal: AmbushReveal                       # LOOK-8: the reveal stage's light and figure, while it runs
var reveal_runner: AmbushStageRunner           # LOOK-8: the reveal inside the tell: the tell waits, its mist has not closed
var reveal_owed: StringName = &""              # LOOK-8: the actor this wave still has to reveal (AmbushReveal.due_actor); "" = none
var _reveal_veil: bool = false                 # the darkness veil is the reveal's: it lifts with the rest of the tell
var _reveal_actor: StringName = &""            # who stands in the shaft
var _reveal_tell_progress: float = 0.0         # where the tell waits
var _early: Array[CombatActor] = []            # the figure, already standing: it is told with the first burst
var _ahead: CombatActor                        # LOOK-11: the figure, built in the dark and not yet in the world
var _ahead_id: StringName = &""
var _ahead_rim: ShaderMaterial
var _ahead_ticks: int = 0                      # ticks to the next step of building it; 0 = nothing to do
var _ahead_step: int = 0                       # parts of its body built
var type_override: AmbushType                 # LOOK-8: a setup callable may hand in a type of its own (a trial), instead of the shipped `type_id`
var tell: AmbushTell
var controller: WaveController = WaveController.new()    # P3-F: the perk of the type (straw, penitents, mob, sisters)
var ground: AmbushGround = YardGround.new()
var origin: Vector3 = Vector3.INF          # the side the wave comes from (the Revived's graves, the Mob's square): gates lie on its bearing
var tell_length_s: float = -1.0            # the whole tell, stages included, played in this many real seconds (the reveal stays); -1 = as tuned
var size_scale: float = 1.0                # share of the fodder (a first meeting): at least one to a burst, the elites unchanged
var spread_begin: bool = false             # the planning is done a piece a tick (the valley: it costs 100 ms at once), with the same draws
var bell_at: Vector3 = Vector3.INF         # where a tell's bell hangs (the church); INF = the sound comes from the wave's side
var arena: Node3D
var player: Player
var phase: Phase = Phase.IDLE
var actors: Array[CombatActor] = []        # every wave actor spawned so far (the yard controller's fight list)
var fodder_planned: int = 0
var elites_planned: int = 0
var bursts_planned: int = 0
var tell_scale: float = 1.0                # the bot plays the tell at a fraction of its length
var subtitle_host: Node = null             # where the subtitle line is drawn; the tree root when null (a capture passes its viewport)
var time_s: float = 0.0                    # since begin()
var fight_time_s: float = 0.0              # since the first burst
var peak_alive: int = 0
var peak_fodder_attackers: int = 0
var peak_elite_attackers: int = 0
var spawned_fodder: int = 0
var spawned_elites: int = 0
var kills: int = 0
var subtitle_log: Array[StringName] = []
var moans_played: int = 0
var escaped: int = 0                       # brigands that ran off into the dark
var sound_log: Array[StringName] = []      # cue ids of the tell, in order
var post_scale: float = 1.0                # the stages after the fight at this share of their length (tests)
var stage_log: Array[Dictionary] = []      # {"kind": StringName, "at_s": float, "post": bool}, every stage entered
var pre_runner: AmbushStageRunner
var post_runner: AmbushStageRunner

var type_id: StringName = TYPE_STRUCK
var _dissolving: bool = false
var _plan_step: int = 0                    # the next step of a spread beginning; 0 = none under way
var _search_i: int = 0                     # candidates tried in the search under way
var _search_cands: Array[Vector3] = []
var _marks_ahead: bool = false             # `_mark_cands` holds the tell's mark candidates, found ahead (a spread beginning)
var _mark_cands: Array[Vector3] = []
var _ring: RingSearch
var _signs_left_s: float = 0.0
var _darkness_from: float = 1.0
var _planned_at: Vector3                   # where the player stood when the gates were planned
var _gate_wait_s: float = 0.0
var _no_ground_s: float = 0.0
var _plan_tries: int = 0
var _plan_pause: int = 0
var _fog_time: TimeState                   # the state whose weather the fog overrides
var _putting_fog: bool = false
var _rng: RandomNumberGenerator
var _handlers: Dictionary[StringName, AmbushStageRunner.Handler] = {}
var _tell_begun: bool = false
var _routed_wait_s: float = 0.0
var _stranded: Dictionary[int, float] = {}   # actor instance id -> seconds it has stood near the player behind a wall
var _stranded_from: Dictionary[int, float] = {}   # ...and how far from the player it was when that window began
var stranded_moved: int = 0                  # bodies brought round again (a nook, the back of the platform)
var _subtitle_two_done: bool = false
var _burst_fodder: Array[int] = []
var _burst_elites: Array[int] = []
var _burst_at_s: Array[float] = []
var _gates: Array[Vector3] = []          # where the tell points: the far edge of the yard
var _spawn_gates: Array[Vector3] = []    # P3-L: where the bursts stand: a ring of ring_min_m..ring_max_m round the player, inside the thick mist, on the bearing of its gate
var _next_burst: int = 0
var _queue: Array[Array] = []             # bodies of the bursts not yet built: [actor id, spot, first of burst, elite, burst, made, last]
var warmup: AmbushWarmup
var _backlog_fodder: int = 0
var _backlog_elites: int = 0
var _fog_on: bool = false
var _fade_saved_s: float = -1.0
var _weather_before: Enums.Weather = Enums.Weather.CLEAR
var _subtitle_layer: CanvasLayer
var _subtitle: Label
var _subtitle_left_s: float = 0.0


## A wave under `arena` against `p`. `scale_tell`: 1 = the tuned length; a bot passes a small number.
static func start(p_arena: Node3D, p_player: Player, scale_tell: float = 1.0, type_id: StringName = TYPE_STRUCK, setup: Callable = Callable()) -> WaveDirector:
	for old: Node in p_arena.get_tree().get_nodes_in_group(GROUP):
		(old as WaveDirector).dismiss()
	var d: WaveDirector = WaveDirector.new()
	d.name = "WaveDirector"
	d.tell_scale = scale_tell
	d.type_id = type_id
	p_arena.add_child(d)
	if setup.is_valid():
		setup.call(d)
	d.begin(p_arena, p_player)
	return d


## P3-Z4: out of the tree at once, then freed. queue_free alone left it ticking until the end of the frame, over a mist that the next
## wave had already freed (a crash); and its _exit_tree put the weather back over the next wave's fog.
func dismiss() -> void:
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	_drop_ahead()
	set_weather_fog(false)
	if _dissolving:
		for a: CombatActor in actors:            # who was still walking off goes with the wave
			if is_instance_valid(a) and a.is_alive():
				a.queue_free()
		if mist != null and is_instance_valid(mist):
			mist.queue_free()
	if tell != null:
		tell.cleanup()
	controller.finish()
	if phase != Phase.DONE and mist != null and is_instance_valid(mist):
		mist.queue_free()                  # freed before it was over (Clear the yard): the mist goes with it
	if darkness != null and is_instance_valid(darkness):
		darkness.queue_free()
	if is_instance_valid(_subtitle_layer):
		_subtitle_layer.queue_free()


## Plans the wave from the random stream (counts, bursts, gates) and starts the tell. With `spread_begin` only the counts are drawn here and
## the rest follows a piece a tick (`_plan_next`); the wave is in its tell from the first moment either way.
func begin(p_arena: Node3D, p_player: Player) -> void:
	arena = p_arena
	player = p_player
	tuning = AmbushTuning.load_default()
	ground.bind(self)
	_planned_at = player.global_position
	type = type_override if type_override != null else tuning.type_def(type_id)
	_rng = Rng.stream(&"ambush")
	elites_planned = _rng.randi_range(_i(type.elite_min, tuning.elite_min), _i(type.elite_max, tuning.elite_max))
	bursts_planned = _rng.randi_range(_i(type.bursts_min, tuning.bursts_min), _i(type.bursts_max, tuning.bursts_max))
	_plan_bursts()
	if spread_begin:
		phase = Phase.TELL
		_plan_step = 1
		return
	_gates = _pick_gates(bursts_planned)
	_spawn_gates = _pick_ring_gates(_gates)
	phase = Phase.TELL
	_make_warmup()
	_make_stages()


## True while a spread beginning is still under way: no gates, mist or tell yet.
func is_planning() -> bool:
	return _plan_step > 0


## One piece of a spread beginning, in the order `begin` does them.
func _plan_next() -> void:
	if _plan_pause > 0:
		_plan_pause -= 1
		return
	match _plan_step:
		1:
			if not ground.ready():
				return
			if _search_i == 0:
				_planned_at = player.global_position      # he may have walked on while the ground was read
			if _search(SPREAD_BUDGET_USEC):
				_gates = _choose_gates(bursts_planned, _take_search())
				_ring = RingSearch.new()
				_ring.far_gates = _gates
				_plan_step = 2
		2:
			if _ring_search(_ring, SPREAD_BUDGET_USEC):
				_spawn_gates = _ring.out
				_ring = null
				_plan_step = 3
				if not ground.makes_do() and _spawn_gates.all(func(g: Vector3) -> bool: return g == Vector3.INF):
					if _plan_tries < PLAN_TRIES:    # chunks just streamed in: their mesh joins the map a little later
						_plan_tries += 1
						_plan_pause = PLAN_PAUSE_TICKS
						_plan_step = 1
					else:
						dissolve(&"no_ground")      # nothing shown yet: the caller tries again later
		3:
			_make_warmup()
			_plan_step = 4
		4:
			var wanted: int = type.tell_visuals * (2 if type.tell == AmbushType.Tell.TORCHES else 1)
			if wanted <= 0 or _marks_from_gates(wanted).size() >= wanted:
				_plan_step = 5
			elif _search(SPREAD_BUDGET_USEC):
				_mark_cands = _take_search()
				_marks_ahead = true
				_plan_step = 5
		5:
			_make_tell()
			_plan_step = 6
		6:
			if _opens_with_tell():
				_begin_tell()                    # its figures and props, ahead of the first stage
				_marks_ahead = false
			_plan_step = 7
		7:
			if _opens_with_tell():
				set_weather_fog(true)
			_plan_step = 8
		8:
			_plan_step = 0
			_run_stages()


func _opens_with_tell() -> bool:
	return type.pre_stages.is_empty() or type.pre_stages[0].kind == AmbushStage.TELL


func _make_warmup() -> void:
	reveal_owed = AmbushReveal.due_actor(self)
	var extra: Array[String] = []
	if reveal_owed != &"" or type.pre_stages.any(func(s: AmbushStage) -> bool: return s.kind == AmbushStage.REVEAL):
		extra.append(AmbushReveal.RIM_SHADER)
	warmup = AmbushWarmup.make(self, [type.fodder_actor, type.elite_actor], extra)


func _make_stages() -> void:
	_make_tell()
	_run_stages()


func _make_tell() -> void:
	mist = AmbushMist.make(arena, player, tuning)
	mist.color = type.mist_color
	mist.density_scale = _f(type.mist_density, tuning.mist_density) / maxf(tuning.mist_density, 0.001)
	mist.emission_scale = _f(type.mist_emission, tuning.mist_emission) / maxf(tuning.mist_emission, 0.001)
	tell = AmbushTell.create(type.tell)
	controller = WaveController.create(type.controller)
	controller.begin(self)


func _run_stages() -> void:
	_register_builtin_stages()
	pre_runner = AmbushStageRunner.new(_handlers)
	post_runner = AmbushStageRunner.new(_handlers)
	var list: Array[AmbushStage] = _stage_list(type.pre_stages, AmbushStage.TELL)
	var lengths: Array[float] = _durations(list, tell_scale)
	if tell_length_s >= 0.0:
		_stretch(list, lengths, tell_length_s)
	pre_runner.start(list, lengths)
	tell_started.emit()


func _i(own: int, base: int) -> int:
	return own if own >= 0 else base


func _f(own: float, base: float) -> float:
	return own if own >= 0.0 else base


func rng() -> RandomNumberGenerator:
	return _rng


func alive_cap() -> int:
	return _i(type.alive_max, tuning.alive_max)


## Spots for the visual twins of the tell, far from the player and in the dark: the gates first, then more spots of the same kind,
## each at least `tell_visual_gap_m` from the others (a yard with few good places gives fewer spots rather than the same one twice).
func mark_spots(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = _far_marks(count)
	if ground.makes_do() or type.tell_mark_min_m > 0.0:
		return out
	for i: int in range(out.size()):
		out[i] = _nearer(out, i)
	return out


## On real ground a dark shape 30 m off is lost in the night: the mark `i` comes in along its bearing to where it can be made out, on open
## ground in the player's sight and apart from the others. It stays where it is when there is no such place.
func _nearer(marks: Array[Vector3], i: int) -> Vector3:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var centre: Vector3 = player.global_position
	var flat: Vector3 = Vector3(marks[i].x - centre.x, 0.0, marks[i].z - centre.z)
	if flat.length() <= tuning.mark_seen_max_m:
		return marks[i]
	for k: int in range(MARK_TURNS.size()):
		var way: Vector3 = flat.normalized().rotated(Vector3.UP, deg_to_rad(MARK_TURNS[k]))
		var reach: float = lerpf(tuning.mark_seen_min_m, tuning.mark_seen_max_m, fposmod(float(i + k) * 0.618034, 1.0))
		var at: Vector3 = ground.ground_at(space, centre + way * reach)
		if at == Vector3.INF or _lit(at) or (type.rises and not ground.clear_round(space, at, tuning.rise_clearance_m)):
			continue
		var others: Array[Vector3] = marks.duplicate()
		others.remove_at(i)
		if not _apart(others, at, maxf(type.tell_visual_gap_m, 0.5)):
			continue
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(player.camera.global_position, at + Vector3.UP * 0.8, Layers.WORLD)
		if space.intersect_ray(q).is_empty():
			return at
	return marks[i]


func _far_marks(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if count <= 0:
		return out
	var gap: float = maxf(type.tell_visual_gap_m, 0.5)
	var mark_min: float = _f(type.tell_mark_min_m, tuning.mark_min_m)
	out = _marks_from_gates(count)
	if out.size() >= count:
		return out
	var centre: Vector3 = player.global_position
	var cands: Array[Vector3] = _mark_cands
	if not _marks_ahead:
		_search(0)
		cands = _take_search()
	var far_enough: Array[Vector3] = []
	for c: Vector3 in cands:
		if c.distance_to(centre) >= mark_min:
			far_enough.append(c)
	cands = far_enough
	cands.sort_custom(func(l: Vector3, r: Vector3) -> bool: return l.distance_to(centre) > r.distance_to(centre))
	for c: Vector3 in cands:
		if out.size() >= count:
			break
		if _apart(out, c, gap):
			out.append(c)
	# P3-L: a type that wants its marks far (Red Eyes: 20 to 40 m, game-design.md 8.8) in a yard smaller than that: the rest stand beyond the
	# walls, high, looming out of the dark over the wall tops.
	if type.tell_mark_min_m > 0.0 and out.size() < count:
		var k: int = 0
		while out.size() < count and k < GATE_TRIES:
			var ang: float = TAU * fposmod(float(k) * 0.618034 + _rng.randf() * 0.05, 1.0)
			var far_m: float = _rng.randf_range(maxf(type.tell_mark_min_m + 2.0, 22.0), 36.0)
			var p: Vector3 = ground.looming(centre + Vector3(sin(ang), 0.0, cos(ang)) * far_m, centre, tuning.far_mark_rise_m)
			k += 1
			if _apart(out, p, gap):
				out.append(p)
	if out.is_empty() and not ground.makes_do() and not _gates.is_empty():
		out.append(_gates[0])                     # a tell must have a mark to stand at
	return out


## The gates that serve as marks, up to `count`.
func _marks_from_gates(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var gap: float = maxf(type.tell_visual_gap_m, 0.5)
	var mark_min: float = _f(type.tell_mark_min_m, tuning.mark_min_m)
	for g: Vector3 in _gates:
		if out.size() >= count:
			break
		if _apart(out, g, gap * 0.5) and Vector2(g.x - player.global_position.x, g.z - player.global_position.z).length() >= mark_min:
			out.append(g)
	return out


## Candidates far round the player (for the gates and for the tell's marks), into `_search_cands`. With a `budget_usec` it stops after that
## long and goes on at the next call; false = not finished.
func _search(budget_usec: int) -> bool:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var centre: Vector3 = player.global_position
	var began: int = Time.get_ticks_usec()
	while _search_i < GATE_TRIES and _search_cands.size() < ground.enough_spots():
		if budget_usec > 0 and Time.get_ticks_usec() - began >= budget_usec:
			return false
		_search_i += 1
		var at: Vector3 = ground.ground_at(space, ground.far_point(_rng.randf(), centre, _rng))
		if at == Vector3.INF or _lit(at) or not _open_to(space, at, centre):
			continue
		if type.rises and not ground.clear_round(space, at, tuning.rise_clearance_m):
			continue
		_search_cands.append(at)
	return true


func _take_search() -> Array[Vector3]:
	var out: Array[Vector3] = _search_cands
	_search_cands = []
	_search_i = 0
	return out


func _apart(spots: Array[Vector3], p: Vector3, gap_m: float) -> bool:
	for o: Vector3 in spots:
		if o.distance_to(p) < gap_m:
			return false
	return true


## One sound of the tell: the cue at `at`, `extra_db` louder, with the attenuation unit set to `unit_m` (0 = the pool's own) so that it carries.
func play_tell(cue_id: StringName, at: Vector3, extra_db: float = 0.0, unit_m: float = 0.0) -> AudioStreamPlayer3D:
	sound_log.append(cue_id)
	if cue_id == type.tell_cue:
		moans_played += 1
	if Audio.music != null and Audio.music.covers_cue(cue_id):
		return null                        # the music sings it; subtitle and lights stay
	var cue: AudioCue = Content.get_def(AudioRules.cue_id(cue_id)) as AudioCue
	if cue == null or Audio.pool == null:
		return null
	var p: AudioStreamPlayer3D = Audio.pool.play(cue, at, null, extra_db)
	if p != null:
		if unit_m > 0.0:
			p.unit_size = unit_m
		p.pitch_scale *= tuning.tell_moan_pitch
	return p


func is_done() -> bool:
	return phase == Phase.DONE


## Alive and not yet run off: what a wave still has to beat. Brigands that broke and ran count as beaten.
func unresolved_count() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and not a.is_routed():
			n += 1
	return n


func alive_count() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive():
			n += 1
	return n


func fodder_alive() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and a.is_fodder():
			n += 1
	return n


## The burst gates (where the bursts will come in), for tests and captures.
func gates() -> Array[Vector3]:
	return _gates


## P3-L: where the bursts stand when they come out of the mist (a ring round the player, on the bearing of each gate).
func spawn_gates() -> Array[Vector3]:
	return _spawn_gates


## Two bursts of 6 to 8 close together, then the stragglers; the elite comes in the second burst, so that the horde is read before its captain.
func _plan_bursts() -> void:
	_burst_fodder.clear()
	_burst_elites.clear()
	_burst_at_s.clear()
	var at: float = 0.0
	var total: int = 0
	for i: int in range(bursts_planned):
		var n: int
		if i < bursts_planned - 1 or bursts_planned < 2:
			n = _rng.randi_range(_i(type.burst_fodder_min, tuning.burst_fodder_min), _i(type.burst_fodder_max, tuning.burst_fodder_max))
		else:
			n = _rng.randi_range(_i(type.straggler_min, tuning.straggler_min), _i(type.straggler_max, tuning.straggler_max))
		if i == 1:
			at += _rng.randf_range(_f(type.burst_gap_min_s, tuning.burst_gap_min_s), _f(type.burst_gap_max_s, tuning.burst_gap_max_s))
		elif i >= 2:
			at += _f(type.straggler_delay_s, tuning.straggler_delay_s)
		if size_scale != 1.0:
			n = maxi(roundi(float(n) * size_scale), 1)
		_burst_fodder.append(n)
		_burst_elites.append(0)
		_burst_at_s.append(at)
		total += n
	fodder_planned = total
	for e: int in range(elites_planned):
		_burst_elites[mini(type.elite_burst, bursts_planned - 1)] += 1


func _physics_process(delta: float) -> void:
	time_s += delta
	_tick_subtitle(delta)
	if _plan_step > 0:
		_plan_next()
		return
	if _reveal_veil and player.wounds != null and player.wounds.dead:
		_abandon_reveal()
	_tick_ahead()
	if post_runner != null and not post_runner.finished:
		post_runner.tick(delta)
	match phase:
		Phase.TELL:
			if not Rites.is_hushed():         # a rite is under way: the tell waits (game-design.md 9.3)
				_tick_stages(delta)
		Phase.BURSTS:
			fight_time_s += delta
			_tick_bursts(delta)
			if phase != Phase.BURSTS and phase != Phase.FIGHT:
				return
			controller.tick(delta)
			_sample()
			_rescue_stranded(delta)    # P3-J: bodies shut in the nook also count while a backlog waits for room (alive_max), or the wave never ends
		Phase.FIGHT:
			fight_time_s += delta
			controller.tick(delta)
			_sample()
			_rescue_stranded(delta)
			if alive_count() == 0:
				_finish()
			elif unresolved_count() == 0:
				_routed_wait_s += delta
				if _routed_wait_s >= ROUTED_WAIT_S:
					_finish()
			else:
				_routed_wait_s = 0.0
	if _dissolving:
		_tick_dissolve(delta)
	if phase == Phase.DONE and is_in_group(GROUP) and (_dissolving or not ground.gates_stand()) and is_over():
		remove_from_group(GROUP)               # nothing is left of it: no music, no talk or burial waits on it any more


## A body that has had a wall between it and the player for `stranded_s` without getting `stranded_progress_m` nearer (the yard's nook has a
## gap too narrow to walk through) comes in again from a gate that is open to the player: a wave must be finishable.
func _rescue_stranded(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var every: int = ground.stranded_every_ticks()
	_tick_rescue()
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive() or a.is_routed():
			continue
		var id: int = a.get_instance_id()
		if every > 1 and posmod(Engine.get_physics_frames() + id, every) != 0:
			continue                             # a way over real ground is a path search: a few bodies a tick
		var d: float = a.global_position.distance_to(player.global_position)
		if _open_to(space, a.global_position, player.global_position):
			_stranded.erase(id)
			_stranded_from.erase(id)
			continue
		if not _stranded.has(id):
			_stranded[id] = 0.0
			_stranded_from[id] = d
		_stranded[id] += delta * float(every)
		if _stranded[id] < tuning.stranded_s:
			continue
		if d > _stranded_from[id] - tuning.stranded_progress_m and ground.unseen(space, a.global_position):
			if ground.gates_stand():
				_bring_round(a, _pick_ring_gates(_pick_gates(1), true)[0])
			elif _rescue_job == null:                  # on real ground the search takes several ticks; others wait their turn
				_rescue_job = RescueJob.new()
				_rescue_job.actor = a
		_stranded[id] = 0.0
		_stranded_from[id] = d


func _bring_round(a: CombatActor, gate: Vector3) -> void:
	if gate == Vector3.INF:
		return
	a.global_position = gate
	a.velocity = Vector3.ZERO
	stranded_moved += 1


func _tick_rescue() -> void:
	var j: RescueJob = _rescue_job
	if j == null or _burst_job != null:         # one search a tick
		return
	if not is_instance_valid(j.actor) or not j.actor.is_alive() or j.actor.is_routed():
		_rescue_job = null
		_take_search()
		return
	if j.ring == null:
		if _search(SPREAD_BUDGET_USEC):
			j.ring = RingSearch.new()
			j.ring.far_gates = _choose_gates(1, _take_search())
			j.ring.may_grave = false
		return
	if _ring_search(j.ring, SPREAD_BUDGET_USEC):
		if ground.unseen(arena.get_world_3d().direct_space_state, j.actor.global_position):
			_bring_round(j.actor, j.ring.out[0])
		_rescue_job = null


func _tick_stages(delta: float) -> void:
	if _interlude():
		tell.tick(delta, _reveal_tell_progress)       # its sounds go on
		reveal_runner.tick(delta)
		return
	if not pre_runner.tick(delta) and not _interlude():
		_begin_bursts()


## Bodies of begun bursts that are not yet built.
func queued_bodies() -> int:
	return _queue.size()


## Bursts that have begun (the music brings its drums with the second).
func bursts_in() -> int:
	return _next_burst


## LOOK-8: true while the tell waits for the reveal.
func _interlude() -> bool:
	return reveal_runner != null and not reveal_runner.finished


## The mist is about to close: if there is a spot for the figure, the darkness closes in and the figure is shown first (the spot is looked for
## again when the shaft is due: the player moves meanwhile). No spot: the tell goes on as ever, and the type stays unmet.
func _try_reveal(tell_progress: float) -> void:
	_reveal_actor = reveal_owed
	reveal_owed = &""                                 # asked once a wave
	if AmbushReveal.find_spot(self) == Vector3.INF:
		return
	_reveal_tell_progress = tell_progress
	_reveal_veil = true
	reveal_runner = AmbushStageRunner.new(_handlers)
	var list: Array[AmbushStage] = [AmbushStage.make(AmbushStage.DARKNESS_IN, tuning.reveal_darkness_in_s), AmbushStage.make(AmbushStage.REVEAL)]
	reveal_runner.start(list, _durations(list, tell_scale))


## After the reveal the veil lifts over what is left of the tell, as the thick mist closes, and is gone when the tell ends.
func _lift_reveal_veil(tell_progress: float) -> void:
	var left: float = 1.0 - _reveal_tell_progress
	var k: float = clampf((tell_progress - _reveal_tell_progress) / left, 0.0, 1.0) if left > 0.0 else 1.0
	if k >= 1.0 or tell_progress >= 1.0:
		_drop_reveal_veil()
		return
	_set_reveal_veil(1.0 - k)


## The tell's visible balls go out as the dark comes down, and come back as it lifts.
func _set_reveal_veil(amount: float) -> void:
	if darkness != null and is_instance_valid(darkness):
		darkness.set_amount(amount)
	if tell != null:
		tell.set_shown(1.0 - amount)


func _drop_reveal_veil() -> void:
	if not _reveal_veil:
		return
	_set_reveal_veil(0.0)
	_reveal_veil = false
	if darkness != null and is_instance_valid(darkness):
		darkness.queue_free()
	darkness = null


## The player is dead: no shaft, no veil.
func _abandon_reveal() -> void:
	if reveal != null and is_instance_valid(reveal):
		reveal.queue_free()
	reveal = null
	reveal_runner = null
	_drop_reveal_veil()
	_drop_ahead()


# LOOK-11: building the figure is most of what its appearance cost (a frame of 40 to 52 ms), so it is done in the dark before, a part every
# few ticks: the scene, the parts of the body, the rim overlay. If the shaft comes sooner than that, the rest is built there and then.
func _plan_ahead(actor_id: StringName) -> void:
	_drop_ahead()
	_ahead_id = actor_id
	_ahead_ticks = BUILD_AFTER_TICKS


func _tick_ahead() -> void:
	if _ahead_ticks <= 0:
		return
	_ahead_ticks -= 1
	if _ahead_ticks > 0:
		return
	if _ahead == null:
		_ahead = EnemySpawner.prepare(arena, _ahead_id)
		if _ahead != null:
			_ahead.global_position = player.global_position + Vector3.DOWN * BUILD_DEPTH_M
			_ahead_ticks = BUILD_STEP_TICKS
	elif not is_instance_valid(_ahead):
		return
	elif _ahead_step < CombatActor.BUILD_STEPS:
		_ahead.build_step()
		_ahead_step += 1
		_ahead_ticks = BUILD_STEP_TICKS
	else:
		_ahead_rim = AmbushReveal.rim_material(tuning)
		AmbushReveal.overlay_rim(_ahead, _ahead_rim)


## No shaft after all: the figure built ahead goes, and nothing shows that it was.
func _drop_ahead() -> void:
	if is_instance_valid(_ahead):
		_ahead.queue_free()
	_ahead = null
	_ahead_rim = null
	_ahead_ticks = 0
	_ahead_step = 0


func _begin_bursts() -> void:
	_drop_ahead()
	_drop_reveal_veil()
	if mist != null and is_instance_valid(mist):
		mist.set_strength(1.0)
	if tell != null:
		tell.finish()
	phase = Phase.BURSTS
	_next_burst = 0
	fight_time_s = 0.0


# --- stages (P3-B) -------------------------------------------------------------------------------------------------------

## Plugs a stage kind in (see the header). Replaces a handler of the same kind.
func register_stage(kind: StringName, enter: Callable, tick: Callable = Callable(), exit: Callable = Callable()) -> void:
	var h: AmbushStageRunner.Handler = AmbushStageRunner.Handler.new()
	h.enter = enter
	h.tick = tick
	h.exit = exit
	_handlers[kind] = h


func _register_builtin_stages() -> void:
	_register_default(AmbushStage.TELL, _tell_enter, _tell_tick)
	_register_default(AmbushStage.DARKNESS_IN, _darkness_in_enter, _darkness_in_tick)
	_register_default(AmbushStage.EYES, _eyes_enter, _eyes_tick)
	_register_default(AmbushStage.MIST_IN, _mist_in_enter, _mist_in_tick)
	_register_default(AmbushStage.MIST_OUT, _mist_out_enter)
	_register_default(AmbushStage.DARKNESS_OUT, _darkness_out_enter, _darkness_out_tick, _darkness_out_exit)
	_register_default(AmbushStage.REVEAL, _reveal_enter, _reveal_tick, _reveal_exit)


## A built-in handler unless a setup callable already registered one for the kind.
func _register_default(kind: StringName, enter: Callable, tick: Callable = Callable(), exit: Callable = Callable()) -> void:
	if not _handlers.has(kind):
		register_stage(kind, enter, tick, exit)


## The type's own stages, or one stage of `default_kind`.
func _stage_list(own: Array[AmbushStage], default_kind: StringName) -> Array[AmbushStage]:
	if not own.is_empty():
		return own
	var out: Array[AmbushStage] = [AmbushStage.make(default_kind)]
	return out


## Real lengths of `list`, in seconds: the stage's own, else the default of its kind; `scale` is the bot's fraction.
func _durations(list: Array[AmbushStage], scale: float) -> Array[float]:
	var out: Array[float] = []
	for st: AmbushStage in list:
		var d: float = st.duration_s
		if d < 0.0:
			match st.kind:
				AmbushStage.TELL:
					d = _f(type.tell_s, tuning.tell_s)
				AmbushStage.DARKNESS_IN:
					d = tuning.darkness_in_s
				AmbushStage.MIST_IN:
					d = tuning.mist_in_s
				AmbushStage.MIST_OUT:
					d = tuning.mist_out_s
				AmbushStage.DARKNESS_OUT:
					d = tuning.darkness_out_s
				AmbushStage.REVEAL:
					d = tuning.reveal_fade_in_s + tuning.reveal_hold_max_s + tuning.reveal_fade_out_s      # the hold is drawn when it starts
				_:
					d = tuning.tell_s
		out.append(maxf(d * scale, 0.01))
	return out


func _stage_entered(st: AmbushStage, post: bool) -> void:
	stage_log.append({"kind": st.kind, "at_s": time_s, "post": post})
	if st.subtitle != &"":
		say(st.subtitle)
	stage_started.emit(st.kind)


func _begin_tell() -> void:
	if _tell_begun:
		return
	_tell_begun = true
	tell.begin(self, type)


# The classic tell: moans or horns or the bell, the mist closing in over its last `mist_in_s`.
func _tell_enter(st: AmbushStage) -> void:
	_stage_entered(st, false)
	_begin_tell()
	set_weather_fog(true)
	if st.subtitle == &"":
		say(type.subtitle_open)
	_subtitle_two_done = false


func _tell_tick(_st: AmbushStage, delta: float, progress: float) -> void:
	tell.tick(delta, progress)
	var total: float = pre_runner.durations_s[pre_runner.index]
	var mist_share: float = clampf(tuning.mist_in_s * tell_scale / total, 0.05, 1.0)
	if reveal_owed != &"" and progress >= 1.0 - mist_share:
		_try_reveal(progress)
	mist.set_strength(0.0 if _interlude() else clampf((progress - (1.0 - mist_share)) / mist_share, 0.0, 1.0))
	if _reveal_veil and not _interlude():
		_lift_reveal_veil(progress)
	if progress > 0.6 and not _subtitle_two_done:
		_subtitle_two_done = true
		say(type.subtitle_close)


func _darkness_in_enter(st: AmbushStage) -> void:
	_stage_entered(st, false)
	if darkness == null or not is_instance_valid(darkness):
		darkness = AmbushDarkness.make(player, tuning)
	if _interlude():
		_plan_ahead(_reveal_actor)
	elif pre_runner.stages.any(func(s: AmbushStage) -> bool: return s.kind == AmbushStage.REVEAL) and not _burst_fodder.is_empty() and _burst_fodder[0] > 0:
		_plan_ahead(type.fodder_actor)


func _darkness_in_tick(_st: AmbushStage, _delta: float, progress: float) -> void:
	if _reveal_veil:
		_set_reveal_veil(progress)
	elif darkness != null and is_instance_valid(darkness):
		darkness.set_amount(progress)


func _eyes_enter(st: AmbushStage) -> void:
	_stage_entered(st, false)
	_begin_tell()


func _eyes_tick(_st: AmbushStage, delta: float, progress: float) -> void:
	tell.tick(delta, progress)


func _mist_in_enter(st: AmbushStage) -> void:
	_stage_entered(st, false)
	_begin_tell()                           # a list without a tell or eyes stage before it (the reveal trial) has not begun it yet
	set_weather_fog(true)


func _mist_in_tick(_st: AmbushStage, delta: float, progress: float) -> void:
	mist.set_strength(progress)
	tell.tick(delta, 1.0)


func _mist_out_enter(st: AmbushStage) -> void:
	_stage_entered(st, true)
	if mist != null and is_instance_valid(mist):
		mist.thin_out(post_runner.durations_s[post_runner.index])
	set_weather_fog(false)


func _darkness_out_enter(st: AmbushStage) -> void:
	_stage_entered(st, true)
	_darkness_from = darkness.amount if darkness != null and is_instance_valid(darkness) else 0.0


func _darkness_out_tick(_st: AmbushStage, _delta: float, progress: float) -> void:
	if darkness != null and is_instance_valid(darkness):
		darkness.set_amount(_darkness_from * (1.0 - progress))


func _darkness_out_exit(_st: AmbushStage) -> void:
	if darkness != null and is_instance_valid(darkness):
		darkness.queue_free()
	darkness = null


# LOOK-8, "The reveal": one body of the wave is brought in early and shown in a shaft of moonlight (AmbushReveal). It runs inside the tell
# (`_try_reveal`) or as a stage of a type that lists it (the trial). No good spot, or nobody to show: the stage is skipped. It ends early when
# the figure is struck or the player comes near; what comes next follows.
func _reveal_enter(st: AmbushStage) -> void:
	_stage_entered(st, false)
	var runner: AmbushStageRunner = reveal_runner if _interlude() else pre_runner
	var spot: Vector3 = Vector3.INF
	if runner == pre_runner:
		_reveal_actor = type.fodder_actor
	if runner == reveal_runner or (not _burst_fodder.is_empty() and _burst_fodder[0] > 0):
		if not ground.gates_stand():               # on real ground the search takes several ticks (_reveal_tick), the dark already down
			_reveal_search = AmbushReveal.SpotSearch.new()
			runner.durations_s[runner.index] = REVEAL_SEARCH_MAX_S
			return
		spot = AmbushReveal.find_spot(self)
	_reveal_show(st, runner, spot)


## The figure at `spot` and its shaft; no spot, no stage.
func _reveal_show(st: AmbushStage, runner: AmbushStageRunner, spot: Vector3) -> void:
	var figure: CombatActor = null
	if spot != Vector3.INF:
		figure = _spawn(_reveal_actor, spot, false, true)
	if figure == null:
		_drop_ahead()
		runner.end_current()
		return
	_count_early(figure)
	var hold_s: float = Rng.stream(AmbushReveal.RNG_STREAM).randf_range(tuning.reveal_hold_min_s, tuning.reveal_hold_max_s)
	if st.duration_s >= 0.0:
		hold_s = maxf(st.duration_s - tuning.reveal_fade_in_s - tuning.reveal_fade_out_s, 0.0)
	reveal = AmbushReveal.make(self, figure, hold_s, _ahead_rim if figure == _ahead else null)
	if figure == _ahead:
		_ahead = null               # it is in the world now: not to be dropped
	_drop_ahead()
	runner.durations_s[runner.index] = maxf(reveal.total_s() * tell_scale, 0.01)


## The figure is one of the planned number, never an extra: a leader comes out of the burst he was to come in.
func _count_early(figure: CombatActor) -> void:
	_early.append(figure)
	if _reveal_actor != type.fodder_actor:
		_burst_elites[mini(type.elite_burst, bursts_planned - 1)] -= 1
		spawned_elites += 1
	else:
		_burst_fodder[0] -= 1
		spawned_fodder += 1


func _reveal_tick(st: AmbushStage, _delta: float, progress: float) -> void:
	if _reveal_search != null:
		if AmbushReveal.search(self, _reveal_search, SPREAD_BUDGET_USEC):
			var found: Vector3 = _reveal_search.spot
			_reveal_search = null
			var runner: AmbushStageRunner = reveal_runner if _interlude() else pre_runner
			runner.elapsed_s = 0.0                    # the shaft's time starts now
			_reveal_show(st, runner, found)
		return
	if reveal == null or not is_instance_valid(reveal):
		return
	if reveal.interrupted():
		(reveal_runner if _interlude() else pre_runner).end_current()
		return
	reveal.set_time(progress * reveal.total_s())


## It has played: the type (and the leader, when it was he) is met.
func _reveal_exit(_st: AmbushStage) -> void:
	_reveal_search = null
	if reveal != null and is_instance_valid(reveal):
		AmbushReveal.mark_seen(type.id)
		if _reveal_actor != type.fodder_actor:
			AmbushReveal.mark_seen(_reveal_actor)
		reveal.dismiss()
	reveal = null


## Real length of everything before the first burst, in seconds.
func tell_total_s() -> float:
	var t: float = 0.0
	if pre_runner == null:
		return maxf(tell_length_s, 0.0)
	for d: float in pre_runner.durations_s:
		t += d
	if reveal_runner != null:
		for d: float in reveal_runner.durations_s:
			t += d
	return t


## True while the staging of this wave still has a stage to run (before the fight or after it).
func is_staging() -> bool:
	return (not _dissolving and (pre_runner == null or not pre_runner.finished or _interlude())) or (post_runner != null and not post_runner.finished)


func _tick_bursts(delta: float) -> void:
	_spawn_next()
	if _gate_wait_s > 0.0:
		_gate_wait_s -= delta
		return
	if _burst_job != null:
		_tick_burst_job()
		return
	while _next_burst < bursts_planned and fight_time_s >= _burst_at_s[_next_burst]:
		if not ground.gates_stand():
			_start_burst_job(_next_burst, true)
			return
		_spawn_burst(_next_burst)
		_next_burst += 1
	if _next_burst >= bursts_planned:
		if not _queue.is_empty():
			pass
		elif _backlog_fodder > 0 or _backlog_elites > 0:
			_spawn_backlog()
		else:
			phase = Phase.FIGHT


func _wait_for_ground() -> void:
	_gate_wait_s = GATE_RETRY_S
	_no_ground_s += GATE_RETRY_S
	if _no_ground_s >= NO_GROUND_S:
		dissolve(&"no_ground")


## The search for the gate of burst `index` when the gates do not stand (the valley): the ring gate is chosen anew as the burst comes, from
## where the player is now, on the bearing its far gate had (or toward `origin`).
func _burst_ring(index: int) -> RingSearch:
	var far: Vector3 = _gates[mini(index, _gates.size() - 1)]
	var centre: Vector3 = player.global_position
	var moved: Vector3 = far + centre - _planned_at
	if origin != Vector3.INF:
		var to: Vector3 = Vector3(origin.x - centre.x, 0.0, origin.z - centre.z)
		moved = centre + to.normalized() * Vector2(far.x - _planned_at.x, far.z - _planned_at.z).length()
	var r: RingSearch = RingSearch.new()
	r.far_gates = [moved] as Array[Vector3]
	r.may_grave = index == 0
	return r


## A burst on real ground: its gate and spots are searched over as many ticks as they take, then it is queued (M3-27: a whole burst's
## path searches in one tick froze the game for 30 to 76 ms).
func _start_burst_job(index: int, planned: bool) -> void:
	_burst_job = BurstJob.new()
	_burst_job.index = index
	_burst_job.planned = planned
	_burst_job.ring = _burst_ring(index)


func _tick_burst_job() -> void:
	var j: BurstJob = _burst_job
	if j.ring != null:
		if not _ring_search(j.ring, SPREAD_BUDGET_USEC):
			return
		var gate: Vector3 = j.ring.out[0]
		if gate == Vector3.INF:
			_burst_job = null
			_wait_for_ground()
			return
		_no_ground_s = 0.0
		if j.index < _spawn_gates.size():
			_spawn_gates[j.index] = gate
		j.ring = null
		var n: Vector2i = _burst_size(j.index, j.planned)
		j.elites = n.x
		j.fodder = n.y
		j.cluster = ClusterSearch.new()
		j.cluster.gate = gate
		j.cluster.count = n.x + n.y
		return
	if not _cluster_search(j.cluster, SPREAD_BUDGET_USEC):
		return
	_burst_job = null
	if j.planned:
		_next_burst += 1
	_queue_burst(j.index, j.planned, j.elites, j.fodder, j.cluster.out)


## Elites (x) and fodder (y) that burst `index` brings now; what the cap of `alive_max` does not allow waits for the next free places.
func _burst_size(index: int, planned: bool) -> Vector2i:
	var want_f: int = (_burst_fodder[index] if planned else 0) + _backlog_fodder
	var want_e: int = (_burst_elites[index] if planned else 0) + _backlog_elites
	var room: int = alive_cap() - alive_count() - _queue.size()
	var n_e: int = mini(want_e, maxi(room, 0))
	var n_f: int = mini(want_f, maxi(room - n_e, 0))
	_backlog_fodder = want_f - n_f
	_backlog_elites = want_e - n_e
	return Vector2i(n_e, n_f)


## A burst where the gates stand (the yard), all in one tick.
func _spawn_burst(index: int, planned: bool = true) -> void:
	var gate: Vector3 = _spawn_gates[index] if index < _spawn_gates.size() else _spawn_gates[_spawn_gates.size() - 1]
	var n: Vector2i = _burst_size(index, planned)
	_queue_burst(index, planned, n.x, n.y, _cluster(gate, n.x + n.y))


func _queue_burst(index: int, planned: bool, n_e: int, n_f: int, spots: Array[Vector3]) -> void:
	if type.rises and not spots.is_empty():
		play_tell(&"ambush_dig", spots[0], tuning.rise_announce_db, 8.0)      # the spades are heard before the earth breaks
	var made: Array[CombatActor] = []
	if index == 0 and planned:
		for a: CombatActor in _early:
			if is_instance_valid(a):
				made.append(a)
	for i: int in range(n_e + n_f):
		_queue.append([type.elite_actor if i < n_e else type.fodder_actor, spots[i], i == 0, i < n_e, index, made, i == n_e + n_f - 1])
	if n_e + n_f == 0:
		if not made.is_empty():
			_mark_come()
		burst_spawned.emit(index, made)
	elif _queue.size() == n_e + n_f:
		_spawn_next()                                          # the first of them this tick


func _mark_come() -> void:
	if not has_come:
		has_come = true
		came.emit()


## P3-Z3: one body of the queued bursts a tick (a body takes some 20 ms to build: a whole burst in one frame froze the game).
func _spawn_next() -> void:
	if _queue.is_empty() or is_queued_for_deletion():          # "Clear the yard" has freed it: nothing more is built
		return
	var keep_away: bool = false
	if not ground.gates_stand() and not type.rises:        # the player may have turned since the spot was chosen
		var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
		var spot: Vector3 = _queue[0][1]
		if not ground.unseen(space, spot):
			var other: Vector3 = _unseen_spot(space, spot)
			if other != Vector3.INF:
				_queue[0][1] = other
			else:
				_view_wait_s += get_physics_process_delta_time()
				if _view_wait_s < VIEW_WAIT_S:
					return
				keep_away = true
	_view_wait_s = 0.0
	var e: Array = _queue.pop_front()
	var id: StringName = e[0]
	var where: Vector3 = e[1]
	var first: bool = e[2]
	var made: Array[CombatActor] = e[5]
	var a: CombatActor = null
	if keep_away:                                           # the wave must end: one fewer
		if e[3]:
			elites_planned -= 1
		else:
			fodder_planned -= 1
	else:
		a = _spawn(id, where, first)
	if a != null:
		made.append(a)
		if e[3]:
			spawned_elites += 1
		else:
			spawned_fodder += 1
		_mark_come()
	if e[6]:
		var index: int = e[4]
		burst_spawned.emit(index, made)


## A spot near `spot` that the player does not see, with a way to him and no lamp on it; Vector3.INF when this tick found none.
func _unseen_spot(space: PhysicsDirectSpaceState3D, spot: Vector3) -> Vector3:
	var began: int = Time.get_ticks_usec()
	for i: int in range(VIEW_TRIES):
		if Time.get_ticks_usec() - began >= SPREAD_BUDGET_USEC:
			break
		var ang: float = _rng.randf() * TAU
		var rad: float = _rng.randf_range(1.0, tuning.cluster_radius_m * 3.0)
		var at: Vector3 = ground.ground_at(space, ground.clamp_to(spot + Vector3(cos(ang), 0.0, sin(ang)) * rad))
		if at == Vector3.INF or _lit(at) or not ground.unseen(space, at) or not _open_to(space, at, player.global_position):
			continue
		if actors.any(func(o: CombatActor) -> bool: return is_instance_valid(o) and o.global_position.distance_to(at) < tuning.cluster_gap_m):
			continue
		return at
	return Vector3.INF


func _spawn_backlog() -> void:
	if alive_count() >= alive_cap():
		return
	if ground.gates_stand():
		_spawn_burst(bursts_planned - 1, false)
	else:
		_start_burst_job(bursts_planned - 1, false)


## `figure`: the body of a reveal; it stands there already (risen, if its kind rises) and is held until the shaft lets it go.
func _spawn(actor_id: StringName, where: Vector3, first_of_burst: bool = false, figure: bool = false) -> CombatActor:
	var a: CombatActor = null
	if figure and is_instance_valid(_ahead) and actor_id == _ahead_id:
		EnemySpawner.place(_ahead, where, true, player.global_position)
		a = _ahead                  # LOOK-11: built in the dark
	else:
		a = EnemySpawner.spawn(arena, actor_id, where, true, player.global_position)
	if a != null:
		a.in_wave = true
		a.of_ambush = type.id
		actors.append(a)
		a.died.connect(func(who: CombatActor, _info: HitInfo) -> void:
			kills += 1
			if not _dissolving:
				controller.on_died(who))
		a.reacted.connect(func(kind: StringName) -> void:
			if kind == &"escaped":
				escaped += 1)
		a.staged = figure
		if a.brain is ShadeBrain:
			(a.brain as ShadeBrain).ground = ground
		if type.rises and not figure:
			a.begin_rise(tuning.rise_s, true, 0.0 if first_of_burst else _rng.randf() * tuning.rise_stagger_s)
			if first_of_burst and mist != null and is_instance_valid(mist):
				mist.add_clearing(where, tuning.rise_clear_radius_m, tuning.rise_s + tuning.rise_clear_extra_s)    # P3-P: the mist thins round the grave and the earth glows
		controller.on_spawn(a)
	return a


func _sample() -> void:
	var f: int = 0
	var e: int = 0
	var alive: int = 0
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		alive += 1
		if a.brain != null and a.brain.is_attacking():
			if a.is_fodder():
				f += 1
			else:
				e += 1
	peak_alive = maxi(peak_alive, alive)
	peak_fodder_attackers = maxi(peak_fodder_attackers, f)
	peak_elite_attackers = maxi(peak_elite_attackers, e)


func _finish() -> void:
	phase = Phase.DONE
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and a.is_routed():
			escaped += 1
			a.queue_free()                    # the men that ran are gone into the dark
	if tell != null:
		tell.cleanup()
	controller.finish()
	_put_away()
	cleared.emit()


## The stages after a wave: the mist thins, the weather goes back, the dark lifts.
func _put_away() -> void:
	var after: Array[AmbushStage] = _stage_list(type.post_stages, AmbushStage.MIST_OUT)
	if darkness != null and is_instance_valid(darkness) and not after.any(func(s: AmbushStage) -> bool: return s.kind == AmbushStage.DARKNESS_OUT):
		after = after.duplicate()
		after.append(AmbushStage.make(AmbushStage.DARKNESS_OUT))
	post_runner.start(after, _durations(after, post_scale))


# --- dissolving (M3-27) --------------------------------------------------------------------------------------------------

## The wave ends without a win (the player reached safety, dawn). In the tell nothing comes and the signs fade; in the fight no more bodies
## come and the living break off. Nothing, or a second call, once it is over.
func dissolve(reason: StringName, run_away: bool = false) -> void:
	if phase == Phase.IDLE or phase == Phase.DONE:
		return
	var in_tell: bool = phase == Phase.TELL
	if _plan_step > 0:                        # not begun for anyone yet: what was made goes at once
		_plan_step = 0
		if tell != null:
			tell.cleanup()
		set_weather_fog(false)
		post_runner = AmbushStageRunner.new(_handlers)
		phase = Phase.DONE
		_dissolving = true
		dissolved.emit(reason)
		return
	_dissolving = true
	phase = Phase.DONE                        # for everyone else the fight is over now
	_queue.clear()
	_burst_job = null
	_rescue_job = null
	_reveal_search = null
	_backlog_fodder = 0
	_backlog_elites = 0
	reveal_owed = &""
	if reveal != null and is_instance_valid(reveal):
		reveal.dismiss()
	reveal = null
	reveal_runner = null
	_reveal_veil = false
	_drop_ahead()
	controller.finish()
	if in_tell and _tell_begun:
		_signs_left_s = DISSOLVE_SIGNS_S
	elif tell != null:
		tell.cleanup()
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		a.in_wave = false
		a.staged = false
		if type.rises:
			a.sink_for_good(tuning.rise_sink_s)
		elif run_away and a.brain is HumanoidBrain:
			a.run_off()                       # cowed (the Brigands' Pride): they run, not walk
		else:
			a.leave_fight()
	_put_away()
	dissolved.emit(reason)


## It was broken off, not fought out.
func is_dissolved() -> bool:
	return _dissolving


## Done or dissolved, the mist and weather put away and nobody of it left walking.
func is_over() -> bool:
	if phase != Phase.DONE or post_runner == null or not post_runner.finished or _signs_left_s > 0.0:
		return false
	if _dissolving:
		for a: CombatActor in actors:
			if is_instance_valid(a) and a.is_alive() and not a.is_queued_for_deletion():
				return false
	return true


func _tick_dissolve(delta: float) -> void:
	if _signs_left_s > 0.0:
		_signs_left_s -= delta
		if _signs_left_s <= 0.0:
			tell.cleanup()
		else:
			tell.set_shown(_signs_left_s / DISSOLVE_SIGNS_S)
			tell._tick(delta, clampf(pre_runner.elapsed_s / maxf(tell_total_s(), 0.01), 0.0, 1.0))      # the signs only: no more sounds
	if type.rises or Engine.get_physics_frames() % LEAVE_CHECK_TICKS != 0:
		return                                 # the risen go into the earth by themselves
	for a: CombatActor in actors:               # a cowed one that ran and now crouches gets up and walks off
		if is_instance_valid(a) and a.is_alive() and a.brain is HumanoidBrain and (a.brain as HumanoidBrain).state == Brain.S.COWER:
			a.leave_fight()
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var sight: float = mist.visibility_m() if mist != null and is_instance_valid(mist) else SIGHT_MAX_M
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive() or a.is_queued_for_deletion():
			continue
		var d: float = a.global_position.distance_to(player.global_position)
		if d > sight or (d > LEAVE_MIN_M and ground.out_of_view(space, a.global_position)):
			a.queue_free()


## How far the player sees in this wave's mist once it is thick (AmbushMist.visibility_m at full strength).
func mist_sight_m() -> float:
	var sigma: float = tuning.mist_extinction_k * _f(type.mist_density, tuning.mist_density)
	return SIGHT_MAX_M if sigma <= 0.0001 else minf(SIGHT_MAX_M, log(4.0) / sigma)


## Every stage of the tell but the reveal, stretched or pressed so that they take `total_s` together.
func _stretch(list: Array[AmbushStage], lengths: Array[float], total_s: float) -> void:
	var sum: float = 0.0
	for i: int in range(list.size()):
		if list[i].kind != AmbushStage.REVEAL:
			sum += lengths[i]
	if sum <= 0.0:
		return
	for i: int in range(list.size()):
		if list[i].kind != AmbushStage.REVEAL:
			lengths[i] = maxf(lengths[i] * total_s / sum, 0.01)


# --- where --------------------------------------------------------------------------------------------------------------

## Spots far from the player (in the yard its perimeter; 25 to 40 m when there is room), not under a lamp, spread round him, or on the
## bearing of `origin`.
func _pick_gates(count: int) -> Array[Vector3]:
	_search(0)
	return _choose_gates(count, _take_search())


func _choose_gates(count: int, cands: Array[Vector3]) -> Array[Vector3]:
	var centre: Vector3 = player.global_position
	var wanted: Vector2 = ground.gate_range(type, tuning)
	var far: Array[Vector3] = _within(cands, centre, wanted.x, wanted.y)
	if far.size() < count:
		far = _within(cands, centre, tuning.spawn_fallback_min_m, INF)
	if far.is_empty():
		far = cands
	if origin != Vector3.INF:
		far = _toward_origin(far if not far.is_empty() else cands, cands, centre)
	if far.is_empty():
		var back: Vector3 = centre + Vector3(0.0, 0.05, -tuning.spawn_fallback_min_m)
		if not ground.makes_do():                  # a bearing for the tell only: nothing is spawned on it unchecked
			var side: Vector3 = origin if origin != Vector3.INF else back
			var to: Vector3 = Vector3(side.x - centre.x, 0.0, side.z - centre.z).normalized()
			back = ground.clamp_to(centre + to * wanted.x)
		far.append(back)
	var chosen: Array[Vector3] = []
	for c: Vector3 in far:
		if chosen.size() >= count:
			break
		var apart: bool = true
		for o: Vector3 in chosen:
			if absf(angle_difference(atan2(c.x - centre.x, c.z - centre.z), atan2(o.x - centre.x, o.z - centre.z))) < GATE_MIN_SEPARATION_RAD:
				apart = false
		if apart:
			chosen.append(c)
	for c: Vector3 in far:
		if chosen.size() >= count:
			break
		if not chosen.has(c):
			chosen.append(c)
	while chosen.size() < count:
		chosen.append(chosen[chosen.size() - 1])
	return chosen


## Those of `far` on the side of `origin`; else of all `cands`; else the one of them nearest its bearing.
func _toward_origin(far: Array[Vector3], cands: Array[Vector3], centre: Vector3) -> Array[Vector3]:
	for list: Array[Vector3] in [far, cands]:
		var out: Array[Vector3] = []
		for p: Vector3 in list:
			if _off_origin(p, centre) <= ORIGIN_CONE_RAD:
				out.append(p)
		if not out.is_empty():
			return out
	var best: Array[Vector3] = []
	for p: Vector3 in cands:
		if best.is_empty():
			best.append(p)
		elif _off_origin(p, centre) < _off_origin(best[0], centre):
			best[0] = p
	return best


## The angle between the bearings of `p` and of `origin`, seen from `centre`.
func _off_origin(p: Vector3, centre: Vector3) -> float:
	return absf(angle_difference(atan2(p.x - centre.x, p.z - centre.z), atan2(origin.x - centre.x, origin.z - centre.z)))


## A way for a body at `from` to reach `to` (ground.open_to).
func _open_to(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return ground.open_to(space, from, to)


func _within(cands: Array[Vector3], centre: Vector3, lo: float, hi: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Vector3 in cands:
		var d: float = Vector2(c.x - centre.x, c.z - centre.z).length()
		if d >= lo and d <= hi:
			out.append(c)
	return out


## P3-L: for each far gate, a spot `ring_min_m`..`ring_max_m` from the player on about the same bearing: the bodies stand just inside the
## thick mist, a grey shape that comes into sight as it comes, not a man standing at the yard's wall. Bare, open ground (and clear of
## graves' neighbours for the Revived); out of a lamp's light when it can be; the far gate itself when the yard has nothing. Real ground
## (ground.makes_do false) gives Vector3.INF instead, and never a lit spot or one seen nearer than the mist. `may_grave`: the first of
## these gates may be the Revived's first grave, in the player's view.
func _pick_ring_gates(far_gates: Array[Vector3], may_grave: bool = true) -> Array[Vector3]:
	var r: RingSearch = RingSearch.new()
	r.far_gates = far_gates
	r.may_grave = may_grave
	_ring_search(r, 0)
	return r.out


## The search behind `_pick_ring_gates`, one gate after the other. With a `budget_usec` it stops after that long and goes on at the next
## call; false = not finished.
func _ring_search(r: RingSearch, budget_usec: int) -> bool:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var centre: Vector3 = player.global_position
	var began: int = Time.get_ticks_usec()
	var ring_lo: float = _f(type.spawn_min_m, tuning.ring_min_m)
	var ring_hi: float = _f(type.spawn_max_m, tuning.ring_max_m)
	while r.gi < r.far_gates.size():
		var gate: Vector3 = r.far_gates[r.gi]
		if r.t < 0:
			var facing: Vector3 = -player.camera.global_transform.basis.z if player.camera != null else -player.global_transform.basis.z
			r.base = atan2(gate.x - centre.x, gate.z - centre.z)
			r.first_grave = type.rises and r.gi == 0 and r.may_grave and origin == Vector3.INF
			r.lo_m = ring_lo
			r.hi_m = ring_hi
			if r.first_grave:
				r.base = atan2(facing.x, facing.z)          # the first graves are dug where the player looks: at least one rise is seen
				r.lo_m = tuning.rise_first_min_m            # P3-P: 4 to 6 m ahead, not in the far fog: the player's own eyes see the whole rise
				r.hi_m = tuning.rise_first_max_m
			r.best = Vector3.INF
			r.lit_pick = Vector3.INF
			r.lost = 0
			r.t = 0
		while r.t < GATE_TRIES:
			if budget_usec > 0 and Time.get_ticks_usec() - began >= budget_usec:
				return false
			var t: int = r.t
			r.t += 1
			if r.first_grave and not ground.makes_do() and t == FIRST_GRAVE_TRIES:
				r.first_grave = false                  # a tree or a bank where he looks: the grave is dug in the ring like any other
				r.base = atan2(gate.x - centre.x, gate.z - centre.z)
				r.lo_m = ring_lo
				r.hi_m = ring_hi
				r.lost = 0
			var spread: float = tuning.rise_first_spread_rad if r.first_grave else 0.15 + float(t) * 0.03
			var ang: float = r.base + _rng.randf_range(-1.0, 1.0) * minf(spread, PI)
			var rad: float = _rng.randf_range(r.lo_m, r.hi_m)
			var p: Vector3 = centre + Vector3(sin(ang), 0.0, cos(ang)) * rad
			if not ground.holds(p):
				continue
			var at: Vector3 = ground.ground_at(space, p)
			if at == Vector3.INF or (not ground.lit_as_last_resort() and (_lit(at) or not (r.first_grave or ground.unseen(space, at)))):
				continue
			if not _open_to(space, at, centre):
				r.lost += 1
				if r.lost >= ground.lost_searches() and not r.first_grave:
					break
				continue
			if type.rises and not ground.clear_round(space, at, tuning.rise_clearance_m):
				continue
			if _lit(at):
				if r.lit_pick == Vector3.INF:
					r.lit_pick = at
				continue
			r.best = at
			break
		if r.best == Vector3.INF and ground.makes_do():
			r.best = r.lit_pick if r.lit_pick != Vector3.INF else gate
		r.out.append(r.best)
		r.gi += 1
		r.t = -1
	if r.out.is_empty():
		r.out.append(centre + Vector3(0.0, 0.05, -tuning.ring_min_m))
	return true


## `count` spots round `gate`, on bare ground, `cluster_gap_m` apart, inside the yard.
func _cluster(gate: Vector3, count: int) -> Array[Vector3]:
	var c: ClusterSearch = ClusterSearch.new()
	c.gate = gate
	c.count = count
	_cluster_search(c, 0)
	return c.out


## The search behind `_cluster`, one spot after the other. With a `budget_usec` it stops after that long and goes on at the next call;
## false = not finished.
func _cluster_search(c: ClusterSearch, budget_usec: int) -> bool:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var gate: Vector3 = c.gate
	var began: int = Time.get_ticks_usec()
	while c.out.size() < c.count:
		var i: int = c.out.size()
		var spot: Vector3 = Vector3.INF
		if i == 0 and c.t == 0 and type.rises and ground.ground_at(space, gate) != Vector3.INF:
			c.out.append(ground.ground_at(space, gate))         # the first grave is at the gate itself: in view, in the visible ring
			continue
		while c.t < SPOT_TRIES:
			if budget_usec > 0 and Time.get_ticks_usec() - began >= budget_usec:
				return false
			var t: int = c.t
			c.t += 1
			var ang: float = _rng.randf() * TAU
			var rad: float = tuning.cluster_radius_m * sqrt(_rng.randf()) * (1.0 + float(t) / float(SPOT_TRIES))
			var p: Vector3 = gate + Vector3(cos(ang), 0.0, sin(ang)) * rad
			var at: Vector3 = ground.ground_at(space, ground.clamp_to(p))
			if at == Vector3.INF or (type.rises and not ground.clear_round(space, at, tuning.rise_clearance_m)) or not ground.takes(space, at, gate):
				continue
			var ok: bool = true
			for o: Vector3 in c.out:
				if o.distance_to(at) < tuning.cluster_gap_m:
					ok = false
					break
			if ok:
				spot = at
				break
		var huddle: Vector3 = gate + Vector3(float(i) * 0.4, 0.0, 0.0) if ground.makes_do() else gate
		c.out.append(spot if spot != Vector3.INF else huddle)
		c.t = 0
	return true


## The yard's ground, kept for who does not yet ask `ground` (M3-27).
static func ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	return YardGround.probe(space, p)


static func has_clearance(space: PhysicsDirectSpaceState3D, p: Vector3, radius_m: float) -> bool:
	return YardGround.probe_clear(space, p, radius_m)


## Inside the light of a lamp (ground.lit).
func _lit(p: Vector3) -> bool:
	return ground.lit(p)


# --- the tell ----------------------------------------------------------------------------------------------------------

## The weather goes to fog (its light fades in `tell_fog_in_s`) or back to what it was.
func set_weather_fog(on: bool) -> void:
	if on == _fog_on:
		return
	_fog_on = on
	_fade_controllers(on)
	if on:
		_fog_time = Game.state.time
		_weather_before = _fog_time.weather
		_fog_time.saved_weather = _weather_before      # a save written now holds the weather under the fog
		_put_fog()
		Bus.weather_changed.connect(_on_weather_under_fog)
	else:
		if Bus.weather_changed.is_connected(_on_weather_under_fog):
			Bus.weather_changed.disconnect(_on_weather_under_fog)
		_fog_time.saved_weather = -1
		if _fog_time != Game.state.time:
			return                                     # another game was loaded meanwhile: its weather is its own
		_fog_time.weather = _weather_before
		Bus.weather_changed.emit(_weather_before)


func _put_fog() -> void:
	if not _fog_on or _fog_time != Game.state.time:
		return
	_putting_fog = true
	_fog_time.weather = Enums.Weather.FOG
	Bus.weather_changed.emit(Enums.Weather.FOG)
	_putting_fog = false


## The clock (or the console) has begun a new spell under the ambush's fog: that is what comes back afterwards, and the fog stays for now.
func _on_weather_under_fog(w: Enums.Weather) -> void:
	if _putting_fog or _fog_time != Game.state.time:
		return
	_weather_before = w
	_fog_time.saved_weather = w
	if w != Enums.Weather.FOG:
		_put_fog.call_deferred()


## The weather cross-fade of the world's light takes 20 s: too slow for a tell of 12. While the ambush's fog is up the fade runs at
## `tell_fog_in_s`; when the fog is put away the old fade comes back (so the fog clears slowly).
func _fade_controllers(fast: bool) -> void:
	if not is_inside_tree():
		return
	var ctl: WorldEnvironmentController = WorldEnvironmentController.current()      # (looking through the whole valley for it took a long frame)
	if ctl != null and ctl.tuning != null:
		if fast:
			if _fade_saved_s < 0.0:
				_fade_saved_s = ctl.tuning.weather_fade_s
			ctl.tuning.weather_fade_s = tuning.tell_fog_in_s
		elif _fade_saved_s >= 0.0:
			ctl.tuning.weather_fade_s = _fade_saved_s
	if not fast:
		_fade_saved_s = -1.0


## Puts `key` on screen as a subtitle line (and keeps it in `subtitle_log`).
func say(key: StringName) -> void:
	subtitle_log.append(key)
	if not Settings.subtitles or not is_inside_tree():
		return
	if _subtitle == null:
		_subtitle_layer = CanvasLayer.new()
		_subtitle_layer.layer = SUBTITLE_LAYER
		(subtitle_host if subtitle_host != null else get_tree().root).add_child(_subtitle_layer)
		_subtitle = Label.new()
		_subtitle.add_theme_font_size_override(&"font_size", SUBTITLE_SIZE)
		_subtitle.add_theme_color_override(&"font_color", SUBTITLE_COLOR)
		_subtitle.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_subtitle.add_theme_constant_override(&"outline_size", 6)
		_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_subtitle.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_subtitle.offset_bottom = -120.0
		_subtitle_layer.add_child(_subtitle)
	_subtitle.text = tr(key)
	_subtitle.visible = true
	_subtitle_left_s = tuning.subtitle_s


func _tick_subtitle(delta: float) -> void:
	if _subtitle_left_s <= 0.0:
		return
	_subtitle_left_s -= delta
	if _subtitle_left_s <= 0.0 and _subtitle != null:
		_subtitle.visible = false
