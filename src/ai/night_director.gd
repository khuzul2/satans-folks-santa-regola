class_name NightDirector
extends Node
## The valley's night ambushes (game-design.md 8.8; architecture.md 7; M3-27, M3-28, M3-30, M3-31). At the first moment of a night's window
## (18:00 to 05:00, counted in the clock's real seconds) it rolls how many ambushes the night brings and when (AmbushRules), and writes that to
## `Game.state.night`; a load does not roll again. A slot opens at its moment, waits while something blocks it and lapses at the end of its
## slice; its wave is chosen as it opens, from where the player is and what he has done, and is played by a WaveDirector on the real ground
## (ValleyGround). A wave counts as spent from its tell on; nothing of a running one is saved. It dissolves when the player reaches safety, at
## dawn or with his death. The Mob is not rolled: a cause calls it. A node of the valley (GameMain), so the yard frees it; a timer looks
## four times a second and nothing of it runs each tick.

signal wave_started(wave: WaveDirector)
signal wave_ended(type_id: StringName, reason: StringName)   # reason &"" = fought out

const GROUP: StringName = &"night_director"
const STREAM: StringName = &"night"
const PLAYER_ID: StringName = &"player"
const DEED_VIOLENCE: StringName = &"deed_violence"
const DEED_TRAIT: StringName = &"deed_trait_exposed"
const BODY_KEY: String = "body:"
const POINTS_TO_PLAYER: float = 0.5
## Wave folk who are people of no village: killed before a villager's eyes it is violence seen, never murder (game-design.md 8.8).
const SEEN_AS_VIOLENCE: Array[StringName] = [&"en_brigand", &"en_elite_brigand", &"en_penitent", &"en_cross_bearer", &"en_thrall"]

var tuning: NightTuning = load(NightTuning.PATH) as NightTuning
var player: Player
var opening: OpeningDirector             # null in tests and captures: the saved flag alone decides
var stage: Node3D                        # the valley; the waves are put under `arena` in it
var arena: Node3D
var wave: WaveDirector                   # the one that runs, its tell included
var tell_scale: float = 1.0              # tests and bots play the tell and what follows the fight at a share of its length
var post_scale: float = 1.0
var prewarming: bool = true              # tests that do not look at it leave it off

var _timer: Timer
var _warm: AmbushWarmup
var _warmed: Dictionary[StringName, bool] = {}
var _talking: bool = false
var _noise_ago_s: float = INF
var _cede_ago_s: float = INF
var _since_end_s: float = INF             # real seconds since the last wave began or ended: the gap in the last night, when the clock stands
var _safe_s: float = 0.0
var _far_s: float = 0.0
var _by_hand: bool = false               # started by the console: no dawn ends it
var _owed: bool = false                  # a slot's wave runs (not the console's)
var _booked: bool = false                # its tell has begun: the slot is spent
var _owed_type: StringName = &""
var _owed_cause: StringName = &""        # the Mob's
var _owed_added: bool = false            # past the night's last slot: the slot is made when it is spent
var _owed_night: int = -1
var _why: StringName = &""               # why the wave dissolved
var _retry_s: float = 0.0                # a wave that found no ground: the slot waits this long


static func current(tree: SceneTree) -> NightDirector:
	return tree.get_first_node_in_group(GROUP) as NightDirector


static func make(world: Node3D, p_player: Player, p_opening: OpeningDirector = null) -> NightDirector:
	var d: NightDirector = NightDirector.new()
	d.name = "NightDirector"
	d.stage = world
	d.player = p_player
	d.opening = p_opening
	world.add_child(d)
	return d


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer = Timer.new()
	_timer.wait_time = tuning.look_s
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.timeout.connect(_on_look)
	add_child(_timer)
	_timer.start()
	Bus.dialogue_started.connect(_on_talk.bind(true))
	Bus.dialogue_ended.connect(_on_talk.bind(false))
	Bus.noise_made.connect(_on_noise)
	Bus.sin_ceded.connect(_on_ceded)
	Bus.ritual_finished.connect(_on_ritual)
	Bus.deed_committed.connect(_on_deed)
	Bus.actor_died.connect(_on_actor_died)


