class_name PlayerFsm
extends RefCounted
## State ids and the one transition table of the player (architecture.md 6.3).

enum Id { FREE, ATTACK, BLOCK, STAGGER, DODGE, AIM, BANDAGE, INTERACT, DIALOGUE, RITUAL, DOWN, SHOVE, EXECUTE, CONFESS, READ, BREW }

const NO_CHANGE: int = -1

## from -> allowed targets. Entering a state that is not listed is refused.
const TABLE: Dictionary = {
	Id.FREE: [Id.SHOVE, Id.ATTACK, Id.BLOCK, Id.STAGGER, Id.DODGE, Id.AIM, Id.BANDAGE, Id.INTERACT, Id.DIALOGUE, Id.RITUAL, Id.DOWN, Id.EXECUTE, Id.CONFESS, Id.READ, Id.BREW],
	Id.ATTACK: [Id.SHOVE, Id.FREE, Id.ATTACK, Id.BLOCK, Id.DODGE, Id.STAGGER, Id.DOWN, Id.EXECUTE],
	Id.BLOCK: [Id.SHOVE, Id.FREE, Id.ATTACK, Id.DODGE, Id.STAGGER, Id.DOWN, Id.EXECUTE],
	Id.STAGGER: [Id.FREE, Id.BLOCK, Id.DODGE, Id.DOWN],
	Id.DODGE: [Id.FREE, Id.ATTACK, Id.BLOCK, Id.STAGGER, Id.DOWN],
	Id.AIM: [Id.FREE, Id.ATTACK, Id.DODGE, Id.STAGGER, Id.DOWN],
	Id.BANDAGE: [Id.FREE, Id.STAGGER, Id.DOWN],
	Id.INTERACT: [Id.FREE, Id.DIALOGUE, Id.RITUAL, Id.STAGGER, Id.DOWN],
	Id.DIALOGUE: [Id.FREE, Id.DOWN, Id.CONFESS],
	Id.RITUAL: [Id.FREE, Id.DOWN],
	Id.DOWN: [Id.FREE],
	Id.SHOVE: [Id.FREE, Id.BLOCK, Id.DODGE, Id.ATTACK, Id.STAGGER, Id.DOWN, Id.EXECUTE],
	Id.EXECUTE: [Id.FREE, Id.DOWN],
	Id.CONFESS: [Id.FREE, Id.DIALOGUE, Id.DOWN],
	Id.READ: [Id.FREE, Id.STAGGER, Id.DIALOGUE, Id.CONFESS, Id.DOWN],
	Id.BREW: [Id.FREE, Id.STAGGER, Id.DIALOGUE, Id.DOWN],
}


static func allowed(from_id: int, to_id: int) -> bool:
	var targets: Array = TABLE.get(from_id, [])
	return targets.has(to_id)


static func all_transitions() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for from_id: int in TABLE:
		var targets: Array = TABLE[from_id]
		for to_id: int in targets:
			out.append(Vector2i(from_id, to_id))
	return out


static func name_of(id: int) -> String:
	var keys: Array = Id.keys()
	var key: String = keys[id]
	return key
