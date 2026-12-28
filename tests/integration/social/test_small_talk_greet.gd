extends AiTestBase
## Greetings (studio/talk/plan.md step 5) with a real body and a real player in the arena: who walks past is greeted, and how seldom.

const SPEAKER: StringName = &"amb_01"

var talks: TalkService
var small: SmallTalk
var speaker: CombatActor
var said: Array[StringName] = []


func _set_up() -> void:
	said.clear()
	await make_world()
	Clock.set_hour(12.0)
	talks = TalkService.new()
	root.add_child(talks)
	small = SmallTalk.new()
	root.add_child(small)
	speaker = _villager(Vector3(1.2, 0.05, -3.0))
	Bus.line_said.connect(_on_line)
	await frames(30)


func after_each() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Game.new_game(1)


func _on_line(_id: StringName, key: StringName) -> void:
	said.append(key)


func _villager(at: Vector3) -> CombatActor:
	var def: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = SPEAKER
	a.civil = true
	a.actor_def = def
	a.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	a.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	arena.add_child(a)
	a.global_position = at
	a.rotation.y = PI                              # faces +Z, where the player comes from
	return a


## From the origin, past the villager.
func _walk_past(t: String) -> void:
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	await frames(100)
	player.feed(PlayerCommand.new())
	await frames(10)
	assert_true(speaker.is_alive(), t)


## Time goes on for SmallTalk alone.
func _pass(seconds: float) -> void:
	small._physics_process(seconds)


func test_who_walks_past_is_greeted_and_seldom() -> void:
	await _set_up()
	assert_eq(said.size(), 0, "nobody greets who stands still")
	await _walk_past("first")
	assert_eq(said.size(), 1, "greeted")
	if said.is_empty():
		return
	assert_true(SmallTalkRules.is_small_talk(said[0]))
	_pass(10.0)
	await _walk_past("at once again")
	assert_eq(said.size(), 1)
	_pass(30.0)
	await _walk_past("the village may, this person may not")
	assert_eq(said.size(), 1)
	Clock.set_hour(18.5)
	player.wounds.since_combat_s = 0.0
	await _walk_past("in a fight")
	assert_eq(said.size(), 1)
	player.wounds.since_combat_s = 1000.0
	await _walk_past("six hours on")
	assert_eq(said.size(), 2)


func test_the_village_greets_once_in_a_while() -> void:
	await _set_up()
	await _walk_past("first")
	assert_eq(said.size(), 1)
	var other: CombatActor = _villager(Vector3(-1.2, 0.05, -3.0))
	other.actor_id = &"amb_02"
	await frames(30)
	await _walk_past("within 25 s")
	assert_eq(said.size(), 1)
	_pass(30.0)
	await _walk_past("later")
	assert_eq(said.size(), 2)


func test_pressing_says_one_line_and_waits() -> void:
	await _set_up()
	assert_true(small.speak(speaker))
	assert_eq(said.size(), 1)
	assert_null(talks.talk)
	assert_false(small.speak(speaker), "not again so soon")
	_pass(4.1)
	assert_true(small.speak(speaker))
	assert_eq(said.size(), 2)
	assert_ne(said[0], said[1])


func test_a_press_can_give_a_rumour_and_a_greeting_the_name() -> void:
	await _set_up()
	var tuning_of: RumourTuning = Rumours.tuning()
	var hear: float = tuning_of.hear_chance
	var named: float = tuning_of.name_greet_chance
	tuning_of.hear_chance = 1.0
	tuning_of.name_greet_chance = 1.0
	Rumours.start(&"rum_smith", false)
	assert_true(small.speak(speaker))
	assert_eq(said, [&"RUM_SMITH_TELL1"] as Array[StringName])
	Game.state.run.known_as = &"rum_fist"
	said.clear()
	_pass(40.0)
	await _walk_past("by name")
	assert_eq(said.size(), 1)
	assert_true(not said.is_empty() and String(said[0]).begins_with("RUM_FIST_GREET"), str(said))
	tuning_of.hear_chance = hear
	tuning_of.name_greet_chance = named


## Who has traced a rumour and not yet said so keeps their mouth shut.
func test_a_victim_who_knows_does_not_greet() -> void:
	await _set_up()
	await _walk_past("to be seen")
	speaker.actor_id = &"npc_blacksmith"
	small._greeted_h.clear()
	player.global_position = speaker.global_position + Vector3(0.0, 0.0, 2.0)
	assert_true(small._may_greet(speaker, player, talks), "as usual")
	Game.state.run.rumours[&"rum_smith"] = RumourRules.entry(Clock.absolute_hours(), true)
	Game.state.run.rumours[&"rum_smith"]["stage"] = RumourRules.LAST_STAGE
	Game.state.run.rumours[&"rum_smith"]["traced"] = true
	assert_false(small._may_greet(speaker, player, talks))
