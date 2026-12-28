class_name Talk
extends RefCounted
## One conversation, without a scene (studio/talk/plan.md). It says what the node says, applies what a line or an answer does,
## and writes where it stands into Game.state.dialogue (not for a talk of the dream). TalkService opens and closes it in the game.

signal line_shown(line: TalkLine)
signal closed(reason: StringName)            # &"end", &"left", &"enough", &"harm", &"surrender", &"forced"
signal answered(key: StringName)             # the player said this: an answer as it stood on screen, or the one a sin forced
signal served(service: StringName)           # a service is done and paid for (the herbalist's healing)
signal silence_begun                         # "Say nothing..." was taken: the line stays, nothing counts for a while

## Effects of a Cede that last "until used": the forced answer uses them up.
const SPENT_BY_THE_ANSWER: Array[StringName] = [CedeRules.LUST_FORCE, CedeRules.PRIDE_INTIMIDATION, CedeRules.AVARICE_SURGE]
const DEED_WITNESSES: int = 1                # the one spoken to
const LEAVE_KEY: StringName = &"SHOP_LEAVE"  # the last row of every counter
const STOP_KEY: StringName = &"SHOP_STOP"    # the only row while the player is being healed
const SILENCE_KEY: StringName = &"TALK_SILENCE"      # the two standing rows under the answers of a line
const WALK_KEY: StringName = &"TALK_LEAVE"
const STANDING_ROWS: int = 2
const SAID_KEPT: int = 300                   # answers remembered in a run

var line: TalkLine = null
var selected: int = 0
var healing_left_s: float = 0.0              # > 0: the talk holds the player at a service
var preface: StringName = &""                # said before the start of the talk, once (the Regola)

var _def: DialogueDef
var _position: Vector3
var _node: DialogueNode
var _choices: Array[DialogueChoice] = []
var _forced: DialogueChoice = null           # the answer a sin offers on this line
var _over: bool = false
var _ceding: bool = false
var _offers: Array[ShopOffer] = []           # the rows of the counter on screen
var _pending: ShopOffer = null               # what was too dear; not saved
var _pending_shop: ShopDef = null
var _pending_node: StringName = &""          # the node in which it may still be forced
var _counter_node: StringName = &""          # where it was asked for
var _service: ShopOffer = null               # being served
var _service_shop: ShopDef = null
var _service_cost: int = 0
var _tuning: TalkTuning = load(TalkTuning.PATH) as TalkTuning
var _silence_left_s: float = 0.0
var _had_enough: bool = false                # the line on screen is the last one: they have had enough
var _worded: DialogueChoice = null           # the one answer on screen that a sin words, and
var _worded_sin: int = -1                    # ...which
var _on_screen: Array[StringName] = []       # the keys of the answers as they are shown, in the order of _choices
var _voiced: Dictionary[StringName, StringName] = {}    # node id -> what Satan said over it in this talk


func _init(def: DialogueDef, at: Vector3 = Vector3.ZERO) -> void:
	_def = def
	_position = at


## &"" = from the start; a node id = take up there: what that line does is not done again.
func begin(at_node: StringName = &"") -> void:
	if _over or line != null:
		return
	if at_node == &"":
		if preface != &"":
			var first: DialogueNode = DialogueNode.new()
			first.text_key = preface
			first.next_id = _def.start_id
			_show(first)
		else:
			_go(_def.start_id)
		return
	var node: DialogueNode = DialogueRules.resolve(_def, at_node, TalkFacts.gather(_def.npc_id))
	if node == null:
		close(&"end")
		return
	_show(node)


## The wheel: round and round the answers.
func select(step: int) -> void:
	if line != null and not line.paused and not line.choice_keys.is_empty():
		selected = posmod(selected + step, line.choice_keys.size())


func confirm() -> void:
	if line == null or line.paused:
		return
	if _had_enough:
		close(&"enough")
	elif line.choice_keys.is_empty():
		_go(_node.next_id)
	else:
		choose(selected)


func choose(index: int) -> void:
	if line == null or line.paused or index < 0 or index >= line.choice_keys.size():
		return
	if healing_left_s > 0.0:
		_stop_service()
		return
	if line.counter:
		_choose_row(index)
		return
	if line.standing > 0 and index >= _choices.size():
		if index == _choices.size():
			_say_nothing()
		else:
			close(&"left")
		return
	var choice: DialogueChoice = _choices[index]
	var next: StringName = choice.next_id
	if choice == _worded:
		next = choice.by_sin_next.get(_worded_sin, next)
	_record(_on_screen[index])
	answered.emit(_on_screen[index])
	_apply(choice.effects)
	if not _over:
		_go(next)


## Why the red prompt is up, for Soul; null when this line tempts nobody.
func cede_context() -> CedeContext:
	if _forced == null or (line != null and line.paused):
		return null
	return _context(_forced)


