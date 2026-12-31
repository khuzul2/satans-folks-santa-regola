class_name RiteSite
extends Node3D
## The rites' part of the valley (studio/craft/plan.md): what waking from the Dream puts in the player's hand, and at the
## crossroads the mandrake to harvest and the place of the circle. Made with the valley and freed with it.

const PLACE: StringName = &"poi_crossroads"
const PLANT_NODE: NodePath = ^"Mandrake"
const GIFTS_FLAG: StringName = &"rite_gifts"
const CHECK: StringName = &"rite"                 # Soul: no temptation check while the hands are at the rite

var player: Player
var opening: OpeningDirector
var mandrake: Mandrake
var circle: RiteCircle
var plant: Node3D                                 # the mandrake that grows there, and the middle of the crossing: from the place, unless they are given
var at: Vector3 = Vector3.ZERO


static func make(world: Node, p_player: Player, p_opening: OpeningDirector = null) -> RiteSite:
	var s: RiteSite = RiteSite.new()
	s.name = "RiteSite"
	s.player = p_player
	s.opening = p_opening
	world.add_child(s)
	return s


func _ready() -> void:
	if plant == null:
		var places: PlaceLoader = PlaceLoader.current(get_tree())
		var place: Node3D = places.place(PLACE) if places != null else null
		if place == null:
			return
		plant = place.get_node_or_null(PLANT_NODE) as Node3D
		at = place.global_position
	mandrake = Mandrake.new()
	mandrake.name = "MandrakeHarvest"
	mandrake.plant = plant
	add_child(mandrake)
	mandrake.global_position = plant.global_position if plant != null else at
	circle = RiteCircle.new()
	circle.name = "RiteCircle"
	circle.player = player
	add_child(circle)
	var offset: Vector2 = Rites.tuning().circle_offset
	var middle: Vector3 = at + Vector3(offset.x, 0.0, offset.y)
	var field: HeightField = HeightField.shared()
	if field != null:
		middle.y = field.height_at(middle.x, middle.z)
	circle.global_position = middle
	CraftWarmup.run(self)


func _exit_tree() -> void:
	Soul.set_check_blocked(CHECK, false)


func _physics_process(_delta: float) -> void:
	# past the opening (waking now, or a saved run that never had them), and in the world
	if opening != null and opening.stage == OpeningDirector.Stage.DONE and player != null and player.can_process():
		give_gifts()


## The candle and the formula, once a run.
func give_gifts() -> void:
	if Game.flag(GIFTS_FLAG):
		return
	var t: RiteTuning = Rites.tuning()
	Game.set_flag(GIFTS_FLAG)
	Game.add_item(t.gift_item, 1)
	Rites.learn(t.gift_rite)
	Bus.line_said.emit(&"", &"RITE_SAY_GIFTS")
