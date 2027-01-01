extends Node
## Autoload Soul (architecture.md 5.2, game-design.md 4, 5, 6, 10). Thin: every decision is made by a
## pure class in src/rules/ (SinRules, CedeRules, MarkRules, TemptationRules, ModifierRules,
## DeedRules, ShadowRules, StandingRules) with numbers from content/rules/{sin,soul,shadow,standing}.tres.
## All state is in Game.state.run, so it saves. Soul keeps only transient things (a check in progress).
##
## Times: effect windows and the temptation cooldown are world seconds (ClockRules.absolute_seconds,
## real seconds except while a dialogue is open). `last_ceded` is absolute in-game hours.
##
## Ire for COMBAT: `cede(Enums.Sin.IRE, ctx)` in a COMBAT context returns a CedeResult with
## effect_id &"ire_surge" and duration_s 12. Then `is_in_ire()`, `modifier(&"melee_damage")` (x2.0 plus
## marks), `modifier(&"stagger_taken")` (0.0) and the aftermath (`is_effect_active(&"ire_exhausted")`,
## `&"ire_slow_regen"`, `&"ire_trail"`) read from the same windows. `effect_started` and `effect_ended`
## say when each begins and ends.

signal effect_started(effect_id: StringName)
signal effect_ended(effect_id: StringName)
## Somebody who was forced has something to say about it now (GD 4): the robbed and the humbled at a discovery bell, an
## Obsessed person when they gossip. `sin_id` is what was done to them.
signal fallout_due(npc_id: StringName, sin_id: Enums.Sin)

const STATS: Array[StringName] = [
	&"melee_damage", &"stagger_taken", &"stamina_regen", &"sprint_speed", &"footstep_noise",
	&"bleed_rate", &"bandage_time", &"lockpick_time", &"detection", &"price", &"stamina_cost",
]
const SIN_TUNING_PATH: String = "res://content/rules/sin.tres"
const SOUL_TUNING_PATH: String = "res://content/rules/soul.tres"
const SHADOW_TUNING_PATH: String = "res://content/rules/shadow.tres"
const STANDING_TUNING_PATH: String = "res://content/rules/standing.tres"
const RNG_STREAM: StringName = &"soul"
const FLAG_TEMPTATION_DAY: StringName = &"soul_temptation_day"   # day + 1 of the count in temptations_today
const PENDING_THEFT: String = "pending_theft"
const PENDING_COMPLAINT: String = "pending_complaint"

var sin_tuning: SinTuning = load(SIN_TUNING_PATH) as SinTuning
var soul_tuning: SoulTuning = load(SOUL_TUNING_PATH) as SoulTuning
var shadow_tuning: ShadowTuning = load(SHADOW_TUNING_PATH) as ShadowTuning
var standing_tuning: StandingTuning = load(STANDING_TUNING_PATH) as StandingTuning

var _run_ref: RunState = null            # to notice a new game or a loaded save
var _active_cache: Array[StringName] = []
var _blockers: Dictionary[StringName, bool] = {}   # dialogue-like reasons that delay a check
var _pending: Dictionary = {}            # {"sin": int, "ctx": CedeContext} provoked while blocked
var _check: Dictionary = {}              # {"sin", "ctx", "elapsed", "outside"} while a check runs
var _last_tier: Enums.WoundTier = Enums.WoundTier.UNHURT
var _offered: bool = false
var _offered_sin: int = -1


func _ready() -> void:
	Bus.actor_died.connect(_on_actor_died)
	Bus.player_wounded.connect(_on_player_wounded)
	Bus.bell_rang.connect(_on_bell_rang)
	Bus.dialogue_ended.connect(_on_dialogue_ended)


func _process(delta: float) -> void:
	var visit: DreamVisit = DreamVisit.current(get_tree())
	if visit != null and visit.is_active():
		return                              # the dream village: timers are as they were on waking (game-design.md 12.5)
	if Clock.is_held():
		_run().effect_held_s += delta
	update_effects()


