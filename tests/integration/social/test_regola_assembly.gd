class_name TestRegolaAssembly
extends TestCase
## The Regola as it runs (studio/talk/plan.md step 7), with the villagers of the content on flat ground with the stand-in places:
## the one answer and the red one, the hands, what breaks it off, a load in the middle, and the words before and after.

const SCENE_HOUR: float = 11.5
const SETTLE: int = 200
const LIMIT: int = 6000
const BACK: float = 3.5
const SMITH: StringName = &"npc_blacksmith"

var _tree: SceneTree
var _stage: Node3D
var _director: VillageDirector
var _places: Dictionary[StringName, PlaceDef]
var _player: Player
var _talks: TalkService
var _regola: Regola
var _nodes: Array[Node] = []
var _lines: Array[StringName] = []
var _by: Array[StringName] = []
var _prompts: Array[int] = [0]
var _kept: Dictionary[StringName, float] = {}


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_lines.clear()
	_by.clear()
	_prompts[0] = 0
	var t: RegolaTuning = Regola.tuning()
	for field: StringName in [&"wait_s", &"letter_s", &"min_line_s", &"gap_s", &"hands_s", &"answer_s", &"release_gap_s"]:
		_kept[field] = t.get(field)
	t.wait_s = 30.0
	t.letter_s = 0.01
	t.min_line_s = 0.5
	t.gap_s = 0.1
	t.hands_s = 1.5
	t.answer_s = 3.0
	t.release_gap_s = 0.02
	Bus.line_said.connect(_on_line)
	Bus.focus_changed.connect(_on_focus)


func after_each() -> void:
	Engine.time_scale = 1.0
	Bus.line_said.disconnect(_on_line)
	Bus.focus_changed.disconnect(_on_focus)
	for field: StringName in _kept:
		Regola.tuning().set(field, _kept[field])
	_free()
	await _frames(5)
	Clock.set_dialogue(false)
	Game.new_game(1)


func _on_line(npc_id: StringName, key: StringName) -> void:
	_by.append(npc_id)
	_lines.append(key)


func _on_focus(key: StringName) -> void:
	if key == Regola.def().prompt_key:
		_prompts[0] += 1


func _free() -> void:
	for n: Node in _nodes:
		_tree.root.remove_child(n)
		n.queue_free()
	_nodes.clear()


func _add(n: Node, to: Node = null) -> void:
	if to == null:
		_tree.root.add_child(n)
		_nodes.append(n)
	else:
		to.add_child(n)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _until(done: Callable, limit: int = LIMIT) -> bool:
	for i: int in range(limit):
		if done.call():
			return true
		await _tree.physics_frame
	return false


func _village(hour: float = SCENE_HOUR) -> void:
	Game.state.time.day = Regola.tuning().day
	Clock.set_hour(hour)
	_places = VillageFixture.places()
	_stage = Node3D.new()
	_add(_stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 2.0, 600.0)
	shape.shape = box
	shape.position.y = -1.0
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	VillageFixture.doors(_stage, _places)
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	_add(_player, _stage)
	_player.global_position = Vector3(2.0, 0.05, 20.0)
	_player.feed(PlayerCommand.new())
	_director = VillageDirector.new()
	_director.places_override = _places
	_director.player = _player
	_stage.add_child(_director)
	_talks = TalkService.new()
	_add(_talks, _stage)
	_add(SmallTalk.new(), _stage)
	_regola = Regola.new()
	_add(_regola, _stage)
	await _frames(SETTLE)


## In front of who speaks, looking at them.
func _stand_before(id: StringName) -> void:
	var body: CombatActor = _director.body_of(id)
	var away: Vector3 = body.global_position - _regola.centre
	away.y = 0.0
	var at: Vector3 = body.global_position + Vector3(BACK, 0.0, 0.0)
	_player.global_position = Vector3(at.x, 0.05, at.z)
	var to: Vector3 = body.global_position + Vector3.UP * 1.5 - (_player.global_position + Vector3.UP * 1.6)
	_player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _press(actions: Array[StringName]) -> void:
	_player.feed(PlayerCommand.make(Vector2.ZERO, [], actions))
	await _frames(2)
	_player.feed(PlayerCommand.new())
	await _frames(2)