func _exit_tree() -> void:
	ValleyGround.finish_reading()
	for c: Array in [[Bus.noise_made, _on_noise], [Bus.sin_ceded, _on_ceded], [Bus.ritual_finished, _on_ritual],
			[Bus.deed_committed, _on_deed], [Bus.actor_died, _on_actor_died]]:
		var s: Signal = c[0]
		var f: Callable = c[1]
		if s.is_connected(f):
			s.disconnect(f)


func _on_look() -> void:
	step(tuning.look_s)


## One moment. The game calls it from the timer.
func step(delta: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	_since_end_s += delta
	_noise_ago_s += delta
	_cede_ago_s += delta
	_retry_s = maxf(_retry_s - delta, 0.0)
	_bind_packs()
	if wave != null:
		_tick_wave(delta)
		return
	if prewarming:
		_prewarm()
	if not _opening_over() or _clock_held() or _player_dead():
		return
	var window: Vector2 = AmbushRules.window_s(Clock.tuning, tuning)
	var now: float = now_s()
	if now < window.x or now >= window.y:
		return
	var night: NightState = Game.state.night
	var key: int = AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day)
	if night.key != key:
		_roll(night, key, window, now)
	_run_slots(night, window, now)


## Real seconds since 05:00.
func now_s() -> float:
	return ClockRules.seconds_of_hour(Clock.now_hours(), Clock.tuning)


func _opening_over() -> bool:
	if opening != null and opening.stage == OpeningDirector.Stage.DONE:
		Game.state.miclet.opening_over = true
	return Game.state.miclet.opening_over


func _bind_packs() -> void:
	var packs: WolfPacks = WolfPacks.current(get_tree())
	if packs != null and not is_same(packs.state, Game.state.night.packs):
		packs.state = Game.state.night.packs


# --- the night's count and its slots -----------------------------------------------------------------------------

func _roll(night: NightState, key: int, window: Vector2, now: float) -> void:
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	night.key = key
	night.count = AmbushRules.roll_count(Soul.shadow(), rng, tuning)
	night.slots.clear()
	for s: Vector3 in AmbushRules.slots(night.count, rng, window):
		night.slots.append(s.y)
	night.next = 0
	night.last_type = &""
	night.last_end_s = 0.0
	ValleyGround.prepare()                     # the plants are read long before the first wave asks
	Log.info(&"ai", &"night_rolled", {"count": night.count, "shadow": Soul.shadow(), "at": now})


func _run_slots(night: NightState, window: Vector2, now: float) -> void:
	var reckoning: bool = Soul.shadow() >= tuning.reckoning_shadow
	if reckoning and night.count < tuning.max_per_night:
		_reckon(night, window, now)                  # the Shadow rose to it in the night
	while not reckoning and night.next < night.slots.size() and now >= AmbushRules.slice_end_s(night.slots[night.next], night.count, window):
		night.next += 1                              # its slice is over: it lapses
	var due: bool = night.next < night.slots.size() and now >= night.slots[night.next]
	var added: bool = night.next >= night.slots.size()
	if not due and not added or _retry_s > 0.0:
		return
	if blocker() != &"":
		return
	var ctx: AmbushContext = context()
	var cause: StringName = AmbushRules.mob_cause(ctx, night, tuning)
	var type_id: StringName = &""
	if added:
		# past the night's last slot: only the Mob, while the night holds fewer than its most; at the Reckoning, on and on
		if cause != &"" and (night.count < tuning.max_per_night or reckoning):
			type_id = AmbushRules.MOB
		elif reckoning:
			type_id = AmbushRules.pick_type(Soul.shadow(), ctx, Rng.stream(STREAM), tuning)
		if type_id == &"":
			return
	else:
		type_id = AmbushRules.MOB if cause != &"" else AmbushRules.pick_type(Soul.shadow(), ctx, Rng.stream(STREAM), tuning)
		if type_id == &"":
			return                                   # nothing comes here: it waits for him to move on, or lapses
	_open(type_id, cause if type_id == AmbushRules.MOB else &"", added, night)


## Waves keep coming: what is left of the night is cut again for the most it holds.
func _reckon(night: NightState, window: Vector2, now: float) -> void:
	var left: int = tuning.max_per_night - night.next
	night.count = maxi(night.count, tuning.max_per_night)
	night.slots.resize(mini(night.next, night.slots.size()))
	for s: Vector3 in AmbushRules.slots(left, Rng.stream(STREAM), Vector2(now, window.y)):
		night.slots.append(s.y)


