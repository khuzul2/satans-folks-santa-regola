class_name DuelTestBase
extends TestCase
## Shared by the duel-bot sim tests. One file per archetype so each runs in its own worker (a worker has a frame cap).

const COUNT: int = 20
const BASE_SEED: int = 100

var _root: Node
# game-design.md 8.9: the limits of the sims are those of Easy's enemies (today's, by definition) with today's stamina cost.
var sim_level: int = Difficulty.Level.EASY
var full_stamina_cost: bool = true


func after_each() -> void:
	Settings.difficulty = Difficulty.Level.MEDIUM
	Difficulty.forced = null
	if _root != null:
		_root.queue_free()
		_root = null


func _set_level() -> void:
	Settings.difficulty = sim_level
	Difficulty.forced = null
	if full_stamina_cost:
		var d: DifficultyDef = Difficulty.def_of(sim_level).duplicate() as DifficultyDef
		d.stamina_cost_mult = 1.0
		Difficulty.forced = d


func make_bot() -> DuelBot:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_set_level()
	Game.new_game(BASE_SEED)
	_root = Node.new()
	tree.root.add_child(_root)
	var bot: DuelBot = DuelBot.new()
	_root.add_child(bot)
	return bot


## 20 seeded duels; no script errors, every duel decided or timed out, numbers printed for the report.
func fight(archetype: StringName, enemies: int = 1) -> DuelBot.Summary:
	var bot: DuelBot = make_bot()
	bot.enemies_per_duel = enemies
	await bot.setup(_root)
	var results: Array[DuelBot.Result] = await bot.run_batch(archetype, COUNT, BASE_SEED)
	var s: DuelBot.Summary = DuelBot.summarize(results)
	print("[DUEL] summary %s x%d %s" % [archetype, enemies, JSON.stringify(s.to_dict())])
	assert_eq(s.duels, COUNT)
	assert_eq(s.errors, 0, "%s: no errors" % archetype)
	assert_eq(s.wins + s.losses + s.timeouts, COUNT, "every duel ended")
	bot.teardown()
	return s
