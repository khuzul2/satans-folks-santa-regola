class_name Difficulty
extends RefCounted
## The difficulty the player has chosen (game-design.md 8.9; Settings.difficulty). `now()` is read wherever a number is used.

enum Level { EASY, MEDIUM, HARD }

const PATHS: Array[String] = ["res://content/rules/difficulty_easy.tres", "res://content/rules/difficulty_medium.tres",
		"res://content/rules/difficulty_hard.tres"]
const BLOCK_CAP: float = 0.9

## Tests only: these numbers instead of the chosen level's (the duel and wave sims keep their own stamina cost).
static var forced: DifficultyDef = null
static var _cache: Array[DifficultyDef] = [null, null, null]     # kept: the numbers are read every tick


static func now() -> DifficultyDef:
	return forced if forced != null else def_of(Settings.difficulty)


static func def_of(level: int) -> DifficultyDef:
	var i: int = clampi(level, 0, PATHS.size() - 1)
	if _cache[i] == null:
		_cache[i] = load(PATHS[i]) as DifficultyDef
	return _cache[i]