# --- may one open ------------------------------------------------------------------------------------------------

## Why no ambush may open now, or &"".
func blocker() -> StringName:
	if player == null or not player.is_inside_tree() or _player_dead():
		return &"player_dead"
	var safe: StringName = _safe()
	if safe != &"":
		return safe
	if Rites.is_hushed():
		return &"hush"
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var other: WaveDirector = n as WaveDirector
		if other != null and not other.is_queued_for_deletion() and not other.is_done():
			return &"ambush"
	var wounds: PlayerWounds = player.wounds
	if wounds != null:
		if wounds.in_combat():
			return &"combat"
		if Soul.shadow() < tuning.reckoning_shadow:
			if wounds.tier() >= Enums.WoundTier.MAJOR:
				return &"wounds"
			if wounds.bandaging:
				return &"bandaging"
	if player.state_id == PlayerFsm.Id.RITUAL:
		return &"ritual"
	var packs: WolfPacks = WolfPacks.current(get_tree())
	if packs != null and packs.is_hunting():
		return &"wolves"
	var miclet: MicletDirector = MicletDirector.current(get_tree())
	if miclet != null and miclet.wolf != null:
		return &"miclet"
	if SkyHunt.is_passing_in(get_tree()):
		return &"sky_hunt"
	var watch: WitnessService = WitnessService.current()
	if watch != null and watch.watch != null and watch.watch.muster.active:
		return &"muster"
	if Regola.is_on():
		return &"regola"
	if _burial_near():
		return &"burial"
	if _last_night():
		if _since_end_s < tuning.gap_s:
			return &"gap"
		return &""
	var night: NightState = Game.state.night
	if night.last_end_s > 0.0 and now_s() - night.last_end_s < tuning.gap_s:
		return &"gap"
	return &""


## What keeps him safe (and dissolves a wave): a held clock, the Dream, a talk, a roof, consecrated ground.
func _safe() -> StringName:
	if _clock_held():
		return &"clock_held"
	var visit: DreamVisit = DreamVisit.current(get_tree())
	if (visit != null and visit.is_active()) or (opening != null and opening.stage != OpeningDirector.Stage.ARRIVAL \
			and opening.stage != OpeningDirector.Stage.DONE):
		return &"dream"
	if _talking:
		return &"talk"
	if _indoors():
		return &"indoors"
	if AmbushRules.is_consecrated(_player_xz(), tuning):
		return &"consecrated"
	return &""


## The clock stands, and not for the last night (the Reckoning: its waves go on).
func _clock_held() -> bool:
	return Clock.is_held() and not _last_night()


func _last_night() -> bool:
	return Game.state.time.held_by == &"last_night"


func _indoors() -> bool:
	if IndoorZone.player_is_indoors():
		return true
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	return weather != null and weather.is_indoors()


func _player_dead() -> bool:
	return Game.state.run.flags.has(NextRun.RUN_OVER) or (player.wounds != null and player.wounds.dead)


func _player_xz() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


func _burial_near() -> bool:
	var burial: BurialDirector = get_tree().get_first_node_in_group(BurialDirector.GROUP) as BurialDirector
	if burial == null or not burial.active or burial.over:
		return false
	return burial.world(burial.grave()).distance_to(player.global_position) < BurialRules.tuning().flee_fight_m


# --- what the player has done ------------------------------------------------------------------------------------

## What AmbushRules is told now.
func context() -> AmbushContext:
	var night: NightState = Game.state.night
	var run: RunState = Game.state.run
	var ctx: AmbushContext = AmbushContext.new()
	ctx.xz = _player_xz()
	ctx.region = AmbushRules.region_at(ctx.xz, tuning)
	ctx.last_type = night.last_type
	ctx.bloody = Game.state.player.blood > 0.0
	ctx.loud_s_ago = _noise_ago_s
	ctx.cede_s_ago = _cede_ago_s
	ctx.lit = player.carries_lit_light()
	ctx.status = Soul.status()
	ctx.total_sin = Soul.total_sin()
	ctx.sinned_here = _sinned_at(ctx.xz)
	# the deed of a trait seen: nothing books it yet (M3-16's marks), so this cause waits for it
	ctx.trait_exposed = run.seen_deeds.has(DEED_TRAIT)
	ctx.evidence_key = _evidence_key(night)
	ctx.cave_unsealed = Game.state.valley.persistent_deeds.has(&"deed_cave_unsealed")
	return ctx


