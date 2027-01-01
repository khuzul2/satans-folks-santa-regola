extends Node
## Autoload Game (architecture.md 5, 9). Owns the single GameState. Rule of flow:
## each method changes state first, then emits on Bus.

var state: GameState = GameState.new()


func _ready() -> void:
	Rng.configure(state.valley.world_seed, state.valley.run_number)


func new_game(valley_seed: int) -> void:
	state = GameState.new()
	state.valley.world_seed = valley_seed
	Rng.configure(valley_seed, state.valley.run_number)
	var economy: EconomyTuning = load(PriceRules.ECONOMY_PATH) as EconomyTuning
	state.player.pennies = economy.start_pennies
	state.player.rent_paid_until = economy.rent_prepaid_nights - 1
	Clock.reset_to_start()   # opening clock (18:30, day 0) from clock.tres
	Log.info(&"game", &"new_game", {"seed": valley_seed})


# --- items ---

func has_item(id: StringName, count: int = 1) -> bool:
	return _held(id) >= count


func _held(id: StringName) -> int:
	if state.player.items.has(id):
		return state.player.items[id]
	return 0


func add_item(id: StringName, count: int) -> void:
	if count <= 0:
		return
	var total: int = _held(id) + count
	state.player.items[id] = total
	Bus.item_changed.emit(id, total)


func take_item(id: StringName, count: int) -> bool:
	if count <= 0 or not has_item(id, count):
		return false
	var left: int = state.player.items[id] - count
	if left == 0:
		state.player.items.erase(id)
	else:
		state.player.items[id] = left
	if state.player.weak.get(id, 0) > left:        # no note of a weak potion outlives the potion (ChestRules carries its own)
		if left > 0:
			state.player.weak[id] = left
		else:
			state.player.weak.erase(id)
	Bus.item_changed.emit(id, left)
	return true


func change_pennies(delta: int) -> bool:
	if state.player.pennies + delta < 0:
		return false
	state.player.pennies += delta
	return true


# --- body ---

func set_wounds(points: int, bleed_out_left_s: float) -> void:
	state.player.wound_points = clampi(points, 0, 9)
	state.player.bleed_out_left_s = maxf(bleed_out_left_s, 0.0)
	Bus.player_wounded.emit(state.player.wound_points, tier_of(state.player.wound_points))


func set_blood(amount: float) -> void:
	state.player.blood = maxf(amount, 0.0)


## Wound points to tier (game-design.md 5). Provisional home; the pure rule moves to src/rules/ in M2.
static func tier_of(points: int) -> Enums.WoundTier:
	if points <= 0:
		return Enums.WoundTier.UNHURT
	if points <= 2:
		return Enums.WoundTier.GLANCING
	if points <= 4:
		return Enums.WoundTier.MINOR
	if points <= 6:
		return Enums.WoundTier.MAJOR
	if points <= 8:
		return Enums.WoundTier.GRIEVOUS
	return Enums.WoundTier.DEAD


# --- world ---

func add_evidence(evidence: Evidence) -> void:
	if evidence.id == 0:
		var top: int = 0
		for e: Evidence in state.world.evidence:
			top = maxi(top, e.id)
		evidence.id = top + 1
	state.world.evidence.append(evidence)


## The state of a villager; created on first use.
func npc(id: StringName) -> NpcState:
	if not state.npcs.has(id):
		state.npcs[id] = NpcState.new()
	return state.npcs[id]


## `buried` false: a nameless body of a night ambush; it takes no grave (and calls nobody to one).
func kill_npc(id: StringName, killer_id: StringName, witnesses: int, buried: bool = true) -> void:
	if Settings.protects(ChildRules.def_of(id)):
		return                                       # whoever asks: a protected child does not die
	var n: NpcState = npc(id)
	if not n.alive:
		return
	n.alive = false
	n.died_day = Clock.day()
	state.valley.dead_npcs[id] = n.died_day
	if killer_id == &"player" and buried:                # LOOK-5: a burial the next morning
		var kind: BurialRules.Kind = BurialRules.kind_of(id)
		BurialRules.count_death(state.valley.burial_days, state.valley.burial_counts, n.died_day, kind)
		BurialRules.record(state.valley.burial_days, n.died_day, kind)
	Bus.actor_died.emit(id, killer_id, witnesses)


func flag(id: StringName) -> bool:
	return state.run.flags.has(id) and state.run.flags[id] != 0


func set_flag(id: StringName, value: bool = true) -> void:
	if value:
		state.run.flags[id] = 1
	else:
		state.run.flags.erase(id)


func end_run(cause: Enums.RunEnd) -> void:
	state.valley.ended_by = int(cause)
	if cause == Enums.RunEnd.DEATH:
		state.valley.deaths += 1
	Log.info(&"game", &"run_ended", {"cause": int(cause)})
	Bus.run_ended.emit(cause)