## Held under `robbed_blacksmith` up to the prompt after what the smith says.
func _to_the_smith() -> bool:
	Game.state.run.flags[&"robbed_blacksmith"] = 1
	_regola.start()
	Engine.time_scale = 2.0
	if not await _until(func() -> bool: return _regola.phase == Regola.Phase.SPEAK and _regola.speaking == SMITH and _regola.at > 0):
		return false
	Engine.time_scale = 1.0
	_stand_before(SMITH)
	return await _until(func() -> bool: return _regola.phase == Regola.Phase.WINDOW and _regola.speaking == SMITH, 600)


func _finished() -> bool:
	Engine.time_scale = 3.0
	var out: bool = await _until(func() -> bool: return _regola.phase == Regola.Phase.OFF)
	Engine.time_scale = 1.0
	return out


func _grown_speakers_only() -> void:
	for id: StringName in _by:
		assert_ne(Content.actor(id).age_group, Enums.AgeGroup.CHILD, "no child speaks: %s" % id)


func test_one_answer_turns_the_vote() -> void:
	await _village()
	Soul.add_standing(-55)
	assert_eq(Soul.status(), -1)
	assert_true(await _to_the_smith(), "the prompt after the smith")
	await _frames(3)
	assert_true(_prompts[0] > 0, "the prompt stands")
	await _press([InputActions.INTERACT])
	assert_not_null(_talks.talk, "the exchange is open")
	if _talks.talk == null:
		return
	var def: RegolaDef = Regola.def()
	var rows: Array[StringName] = _talks.talk.line.choice_keys
	assert_true(rows.has(&"REG_S_SMITH_ROBBED_TRUE") and rows.has(&"REG_S_SMITH_ROBBED_DENY") and rows.has(Talk.SILENCE_KEY)
			and rows.has(Talk.WALK_KEY), str(rows))
	assert_eq(Game.state.dialogue.npc_id, &"", "not a talk to be taken up")
	_talks.talk.choose(rows.find(&"REG_S_SMITH_ROBBED_TRUE"))
	assert_eq(Soul.status(), 0, "Standing is changed by it")
	await _frames(3)
	_talks.talk.confirm()
	await _frames(3)
	assert_null(_talks.talk, "over")
	var prompts: int = _prompts[0]
	assert_true(await _finished(), "it goes on to its end")
	assert_eq(_prompts[0], prompts, "one answer in the whole assembly")
	assert_true(Game.flag(Regola.FLAG_GUEST), "a guest after all")
	assert_false(Game.flag(Regola.FLAG_STRANGER))
	assert_true(_lines.has(def.hands_key) and _lines.has(def.consent[def.consent.size() - 1].text_key), str(_lines))
	_grown_speakers_only()


func test_silence_counts_as_nothing_and_a_refusal() -> void:
	await _village()
	Soul.add_standing(-55)
	assert_true(await _to_the_smith(), "the prompt after the smith")
	await _press([InputActions.INTERACT])
	assert_not_null(_talks.talk)
	if _talks.talk == null:
		return
	_talks.talk.choose(_talks.talk.line.choice_keys.find(Talk.SILENCE_KEY))
	await _frames(240)
	if _talks.talk != null:
		_talks.talk.confirm()
	await _frames(3)
	assert_eq(Soul.status(), -1, "nothing for silence")
	assert_true(await _finished())
	assert_true(Game.flag(Regola.FLAG_STRANGER) and Game.flag(Regola.FLAG_WHY))
	assert_eq(_regola.preface_for(Regola.INNKEEPER), Regola.def().why_innkeeper_key, "the innkeeper says why, once")
	_regola.prefaced(Regola.def().why_innkeeper_key)
	assert_eq(_regola.preface_for(Regola.INNKEEPER), &"")
	assert_false(Game.flag(Regola.FLAG_WHY))


