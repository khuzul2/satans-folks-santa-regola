extends Node
## Autoload Saves (architecture.md 5, 9). Thin: the work is in SaveService (src/meta/saves/). Saving is off until GameMain
## starts it, so nothing else ever writes a file.

var service: SaveService


func _ready() -> void:
	service = SaveService.new()
	service.name = "SaveService"
	add_child(service)


## Writes the current valley and returns once it is on disk. False when saving is off or the write failed.
func save_now() -> bool:
	return service.save_now()


## The same before the game or the valley is left (quit, window closed, a new valley).
func save_leaving() -> bool:
	return service.save_leaving()


## Puts a valley of the running store into Game.state (before a scene is built from it). False when there is none to read.
func load_slot(slot: StringName) -> bool:
	var store: SaveStore = service.store if service.store != null else SaveStore.new()
	var read: SaveStore.Result = store.read(slot)
	if read.status != SaveStore.Status.OK:
		Log.warn(&"saves", &"load_failed", {"slot": slot, "status": read.status})
		return false
	Game.state = GameState.from_dict(read.data)
	Rng.restore_states()
	return true
