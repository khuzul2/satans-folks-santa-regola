class_name Craft
extends RefCounted
## Potions in the running game (game-design.md 9.1, studio/craft/plan.md): what the player knows, brews and uses. Statics over
## Game.state; the arithmetic is CraftRules'.

const COAT: StringName = &"coat"
const DRESS: StringName = &"dress"
const DRINK: StringName = &"drink"
## RunState.flags: the effect second (Soul.effect_seconds) until which the tincture holds. A flag and not one of the run's
## `effects`, so that nothing that counts what a Cede started ever sees it.
const TINCTURE_UNTIL: StringName = &"tincture_until"

static var _tuning: CraftTuning = null


static func tuning() -> CraftTuning:
	if _tuning == null:
		_tuning = load(CraftTuning.PATH) as CraftTuning
	return _tuning


## The recipes known, in the order they were learned.
static func known() -> Array[StringName]:
	return Game.state.run.recipes


## Learns a recipe; nothing happens when it is known.
static func learn(recipe_id: StringName) -> void:
	if not Game.state.run.recipes.has(recipe_id):
		Game.state.run.recipes.append(recipe_id)


## What the player does not carry enough of for one brew: ingredient -> how many are missing. Empty = it can be brewed.
static func lacking(recipe: RecipeDef) -> Dictionary[StringName, int]:
	return CraftRules.lacking(recipe.inputs, Game.state.player.items)


## Takes the ingredients. False (and nothing taken) when something is lacking.
static func take_inputs(recipe: RecipeDef) -> bool:
	if not lacking(recipe).is_empty():
		return false
	for id: StringName in recipe.inputs:
		Game.take_item(id, recipe.inputs[id])
	return true


## Whether what one brew gives still fits into the pockets (the item's stack).
static func fits(recipe: RecipeDef) -> bool:
	if not Content.has_def(recipe.output_id):
		return true
	return ChestRules.room(recipe.output_id) >= recipe.yield_count


## The brew is done with `missed` missed steps: gives the product and returns how many.
static func finish(recipe: RecipeDef, missed: int) -> int:
	var id: StringName = recipe.output_id
	var share: float = tuning().weak_share
	var count: int = CraftRules.yield_of(recipe.yield_count, missed, share)
	if Content.has_def(id):
		count = mini(count, ChestRules.room(id))       # never over the stack
	var weak: int = weak_count(id)
	if CraftRules.is_weak(recipe.yield_count, missed, share):
		weak += count
	set_weak(id, weak)                               # before the thing arrives: whoever hears of it reads it right
	Game.add_item(id, count)
	return count


static func held(item_id: StringName) -> int:
	return Game.state.player.items.get(item_id, 0)


## How many of those carried were brewed with a missed step.
static func weak_count(item_id: StringName) -> int:
	var noted: int = Game.state.player.weak.get(item_id, 0)
	return CraftRules.weak_held(noted, held(item_id))


## The note of how many carried are weak; none, no note.
static func set_weak(item_id: StringName, count: int) -> void:
	if count > 0:
		Game.state.player.weak[item_id] = count
	else:
		Game.state.player.weak.erase(item_id)


static func _player() -> Player:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group(GroupNames.PLAYER) as Player


## Text key of why this cannot be used now, empty when it can.
static func can_use(item_id: StringName) -> StringName:
	if held(item_id) <= 0 or not Content.has_def(item_id) or Content.item(item_id).use_kind == &"":
		return &"USE_NOTHING"
	var p: Player = _player()
	match Content.item(item_id).use_kind:
		COAT:
			if p == null or p.combat.weapon == null:
				return &"USE_NO_WEAPON"
		DRESS:
			if p == null or p.wounds.points() <= 0:
				return &"USE_UNHURT"
			var weak: bool = CraftRules.takes_weak(weak_count(item_id), held(item_id))
			var reach: int = tuning().dress_weak_max_tier if weak else tuning().dress_max_tier
			if p.wounds.tier_index() > reach:
				return &"USE_TOO_DEEP"
			if p.wounds.in_combat():
				return &"USE_FIGHTING"
			if Game.state.player.dressed:
				return &"USE_DRESSED"
		DRINK:
			if tincture_left_s() > 0.0:
				return &"USE_CALM"
	return &""


## Uses one of a carried item, at once (the 2 s with both hands are StateInteract's). False when it could not be.
static func use(item_id: StringName) -> bool:
	if can_use(item_id) != &"":
		return false
	var item: ItemDef = Content.item(item_id)
	var count: int = held(item_id)
	var weak_n: int = weak_count(item_id)
	var weak: bool = CraftRules.takes_weak(weak_n, count)
	set_weak(item_id, weak_n - 1 if weak else weak_n)
	match item.use_kind:
		COAT:
			var p: Player = _player()
			var id: StringName = p.combat.weapon.id
			var full: int = item.use_amount
			if PlayerRanged.kind_of(p.combat.weapon) != PlayerRanged.Kind.NONE:
				full = tuning().coat_ranged_shots
			Game.state.player.coating_kind[id] = item_id
			Game.state.player.coatings[id] = CraftRules.amount(full, weak, tuning().weak_share)
		DRESS:
			Game.state.player.dressed = true
		DRINK:
			var seconds: int = CraftRules.amount(item.use_amount, weak, tuning().weak_share)
			Game.state.run.flags[TINCTURE_UNTIL] = ceili(Soul.effect_seconds()) + seconds
	Game.take_item(item_id, 1)                        # last: whoever hears of it sees what it did
	return true


## Hits or shots left of the coating on a weapon, 0 when it has none.
static func coating_left(weapon_id: StringName) -> int:
	return Game.state.player.coatings.get(weapon_id, 0) if Game.state.player.coating_kind.has(weapon_id) else 0


## The HitInfo tags that the coating on this weapon adds.
static func coating_tags(weapon_id: StringName) -> int:
	if coating_left(weapon_id) <= 0:
		return 0
	return tuning().coat_tags.get(Game.state.player.coating_kind[weapon_id], 0)


## One blow or shot has gone with the coating.
static func spend_coating(weapon_id: StringName) -> void:
	var left: int = coating_left(weapon_id)
	if left <= 0:
		return
	if left == 1:
		Game.state.player.coatings.erase(weapon_id)
		Game.state.player.coating_kind.erase(weapon_id)
	else:
		Game.state.player.coatings[weapon_id] = left - 1


static func tincture_left_s() -> float:
	var until: int = Game.state.run.flags.get(TINCTURE_UNTIL, 0)
	return maxf(float(until) - Soul.effect_seconds(), 0.0) if until > 0 else 0.0


## What the tincture adds to the temptation band now.
static func band_bonus() -> float:
	return tuning().tincture_band if tincture_left_s() > 0.0 else 0.0
