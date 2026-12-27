class_name Arsenal
extends RefCounted
## The weapons there are and which of them the player owns. Owned means `Game.state.player.items` holds the id; there is no
## other state. ORDER fixes the number key of each (game-design.md 8.4: the yard's eight); the buckler goes to the off hand.

const ORDER: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword",
		&"wpn_bow", &"wpn_crossbow", &"wpn_throwing_knife"]
const BUCKLER: StringName = &"shd_buckler"
const CUE_TAKE: StringName = &"keys"


## A weapon or the buckler.
static func is_gear(id: StringName) -> bool:
	return id == BUCKLER or ORDER.has(id)


static func is_owned(id: StringName) -> bool:
	return Game.has_item(id)


static func owned() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for id: StringName in ORDER:
		if is_owned(id):
			out.append(Content.weapon(id))
	return out


## The number key that draws `id`, 0 for what has none.
static func key_of(id: StringName) -> int:
	return ORDER.find(id) + 1


static func prompt_key(id: StringName) -> StringName:
	return StringName("PROMPT_TAKE_" + String(id).to_upper())


## `extra_items` (id -> count) come with it: the arrows with the bow.
static func take(id: StringName, extra_items: Dictionary = {}) -> void:
	for item: Variant in extra_items:
		var count: float = extra_items[item]
		Game.add_item(StringName(str(item)), roundi(count))
	Game.add_item(id, 1)


## Gives the valley's player what is owned; what is drawn stays drawn.
static func arm(p: Player) -> void:
	p.combat.set_owned(owned())
	if is_owned(BUCKLER):
		p.off_hand.grant(OffHand.Kind.SHIELD)
