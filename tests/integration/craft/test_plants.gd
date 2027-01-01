extends TestCase
## Herbs that are cut (studio/craft/plan.md): taken, gone for two days, only in their hours, and theft in the herbalist's garden.

class Seer extends WitnessService:
	var seen_by: Array[StringName] = []

	func witnesses(_position: Vector3, _kind: Enums.WitnessKind, _without: StringName = &"") -> Array[StringName]:
		return seen_by


var _root: Node3D
var _actor: Node3D
var _holder: Node3D


func before_each() -> void:
	Game.new_game(1)
	_root = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	_actor = Node3D.new()
	_root.add_child(_actor)
	_holder = PlantSpot.plant_all(_root)


func after_each() -> void:
	_root.free()
	Game.new_game(1)


func _spot(id: StringName) -> PlantSpot:
	return _holder.get_node(String(id)) as PlantSpot


func _cut(id: StringName) -> void:
	_actor.global_position = _spot(id).global_position
	_spot(id).trigger(_actor)


func test_every_spot_of_the_file_stands_on_the_ground() -> void:
	var field: HeightField = HeightField.shared()
	for e: Dictionary in PlantSpot.load_entries():
		var spot: PlantSpot = _spot(StringName(JsonUtil.get_string(e, "id")))
		assert_not_null(spot)
		assert_not_null(Content.item(spot.item_id), str(spot.item_id))
		assert_ne(tr(spot.prompt_key), String(spot.prompt_key))
		assert_almost(spot.global_position.y, field.height_at(spot.global_position.x, spot.global_position.z), 0.01)


func test_cut_it_is_gone_for_two_days() -> void:
	var spot: PlantSpot = _spot(&"plant_yarrow_1")
	assert_true(spot.is_available(_actor))
	var day: int = Clock.day()
	_cut(&"plant_yarrow_1")
	assert_eq(Craft.held(&"ing_yarrow"), 1)
	assert_eq(Game.state.run.picked.get(&"plant_yarrow_1", -1), day)
	assert_false(spot.is_available(_actor))
	_cut(&"plant_yarrow_1")
	assert_eq(Craft.held(&"ing_yarrow"), 1)
	assert_true(Game.state.run.thefts.is_empty() and Game.state.run.deed_counts.is_empty(), "nobody's")
	Game.state.time.day = day + 1
	spot.refresh()
	assert_false(spot.enabled)
	Game.state.time.day = day + 2
	spot.refresh()
	assert_true(spot.is_available(_actor))


func test_dew_herbs_only_at_dawn() -> void:
	var spot: PlantSpot = _spot(&"plant_dew_herb_1")
	Game.state.time.hour = 12.0
	assert_false(spot.is_available(_actor), "noon (now %s)" % Clock.now_hours())
	Game.state.time.hour = 6.0
	assert_true(spot.is_available(_actor), "dawn (now %s)" % Clock.now_hours())


func test_unseen_in_the_garden_it_is_missed_later() -> void:
	_cut(&"plant_hemlock_garden")
	assert_eq(Game.state.run.thefts.size(), 1)
	assert_eq(str(Game.state.run.thefts[0]["owner"]), "npc_herbalist")


func test_seen_in_the_garden_it_is_theft() -> void:
	var seer: Seer = Seer.new()
	seer.seen_by = [&"npc_herbalist"] as Array[StringName]
	_root.add_child(seer)
	_cut(&"plant_hemlock_garden")
	assert_eq(Game.state.run.deed_counts.get("deed_theft:plant_hemlock_garden", 0), 1)