func test_the_red_answer_turns_their_hand() -> void:
	await _village()
	assert_true(await _to_the_smith(), "the prompt after the smith")
	await _press([InputActions.INTERACT])
	assert_not_null(_talks.talk)
	if _talks.talk == null:
		return
	assert_eq(_talks.talk.line.cede_sin, Enums.Sin.PRIDE, "offered")
	var sins: int = Game.state.run.sins[Enums.Sin.PRIDE]
	_player.feed(PlayerCommand.make(Vector2.ZERO, [], []))
	await _frames(3)
	_player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE], []))
	await _frames(int(_talks.tuning.cede_hold_s * 60.0) + 20)
	_player.feed(PlayerCommand.new())
	assert_true(Game.state.run.sins[Enums.Sin.PRIDE] > sins, "it costs what it costs anywhere")
	await _frames(3)
	if _talks.talk != null:
		_talks.talk.confirm()
	Engine.time_scale = 2.0
	assert_true(await _until(func() -> bool: return _regola.at == _regola.statements.size() + 1), "the hands")
	await _frames(3)
	assert_true(_regola.raised.has(SMITH), "the smith is for it now: %s" % str(_regola.raised))
	assert_true(await _finished())
	assert_true(_lines.has(Regola.def().cede_after_key), "and says so")


func test_a_blow_breaks_it_off() -> void:
	await _village()
	_regola.start()
	var called: Array[StringName] = _regola.attendees.duplicate()
	assert_true(called.size() > 20, "called: %d" % called.size())
	assert_true(Regola.busy_with(called[0]))
	Engine.time_scale = 2.0
	assert_true(await _until(func() -> bool: return _regola.at > 0), "under way")
	Bus.player_wounded.emit(1, Enums.WoundTier.MINOR)
	assert_eq(_regola.phase, Regola.Phase.OFF)
	assert_false(Game.flag(Regola.FLAG_GUEST) or Game.flag(Regola.FLAG_STRANGER), "no verdict")
	assert_true(Game.flag(Regola.FLAG_NONE))
	assert_false(called.any(func(id: StringName) -> bool: return _director.is_summoned(id)), "all back to their day")
	_regola.start()
	assert_eq(_regola.phase, Regola.Phase.OFF, "not again")
	Clock.set_hour(Regola.tuning().afternoon_end_hour + 0.5)
	await _frames(5)
	assert_false(Game.flag(Regola.FLAG_NONE), "only that afternoon")


## The bell has called them, the player is far off and nobody is alarmed.
func _called() -> void:
	await _village()
	_regola.start()
	await _frames(30)
	assert_ne(_regola.phase, Regola.Phase.OFF, "called")


## Somebody of the ring who neither speaks nor calls.
func _listener() -> StringName:
	for id: StringName in _regola.attendees:
		if id != _regola.caller and not _regola.speakers.has(id) and _grown(id) and _director.body_of(id) != null:
			return id
	return &""


func _grown(id: StringName) -> bool:
	return Content.actor(id).age_group != Enums.AgeGroup.CHILD


func _assert_broken_off(called: Array[StringName]) -> void:
	assert_eq(_regola.phase, Regola.Phase.OFF, "broken off")
	assert_true(Game.flag(Regola.FLAG_NONE))
	assert_false(called.any(func(id: StringName) -> bool: return _director.is_summoned(id)), "all back to their day")


## Through Bus as the game sends it: a listener with other types is refused with no more than a line in the log.
func test_a_villager_who_is_hit_breaks_it_off() -> void:
	await _called()
	var called: Array[StringName] = _regola.attendees.duplicate()
	Bus.actor_damaged.emit(&"en_wolf_grey", HitResult.new())
	assert_ne(_regola.phase, Regola.Phase.OFF, "a wolf somewhere is none of theirs")
	Bus.actor_damaged.emit(_listener(), HitResult.new())
	_assert_broken_off(called)


func test_a_death_in_the_village_breaks_it_off() -> void:
	await _called()
	var called: Array[StringName] = _regola.attendees.duplicate()
	Bus.actor_died.emit(&"en_wolf_grey", &"player", 0)
	assert_ne(_regola.phase, Regola.Phase.OFF, "a wolf somewhere is none of theirs")
	Bus.actor_died.emit(_listener(), &"player", 0)
	_assert_broken_off(called)


## Nobody sees it, nobody is alarmed, no blow is told: the death alone ends it.
func test_a_villager_killed_quietly_breaks_it_off() -> void:
	await _called()
	var called: Array[StringName] = _regola.attendees.duplicate()
	var victim: StringName = _listener()
	assert_ne(victim, &"")
	var blow: HitInfo = HitInfo.new()
	blow.attacker_id = &"player"
	_director.body_of(victim).die(blow, null, &"player")
	_assert_broken_off(called)
	await _frames(10)
	assert_eq(_regola.phase, Regola.Phase.OFF)
	assert_true(Rumours.is_dead(victim), "and stays dead")
	assert_false(Game.flag(Regola.FLAG_GUEST) or Game.flag(Regola.FLAG_STRANGER), "no verdict")