# --- time and sync ---

## World seconds since 05:00 of day 0.
func world_seconds() -> float:
	return ClockRules.absolute_seconds(Clock.day(), Clock.now_hours(), Clock.tuning)


## The time the effect windows run on: world seconds plus the real seconds the clock spent held (the combat yard, the
## Dream, the last night), kept in RunState.effect_held_s so it saves and a new run starts at 0. Effects that last seconds of combat (Ire 12 s) must end in real time even then; the
## game-hour data (`last_ceded`, deeds, `temptation_ready_at`) stays on the clock.
func effect_seconds() -> float:
	return world_seconds() + _run().effect_held_s


func _run() -> RunState:
	if _run_ref != Game.state.run:
		_run_ref = Game.state.run
		_active_cache.clear()
		_blockers.clear()
		_pending.clear()
		_check.clear()
		_last_tier = Game.tier_of(Game.state.player.wound_points)      # a loaded save: wounds it already has are no new wound
		_offered = false
	return _run_ref


# --- deeds and witnesses ---

## Books a deed (game-design.md 6, 10): repeat limits and caps by DeedRules, then Shadow points,
## Standing, the persistent list, and `Bus.deed_committed`. `witnesses` > 0 means seen.
func commit_deed(id: StringName, position: Vector3, witnesses: int, subject_id: StringName = &"") -> void:
	var run: RunState = _run()
	if not Content.has_def(id):
		Log.error(&"soul", &"unknown_deed", {"id": id})
		return
	var def: DeedDef = Content.deed(id)
	var seen: bool = witnesses > 0
	if seen and not run.seen_deeds.has(id):              # whether or not it is booked again: it was done before somebody
		run.seen_deeds.append(id)
	var b: DeedBooking = DeedRules.book(def, subject_id, seen, Clock.day(), Clock.absolute_hours(),
			run.deed_last, run.cap_totals)
	if not b.booked:
		Log.info(&"soul", &"deed_not_booked", {"id": id, "subject": subject_id})
		return
	DeedRules.commit(b, run.deed_last, run.cap_totals)
	var count_key: String = "%s:%s" % [id, subject_id]
	run.deed_counts[count_key] = (run.deed_counts[count_key] if run.deed_counts.has(count_key) else 0) + 1
	if soul_tuning.persistent_deeds.has(id) and not Game.state.valley.persistent_deeds.has(id):
		Game.state.valley.persistent_deeds.append(id)
	_add_shadow_points(b.shadow_points)
	_add_standing(b.standing_delta)
	var deed: Deed = Deed.new()
	deed.id = id
	deed.subject_id = subject_id
	deed.position = position
	deed.day = Clock.day()
	deed.hour = Clock.now_hours()
	deed.witnesses = witnesses
	deed.shadow_points = b.shadow_points
	deed.standing_delta = float(b.standing_delta) / 100.0
	Log.info(&"soul", &"deed", {"id": id, "seen": seen, "points": b.shadow_points, "standing": b.standing_delta})
	Bus.deed_committed.emit(deed)


func _add_shadow_points(points: int) -> void:
	if points <= 0:
		return
	var run: RunState = _run()
	var old_level: int = shadow()
	run.shadow_points = ShadowRules.add_points(run.shadow_points, points)
	var new_level: int = shadow()
	if new_level != old_level:
		Log.info(&"soul", &"shadow_changed", {"old": old_level, "new": new_level, "points": run.shadow_points})
		Bus.shadow_changed.emit(old_level, new_level)


## Standing changed by something that is no deed (a line of a conversation, EffStanding).
func add_standing(delta_hundredths: int) -> void:
	_add_standing(delta_hundredths)


func _add_standing(delta_hundredths: int) -> void:
	if delta_hundredths == 0:
		return
	var run: RunState = _run()
	run.standing_hundredths = StandingRules.add(run.standing_hundredths, delta_hundredths, standing_tuning)
	Bus.standing_changed.emit(float(run.standing_hundredths) / 100.0, status())


