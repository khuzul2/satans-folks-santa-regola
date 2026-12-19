class_name IndoorZone
extends Area3D
## A room-sized volume: while the player is inside, the ambience is indoors (rain on the roof, muffled
## wind: Audio.set_indoors) and the WeatherSystem counts the player as indoors even where no roof is
## overhead (a doorway). Several zones may overlap; the player is indoors while any holds them.

const WEATHER_GROUP: StringName = &"weather_system"

## Bodies currently inside (the player, in practice).
var inside: int = 0


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.BODY
	monitoring = true
	monitorable = false
	body_entered.connect(_on_enter)
	body_exited.connect(_on_exit)


func _exit_tree() -> void:
	if inside > 0:
		inside = 0
		_report(-1)


func _on_enter(body: Node3D) -> void:
	if not body is Player:
		return
	inside += 1
	if inside == 1:
		_report(1)


func _on_exit(body: Node3D) -> void:
	if not body is Player or inside == 0:
		return
	inside -= 1
	if inside == 0:
		_report(-1)


static var _held: int = 0   # zones holding the player right now, across all instances


## True while the player stands in any indoor zone (the far outdoor layers are hidden then: IndoorCull).
static func player_is_indoors() -> bool:
	return _held > 0


func _report(delta: int) -> void:
	_held = maxi(_held + delta, 0)
	Audio.set_indoors(_held > 0)
	var weather: Node = get_tree().get_first_node_in_group(WEATHER_GROUP) if is_inside_tree() else null
	if weather is WeatherSystem:
		(weather as WeatherSystem).add_indoor_zone(delta)
