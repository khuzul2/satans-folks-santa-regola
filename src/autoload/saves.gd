extends Node
## Autoload Saves (architecture.md 5, 9). Stub: does nothing yet.


func save_now() -> bool:
	return false   # real saving comes in a later task


func load_slot(slot: StringName) -> bool:
	Log.warn(&"saves", &"load_not_implemented", {"slot": slot})
	return false   # real saving comes in a later task