func test_a_load_in_the_middle() -> void:
	await _village()
	_regola.start()
	Engine.time_scale = 2.0
	assert_true(await _until(func() -> bool: return _regola.at >= 2), "at the second statement")
	var at: int = _regola.at
	var speakers: Array[StringName] = _regola.speakers.duplicate()
	var run: String = JSON.stringify(Game.state.run.to_dict())
	_free()
	await _frames(5)
	Engine.time_scale = 1.0
	Game.new_game(1)
	Game.state.time.day = Regola.tuning().day
	var stored: Dictionary = JSON.parse_string(run)
	Game.state.run = RunState.from_dict(stored)
	_lines.clear()
	await _village(12.2)
	assert_true(await _until(func() -> bool: return _regola.phase != Regola.Phase.OFF, 900), "taken up")
	assert_eq(_regola.at >= at, true, "where it was: %d of %d" % [_regola.at, at])
	assert_eq(_regola.speakers, speakers)
	assert_true(await _finished())
	assert_eq(Game.state.run.regola.get("state", ""), "done")
	assert_true(Game.flag(Regola.FLAG_GUEST) or Game.flag(Regola.FLAG_STRANGER))
	assert_false(_lines.has(Regola.def().open[0].text_key), "not from the start again")


func test_a_player_far_away_hears_nothing_and_it_is_held() -> void:
	await _village()
	_player.global_position = Vector3(2.0, 0.05, 90.0)
	var money: int = Game.state.player.pennies
	_regola.start()
	assert_true(await _finished())
	for key: StringName in _lines:
		assert_false(RegolaRules.is_regola(key), "not heard: %s" % key)
	assert_true(Game.flag(Regola.FLAG_GUEST), "the same rules")
	assert_true(Game.flag(Regola.FLAG_GONE))
	assert_eq(Game.state.player.pennies, money, "only words change")
	Bus.line_said.emit(SMITH, Regola.def().gone_key)
	assert_false(Game.flag(Regola.FLAG_GONE), "said once")


func test_a_murder_seen_and_it_does_not_meet() -> void:
	await _village()
	Game.state.run.seen_deeds.append(Regola.tuning().murder_deeds[0])
	_regola.start()
	assert_eq(_regola.phase, Regola.Phase.OFF)
	assert_eq(Game.state.run.regola.get("held"), false)
	assert_true(Game.flag(Regola.FLAG_NONE))


func test_the_evening_before() -> void:
	await _village(19.0)
	Game.state.time.day = Regola.tuning().day - 1
	await _frames(3)
	assert_true(Game.flag(Regola.FLAG_EVE), "never met: anybody says it")
	Game.state.run.flags[Regola.MET_INNKEEPER] = 1
	await _frames(3)
	assert_false(Game.flag(Regola.FLAG_EVE), "the innkeeper will")
	assert_eq(_regola.preface_for(Regola.INNKEEPER), Regola.def().eve_key)
	assert_eq(_regola.preface_for(SMITH), &"")
	Game.state.valley.dead_npcs[Regola.INNKEEPER] = 1
	await _frames(3)
	assert_true(Game.flag(Regola.FLAG_EVE), "dead: anybody")
	Bus.line_said.emit(SMITH, Regola.def().eve_folk_key)
	await _frames(3)
	assert_false(Game.flag(Regola.FLAG_EVE), "once")


func test_the_talk_begins_with_the_preface() -> void:
	var def: DialogueDef = Content.get_def(TalkService.dialogue_for(Regola.INNKEEPER)) as DialogueDef
	var talk: Talk = Talk.new(def)
	talk.preface = Regola.def().eve_key
	talk.begin(&"")
	assert_eq(talk.line.text_key, Regola.def().eve_key, "before anything else")
	assert_true(talk.line.choice_keys.is_empty())
	talk.confirm()
	assert_ne(talk.line.text_key, Regola.def().eve_key, "then the talk")
	talk.close(&"left")
