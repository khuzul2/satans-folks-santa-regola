extends Node
## Autoload Rng (architecture.md 5). Named random streams, seeded from
## hash([valley_seed, run_number, name]). Stream states are saved in Game.state.rng.

var _valley_seed: int = 0
var _run_number: int = 1
var _streams: Dictionary[StringName, RandomNumberGenerator] = {}


func configure(valley_seed: int, run_number: int) -> void:
	_valley_seed = valley_seed
	_run_number = run_number
	_streams.clear()


func stream(name: StringName) -> RandomNumberGenerator:
	if _streams.has(name):
		return _streams[name]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([_valley_seed, _run_number, String(name)])
	_streams[name] = rng
	return rng


## Writes the state of every stream into `Game.state.rng`.
func save_states() -> void:
	var out: Dictionary[StringName, int] = {}
	for k: StringName in _streams:
		out[k] = _streams[k].state
	Game.state.rng = out


## Restores streams from `Game.state.rng`; streams not in the state are reseeded on first use.
func restore_states() -> void:
	_valley_seed = Game.state.valley.world_seed
	_run_number = Game.state.valley.run_number
	_streams.clear()
	for k: StringName in Game.state.rng:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash([_valley_seed, _run_number, String(k)])
		rng.state = Game.state.rng[k]
		_streams[k] = rng