## The killing of an actor by the player books the one murder deed that fits (architecture.md 5.2),
## and stains Ire: +1 once per cycle for a villager, +2 at once for a child.
func _on_actor_died(actor_id: StringName, killer_id: StringName, witnesses: int) -> void:
	if killer_id != soul_tuning.player_id:
		return
	var base_id: StringName = StringName(String(actor_id).get_slice("#", 0))
	if not Content.has_def(base_id):
		return
	var def: ActorDef = Content.actor(base_id)
	var deed_id: StringName = ModifierRules.murder_deed_for(def, base_id, soul_tuning)
	if deed_id == &"":
		return
	var run: RunState = _run()
	var is_child: bool = def.age_group == Enums.AgeGroup.CHILD
	var stained: bool = run.murder_ire_day == Clock.day()
	var delta: int = SinRules.murder_ire_delta(run.sins[Enums.Sin.IRE], is_child, stained, sin_tuning)
	if SinRules.murder_consumes_cycle_stain(is_child, stained):
		run.murder_ire_day = Clock.day()
	if delta > 0:
		_set_sin(Enums.Sin.IRE, run.sins[Enums.Sin.IRE] + delta)
	commit_deed(deed_id, Vector3.ZERO, witnesses, base_id)


# --- Cede ---

## NONE means the prompt may appear and the Cede may be made.
func can_cede(sin_id: Enums.Sin, context: CedeContext) -> Enums.CedeRefusal:
	var run: RunState = _run()
	update_effects()
	var target_given: bool = context.target_id != &""
	var allowed: bool = false
	if target_given and Content.has_def(context.target_id):
		allowed = CedeRules.lust_target_allowed(Content.actor(context.target_id))
	return CedeRules.refusal(sin_id, context.situation, context.ward_blocked,
			run.ending == int(Enums.Ending.RENUNCIATION), target_given, allowed, active_effects())


## Makes the Cede. `forced` is a failed temptation: it skips the refusals but not the Brink.
## A DREAM Cede is free and does not count. At the Brink the Cede is Surrender: ok and surrendered
## are true, nothing else changes and the run ends (Game.end_run).
func cede(sin_id: Enums.Sin, context: CedeContext, forced: bool = false) -> CedeResult:
	var run: RunState = _run()
	var r: CedeResult = CedeResult.new()
	var level: int = run.sins[int(sin_id)]
	r.new_value = level
	r.at_brink = SinRules.is_brink(level, sin_tuning)
	if context.situation == Enums.CedeSituation.DREAM and not forced:
		r.ok = true
		r.effect_id = CedeRules.DREAM_CEDE
		return r
	if not forced:
		var why: Enums.CedeRefusal = can_cede(sin_id, context)
		if why != Enums.CedeRefusal.NONE:
			r.refusal = why
			return r
	if sin_id == Enums.Sin.LUST and _lust_forbidden(context.target_id):     # not even a failed check names them
		r.refusal = Enums.CedeRefusal.TARGET_FORBIDDEN
		return r
	if SinRules.is_surrender(level, sin_tuning):
		r.ok = true
		r.surrendered = true
		Log.info(&"soul", &"surrender", {"sin": int(sin_id), "forced": forced})
		Game.end_run(Enums.RunEnd.SURRENDER)
		return r
	var now: float = effect_seconds()
	var new_level: int = SinRules.add_cede(level, sin_tuning)
	run.last_ceded[int(sin_id)] = Clock.absolute_hours()
	var situation: Enums.CedeSituation = context.situation
	if forced and CedeRules.primary_effect(sin_id, situation) == &"":
		situation = CedeRules.forced_situation(sin_id)
	var primary: StringName = CedeRules.primary_effect(sin_id, situation)
	for w: Dictionary in CedeRules.plan(sin_id, situation, now, sin_tuning):
		run.effects.append(w)
	r.ok = true
	r.effect_id = primary
	r.duration_s = CedeRules.primary_duration_s(primary, sin_tuning)
	_apply_costs(sin_id, context, now)
	_set_sin(sin_id, new_level)
	r.new_value = new_level
	r.at_brink = SinRules.is_brink(new_level, sin_tuning)
	Log.info(&"soul", &"cede", {"sin": int(sin_id), "value": new_level, "forced": forced, "effect": primary})
	Bus.sin_ceded.emit(sin_id, new_level, forced)
	update_effects()
	return r