## The newest body that points to him and has not called a Mob too lately.
func _evidence_key(night: NightState) -> StringName:
	var best: StringName = &""
	var newest: float = -INF
	for e: Evidence in Game.state.world.evidence:
		if e.kind != Enums.EvidenceKind.BODY or e.points_to_player < POINTS_TO_PLAYER or e.created_at < newest:
			continue
		var cause: StringName = StringName(BODY_KEY + String(e.subject_id))
		if night.mob_causes.has(cause) and (night.mob_causes[cause] == NightState.NEVER or night.key - night.mob_causes[cause] <= tuning.mob_rest_nights):
			continue
		best = cause
		newest = e.created_at
	return best


func _sinned_at(xz: Vector2) -> bool:
	for s: Dictionary in Game.state.night.sins:
		if xz.distance_to(Vector2(JsonUtil.to_float(s["x"]), JsonUtil.to_float(s["z"]))) <= tuning.sin_place_m:
			return true
	# the last rite, where the run keeps one (RunState.last_rite)
	var rite: Variant = Game.state.run.get(&"last_rite")
	if rite is Dictionary:
		var r: Dictionary = rite
		if r.has("x") and r.has("z") and xz.distance_to(Vector2(JsonUtil.to_float(r["x"]), JsonUtil.to_float(r["z"]))) <= tuning.sin_place_m:
			return true
	return false


func _remember_sin() -> void:
	if player == null or not player.is_inside_tree():
		return
	var night: NightState = Game.state.night
	var xz: Vector2 = _player_xz()
	night.sins.append({"x": xz.x, "z": xz.y})
	while night.sins.size() > tuning.sin_places_max:
		night.sins.remove_at(0)


func _on_talk(_npc_id: StringName, talking: bool) -> void:
	_talking = talking


func _on_noise(_position: Vector3, radius_m: float, source: StringName) -> void:
	if source == PLAYER_ID and radius_m > tuning.noise_loud_m:
		_noise_ago_s = 0.0


## A Cede: it draws some waves, and it is the Brigands' two ways out: Avarice buys them off, Pride cows them.
func _on_ceded(sin_id: Enums.Sin, _level: int, _forced: bool) -> void:
	_cede_ago_s = 0.0
	if wave == null or not is_instance_valid(wave) or wave.is_done() or wave.type_id != AmbushRules.BRIGANDS:
		return
	if sin_id == Enums.Sin.AVARICE:
		wave.dissolve(&"bought")
	elif sin_id == Enums.Sin.PRIDE:
		wave.dissolve(&"cowed", true)


func _on_ritual(_ritual_id: StringName, _success: bool) -> void:
	_cede_ago_s = 0.0
	_remember_sin()


func _on_deed(deed: Deed) -> void:
	var t: SoulTuning = Soul.soul_tuning
	if deed.id == t.murder_deed or deed.id == t.murder_key_deed or deed.id == t.murder_child_deed:
		_remember_sin()                        # a murder is booked without a place: it was where he stands


func _on_actor_died(actor_id: StringName, killer_id: StringName, witnesses: int) -> void:
	if _of_the_mob(actor_id):
		Game.state.night.mob_causes[StringName(BODY_KEY + String(actor_id))] = NightState.NEVER     # its dead call no further Mob
	var base: StringName = StringName(String(actor_id).get_slice("#", 0))
	if killer_id != PLAYER_ID or witnesses <= 0 or not SEEN_AS_VIOLENCE.has(base):
		return
	Soul.commit_deed(DEED_VIOLENCE, player.global_position if player != null and player.is_inside_tree() else Vector3.ZERO, witnesses, base)


func _of_the_mob(actor_id: StringName) -> bool:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == actor_id:
			return a.of_ambush == AmbushRules.MOB
	return false


# --- the wave ------------------------------------------------------------------------------------------------------

## The console: `type_id` comes now, whatever the night says; no slot is spent. False when one is already running or the type is unknown.
func start_now(type_id: StringName) -> bool:
	if wave != null or player == null or not player.is_inside_tree() or not WaveDirector.TYPES.has(type_id):
		return false
	_by_hand = true
	_owed = false
	_owed_type = type_id
	_start(type_id, Game.state.night, false)
	return true


