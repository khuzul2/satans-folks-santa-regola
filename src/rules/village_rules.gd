class_name VillageRules
extends RefCounted
## What a person of the village does with what they see (M3-05, game-design.md 6, 7, 8.6). Pure.

enum Cause { NOISE, SIGHT, STRUCK, KILLING }
enum Reaction { NONE, LISTEN, STARE, AVOID, FLEE, CALL_WATCH, FOLLOW, ORDER, MUSTER, FIGHT }   # in order of gravity

const WATCH_PROFILE: StringName = &"en_watchman"
const FACT_MURDER: String = "murder:"
const FACT_VIOLENCE: String = "violence:"
const FACT_BODY: String = "body:"
const SAW_KILLING: StringName = &"saw_killing"   # in NpcState.knows: saw the player kill. Never passed on, never forgotten
const TOLD: String = "told:"           # before a fact: this one has passed it on


## `flags`: DetectionRules.G_* of what is true now. A crime seen or a blow is answered whatever the suspicion; the rest by the
## thresholds of game-design.md 7: 40 look and come nearer, 100 act by role. `status` is the player's (-2..2).
static func decide(cause: Cause, suspicion: float, sees: bool, watch: bool, flags: int, status: int, after_dusk: bool,
		rules: DetectionTuning) -> Reaction:
	if cause == Cause.STRUCK:
		return Reaction.FIGHT if watch else Reaction.FLEE
	if cause == Cause.KILLING:
		return Reaction.FIGHT if watch else Reaction.FLEE
	if sees and status <= -2 and after_dusk:
		return Reaction.FIGHT
	if not sees:
		return Reaction.LISTEN if suspicion >= rules.suspicion_investigate else Reaction.NONE
	if suspicion >= rules.suspicion_alerted and flags != 0:
		if watch:
			return Reaction.ORDER
		if (flags & DetectionRules.G_DRAWN_WEAPON_NIGHT) != 0:
			return Reaction.FLEE
		return Reaction.CALL_WATCH
	if watch and status <= -1 and not after_dusk:
		return Reaction.FOLLOW
	if suspicion >= rules.suspicion_investigate:
		return Reaction.STARE
	return Reaction.NONE


## What a child does where a grown person would do `next` (plan-children.md): never anything beyond running away, so no
## calling the watch, no order, no muster and no fight.
static func for_child(next: Reaction) -> Reaction:
	return mini(next, Reaction.FLEE) as Reaction


## What somebody with an infant in their arms does instead: no fight, muster, call or order and no coming closer; a fright
## runs them home, and whom they would follow or stare at they keep from.
static func for_carrying(next: Reaction) -> Reaction:
	match next:
		Reaction.FIGHT, Reaction.MUSTER, Reaction.CALL_WATCH, Reaction.ORDER:
			return Reaction.FLEE
		Reaction.STARE, Reaction.FOLLOW:
			return Reaction.AVOID
	return next


## What somebody who saw the player kill does on seeing them again, `distance` metres off (game-design.md 7: 100 acts by role,
## 8.6 the watch hunts who is caught red-handed). The watch orders them to stand (and fights if they stay), attacking outright where
## Status already says so; others keep their distance, and cry out and run when the killer is near.
static func remembered(watch: bool, distance: float, status: int, after_dusk: bool, tuning: VillageTuning) -> Reaction:
	if distance > tuning.fear_sight_m:
		return Reaction.NONE
	if watch:
		return Reaction.FIGHT if status <= -2 and after_dusk else Reaction.ORDER
	return Reaction.FLEE if distance <= tuning.fear_near_m else Reaction.AVOID


## Whether the watchman's order is being defied: what can be put right has not been, in `near` metres, past the grace.
static func resists(flags: int, waited_s: float, distance: float, tuning: VillageTuning, murderer: bool = false) -> bool:
	if murderer:
		return waited_s >= tuning.order_grace_s and distance <= tuning.order_reach_m
	var can_end: int = DetectionRules.G_DRAWN_WEAPON_NIGHT | DetectionRules.G_TRESPASSING
	return (flags & can_end) != 0 and waited_s >= tuning.order_grace_s and distance <= tuning.order_reach_m


## The reaction that may take over from the one that runs: only a graver one.
static func takes_over(running: Reaction, next: Reaction) -> bool:
	return next > running