## The costs of GD 4 that are not a timer: the Obsessed, the discovered theft, the humbled's complaint.
func _apply_costs(sin_id: Enums.Sin, context: CedeContext, now: float) -> void:
	var run: RunState = _run()
	match sin_id:
		Enums.Sin.LUST:
			if context.target_id != &"" and not _lust_forbidden(context.target_id):
				var n: NpcState = Game.npc(context.target_id)
				n.obsessed_stage = maxi(n.obsessed_stage, 1)
		Enums.Sin.AVARICE:
			if context.target_id != &"":
				run.effects.append({"id": PENDING_THEFT, "starts_at": now, "ends_at": CedeRules.ENDS_NEVER,
						"target": String(context.target_id), "x": context.position.x, "y": context.position.y,
						"z": context.position.z})
		Enums.Sin.PRIDE:
			if context.target_id != &"":
				run.effects.append({"id": PENDING_COMPLAINT, "starts_at": now, "ends_at": CedeRules.ENDS_NEVER,
						"target": String(context.target_id), "x": context.position.x, "y": context.position.y,
						"z": context.position.z})


## At the next bell of the list: the robbed discovers it, the humbled complains.
func _on_bell_rang(bell: Enums.Bell) -> void:
	var run: RunState = _run()
	if not soul_tuning.discovery_bells.has(int(bell)):
		return
	var keep: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	for e: Dictionary in run.effects:
		var id: String = str(e["id"])
		if id == PENDING_THEFT or id == PENDING_COMPLAINT:
			due.append(e)
		else:
			keep.append(e)
	run.effects = keep
	for e: Dictionary in due:
		var px: float = e["x"]
		var py: float = e["y"]
		var pz: float = e["z"]
		var pos: Vector3 = Vector3(px, py, pz)
		var subject: StringName = StringName(str(e["target"]))
		if str(e["id"]) == PENDING_THEFT:
			commit_deed(soul_tuning.theft_deed, pos, soul_tuning.discovery_witnesses, subject)
			fallout_due.emit(subject, Enums.Sin.AVARICE)
		else:
			commit_deed(soul_tuning.gossip_deed, pos, soul_tuning.discovery_witnesses, subject)
			fallout_due.emit(subject, Enums.Sin.PRIDE)


## A sin gained without a Cede's effect (the confessional's unburdening): marks and the Brink follow as for any.
func add_sin(sin_id: Enums.Sin, delta: int) -> void:
	_set_sin(sin_id, _run().sins[int(sin_id)] + delta)


## Sets a sin counter (never lowered by a system), then marks and the Brink follow.
func _set_sin(sin_id: Enums.Sin, value: int) -> void:
	var run: RunState = _run()
	var old: int = run.sins[int(sin_id)]
	var v: int = clampi(value, old, sin_tuning.sin_max)
	run.sins[int(sin_id)] = v
	var stage: int = SinRules.trait_stage(v, sin_tuning)
	if stage > 0:
		var def: MarkDef = MarkRules.mark_of_sin(sin_id, _mark_defs())
		if def != null:
			_raise_mark(def.id, stage)
	if SinRules.is_brink(v, sin_tuning) and not SinRules.is_brink(old, sin_tuning):
		Log.info(&"soul", &"brink", {"sin": int(sin_id)})
		Bus.brink_reached.emit(sin_id)


func sin_value(sin_id: Enums.Sin) -> int:
	return _run().sins[int(sin_id)]