## The slot's wave. The slot is spent when its tell begins (`_book`), however it ends then (game-design.md 8.8); only a wave that found
## no ground before any tell leaves it for later. The type's first meeting and the Mob's cause are spent when a body comes (`_met`).
func _open(type_id: StringName, cause: StringName, added: bool, night: NightState) -> void:
	_by_hand = false
	_owed = true
	_booked = false
	_owed_type = type_id
	_owed_cause = cause
	_owed_added = added
	_owed_night = night.key
	_since_end_s = 0.0
	_start(type_id, night, not night.met.has(type_id))


func _book() -> void:
	var night: NightState = Game.state.night
	if not _owed or _booked or night.key != _owed_night:
		return
	_booked = true
	var now: float = now_s()
	if _owed_added:
		night.slots.append(now)
		night.count = maxi(night.count, night.slots.size())
	night.next += 1
	night.last_type = _owed_type
	night.last_end_s = now
	if _owed_type == AmbushRules.MOB:
		night.mob_night = night.key                  # one a night
		night.mob_key = &""                          # its cause rests only if they come; an older one rests in mob_causes


func _met() -> void:
	var night: NightState = Game.state.night
	if not _owed or night.key != _owed_night:
		return
	if not night.met.has(_owed_type):
		night.met.append(_owed_type)
	if _owed_type == AmbushRules.MOB:
		night.mob_key = _owed_cause
		night.mob_causes[_owed_cause] = night.key


func _start(type_id: StringName, _night: NightState, first: bool) -> void:
	if arena == null or not is_instance_valid(arena):
		arena = Node3D.new()
		arena.name = "Ambushes"
		stage.add_child(arena)
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	var length: float = tuning.tell_max_s if first else rng.randf_range(tuning.tell_min_s, tuning.tell_max_s)
	_safe_s = 0.0
	_far_s = 0.0
	wave = WaveDirector.start(arena, player, tell_scale, type_id, _setup.bind(type_id, length * tell_scale, first))
	wave.post_scale = post_scale
	_why = &""
	wave.tell_started.connect(_book)
	wave.came.connect(_met)
	wave.dissolved.connect(func(reason: StringName) -> void: _why = reason)
	Log.info(&"ai", &"ambush", {"type": type_id, "tell_s": length, "first": first})
	wave_started.emit(wave)


func _setup(d: WaveDirector, type_id: StringName, length_s: float, first: bool) -> void:
	var ground: ValleyGround = ValleyGround.new(func(xz: Vector2) -> bool: return AmbushRules.is_consecrated(xz, tuning))
	ground.lamp_lit_min = tuning.lamp_lit_min
	d.ground = ground
	d.spread_begin = true
	d.tell_length_s = length_s
	d.size_scale = size_of(type_id, first)
	if type_id == AmbushRules.REVIVED:
		d.origin = _at(tuning.graveyard_xz)
	elif type_id == AmbushRules.MOB:
		d.origin = _at(tuning.square_xz)
	if type_id == AmbushRules.REVIVED or type_id == AmbushRules.MOB:
		d.bell_at = Audio.tuning.bell_position


## Share of the type's fodder that comes: fewer at a first meeting, more shades and Penitents the greater his total sin.
func size_of(type_id: StringName, first: bool) -> float:
	var size: float = tuning.first_meeting_size if first else 1.0
	if type_id == AmbushRules.RED_EYES or type_id == AmbushRules.PENITENTS:
		size *= minf(1.0 + float(Soul.total_sin()) * tuning.sin_size_per_point, tuning.sin_size_max)
	return size


func _at(xz: Vector2) -> Vector3:
	return Vector3(xz.x, ValleyGround.height(xz.x, xz.y), xz.y)