## The hold is complete: the answer that the sin forces is given.
func cede() -> CedeResult:
	var refused: CedeResult = CedeResult.new()
	refused.refusal = Enums.CedeRefusal.NO_USE
	if line == null or line.paused or _forced == null:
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
			_record(choice.text_key)
			answered.emit(choice.text_key)
			if choice.buys:
				_force_sale(choice)
			else:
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
	_on_screen.clear()
	_worded = null
	_offers.clear()
	_forced = null
	_pending = null
	healing_left_s = 0.0                     # left early: nothing was paid
	_service = null
	if not _def.dream and _def.box == &"" and not _def.assembly and Game.state.dialogue.npc_id == _def.npc_id:
		Game.state.dialogue = DialogueState.new()
	closed.emit(reason)


func is_open() -> bool:
	return line != null


## Real time passing: a silence, or the player held at a service.
func tick(delta: float) -> void:
	if line != null and line.paused:
		_silence_left_s -= delta
		if _silence_left_s <= 0.0001:
			_end_silence()
		return
	if healing_left_s <= 0.0 or line == null:
		return
	healing_left_s -= delta
	if healing_left_s > 0.0:
		return
	healing_left_s = 0.0
	var offer: ShopOffer = _service
	_service = null
	if Shop.buy(_service_shop, offer, _service_cost):
		served.emit(offer.service)
	if not _over:
		_show(_node)


## The pause is the same whatever comes of it: what comes is only looked at when it is over.
func _say_nothing() -> void:
	_silence_left_s = _tuning.silence_s
	line.paused = true
	silence_begun.emit()


func _end_silence() -> void:
	line.paused = false
	_record(SILENCE_KEY)
	if _node.silence_id != &"":
		_go(_node.silence_id)
		return
	if _def.box != &"":                                  # a voice in the box is not shut: it is over
		close(&"end")
		return
	if _def.dream:                           # nobody is shut out in a dream, and its people by day know nothing of it
		close(&"enough")
		return
	Game.npc(_def.npc_id).shut_until = DialogueRules.next_bell(Clock.absolute_hours(), Clock.now_hours(), Clock.tuning)
	_had_enough = true
	if _def.enough_key == &"":
		close(&"enough")
		return
	var parting: DialogueNode = DialogueNode.new()
	parting.text_key = _def.enough_key
	_show(parting)


## What was answered, and what else could have been (read by nothing yet). Not in a dream.
func _record(key: StringName) -> void:
	if _def.dream:
		return
	var others: Array[String] = []
	for shown: StringName in _on_screen:
		if shown != key:
			others.append(String(shown))
	var said: Array[Dictionary] = Game.state.run.said
	said.append({"npc": String(_def.npc_id), "node": String(_node.id), "key": String(key), "left": others,
			"at": Clock.absolute_hours()})
	while said.size() > SAID_KEPT:
		said.remove_at(0)


func _choose_row(index: int) -> void:
	if index >= _offers.size():
		_go(_node.next_id)
		return
	var offer: ShopOffer = _offers[index]
	var shop: ShopDef = Shop.def(_node.shop_id)
	var cost: int = Shop.price_today(offer, shop.npc_id)
	if Game.state.player.pennies >= cost:
		selected = index
		_sell(shop, offer, cost)
	elif _node.poor_id != &"":
		var poor: DialogueNode = DialogueRules.resolve(_def, _node.poor_id, TalkFacts.gather(_def.npc_id))
		_pending = offer
		_pending_shop = shop
		_pending_node = poor.id if poor != null else &""
		_counter_node = _node.id
		_go(_node.poor_id)


## Buying keeps the counter open; a service holds it until it is done.
func _sell(shop: ShopDef, offer: ShopOffer, cost: int) -> void:
	if offer.service != &"":
		_service = offer
		_service_shop = shop
		_service_cost = cost
		healing_left_s = Shop.economy().heal_herbalist_s
		selected = 0
		_show(_node)
		return
	var row: int = selected
	Shop.buy(shop, offer, cost)
	if not _over:
		_show(_node)
		selected = mini(row, line.choice_keys.size() - 1)


func _stop_service() -> void:
	healing_left_s = 0.0
	_service = null
	_go(_node.next_id)


## Avarice buys what was too dear, at the forced price. A service is then given at the counter it was asked at.
func _force_sale(choice: DialogueChoice) -> void:
	var offer: ShopOffer = _pending
	var shop: ShopDef = _pending_shop
	var cost: int = Shop.forced_today(offer, shop.npc_id)
	_pending = null
	_apply(choice.effects)
	if _over:
		return
	if offer.service != &"":
		_go(_counter_node)
		if line != null and line.counter:
			_sell(shop, offer, cost)
		return
	Shop.buy(shop, offer, cost)
	if not _over:
		_go(choice.next_id)