func total_sin() -> int:
	var total: int = 0
	for s: int in _run().sins:
		total += s
	return total


## Whether the prompt is on screen: emits cede_offered once per appearance, cede_withdrawn when it goes.
## Returns true while the Cede may be made.
func offer_cede(sin_id: Enums.Sin, context: CedeContext) -> bool:
	var ok: bool = can_cede(sin_id, context) == Enums.CedeRefusal.NONE
	if ok and _offered and _offered_sin != int(sin_id):
		withdraw_cede()                        # one plate, one sin: it is shown anew
	if ok and not _offered:
		_offered = true
		_offered_sin = int(sin_id)
		Bus.cede_offered.emit(sin_id, SinRules.is_brink(sin_value(sin_id), sin_tuning))
	elif not ok:
		withdraw_cede()
	return ok


func withdraw_cede() -> void:
	if _offered:
		_offered = false
		Bus.cede_withdrawn.emit()


# --- effects ---

## Ids of the Cede effects that run now.
func active_effects() -> Array[StringName]:
	return CedeRules.active_ids(_typed_windows(), effect_seconds())


func is_effect_active(effect_id: StringName) -> bool:
	return active_effects().has(effect_id)


func is_in_ire() -> bool:
	return is_effect_active(CedeRules.IRE_SURGE)


## Seconds left of a timed effect, 0 when it is not running or has no end.
func effect_time_left(effect_id: StringName) -> float:
	var now: float = effect_seconds()
	for w: Dictionary in _typed_windows():
		if str(w["id"]) == String(effect_id) and CedeRules.is_active(w, now):
			var ends: float = w["ends_at"]
			return maxf(ends - now, 0.0) if ends != CedeRules.ENDS_NEVER else 0.0
	return 0.0


## Uses up a "until used" effect (a forced confession, one intimidation). True if it was there.
func consume_effect(effect_id: StringName) -> bool:
	var run: RunState = _run()
	for i: int in range(run.effects.size()):
		if str(run.effects[i]["id"]) == String(effect_id):
			run.effects.remove_at(i)
			update_effects()
			return true
	return false


## Drops windows that are over and announces effects that began or ended. Called each frame.
func update_effects() -> void:
	var run: RunState = _run()
	var now: float = effect_seconds()
	var keep: Array[Dictionary] = []
	for w: Dictionary in run.effects:
		if _is_pending(w) or not CedeRules.is_expired(w, now):
			keep.append(w)
	run.effects = keep
	var current: Array[StringName] = CedeRules.active_ids(_typed_windows(), now)
	for id: StringName in current:
		if not _active_cache.has(id):
			effect_started.emit(id)
	for id: StringName in _active_cache:
		if not current.has(id):
			effect_ended.emit(id)
	_active_cache = current


func _typed_windows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in _run().effects:
		if not _is_pending(e):
			out.append(e)
	return out


## Theft and complaint records ride in `effects` (they save with it) but are not effects.
func _is_pending(e: Dictionary) -> bool:
	var id: String = str(e["id"])
	return id == PENDING_THEFT or id == PENDING_COMPLAINT


# --- Shadow, Status ---

## Shadow 1 to 5 from points (never falls, and never below the level the run started at); 6 once an
## ending has begun.
func shadow() -> int:
	var run: RunState = _run()
	if run.ending >= 0:
		return soul_tuning.ending_shadow
	return maxi(run.shadow_start, ShadowRules.level_for_points(run.shadow_points, shadow_tuning))


func status() -> int:
	return StandingRules.status_of(_run().standing_hundredths)


## Committing to an ending (possible only at Shadow 5) starts Shadow 6, the Reckoning.
func begin_ending(ending: Enums.Ending) -> bool:
	var run: RunState = _run()
	if run.ending >= 0 or shadow() < soul_tuning.ending_min_shadow:
		return false
	var old_level: int = shadow()
	run.ending = int(ending)
	Clock.hold(&"last_night", true)
	Log.info(&"soul", &"ending_begun", {"ending": int(ending)})
	Bus.shadow_changed.emit(old_level, shadow())
	Bus.ending_begun.emit(ending)
	return true


