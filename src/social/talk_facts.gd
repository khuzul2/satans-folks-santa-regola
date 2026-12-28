class_name TalkFacts
extends RefCounted
## A value copy of what the conditions of a conversation may ask (studio/talk/plan.md). DialogueRules reads only this.

static var _tuning: TalkTuning = load(TalkTuning.PATH) as TalkTuning      # held: one that nobody holds is read from the disk each time

var flags: Dictionary[StringName, int] = {}
var items: Dictionary[StringName, int] = {}
var status: int = 0
var shadow: int = 1
var truths_found: Array[StringName] = []
var truths_spoken: Array[StringName] = []
var pennies: int = 0
var blood: float = 0.0
var hour: float = 0.0
var weather: int = Enums.Weather.CLEAR
var dead: Dictionary[StringName, bool] = {}
var obsessed_stage: int = 0                  # of the speaker
var deeds: Dictionary[StringName, bool] = {}     # committed at least once in this run
var by_hand: bool = false                     # the player killed the speaker: set for last words alone
var sins: Array[int] = []                     # index = Enums.Sin
var last_ceded: Array[float] = []             # absolute in-game hours, -1 = never
var mouth_level: int = 0                      # TalkTuning.own_mouth_level
var said: Array[Dictionary] = []              # RunState.said: read only
var rumours: Array[StringName] = []           # running
var traced: Array[StringName] = []            # ...and traced to the player
var known_as: StringName = &""
var may_tell_rumour: bool = true
var guilt: Array[StringName] = []             # kinds done and not yet told to the priest
var stains: Array[StringName] = []            # kinds said about the player
var brink: bool = false
var penance: int = 0                          # Masses owed
var seen_deeds: Array[StringName] = []          # done at least once before a witness


static func gather(npc_id: StringName) -> TalkFacts:
	var f: TalkFacts = TalkFacts.new()
	var state: GameState = Game.state
	f.flags = state.run.flags.duplicate()
	f.items = state.player.items.duplicate()
	f.status = Soul.status()
	f.shadow = Soul.shadow()
	f.sins = state.run.sins.duplicate()
	f.last_ceded = state.run.last_ceded.duplicate()
	f.mouth_level = _tuning.own_mouth_level
	f.said = state.run.said.duplicate()
	f.truths_found.assign(state.run.truths_found)
	f.truths_spoken.assign(state.run.truths_spoken)
	f.pennies = state.player.pennies
	f.blood = state.player.blood
	f.hour = Clock.now_hours()
	f.weather = state.time.weather
	for id: StringName in state.valley.dead_npcs:
		f.dead[id] = true
	for id: StringName in state.npcs:            # read only: a person nobody has asked about gets no state
		if not state.npcs[id].alive:
			f.dead[id] = true
	if state.npcs.has(npc_id):
		f.obsessed_stage = state.npcs[npc_id].obsessed_stage
	for key: String in state.run.deed_counts:    # "deed_id:subject_id"
		if state.run.deed_counts[key] > 0:
			f.deeds[StringName(key.get_slice(":", 0))] = true
	for id: StringName in state.run.rumours:
		if Rumours.is_running(id):
			f.rumours.append(id)
			if Rumours.is_traced(id):
				f.traced.append(id)
	f.known_as = state.run.known_as
	f.may_tell_rumour = Rumours.may_tell()
	f.guilt = Confessions.guilt()
	f.stains = Confessions.stains()
	f.brink = state.run.sins.any(func(s: int) -> bool: return SinRules.is_brink(s, Soul.sin_tuning))
	f.penance = state.run.penance
	f.seen_deeds = state.run.seen_deeds.duplicate()
	return f