## One of many does not do what one alone would: with enough already running to the watch, or the watch just told, the next one
## backs away if the player is near, else only looks. `callers`: who is on the way to the watch now; `told_ago_s`: since it was last told.
## Nobody is held below their fear (`fear`): who saw the killing does not stand and stare because the others have gone to the watch.
static func in_a_crowd(next: Reaction, callers: int, told_ago_s: float, distance: float, tuning: VillageTuning,
		fear: Reaction = Reaction.NONE) -> Reaction:
	if next != Reaction.CALL_WATCH or (callers < tuning.callers_max and told_ago_s >= tuning.call_quiet_s):
		return next
	var quieter: Reaction = Reaction.AVOID if distance <= tuning.fear_keep_m else Reaction.STARE
	return maxi(quieter, fear) as Reaction


## Whether one more may cry out: fewer than cries_max have in the last cries_window_s. `cried_s`: when the others did.
static func may_cry(cried_s: Array[float], now_s: float, tuning: VillageTuning) -> bool:
	var recent: int = 0
	for t: float in cried_s:
		if now_s - t < tuning.cries_window_s:
			recent += 1
	return recent < tuning.cries_max


## How many more may come to stand by a body.
static func gather_room(already: int, wanted: int, tuning: VillageTuning) -> int:
	return clampi(tuning.gather_total_max - already, 0, wanted)


## A village home is left unlocked by day while Standing is 0 or better.
static func unlocks_by_day(status: int, phase: Enums.Phase) -> bool:
	return status >= 0 and (phase == Enums.Phase.DAY or phase == Enums.Phase.DAWN)


## A door of the village is locked by day (game-design.md 6, Status -1 and lower).
static func locks_by_day(status: int, phase: Enums.Phase) -> bool:
	return status <= -1 and (phase == Enums.Phase.DAY or phase == Enums.Phase.DAWN)


## Whether a death of this kind of person is a crime the village minds (a body to find, a thing to tell).
static func of_the_village(actor_id: StringName) -> bool:
	return BurialRules.kind_of(actor_id) != BurialRules.Kind.NONE and StringName(String(actor_id).get_slice("#", 0)) != &"en_brigand" \
			and (String(actor_id).begins_with("amb_") or String(actor_id).begins_with("npc_") or String(actor_id).begins_with("en_villager")
			or String(actor_id).begins_with(String(WATCH_PROFILE)))


static func body_found_books(points_to_player: float) -> bool:
	return points_to_player < 0.5            # who was seen killing is booked for the murder already (game-design.md 6: once, the most specific)


## The fact `what` (FACT_* + id) passes from teller to hearer. True when the hearer did not know it.
static func tell(teller: Array[StringName], hearer: Array[StringName], what: StringName) -> bool:
	var mark: StringName = StringName(TOLD + String(what))
	if not teller.has(mark):
		teller.append(mark)
	if hearer.has(what):
		return false
	hearer.append(what)
	hearer.append(mark)                      # who is told does not count as a witness who still has to tell
	return true


## The facts a person saw and has not yet passed on.
static func untold(knows: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = []
	for f: StringName in knows:
		var s: String = String(f)
		if (s.begins_with(FACT_MURDER) or s.begins_with(FACT_VIOLENCE) or s.begins_with(FACT_BODY)) and not knows.has(StringName(TOLD + s)):
			out.append(f)
	return out


## The watch musters (P3-140): the dead that call it out now, or none. The player killed `muster_deaths` of the village within
## `muster_window_h` in-game hours, each seen or known to a watchman. `died_h`: who the player killed and at which absolute hour;
## `known`: those of them seen or known to a watchman; `counted`: those that have raised a muster already. The same dead do not
## raise a second one, a further death does. `muster_deaths` 0 switches it off.
static func muster_dead(died_h: Dictionary[StringName, float], known: Array[StringName], counted: Array[StringName], now_h: float,
		tuning: VillageTuning) -> Array[StringName]:
	var out: Array[StringName] = []
	if tuning.muster_deaths <= 0:
		return out
	var further: bool = false
	for id: StringName in died_h:
		if known.has(id) and now_h - died_h[id] <= tuning.muster_window_h:
			out.append(id)
			further = further or not counted.has(id)
	if out.size() < tuning.muster_deaths or not further:
		out.clear()
	return out


## Where `count` who wait stand round the player, as bearings (atan2(x, z) from them): spread over `arc` radians about the side
## `side` they came from, so that the rest of the way round stays open.
static func wait_bearings(count: int, side: float, arc: float) -> Array[float]:
	var out: Array[float] = []
	for i: int in range(count):
		out.append(wrapf(side + arc * ((float(i) + 0.5) / float(count) - 0.5), -PI, PI))
	return out