# --- marks ---

func marks() -> Dictionary[StringName, int]:
	return _run().marks


func mark_stage(mark_id: StringName) -> int:
	var run: RunState = _run()
	return run.marks[mark_id] if run.marks.has(mark_id) else 0


## Gives a mark at stage 1 if the player lacks it (a botched ritual, the scapegoat pillory).
func grant_mark(mark_id: StringName) -> void:
	_raise_mark(mark_id, 1)


## "A random trait you lack": if all four are held, the one still at stage 1 deepens; none, nothing.
func grant_random_mark() -> void:
	var rng: RandomNumberGenerator = Rng.stream(RNG_STREAM)
	var pick: Dictionary = MarkRules.random_grant(_run().marks, _mark_defs(), rng.randi())
	var id: StringName = pick["id"]
	if id == &"":
		return
	var stage: int = pick["stage"]
	_raise_mark(id, stage)


func _raise_mark(mark_id: StringName, stage: int) -> void:
	var run: RunState = _run()
	var old: int = run.marks[mark_id] if run.marks.has(mark_id) else 0
	if stage <= old:
		return
	run.marks[mark_id] = stage
	Log.info(&"soul", &"mark", {"id": mark_id, "stage": stage})
	Bus.mark_gained.emit(mark_id, stage)


func _mark_defs() -> Dictionary[StringName, MarkDef]:
	var out: Dictionary[StringName, MarkDef] = {}
	for res: Resource in Content.all_of(MarkDef):
		var def: MarkDef = res as MarkDef
		out[def.id] = def
	return out


# --- Lust: the Obsessed ---

## A named person who may not be the object of Lust (CedeRules.lust_target_allowed). Nobody named is not forbidden.
func _lust_forbidden(npc_id: StringName) -> bool:
	return npc_id != &"" and not CedeRules.lust_target_allowed(ChildRules.def_of(npc_id))


## One of an Obsessed person's three events (gossip, following by day, coming to the door) happens.
## Returns the stage it was (1, 2 or 3), 0 if the person is not Obsessed. Gossip books deed_gossip.
func obsession_event(npc_id: StringName) -> int:
	var n: NpcState = Game.npc(npc_id)
	if n.obsessed_stage <= 0 or _lust_forbidden(npc_id):
		return 0
	var fired: int = n.obsessed_stage
	if fired == 1:
		commit_deed(soul_tuning.gossip_deed, Vector3.ZERO, 1, npc_id)
		fallout_due.emit(npc_id, Enums.Sin.LUST)
	n.obsessed_stage = CedeRules.next_obsession_stage(fired, soul_tuning)
	return fired


# --- temptation ---

## A provocation (GD 4) for `sin_id`. True: the check has begun. False: it may not start (cooldown, three
## a day, Shadow outside 3 to 5, sin below 2, a Dream, one already running) or it was delayed because a
## dialogue, bandaging or a ritual is on (it then starts by itself when they end).
func begin_temptation(sin_id: Enums.Sin, context: CedeContext) -> bool:
	_run()
	if not _check.is_empty() or context.situation == Enums.CedeSituation.DREAM:
		return false
	if sin_id == Enums.Sin.LUST and _lust_forbidden(context.target_id):
		return false
	if _run().grace_day == Clock.day():                  # absolved: nothing pulls until the next dawn
		return false
	var blocked: bool = context.situation == Enums.CedeSituation.DIALOGUE or not _blockers.is_empty()
	if not _may_start(sin_id, blocked):
		if blocked and _may_start(sin_id, false):
			_pending = {"sin": int(sin_id), "ctx": context}
		return false
	_start_check(sin_id, context)
	return true


