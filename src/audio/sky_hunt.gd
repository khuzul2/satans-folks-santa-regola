class_name SkyHunt
extends Node
## The hunt in the sky (game-design.md 8.7): on some nights from Shadow 2 far-off hounds pass overhead, against the wind.
## A sound with its subtitle and nothing else: no actor, deed, wave, noise or light that anything reads. A node of the valley
## (GameMain), so the yard frees it. The night's draw is made once, from its own Rng stream, and kept in the run's flags:
## a load does not draw again. A night counts as had from the moment the pass begins.

signal passing(active: bool)

const GROUP: StringName = &"sky_hunt"
const STREAM: StringName = &"sky_hunt"
const CUE: StringName = &"cue_sky_hunt"
const NIGHT_FLAG: StringName = &"sky_hunt_night"      # Clock.day() + 1 of the last draw
const STATE_FLAG: StringName = &"sky_hunt_state"      # State
const MINUTE_FLAG: StringName = &"sky_hunt_minute"    # the drawn hour, in-game minutes after 05:00
const LENGTH_FLAG: StringName = &"sky_hunt_ds"        # length in tenths of a second
const VARIANT_FLAG: StringName = &"sky_hunt_variant"

enum State { QUIET, PENDING, HAD }

var tuning: SkyHuntTuning = load(SkyHuntTuning.PATH) as SkyHuntTuning
var player: Player
var opening: OpeningDirector
var source: AudioStreamPlayer3D
var subtitle_log: Array[StringName] = []

var _passing: bool = false
var _t: float = 0.0
var _length: float = 0.0
var _abort_s: float = -1.0              # >= 0: fading out, so long left
var _calm: float = 0.0
var _left: float = 0.0
var _since_check: float = 0.0
var _talking: bool = false
var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _volume_db: float = 0.0
var _houses: Array[NightLights] = []
var _house_s: float = 0.0               # since the shutters began to close, or to open
var _label_layer: CanvasLayer
var _label: Label
var _label_left: float = 0.0


static func make(world: Node, p_player: Player, p_opening: OpeningDirector = null) -> SkyHunt:
	var d: SkyHunt = SkyHunt.new()
	d.name = "SkyHunt"
	d.player = p_player
	d.opening = p_opening
	world.add_child(d)
	return d


static func is_passing_in(tree: SceneTree) -> bool:
	var d: SkyHunt = tree.get_first_node_in_group(GROUP) as SkyHunt
	return d != null and d.is_passing()


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	source = AudioStreamPlayer3D.new()
	source.name = "Hounds"
	source.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	source.unit_size = tuning.height_m          # straight overhead: the cue's own level, never louder
	source.max_db = 0.0
	source.max_distance = 0.0
	add_child(source)
	Bus.dialogue_started.connect(_on_talk.bind(true))
	Bus.dialogue_ended.connect(_on_talk.bind(false))
	Bus.run_ended.connect(_on_run_ended)


func _exit_tree() -> void:
	if _passing:
		_finish()
	_open_all()
	if is_instance_valid(_label_layer):
		_label_layer.queue_free()


func _on_talk(_npc_id: StringName, talking: bool) -> void:
	_talking = talking
	if talking:
		_abort()


func _on_run_ended(_cause: Enums.RunEnd) -> void:
	_abort()


func is_passing() -> bool:
	return _passing


## Why nothing may pass now, or &"".
func blocker() -> StringName:
	if Game.state.run.flags.has(NextRun.RUN_OVER) or (player != null and player.wounds != null and player.wounds.dead):
		return &"run_over"
	if Game.state.miclet.dead:
		return &"miclet_dead"
	if opening != null and opening.stage != OpeningDirector.Stage.ARRIVAL and opening.stage != OpeningDirector.Stage.DONE:
		return &"dream"
	if Clock.is_held():
		return &"clock_held"
	if _talking:
		return &"talk"
	if player != null and player.wounds != null and player.wounds.in_combat():
		return &"fight"
	if not is_inside_tree():
		return &""
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done():
			return &"ambush"                     # its tell included
	var miclet: MicletDirector = MicletDirector.current(get_tree())
	if miclet != null and miclet.wolf != null:
		return &"wolf"                           # a sighting, and the howl that goes before it
	if WolfPacks.current(get_tree()) != null and WolfPacks.current(get_tree()).has_bodies():
		return &"wolf"                           # a pack of them near
	return &""


