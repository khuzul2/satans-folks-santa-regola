class_name MusicStubWorld
extends MusicWorld
## A game the tests set by hand.

var is_paused: bool = false
var position: Vector3 = Vector3(500.0, 0.0, 500.0)
var has_player: bool = true
var dead: bool = false
var valley: bool = true
var stage: int = -1
var is_loading: bool = false
var in_dream: bool = false
var is_indoors: bool = false
var places: Dictionary[StringName, Vector3] = {}
var bleeding: bool = false
var fighting: bool = false
var walls: int = 0
var wolf: bool = false
var ambush: MusicWave = null


func paused() -> bool:
	return is_paused


func player_exists() -> bool:
	return has_player


func player_id() -> int:
	return 7 if has_player else 0


func player_position() -> Vector3:
	return position if has_player else Vector3.INF


func player_dead() -> bool:
	return dead


func in_valley() -> bool:
	return valley


func opening_stage() -> int:
	return stage


func loading() -> bool:
	return is_loading


func dreaming() -> bool:
	return in_dream


func indoors() -> bool:
	return is_indoors


func place_point(id: StringName, _offset: Vector3) -> Vector3:
	return places[id] if places.has(id) else Vector3.INF


func bleeding_out() -> bool:
	return bleeding


func in_combat() -> bool:
	return fighting


func walls_between(_position: Vector3) -> int:
	return walls


func wolf_watched() -> bool:
	return wolf


func wave() -> MusicWave:
	return ambush
