extends Node
## Autoload Clock (architecture.md 5, game-design.md 2). Drives Game.state.time from real delta
## through ClockRules (pure) and content/rules/clock.tres. Time rule: it runs in _process, never
## touches Engine.time_scale, and only an open dialogue changes its speed (25%). Pausing the tree
## (pause menu) stops it, because this node is PROCESS_MODE_PAUSABLE.
##
## set_hour() (captures, tests, the Dream) emits phase_changed but NOT the bells it jumps over
## (a jump is not a passage of time, so no bell may ring for it) and never day_started; the day
## number is re-derived silently. Bells and day_started come only from the running clock.

const TUNING_PATH: String = "res://content/rules/clock.tres"
const WEATHER_STREAM: StringName = &"weather"
const EVEN_KINDS: int = 4                      # clear, fog, rain, storm: the first four of Enums.Weather
const EVEN_PLACES: int = 25
const DRAW_SPELLS: int = 100

var tuning: ClockTuning = load(TUNING_PATH) as ClockTuning

## Physics ticks of play since the process started. It stops while the tree is paused (this node is pausable) and runs on through a held
## world clock: the gaps and windows of a fight are counted in it (SimTicks).
var sim_ticks: int = 0

var _dialogue: bool = false
var _holds: Dictionary[StringName, bool] = {}
var _abs_s: float = 0.0              # world seconds since 05:00 of day 0
var _seen_day: int = -1              # what we last wrote into Game.state.time
var _seen_hour: float = -1.0
var _last_phase: Enums.Phase = Enums.Phase.DUSK
var _scripted_done_day: int = -1     # day on which the scripted clear dawn was applied (or beaten by a console command)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	reset_to_start()


func _process(delta: float) -> void:
	advance(delta)


func _physics_process(_delta: float) -> void:
	sim_ticks += 1


## New run: the opening clock from clock.tres, no holds, no dialogue. Called by Game.new_game.
func reset_to_start() -> void:
	_holds.clear()
	_dialogue = false
	_scripted_done_day = -1
	var t: TimeState = Game.state.time
	t.day = tuning.start_day
	t.hour = tuning.start_hour
	t.held_by = &""
	t.weather = Enums.Weather.CLEAR
	t.weather_until = 0.0
	_sync_from_state()
	_last_phase = phase()
	_update_weather()


## Advances by `real_s` real seconds (tests call this directly with fixed deltas).
func advance(real_s: float) -> void:
	if is_held() or real_s <= 0.0:
		return
	_sync_from_state()
	var from_abs: float = _abs_s
	var to_abs: float = ClockRules.advance(from_abs, real_s, _dialogue, tuning)
	var bells: Array[int] = ClockRules.bells_crossed(from_abs, to_abs, tuning)
	var first_day: int = ClockRules.day_of(from_abs, tuning)
	var last_day: int = ClockRules.day_of(to_abs, tuning)
	_write(to_abs)
	for b: int in bells:
		Bus.bell_rang.emit(b as Enums.Bell)
	for d: int in range(first_day + 1, last_day + 1):
		Bus.day_started.emit(d)
	_after_move()


func now_hours() -> float:
	return Game.state.time.hour


## Day * 24 + in-game hours since 05:00 (a monotonic hour count).
func absolute_hours() -> float:
	var since: float = fposmod(Game.state.time.hour - tuning.day_start_hour, 24.0)
	return Game.state.time.day * 24.0 + since


## Rolls over at 05:00.
func day() -> int:
	return Game.state.time.day


func phase() -> Enums.Phase:
	return ClockRules.phase_for_hour(Game.state.time.hour, tuning)


func is_held() -> bool:
	return not _holds.is_empty() or Game.state.time.held_by != &""


## In-game hours at 25% while a dialogue is open. Nothing else changes speed.
func set_dialogue(active: bool) -> void:
	_dialogue = active


## The clock stops while any reason holds (Dream, last night).
func hold(reason: StringName, active: bool) -> void:
	var t: TimeState = Game.state.time
	if active:
		_holds[reason] = true
		t.held_by = reason
		return
	_holds.erase(reason)
	if _holds.is_empty():
		if t.held_by == reason:
			t.held_by = &""
	else:
		t.held_by = _holds.keys()[0]


## Captures, tests and the Dream only. Emits phase_changed if the phase differs; skipped bells and
## day boundaries are not announced.
func set_hour(hour: float) -> void:
	_sync_from_state()
	var t: TimeState = Game.state.time
	var h: float = fposmod(hour, 24.0)
	# The day number does not change: 00:00-05:00 belong to the day that began at 05:00.
	t.hour = h
	_abs_s = ClockRules.absolute_seconds(t.day, h, tuning)
	_seen_day = t.day
	_seen_hour = t.hour
	_after_move()


## Waking from the Dream (game-design.md 16): the next day begins at 05:00. Announces day_started and
## phase_changed, but no bell (a jump is not a passage of time). Works while the clock is held.
func wake_to_dawn() -> void:
	_sync_from_state()
	var t: TimeState = Game.state.time
	if t.hour >= tuning.day_start_hour:
		t.day += 1          # 00:00-05:00 still belong to the day that began at 05:00
	t.hour = tuning.day_start_hour
	_abs_s = ClockRules.absolute_seconds(t.day, t.hour, tuning)
	_seen_day = t.day
	_seen_hour = t.hour
	Bus.day_started.emit(t.day)
	_after_move()