func _physics_process(delta: float) -> void:
	step(delta)


## One moment. The game calls it every physics tick.
func step(delta: float) -> void:
	_tick_label(delta)
	_tick_houses(delta)
	if _passing:
		_tick_pass(delta)
		return
	_since_check += delta
	_left -= delta
	if _left > 0.0:
		return
	_left = tuning.check_s
	var passed: float = _since_check
	_since_check = 0.0
	_calm = 0.0 if blocker() != &"" else _calm + passed
	_roll()
	if _due():
		_begin()


## Hours since 05:00, when a day begins: the whole night lies at the end of one day.
static func since_dawn(hour: float) -> float:
	return fposmod(hour - 5.0, 24.0)


func _flag(id: StringName) -> int:
	return Game.state.run.flags[id] if Game.state.run.flags.has(id) else 0


func _night() -> bool:
	return Clock.phase() == Enums.Phase.NIGHT


## Once a night, at its first moment at Shadow 2 or more.
func _roll() -> void:
	var night: int = Clock.day() + 1
	if _flag(NIGHT_FLAG) == night or not _night() or Soul.shadow() < tuning.min_shadow or Game.state.miclet.dead:
		return
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	var comes: bool = rng.randf() < tuning.night_chance
	var from: float = since_dawn(tuning.hour_from)
	var hour: float = rng.randf_range(from, from + fposmod(tuning.hour_to - tuning.hour_from, 24.0))
	var length: float = rng.randf_range(tuning.length_min_s, tuning.length_max_s)
	var variant: int = rng.randi_range(0, 1023)
	Game.state.run.flags[NIGHT_FLAG] = night
	Game.state.run.flags[STATE_FLAG] = State.PENDING if comes else State.QUIET
	Game.state.run.flags[MINUTE_FLAG] = roundi(hour * 60.0)
	Game.state.run.flags[LENGTH_FLAG] = roundi(length * 10.0)
	Game.state.run.flags[VARIANT_FLAG] = variant


func _due() -> bool:
	if _flag(STATE_FLAG) != State.PENDING or _flag(NIGHT_FLAG) != Clock.day() + 1 or not _night():
		return false
	var now: float = since_dawn(Clock.now_hours())
	if now > since_dawn(tuning.latest_hour):
		Game.state.run.flags[STATE_FLAG] = State.HAD          # the night is nearly over: dropped
		return false
	return now >= _flag(MINUTE_FLAG) / 60.0 and _calm >= tuning.calm_s and blocker() == &""


func _begin() -> void:
	var cue: AudioCue = Content.get_def(CUE) as AudioCue
	if cue == null or cue.streams.is_empty():
		return
	Game.state.run.flags[STATE_FLAG] = State.HAD
	_passing = true
	_t = 0.0
	_abort_s = -1.0
	_length = _flag(LENGTH_FLAG) / 10.0
	_lay_way(_flag(VARIANT_FLAG))
	_volume_db = cue.volume_db
	source.stream = cue.streams[_flag(VARIANT_FLAG) % cue.streams.size()]
	source.bus = cue.bus
	_place(0.0)
	source.play()
	Audio.ambience.quiet_dogs = true
	_close_shutters()
	_say(cue.subtitle_key)
	passing.emit(true)


## A high line over the player, from downwind to upwind.
func _lay_way(variant: int) -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	var wind: Vector3 = env.wind() if env != null else Vector3.ZERO
	wind.y = 0.0
	wind = wind.normalized() if wind.length_squared() > 0.000001 else Vector3.RIGHT
	var centre: Vector3 = _listener()
	var side: Vector3 = wind.cross(Vector3.UP) * lerpf(-tuning.side_max_m, tuning.side_max_m, float(variant % 101) / 100.0)
	var up: Vector3 = Vector3.UP * tuning.height_m
	_from = centre + wind * tuning.reach_m + side + up
	_to = centre - wind * tuning.reach_m + side + up


func _listener() -> Vector3:
	if player != null and player.is_inside_tree():
		return player.global_position
	return Vector3.ZERO


