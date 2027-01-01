class_name ChestRules
extends RefCounted
## Moving things between the player and a chest of their own (game-design.md 14). A chest is `Game.state.world.containers[id]`
## ({id: count}, the purse under PENNIES) and is left out of the save while empty. The player carries at most an item's stack,
## and one of each weapon; the chest holds any number. What is worn or in the hand is taken off by being put in. A move never
## makes or loses a thing. Nothing in game-design.md 11 keeps a chest past its owner: the next run finds it empty (NextRun).

const PENNIES: StringName = &"pennies"
## Before an item's id: how many of those in the chest were brewed with a missed step. Kept only while there are any.
const WEAK_PREFIX: String = "weak:"
## The containers that are the player's own: they also take things. All others are looted as before.
const OWN: Array[StringName] = [&"container_inn_chest"]


static func is_own(chest: StringName) -> bool:
	return OWN.has(chest)


static func is_item(id: StringName) -> bool:
	return not Arsenal.is_gear(id) and Content.has_def(id) and Content.item(id) != null


## Everything that can be moved, in the order it is shown: the purse, the weapons and the buckler, the items.
static func kinds() -> Array[StringName]:
	var out: Array[StringName] = [PENNIES]
	out.append_array(Arsenal.ORDER)
	out.append(Arsenal.BUCKLER)
	for res: Resource in Content.all_of(ItemDef):
		out.append((res as ItemDef).id)
	return out


static func is_worn(id: StringName) -> bool:
	if not is_item(id):
		return false
	var slot: StringName = Content.item(id).worn_slot
	return slot != &"" and Game.state.player.equipped.get(slot, &"") == id


## How many the player has: a thing only worn counts as one.
static func held(id: StringName) -> int:
	var p: PlayerState = Game.state.player
	if id == PENNIES:
		return p.pennies
	var n: int = p.items.get(id, 0)
	return maxi(n, 1) if is_worn(id) else n


static func stored(chest: StringName, id: StringName) -> int:
	var things: Dictionary = Game.state.world.containers.get(chest, {})
	var n: int = things.get(String(id), 0)
	return n


## True when a chest of the player's holds it: a weapon put by does not lie in the valley again (WeaponSpots).
static func stored_anywhere(id: StringName) -> bool:
	return OWN.any(func(chest: StringName) -> bool: return stored(chest, id) > 0)


## How many more of `id` the player can take up.
static func room(id: StringName) -> int:
	if id == PENNIES:
		return 0x7FFFFFFF
	var limit: int = 1 if Arsenal.is_gear(id) else Content.item(id).stack
	return maxi(limit - held(id), 0)


## From the player into the chest; returns how many went.
static func put(chest: StringName, id: StringName, count: int) -> int:
	if not is_own(chest) or not (id == PENNIES or Arsenal.is_gear(id) or is_item(id)):
		return 0
	var moved: int = mini(count, held(id))
	if moved <= 0:
		return 0
	var left: int = held(id) - moved
	var weak: int = Craft.weak_count(id)
	var weak_moved: int = maxi(moved - (held(id) - weak), 0)     # the weak ones go in last
	_set_stored(chest, id, stored(chest, id) + moved)     # first: whoever hears the player lose it finds it here
	if id == PENNIES:
		Game.change_pennies(-moved)
		return moved
	if left == 0:
		var equipped: Dictionary[StringName, StringName] = Game.state.player.equipped
		for slot: StringName in equipped.keys():
			if equipped[slot] == id:
				equipped.erase(slot)
	Craft.set_weak(id, weak - weak_moved)
	_set_weak_stored(chest, id, weak_stored(chest, id) + weak_moved)
	Game.state.player.items[id] = left + moved            # a thing only worn was not counted among the items
	Game.take_item(id, moved)
	return moved


## From the chest to the player, up to what can be carried; returns how many came.
static func take(chest: StringName, id: StringName, count: int) -> int:
	if not is_own(chest) or stored(chest, id) <= 0:
		return 0
	var moved: int = mini(mini(count, stored(chest, id)), room(id))
	if moved <= 0:
		return 0
	if id == PENNIES:
		Game.change_pennies(moved)
		_set_stored(chest, id, stored(chest, id) - moved)
		return moved
	var left: int = stored(chest, id) - moved
	var weak: int = weak_stored(chest, id)
	var weak_moved: int = maxi(moved - (stored(chest, id) - weak), 0)     # the weak ones come out last
	Craft.set_weak(id, Craft.weak_count(id) + weak_moved)
	_set_weak_stored(chest, id, weak - weak_moved)
	Game.add_item(id, moved)                              # first, as in put: it is never nowhere
	_set_stored(chest, id, left)
	return moved


## How many of those a chest holds are weak.
static func weak_stored(chest: StringName, id: StringName) -> int:
	var things: Dictionary = Game.state.world.containers.get(chest, {})
	var n: int = things.get(WEAK_PREFIX + String(id), 0)
	return n


static func _set_weak_stored(chest: StringName, id: StringName, count: int) -> void:
	_set_stored(chest, StringName(WEAK_PREFIX + String(id)), count)


static func _set_stored(chest: StringName, id: StringName, count: int) -> void:
	var all: Dictionary[StringName, Dictionary] = Game.state.world.containers
	var things: Dictionary = all.get(chest, {})
	if count > 0:
		things[String(id)] = count
	else:
		things.erase(String(id))
	if things.is_empty():
		all.erase(chest)
	else:
		all[chest] = things