## DEBUG ONLY (M0-15): forces the weather for the debug console. The seeded rotation resumes when it ends.
func debug_set_weather(w: Enums.Weather) -> void:
	_sync_from_state()
	_scripted_done_day = Game.state.time.day      # a console command beats the scripted first dawn
	Game.state.time.weather = w
	Bus.weather_changed.emit(w)


# --- internals ---

## First dawn: a rain or storm that would be running in the scripted window is replaced by clear weather that lasts
## until the window ends; the seeded stream is not consumed, so the rotation after it is unchanged.
func _apply_scripted_clear(t: TimeState) -> void:
	if tuning.scripted_clear_day < 0 or t.day != tuning.scripted_clear_day or _scripted_done_day == t.day:
		return
	if t.hour < tuning.day_start_hour or t.hour >= tuning.scripted_clear_until_hour:
		return
	_scripted_done_day = t.day
	var mild: bool = t.weather == Enums.Weather.CLEAR or t.weather == Enums.Weather.FOG
	if mild and absolute_hours() < t.weather_until:
		return
	t.weather = Enums.Weather.CLEAR
	t.weather_until = float(t.day) * 24.0 + fposmod(tuning.scripted_clear_until_hour - tuning.day_start_hour, 24.0)
	Bus.weather_changed.emit(Enums.Weather.CLEAR)

func _sync_from_state() -> void:
	var t: TimeState = Game.state.time
	if t.day != _seen_day or t.hour != _seen_hour:
		_abs_s = ClockRules.absolute_seconds(t.day, t.hour, tuning)
		_seen_day = t.day
		_seen_hour = t.hour


func _write(to_abs: float) -> void:
	var t: TimeState = Game.state.time
	_abs_s = to_abs
	t.day = ClockRules.day_of(to_abs, tuning)
	t.hour = ClockRules.hour_of(to_abs, tuning)
	_seen_day = t.day
	_seen_hour = t.hour


func _after_move() -> void:
	var p: Enums.Phase = phase()
	if p != _last_phase:
		_last_phase = p
		Bus.phase_changed.emit(p)
	_update_weather()


## Weather lasts 4-10 real minutes, chosen by the seeded "weather" stream (shares: clock.tres).
## weather_until is stored in absolute in-game hours (TimeState contract).
func _update_weather() -> void:
	var t: TimeState = Game.state.time
	_apply_scripted_clear(t)
	var guard: int = 0
	while absolute_hours() >= t.weather_until and guard < 8:
		guard += 1
		var rng: RandomNumberGenerator = Rng.stream(WEATHER_STREAM)
		var next: Enums.Weather = _draw_weather(rng)
		var real_s: float = rng.randf_range(tuning.weather_min_real_s, tuning.weather_max_real_s)
		var end_abs: float = _abs_s + real_s
		t.weather = next
		t.weather_until = ClockRules.day_of(end_abs, tuning) * 24.0 \
			+ fposmod(ClockRules.hour_of(end_abs, tuning) - tuning.day_start_hour, 24.0)
		Bus.weather_changed.emit(next)


## One draw from the stream, seeded like every spell. Its remainder by 4 is the even draw over clear, fog, rain and storm
## that came before drizzle, and the quotient a place 0..24 within that kind's spells. weather_table() says what each of
## those 100 places has become: a kind keeps as many of its own places as its share allows, the rest are given away.
func _draw_weather(rng: RandomNumberGenerator) -> Enums.Weather:
	var pick: int = rng.randi_range(0, DRAW_SPELLS - 1)
	@warning_ignore("integer_division")
	var place: int = pick / EVEN_KINDS
	return weather_table()[(pick % EVEN_KINDS) * EVEN_PLACES + place] as Enums.Weather


## 100 weathers, 25 for each kind of the old even draw in turn (clear, fog, rain, storm). A share above 25 and the drizzle
## are filled from the places the other kinds give up: the washing ones (old rain and storm) first by rain, storm and then
## drizzle, so a spell that was dry does not start to wash unless rain and storm together are set above 50.
func weather_table() -> PackedInt32Array:
	var share: PackedInt32Array = [tuning.share_clear, tuning.share_fog, tuning.share_rain, tuning.share_storm, tuning.share_drizzle]
	var table: PackedInt32Array = PackedInt32Array()
	table.resize(DRAW_SPELLS)
	table.fill(-1)
	var want: PackedInt32Array = share.duplicate()
	for kind: int in EVEN_KINDS:
		var keep: int = mini(share[kind], EVEN_PLACES)
		for place: int in keep:
			table[kind * EVEN_PLACES + place] = kind
		want[kind] -= keep
	for taker: int in [Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.DRIZZLE, Enums.Weather.FOG, Enums.Weather.CLEAR]:
		for kind: int in [Enums.Weather.STORM, Enums.Weather.RAIN, Enums.Weather.FOG, Enums.Weather.CLEAR]:
			for place: int in EVEN_PLACES:
				if want[taker] > 0 and table[kind * EVEN_PLACES + place] < 0:
					table[kind * EVEN_PLACES + place] = taker
					want[taker] -= 1
	for i: int in DRAW_SPELLS:
		if table[i] < 0:        # shares that miss 100 in the tuning: the place keeps its first kind
			@warning_ignore("integer_division")
			table[i] = i / EVEN_PLACES
	return table