func _tick_wave(delta: float) -> void:
	if not is_instance_valid(wave) or not wave.is_inside_tree():
		_close(&"gone")                             # cleared away by somebody else
		return
	if wave.is_over():
		var reason: StringName = &"dissolved" if wave.is_dissolved() else &""
		wave.dismiss()
		_close(reason)
		return
	if wave.is_done():
		return                                      # won or dissolving: the mist thins
	if _player_dead():
		wave.dissolve(&"player_dead")
		return
	var window: Vector2 = AmbushRules.window_s(Clock.tuning, tuning)
	if not _by_hand and (now_s() < window.x or now_s() >= window.y):
		wave.dissolve(&"dawn")
		return
	var safe: StringName = _safe()
	var searching: bool = wave.type_id == AmbushRules.MOB and safe == &"indoors"    # the Mob looks for him before it goes
	if safe == &"":
		_safe_s = 0.0
	else:
		_safe_s += delta
		var needed: float = tuning.mob_search_s if searching else (0.0 if wave.phase == WaveDirector.Phase.TELL else tuning.safety_dissolve_s)
		if _safe_s >= needed:
			wave.dissolve(&"safety")
			return
	if wave.phase != WaveDirector.Phase.TELL and _all_far():
		_far_s += delta
		if _far_s >= tuning.far_dissolve_s:
			wave.dissolve(&"far")
	else:
		_far_s = 0.0


func _all_far() -> bool:
	var any: bool = false
	for a: CombatActor in wave.actors:
		if not is_instance_valid(a) or not a.is_alive() or a.is_routed():
			continue
		if a.global_position.distance_to(player.global_position) <= tuning.far_dissolve_m:
			return false
		any = true
	return any


func _close(reason: StringName) -> void:
	var type_id: StringName = _owed_type
	if is_instance_valid(wave):
		type_id = wave.type_id
	var nowhere: bool = _owed and not _booked and _why == &"no_ground"      # no tell was heard: the slot tries again
	_owed = false
	wave = null
	_since_end_s = 0.0
	if nowhere:
		_retry_s = tuning.no_ground_retry_s         # nothing was heard or nobody came: no gap, the slot waits for better ground
	elif not _by_hand:
		var window: Vector2 = AmbushRules.window_s(Clock.tuning, tuning)
		var now: float = now_s()
		if now >= window.x and Game.state.night.key == AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day):
			Game.state.night.last_end_s = now
	wave_ended.emit(type_id, reason)


# --- reading ahead -----------------------------------------------------------------------------------------------

## Bodies that may come tonight are read and drawn once before they are needed, one kind after the other: the wolves of the packs, then the
## likeliest waves where the player is now (at most prewarm_types_max in a run of the game: what is read stays held, P3-33).
func _prewarm() -> void:
	if _warm != null and is_instance_valid(_warm):
		if not _warm.is_done():
			return
		_warm.queue_free()
		_warm = null
	if Clock.is_held() or not _opening_over() or Clock.now_hours() < tuning.prewarm_hour and Clock.now_hours() >= Clock.tuning.day_start_hour:
		return
	var shadow: int = Soul.shadow()
	if shadow >= 1 and not _warmed.has(WolfPacks.WOLF):
		_warmed[WolfPacks.WOLF] = true
		_warm = AmbushWarmup.make(self, [WolfPacks.WOLF] as Array[StringName])
		return
	var ctx: AmbushContext = context()
	ctx.last_type = &""
	var night: NightState = Game.state.night
	var mob: bool = AmbushRules.mob_cause(ctx, night, tuning) != &""
	if night.key == AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day) and night.next >= night.count and not mob:
		return                                   # nothing more is to come tonight
	# the likeliest here first, and only a few: each kind holds a great deal of memory, and a wave reads its own in its tell anyway
	var weights: Dictionary[StringName, float] = AmbushRules.open_types(shadow, ctx, tuning)
	var coming: Array = weights.keys()
	coming.sort_custom(func(a: StringName, b: StringName) -> bool: return weights[a] > weights[b])
	if mob:
		coming.push_front(AmbushRules.MOB)
	var types: int = _warmed.size() - (1 if _warmed.has(WolfPacks.WOLF) else 0)
	if types >= tuning.prewarm_types_max:
		return
	var ambush: AmbushTuning = AmbushTuning.load_default()
	for id: StringName in coming:
		if _warmed.has(id):
			continue
		_warmed[id] = true
		var type: AmbushType = ambush.type_def(id)
		_warm = AmbushWarmup.make(self, [type.fodder_actor, type.elite_actor] as Array[StringName], TellKit.resources(type))
		return


## What has been asked to be read ahead (tests).
func warmed() -> Array[StringName]:
	return _warmed.keys()