## A sale can be forced only of what is still pending here, and only with the money for it.
func _can_force() -> bool:
	return _pending != null and _node.id == _pending_node and Shop.offered(_pending_shop, _pending) \
			and not Shop.refuses(_pending_shop) and Game.state.player.pennies >= Shop.forced_today(_pending, _pending_shop.npc_id)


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
	_offers.clear()
	selected = 0
	_word_one(facts)
	_on_screen.clear()
	for c: DialogueChoice in _choices:
		_on_screen.append(c.by_sin[_worded_sin] if c == _worded else c.text_key)
	if node.id != _pending_node:
		_pending = null
	var shown: TalkLine = TalkLine.new()
	shown.npc_id = _def.npc_id
	if _def.name_key != &"":
		shown.name_key = _def.name_key
	elif Content.has_def(_def.npc_id):
		shown.name_key = Content.actor(_def.npc_id).name_key
	shown.text_key = node.text_key
	if node.shop_id != &"":
		_fill_counter(node, shown)
	else:
		shown.choice_keys.append_array(_on_screen)
		if not node.choices.is_empty():     # the way out, even when no answer's conditions hold
			shown.choice_keys.append(SILENCE_KEY)
			shown.choice_keys.append(WALK_KEY)
			shown.standing = STANDING_ROWS
	_forced = null
	var forced: DialogueChoice = null if _def.dream or not _may_tempt() else DialogueRules.cede_choice(node, facts)
	if forced != null and forced.buys and not _can_force():
		forced = null
	if forced != null and Soul.can_cede(forced.cede_sin as Enums.Sin, _context(forced)) == Enums.CedeRefusal.NONE:
		_forced = forced
		shown.cede_sin = forced.cede_sin
		shown.whisper_key = forced.whisper_key
	var voice: StringName = &"" if _def.dream or _had_enough or _forced != null else _voice_over(node, facts)
	if voice != &"":
		shown.whisper_key = voice                        # no red prompt: cede_sin stays -1
	line = shown
	if _had_enough:                                      # they are shut now: nothing to take up after a load
		Game.state.dialogue = DialogueState.new()
	elif not _def.dream and _def.box == &"" and not _def.assembly and node.id != &"":     # these are not taken up after a load
		Game.state.dialogue.npc_id = _def.npc_id
		Game.state.dialogue.node_id = node.id
		Game.state.dialogue.voice_key = voice
	line_shown.emit(shown)


## The sin that words an answer (DialogueRules.speaking_sin) takes the first answer on screen that has its words.
func _word_one(facts: TalkFacts) -> void:
	_worded = null
	_worded_sin = -1
	if _def.dream or _def.box != &"":                 # through the lattice the sins word nothing
		return
	var sin_id: int = DialogueRules.speaking_sin(facts)
	if sin_id < 0 or (sin_id == Enums.Sin.LUST and not _may_tempt()):
		return
	for c: DialogueChoice in _choices:
		if c.by_sin.has(sin_id):
			_worded = c
			_worded_sin = sin_id
			return


## What Satan says over this line, or &"". A line shown again, or taken up after a load, has the same and costs nothing.
func _voice_over(node: DialogueNode, facts: TalkFacts) -> StringName:
	if node.voice.is_empty():
		return &""
	if not _voiced.has(node.id):
		var saved: DialogueState = Game.state.dialogue
		var key: StringName = &""
		if saved.npc_id == _def.npc_id and saved.node_id == node.id \
				and node.voice.any(func(v: VoiceLine) -> bool: return v.text_key == saved.voice_key):
			key = saved.voice_key
		elif SatanVoice.current() != null:
			key = SatanVoice.current().for_line(node.voice, facts)
		if key == &"":
			return &""
		_voiced[node.id] = key
	return _voiced[node.id]


## The rows of a counter: what the shop sells today, then the way out. While a service runs, only the way to stop it.
func _fill_counter(node: DialogueNode, shown: TalkLine) -> void:
	shown.counter = true
	if healing_left_s > 0.0:
		shown.choice_keys.append(STOP_KEY)
		return
	var shop: ShopDef = Shop.def(node.shop_id)
	if shop != null:
		_offers = Shop.offers_now(shop)
	for o: ShopOffer in _offers:
		shown.choice_keys.append(Shop.name_key(o))
		shown.counts.append(o.count)
		shown.prices.append(Shop.price_today(o, shop.npc_id))
	shown.choice_keys.append(LEAVE_KEY)


func _may_tempt() -> bool:
	return _def.box == &"" and Content.has_def(_def.npc_id) and CedeRules.talk_target_allowed(Content.actor(_def.npc_id))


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
		elif e is EffConfess:
			Confessions.confess((e as EffConfess).kind)
		elif e is EffGrace:
			Confessions.grant_grace()
		elif e is EffPenance:
			Confessions.owe((e as EffPenance).masses)
		elif e is EffUnburden:
			Confessions.unburden((e as EffUnburden).kind)
		elif e is EffByMorning:
			Confessions.by_morning((e as EffByMorning).lie)
		elif e is EffRumour:
			Rumours.tell((e as EffRumour).rumour_id)
		elif e is EffEndRumour:
			Rumours.end((e as EffEndRumour).rumour_id)
		elif e is EffStanding:
			Soul.add_standing((e as EffStanding).delta_hundredths)
		elif e is EffDeed:
			var deed: EffDeed = e as EffDeed
			Soul.commit_deed(deed.deed_id, _position, DEED_WITNESSES, deed.subject_id)
		elif e is EffFindTruth:
			Soul.find_truth((e as EffFindTruth).truth_id)
		elif e is EffSpeakTruth:
			Soul.speak_truth((e as EffSpeakTruth).truth_id, _def.npc_id)
