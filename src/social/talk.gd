class_name Talk
extends RefCounted
## One conversation, without a scene (studio/talk/plan.md). It says what the node says, applies what a line or an answer does,
## and writes where it stands into Game.state.dialogue (not for a talk of the dream). TalkService opens and closes it in the game.

signal line_shown(line: TalkLine)
signal closed(reason: StringName)
signal served(service: StringName)           # a service is done and paid for (the herbalist's healing)

## Effects of a Cede that last "until used": the forced answer uses them up.
const SPENT_BY_THE_ANSWER: Array[StringName] = [CedeRules.LUST_FORCE, CedeRules.PRIDE_INTIMIDATION, CedeRules.AVARICE_SURGE]
const DEED_WITNESSES: int = 1                # the one spoken to
const LEAVE_KEY: StringName = &"SHOP_LEAVE"  # the last row of every counter
const STOP_KEY: StringName = &"SHOP_STOP"    # the only row while the player is being healed

var line: TalkLine = null
var selected: int = 0
var healing_left_s: float = 0.0              # > 0: the talk holds the player at a service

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
	if line != null and not line.choice_keys.is_empty():
		selected = posmod(selected + step, line.choice_keys.size())


func confirm() -> void:
	if line == null:
		return
	if line.choice_keys.is_empty():
		_go(_node.next_id)
	else:
		choose(selected)


func choose(index: int) -> void:
	if line == null or index < 0 or index >= line.choice_keys.size():
		return
	if healing_left_s > 0.0:
		_stop_service()
		return
	if line.counter:
		_choose_row(index)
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
	_offers.clear()
	_forced = null
	_pending = null
	healing_left_s = 0.0                     # left early: nothing was paid
	_service = null
	if not _def.dream and Game.state.dialogue.npc_id == _def.npc_id:
		Game.state.dialogue = DialogueState.new()
	closed.emit(reason)


func is_open() -> bool:
	return line != null


## Real time passing while the player is held at a service.
func tick(delta: float) -> void:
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


func _choose_row(index: int) -> void:
	if index >= _offers.size():
		_go(_node.next_id)
		return
	var offer: ShopOffer = _offers[index]
	var shop: ShopDef = Shop.def(_node.shop_id)
	var cost: int = Shop.price_today(offer)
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
	var cost: int = Shop.forced_today(offer)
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
			and not Shop.refuses(_pending_shop) and Game.state.player.pennies >= Shop.forced_today(_pending)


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
		for c: DialogueChoice in _choices:
			shown.choice_keys.append(c.text_key)
	_forced = null
	var forced: DialogueChoice = null if _def.dream or not _may_tempt() else DialogueRules.cede_choice(node, facts)
	if forced != null and forced.buys and not _can_force():
		forced = null
	if forced != null and Soul.can_cede(forced.cede_sin as Enums.Sin, _context(forced)) == Enums.CedeRefusal.NONE:
		_forced = forced
		shown.cede_sin = forced.cede_sin
		shown.whisper_key = forced.whisper_key
	line = shown
	if not _def.dream:
		Game.state.dialogue.npc_id = _def.npc_id
		Game.state.dialogue.node_id = node.id
	line_shown.emit(shown)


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
		shown.prices.append(Shop.price_today(o))
	shown.choice_keys.append(LEAVE_KEY)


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
