extends TestCase
## MOOD-3: one main flame per room. Every lamp the table names exists in its place, a faint one stays a lamp to the rules, and a
## lamp that is off stays off.

const PLACES: Dictionary = {"poi_inn": "res://scenes/world/poi/poi_inn.tscn", "poi_church": "res://scenes/world/buildings/poi_church.tscn"}


func _tuning() -> RoomFlameTuning:
	return load(RoomFlameTuning.PATH) as RoomFlameTuning


func _lamps(place: Node) -> Dictionary:
	var out: Dictionary = {}
	for n: Node in place.find_children("*", "OmniLight3D", true, false):
		out[RoomFlames.key_of(n)] = n
	return out


func test_every_named_lamp_is_in_its_place() -> void:
	var t: RoomFlameTuning = _tuning()
	var found: Dictionary = {}
	for id: String in PLACES:
		var path: String = PLACES[id]
		var place: Node = (load(path) as PackedScene).instantiate()
		found.merge(_lamps(place))
		place.free()
	for key: String in t.main.keys() + t.faint.keys():
		assert_true(found.has(key), key)
	for key: String in t.flame_cards:
		assert_true(t.main.has(key), key + " card belongs to a main flame")


func test_the_faint_ones_are_faint_and_still_count_for_the_rules() -> void:
	var t: RoomFlameTuning = _tuning()
	for key: String in t.faint:
		assert_true(t.faint[key] >= t.faint_min_energy and t.faint[key] <= 0.15, key)
	for base: float in [0.06, 0.5, 0.8, 3.0]:
		for night: float in [0.0, 0.3, 1.0]:
			assert_true(RoomFlames.energy_at(base, 0.0, night, t) > t.rule_energy, "still burns %f %f" % [base, night])
	for base: float in [0.0, 0.03, 0.05]:
		assert_true(RoomFlames.energy_at(base, 3.0, 1.0, t) <= t.rule_energy, "off stays off %f" % base)
	assert_almost(RoomFlames.energy_at(0.7, 0.07, 0.0, t), 0.7, 0.0001, "by day as authored")


func test_the_flicker_is_slow() -> void:
	var t: RoomFlameTuning = _tuning()
	assert_true(t.flicker_hz * 2.14 < 3.0, "under three flashes a second")
	assert_true(t.flicker_amount <= 0.15, "a shallow flicker")


## The hearth has a flicker of its own (InnDressing): a main flame's writer must be the only one, or the two feed each other.
func test_an_adopted_lamp_keeps_its_own_base_through_night_and_day() -> void:
	var flames: RoomFlames = RoomFlames.new()
	var place: Node = (load(PLACES["poi_inn"]) as PackedScene).instantiate()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.add_child(flames)
	root.add_child(place)
	var hearth: OmniLight3D = _lamps(place)["poi_inn/Hearth"]
	var authored: float = hearth.light_energy
	flames._adopt(hearth)
	assert_true(hearth.has_meta(RoomFlames.OWNED), "marked, so no other flicker writes it")
	for hour: float in [12.0, 19.5, 23.0, 6.0, 12.0]:
		for frame: int in range(4):
			flames.update(hour)
	assert_almost(hearth.light_energy, authored, authored * 0.001, "by day as authored again")
	root.remove_child(place)
	place.free()
	root.remove_child(flames)
	flames.free()
