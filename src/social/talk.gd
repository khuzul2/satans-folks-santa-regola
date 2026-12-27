class_name Talk
extends RefCounted
## One conversation, without a scene (studio/talk/plan.md). It says what the node says, applies what a line or an answer does,
## and writes where it stands into Game.state.dialogue (not for a talk of the dream). TalkService opens and closes it in the game.

signal line_shown(line: TalkLine)
signal closed(reason: StringName)

## Effects of a Cede that last "until used": the forced answer uses them up.
const SPENT_BY_THE_ANSWER: Array[StringName] = [CedeRules.LUST_FORCE, CedeRules.PRIDE_INTIMIDATION, CedeRules.AVARICE_SURGE]
const DEED_WITNESSES: int = 1                # the one spoken to

var line: TalkLine = null
var selected: int = 0

var _def: DialogueDef
var _position: Vector3
var _node: DialogueNode
var _choices: Array[DialogueChoice] = []
var _forced: DialogueChoice = null           # the answer a sin offers on this line
var _over: bool = false
var _ceding: bool = false


func _init(def: DialogueDef, at: Vector3 = Vector3.ZERO) -> void:
	_def = def
	_position = at


## &"" = from the start; a node id = take up there: what that line does is not done again.
func begin(at_node: StringName = &"") -> void:
	if _over or line != null:
		return
	if at_node == &"":
		_go(_def.start_id)
		return
	var node: DialogueNode = DialogueRules.resolve(_def, at_node, TalkFacts.gather(_def.npc_id))
	if node == null:
		close(&"end")
		return
	_show(node)


## The wheel: round and round the answers.
func select(step: int) -> void:
	if line != null and not _choices.is_empty():
		selected = posmod(selected + step, _choices.size())


func confirm() -> void:
	if line == null:
		return
	if _choices.is_empty():
		_go(_node.next_id)
	else:
		choose(selected)


func choose(index: int) -> void:
	if line == null or index < 0 or index >= _choices.size():
		return
	var choice: DialogueChoice = _choices[index]
	_apply(choice.effects)
	if not _over:
		_go(choice.next_id)


## Why the red prompt is up, for Soul; null when this line tempts nobody.
func cede_context() -> CedeContext:
	if _forced == null:
		return null
	return _context(_forced)


## The hold is complete: the answer that the sin forces is given.
func cede() -> CedeResult:
	var refused: CedeResult = CedeResult.new()
	refused.refusal = Enums.CedeRefusal.NO_USE
	if line == null or _forced == null:
		return refused
	var choice: DialogueChoice = _forced
	_ceding = true
	var r: CedeResult = Soul.cede(choice.cede_sin as Enums.Sin, _context(choice))
	if r.ok:
		if r.surrendered:
			close(&"surrender")
		else:
			if SPENT_BY_THE_ANSWER.has(r.effect_id):
				Soul.consume_effect(r.effect_id)
			_forced = null
			_apply(choice.effects)
			if not _over:
				_go(choice.next_id)
	_ceding = false
	return r


## From outside, at any moment; twice is harmless.
func close(reason: StringName) -> void:
	if _over:
		return
	_over = true
	if _ceding and reason == &"forced":
		reason = &"surrender"                # the run ended under the Cede itself
	line = null
	_choices.clear()
	_forced = null
	if not _def.dream and Game.state.dialogue.npc_id == _def.npc_id:
		Game.state.dialogue = DialogueState.new()
	closed.emit(reason)


func is_open() -> bool:
	return line != null


func _go(node_id: StringName) -> void:
	var node: DialogueNode = DialogueRules.resolve(_def, node_id, TalkFacts.gather(_def.npc_id))
	if node == null:
		close(&"end")
		return
	_apply(node.effects)
	if not _over:
		_show(node)


func _show(node: DialogueNode) -> void:
	var facts: TalkFacts = TalkFacts.gather(_def.npc_id)
	_node = node
	_choices = DialogueRules.visible_choices(node, facts)
	selected = 0
	var shown: TalkLine = TalkLine.new()
	shown.npc_id = _def.npc_id
	if Content.has_def(_def.npc_id):
		shown.name_key = Content.actor(_def.npc_id).name_key
	shown.text_key = node.text_key
	for c: DialogueChoice in _choices:
		shown.choice_keys.append(c.text_key)
	_forced = null
	var forced: DialogueChoice = null if _def.dream or not _may_tempt() else DialogueRules.cede_choice(node, facts)
	if forced != null and Soul.can_cede(forced.cede_sin as Enums.Sin, _context(forced)) == Enums.CedeRefusal.NONE:
		_forced = forced
		shown.cede_sin = forced.cede_sin
		shown.whisper_key = forced.whisper_key
	line = shown
	if not _def.dream:
		Game.state.dialogue.npc_id = _def.npc_id
		Game.state.dialogue.node_id = node.id
	line_shown.emit(shown)


func _may_tempt() -> bool:
	return Content.has_def(_def.npc_id) and CedeRules.talk_target_allowed(Content.actor(_def.npc_id))


func _context(choice: DialogueChoice) -> CedeContext:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.DIALOGUE
	ctx.position = _position
	ctx.target_id = _def.npc_id
	ctx.choice_id = choice.text_key
	return ctx


## In the dream nothing that is done counts: no deed, no Standing, no Truth.
func _apply(effects: Array[Eff]) -> void:
	for e: Eff in effects:
		if _over:
			return                           # something that the last effect did has ended the talk
		if e is EffFlag:
			var flag: EffFlag = e as EffFlag
			if flag.value == 0:
				Game.set_flag(flag.flag, false)
			else:
				Game.state.run.flags[flag.flag] = flag.value
		elif e is EffGiveItem:
			var give: EffGiveItem = e as EffGiveItem
			if give.count > 0:
				Game.add_item(give.item_id, give.count)
			else:
				var held: int = Game.state.player.items.get(give.item_id, 0)
				Game.take_item(give.item_id, mini(-give.count, held))
		elif e is EffPennies:
			Game.change_pennies((e as EffPennies).delta)
		elif _def.dream:
			continue
		elif e is EffStanding:
			Soul.add_standing((e as EffStanding).delta_hundredths)
		elif e is EffDeed:
			var deed: EffDeed = e as EffDeed
			Soul.commit_deed(deed.deed_id, _position, DEED_WITNESSES, deed.subject_id)
		elif e is EffFindTruth:
			Soul.find_truth((e as EffFindTruth).truth_id)
		elif e is EffSpeakTruth:
			Soul.speak_truth((e as EffSpeakTruth).truth_id, _def.npc_id)
