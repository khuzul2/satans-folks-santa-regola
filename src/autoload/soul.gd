extends Node
## Autoload Soul (architecture.md 5.2). Stub with the exact signatures; every body marked
## `# M3-03` is replaced by the real rules (src/rules/) in that task. Values returned are safe.

const STATS: Array[StringName] = [
	&"melee_damage", &"stagger_taken", &"stamina_regen", &"sprint_speed", &"footstep_noise",
	&"bleed_rate", &"bandage_time", &"lockpick_time", &"detection", &"price",
]


func commit_deed(id: StringName, position: Vector3, witnesses: int, subject_id: StringName = &"") -> void:
	Log.info(&"soul", &"commit_deed_stub", {"id": id, "pos": position, "witnesses": witnesses, "subject": subject_id})   # M3-03


func can_cede(_sin_id: Enums.Sin, _context: CedeContext) -> Enums.CedeRefusal:
	return Enums.CedeRefusal.NO_USE   # M3-03


func cede(_sin_id: Enums.Sin, _context: CedeContext, _forced: bool = false) -> CedeResult:
	var r: CedeResult = CedeResult.new()   # M3-03
	r.ok = false
	r.refusal = Enums.CedeRefusal.NO_USE
	return r


func sin_value(sin_id: Enums.Sin) -> int:
	return Game.state.run.sins[int(sin_id)]


func total_sin() -> int:
	var total: int = 0
	for s: int in Game.state.run.sins:
		total += s
	return total


func shadow() -> int:
	return Game.state.run.shadow_start   # M3-03


func status() -> int:
	return 0   # M3-03


func marks() -> Dictionary[StringName, int]:
	return Game.state.run.marks


func grant_mark(mark_id: StringName) -> void:
	var stage: int = 1   # M3-03
	if Game.state.run.marks.has(mark_id):
		stage = maxi(Game.state.run.marks[mark_id], 1)
	Game.state.run.marks[mark_id] = stage
	Bus.mark_gained.emit(mark_id, stage)


func grant_random_mark() -> void:
	Log.info(&"soul", &"grant_random_mark_stub")   # M3-03


func begin_temptation(_sin_id: Enums.Sin, _context: CedeContext) -> bool:
	return false   # M3-03


func resolve_temptation(_passed: bool) -> void:
	pass   # M3-03


func find_truth(truth_id: StringName) -> void:
	if not Game.state.run.truths_found.has(truth_id):   # M3-03
		Game.state.run.truths_found.append(truth_id)
		Bus.truth_found.emit(truth_id)


func speak_truth(truth_id: StringName, elder_id: StringName) -> void:
	if not Game.state.run.truths_spoken.has(truth_id):   # M3-03
		Game.state.run.truths_spoken.append(truth_id)
		Bus.truth_spoken.emit(truth_id, elder_id)


func begin_ending(_ending: Enums.Ending) -> bool:
	return false   # M3-03


## Product of all marks, sins, Status and Cede effects. An unknown stat is an error, not 1.0.
func modifier(stat: StringName) -> float:
	if not STATS.has(stat):
		Log.error(&"soul", &"unknown_stat", {"stat": stat})
		push_error("Soul.modifier: unknown stat '%s'" % stat)
		return 1.0
	return 1.0   # M3-03


# --- DEBUG ONLY (M0-15): entry points for the debug console (architecture.md 12.4). M3-03 keeps or replaces them. ---

## DEBUG ONLY. Sets the Shadow level directly (points follow the thresholds) and announces it.
func debug_set_shadow(level: int) -> void:
	var rules: ShadowTuning = load("res://content/rules/shadow.tres") as ShadowTuning
	var old_level: int = shadow()
	var lv: int = clampi(level, rules.start_level, rules.max_level)
	Game.state.run.shadow_start = lv
	Game.state.run.shadow_points = ShadowRules.points_for_level(lv, rules)
	Bus.shadow_changed.emit(old_level, lv)


## DEBUG ONLY. Sets one Sin to `value` (0 to 6).
func debug_set_sin(sin_id: Enums.Sin, value: int) -> void:
	Game.state.run.sins[int(sin_id)] = clampi(value, 0, 6)
