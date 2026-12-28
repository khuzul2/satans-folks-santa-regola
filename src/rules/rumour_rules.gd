class_name RumourRules
extends RefCounted
## How a rumour grows, which one is heard and which names the player (studio/talk/plan.md step 5). Pure: values in, values out.
## An entry is one of RunState.rumours.

const KEY_PREFIX: String = "RUM_"                # of the words said outside a talk
const LAST_STAGE: int = 2                        # there are three tells
const TOLD_TO: StringName = &"npc_baker"         # who is told, and who gives the teller away
const EPSILON_H: float = 0.001


static func stage_of(e: Dictionary) -> int:
	var stage: int = e["stage"]
	return stage


## Hours since it last moved or was told again.
static func age(e: Dictionary, now: float) -> float:
	var at: float = e["at"]
	return now - at


static func is_rumour(text_key: StringName) -> bool:
	return String(text_key).begins_with(KEY_PREFIX)


static func entry(at: float, by_player: bool) -> Dictionary:
	return {"stage": 0, "at": at, "told_by_player": by_player, "heard": -1, "traced": false}


## Whether a bell (never Midnight) moves this one up.
static func moves(e: Dictionary, now: float, tuning: RumourTuning) -> bool:
	return stage_of(e) < LAST_STAGE and age(e, now) >= tuning.stood_h - EPSILON_H


static func is_over(e: Dictionary, now: float, tuning: RumourTuning) -> bool:
	return stage_of(e) >= LAST_STAGE and age(e, now) >= tuning.runs_h - EPSILON_H


## Traced once, traced for good. `teller_alive`: without the baker nobody can give the player away.
static func is_traced(e: Dictionary, now: float, teller_alive: bool, tuning: RumourTuning) -> bool:
	var already: bool = e["traced"]
	var by_player: bool = e["told_by_player"]
	return already or (teller_alive and by_player and stage_of(e) >= LAST_STAGE and age(e, now) >= tuning.traced_h - EPSILON_H)


## The rumour that somebody passes on, or &"": the first whose stage the player has not heard, else any, by `roll` (0 to 1).
## One about the player is not told to their face again at a stage they have heard. `running`: in the order of the content,
## each {"id", "stage", "heard", "player"}.
static func heard(running: Array[Dictionary], roll: float) -> StringName:
	var again: Array[StringName] = []
	for r: Dictionary in running:
		var id: StringName = r["id"]
		var last_heard: int = r["heard"]
		var player: bool = r["player"]
		if last_heard != stage_of(r):
			return id
		if not player:
			again.append(id)
	if again.is_empty():
		return &""
	return again[clampi(int(roll * float(again.size())), 0, again.size() - 1)]


## The name after a night: of the rumours about the player at the last stage the heaviest, a tie keeping the name there is.
## `running` as above with "weight". &"" never takes a name away.
static func named(current: StringName, running: Array[Dictionary]) -> StringName:
	var best: StringName = current
	var best_score: int = 0
	for r: Dictionary in running:
		var player: bool = r["player"]
		if not player or stage_of(r) < LAST_STAGE:
			continue
		var weight: int = r["weight"]
		var score: int = weight * (stage_of(r) + 1)
		if score > best_score or (score == best_score and r["id"] == current):
			best = r["id"]
			best_score = score
	return best