func _may_start(sin_id: Enums.Sin, blocked: bool) -> bool:
	var run: RunState = _run()
	var since: float = world_seconds() - (run.temptation_ready_at - sin_tuning.temptation_cooldown_s)
	return SinRules.can_start_temptation(run.sins[int(sin_id)], shadow(), since, temptations_today(),
			blocked, sin_tuning)


func _start_check(sin_id: Enums.Sin, context: CedeContext) -> void:
	var run: RunState = _run()
	run.temptation_ready_at = world_seconds() + sin_tuning.temptation_cooldown_s
	run.temptations_today = temptations_today() + 1
	run.flags[FLAG_TEMPTATION_DAY] = Clock.day() + 1
	_check = {"sin": int(sin_id), "ctx": context, "elapsed": 0.0, "outside": 0.0}
	_pending.clear()
	var width: float = temptation_band_width()
	Log.info(&"soul", &"temptation_started", {"sin": int(sin_id), "band": width})
	Bus.temptation_started.emit(sin_id, width)


## Checks begun in this cycle (a day); the count starts over at the next 05:00.
func temptations_today() -> int:
	var run: RunState = _run()
	var counted_day: int = run.flags[FLAG_TEMPTATION_DAY] - 1 if run.flags.has(FLAG_TEMPTATION_DAY) else -1
	return run.temptations_today if counted_day == Clock.day() else 0


## Dialogue, bandaging or a ritual starts or ends (`reason` names it). When the last one ends, a
## provocation that waited begins.
func set_check_blocked(reason: StringName, active: bool) -> void:
	_run()
	if active:
		_blockers[reason] = true
		return
	_blockers.erase(reason)
	_retry_pending()


func _on_dialogue_ended(_npc_id: StringName) -> void:
	_retry_pending()


func _retry_pending() -> void:
	if _pending.is_empty() or not _blockers.is_empty() or not _check.is_empty():
		return
	var sin_i: int = _pending["sin"]
	var sin_id: Enums.Sin = sin_i as Enums.Sin
	var ctx: CedeContext = _pending["ctx"]
	_pending.clear()
	if ctx.situation == Enums.CedeSituation.DIALOGUE:
		ctx.situation = Enums.CedeSituation.EXPLORE
	begin_temptation(sin_id, ctx)


func temptation_active() -> bool:
	return not _check.is_empty()


## The sin that pulls while a check runs, -1 otherwise.
func temptation_sin() -> int:
	if _check.is_empty():
		return -1
	var sin_id: int = _check["sin"]
	return sin_id


## Band width of the running check (share of the needle track), 0 if none.
func temptation_band_width() -> float:
	if _check.is_empty():
		return 0.0
	var sin_id: int = _check["sin"]
	return SinRules.band_width(_run().sins[sin_id], shadow(), sin_tuning) + Craft.band_bonus()


## The check's clock: call each frame with the time passed and whether the needle is inside the band.
## It resolves itself after 3 s (passed) or 0.6 s outside the band (failed). True while it runs.
func temptation_tick(delta: float, inside_band: bool) -> bool:
	if _check.is_empty():
		return false
	var elapsed: float = _check["elapsed"]
	var outside: float = _check["outside"]
	var acc: Vector2 = TemptationRules.advance(elapsed, outside, delta, inside_band)
	_check["elapsed"] = acc.x
	_check["outside"] = acc.y
	match TemptationRules.outcome(acc.x, acc.y, sin_tuning):
		TemptationRules.Outcome.PASSED:
			resolve_temptation(true)
			return false
		TemptationRules.Outcome.FAILED:
			resolve_temptation(false)
			return false
	return true


## The check is gone without an outcome: the one who was tempted is down, dead or away in a dream.
func cancel_temptation() -> void:
	if _check.is_empty():
		return
	var sin_i: int = _check["sin"]
	_check.clear()
	Bus.temptation_ended.emit(sin_i as Enums.Sin, true)