func _indoors() -> bool:
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	return weather != null and weather.is_indoors()


## Where the sound is at `_t`, how loud and how dull.
func _place(fade_left: float) -> void:
	source.global_position = _from.lerp(_to, clampf(_t / _length, 0.0, 1.0))
	var far: float = source.global_position.distance_to(_listener())
	var near01: float = clampf(1.0 - (far - tuning.height_m) / maxf(tuning.reach_m - tuning.height_m, 1.0), 0.0, 1.0)
	var envelope: float = clampf(minf(_t / tuning.fade_in_s, (_length - _t) / tuning.fade_out_s), 0.0, 1.0)
	if _abort_s >= 0.0:
		envelope *= fade_left
	var indoors: bool = _indoors()
	source.volume_db = _volume_db + maxf(linear_to_db(envelope), Audio.tuning.silent_db) + (Audio.tuning.indoor_cut_db if indoors else 0.0)
	source.attenuation_filter_cutoff_hz = tuning.indoor_cutoff_hz if indoors else lerpf(tuning.cutoff_far_hz, tuning.cutoff_near_hz, near01)


func gain_db() -> float:
	return source.volume_db


func _tick_pass(delta: float) -> void:
	if _abort_s < 0.0 and (blocker() != &"" or not _night()):
		_abort()
	_t += delta
	if _abort_s >= 0.0:
		_abort_s = maxf(_abort_s - delta, 0.0)
	if _t >= _length or _abort_s == 0.0:
		_finish()
		return
	_place(_abort_s / tuning.abort_fade_s)


## Fades it out; the night counts as had.
func _abort() -> void:
	if _passing and _abort_s < 0.0:
		_abort_s = tuning.abort_fade_s


func _finish() -> void:
	_passing = false
	_calm = 0.0
	if is_instance_valid(source):
		source.stop()
	if Audio.ambience != null:
		Audio.ambience.quiet_dogs = false
	_house_s = 0.0
	passing.emit(false)


## The people shut their windows: only the glow of the panes, which nothing in the game reads.
func _close_shutters() -> void:
	_open_all()
	var at: Vector3 = _listener()
	for n: Node in get_tree().get_nodes_in_group(NightLights.GROUP):
		var lights: NightLights = n as NightLights
		var place: Node3D = n.get_parent() as Node3D
		if lights != null and place != null and place.global_position.distance_to(at) <= tuning.shutter_radius_m:
			_houses.append(lights)
	_house_s = 0.0


## One house after another closes while it passes, and opens again after.
func _tick_houses(delta: float) -> void:
	if _houses.is_empty():
		return
	_house_s += delta
	var left: int = 0
	for lights: NightLights in _houses:
		if not is_instance_valid(lights):
			continue
		var due: bool = _house_s >= lights.key01 * tuning.shutter_delay_s
		if due:
			lights.set_hush(tuning.shutter_dark if _passing else 0.0)
		if _passing or not due:
			left += 1
	if left == 0:
		_houses.clear()


func _open_all() -> void:
	for lights: NightLights in _houses:
		if is_instance_valid(lights):
			lights.set_hush(0.0)
	_houses.clear()


## A subtitle line, drawn as an ambush's are (WaveDirector.say).
func _say(key: StringName) -> void:
	subtitle_log.append(key)
	if not Settings.subtitles:
		return
	if _label == null:
		_label_layer = CanvasLayer.new()
		_label_layer.layer = WaveDirector.SUBTITLE_LAYER
		add_child(_label_layer)
		_label = Label.new()
		_label.add_theme_font_size_override(&"font_size", WaveDirector.SUBTITLE_SIZE)
		_label.add_theme_color_override(&"font_color", WaveDirector.SUBTITLE_COLOR)
		_label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_label.add_theme_constant_override(&"outline_size", 6)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_label.offset_bottom = -120.0
		_label_layer.add_child(_label)
	_label.text = tr(key)
	_label.visible = true
	_label_left = tuning.subtitle_s


func _tick_label(delta: float) -> void:
	if _label_left <= 0.0:
		return
	_label_left -= delta
	if _label_left <= 0.0 and _label != null:
		_label.visible = false