## Ends the check. Failure is an involuntary Cede with its +1 and full effect; at the Brink, Surrender.
func resolve_temptation(passed: bool) -> void:
	if _check.is_empty():
		return
	var sin_i: int = _check["sin"]
	var sin_id: Enums.Sin = sin_i as Enums.Sin
	var ctx: CedeContext = _check["ctx"]
	_check.clear()
	Log.info(&"soul", &"temptation_ended", {"sin": int(sin_id), "passed": passed})
	Bus.temptation_ended.emit(sin_id, passed)
	if not passed:
		cede(sin_id, ctx, true)


## A Major wound or worse provokes Ire (GD 4).
func _on_player_wounded(_points: int, tier: Enums.WoundTier) -> void:
	_run()
	var crossed: bool = tier >= Enums.WoundTier.MAJOR and _last_tier < Enums.WoundTier.MAJOR
	_last_tier = tier
	if crossed:
		var ctx: CedeContext = CedeContext.new()
		ctx.situation = Enums.CedeSituation.COMBAT
		begin_temptation(Enums.Sin.IRE, ctx)


# --- truths ---

func find_truth(truth_id: StringName) -> void:
	var run: RunState = _run()
	if not run.truths_found.has(truth_id):
		run.truths_found.append(truth_id)
		Bus.truth_found.emit(truth_id)


## Speaking a Truth aloud books deed_truth once per Truth (8 Shadow points).
func speak_truth(truth_id: StringName, elder_id: StringName) -> void:
	var run: RunState = _run()
	if not run.truths_spoken.has(truth_id):
		run.truths_spoken.append(truth_id)
		commit_deed(soul_tuning.truth_deed, Vector3.ZERO, 0, truth_id)
		Bus.truth_spoken.emit(truth_id, elder_id)


# --- modifiers ---

## Product of all marks, Cede effects and Status for one stat. An unknown stat is an error, not 1.0.
func modifier(stat: StringName) -> float:
	if not STATS.has(stat):
		Log.error(&"soul", &"unknown_stat", {"stat": stat})
		push_error("Soul.modifier: unknown stat '%s'" % stat)
		return 1.0
	var run: RunState = _run()
	var out: float = MarkRules.product(run.marks, _mark_defs(), stat)
	out *= ModifierRules.effect_product(stat, active_effects(), soul_tuning)
	if stat == &"price":
		out *= ModifierRules.status_price(status(), standing_tuning)
	if stat == &"sprint_speed" and run.ending == int(Enums.Ending.RENUNCIATION):
		out *= ModifierRules.renunciation_speed(run.marks.size(), soul_tuning)
	return out


## `modifier` for the surface under the feet: Cloven Hooves are louder on stone (key "footstep_noise_stone").
func modifier_on(stat: StringName, surface: Enums.Surface) -> float:
	var out: float = modifier(stat)
	if surface == Enums.Surface.STONE:
		out *= mark_effect(StringName("%s_stone" % stat))
	return out


## A mark effect that is not one of the eleven stats (&"night_sight", &"kick_knockdown", &"black_prints",
## &"prints_are_evidence", &"eyes_reflect_light"...). Product over marks; 1.0 when none names it.
func mark_effect(key: StringName) -> float:
	return MarkRules.product(_run().marks, _mark_defs(), key)


# --- DEBUG ONLY (M0-15): entry points for the debug console (architecture.md 12.4). ---

## DEBUG ONLY. Sets the Shadow level directly (points follow the thresholds) and announces it.
func debug_set_shadow(level: int) -> void:
	var run: RunState = _run()
	var old_level: int = shadow()
	var lv: int = clampi(level, shadow_tuning.start_level, shadow_tuning.max_level)
	run.shadow_start = lv
	run.shadow_points = ShadowRules.points_for_level(lv, shadow_tuning)
	Bus.shadow_changed.emit(old_level, lv)


## DEBUG ONLY. Sets one Sin to `value` (0 to 6).
func debug_set_sin(sin_id: Enums.Sin, value: int) -> void:
	_run().sins[int(sin_id)] = clampi(value, 0, 6)
