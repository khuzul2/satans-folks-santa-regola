extends TestCase
## LORE-1: where the named stones stand (game-design.md 3), as rules over content_src/world/named_stones.json.
## The rules themselves are in tools/world/stone_site.gd; a place that breaks one fails here by name.

const CROSSROADS: Vector2 = Vector2(0.0, 196.0)
const GATE: Vector2 = Vector2(0.0, 118.0)
const CHURCH: Vector2 = Vector2(0.0, -38.0)
const SEEN_FROM_M: float = 40.0
const SEEN_TO_M: float = 62.0
const OFF_WAY_MIN_M: float = 6.0
const OFF_WAY_MAX_M: float = 14.0
const PONTIROL_APART_M: float = 100.0

static var _site: StoneSite


func _rules() -> StoneSite:
	if _site == null:
		_site = StoneSite.new()
	return _site


static func _places_of(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in NamedStones.load_data():
		var stone: Dictionary = entry
		if JsonUtil.get_string(stone, "id") == id:
			for p: Variant in JsonUtil.get_array(stone, "places"):
				var place: Dictionary = p
				out.append(place)
	return out


static func _at(place: Dictionary) -> Vector2:
	return Vector2(JsonUtil.get_float(place, "x"), JsonUtil.get_float(place, "z"))


func test_five_stones_and_four_places_for_pontirol() -> void:
	var names: Array[String] = []
	for entry: Variant in NamedStones.load_data():
		var stone: Dictionary = entry
		names.append(JsonUtil.get_string(stone, "name"))
		var count: int = JsonUtil.get_array(stone, "places").size()
		assert_eq(count, PontirolRules.PLACES if JsonUtil.get_string(stone, "id") == "stone_pontirol" else 1,
				JsonUtil.get_string(stone, "id"))
	names.sort()
	assert_eq(names, ["Calcarot", "Manarot", "Pontirol", "Schena da Mul", "Zampa da Gal"] as Array[String])


func test_every_place_keeps_clear() -> void:
	assert_true(_rules().route_cells() > 100, "the stored routes are read")
	for entry: Variant in NamedStones.load_data():
		var stone: Dictionary = entry
		for p: Variant in JsonUtil.get_array(stone, "places"):
			var place: Dictionary = p
			var faults: PackedStringArray = _rules().faults(_at(place))
			assert_eq(faults.size(), 0, "%s at %s: %s" % [JsonUtil.get_string(stone, "id"), _at(place), ", ".join(faults)])


## The room the rules keep is enough for the forged boulders (while there are none, for the stand-in).
func test_solids_fit_the_room_kept() -> void:
	for entry: Variant in NamedStones.load_data():
		var stone: Dictionary = entry
		var id: String = JsonUtil.get_string(stone, "id")
		var path: String = NamedStones.MODEL_DIR + id + ".json"
		if not FileAccess.file_exists(path):
			continue
		var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for piece: Variant in JsonUtil.get_array(root, "solids"):
			for v: Variant in piece:
				var point: Array = v
				var reach: float = Vector2(JsonUtil.to_float(point[0]), JsonUtil.to_float(point[2])).length()
				assert_true(reach <= StoneSite.RADIUS_M, "%s reaches %.2f m" % [id, reach])


## Five stand by the main ways: off the edge, seen from 40 to 60 m along the way, with nothing between way and stone.
func test_the_stones_by_the_ways_are_seen() -> void:
	var by_way: Array[Dictionary] = []
	for id: String in ["stone_zampa_da_gal", "stone_manarot", "stone_schena_da_mul", "stone_calcarot"]:
		by_way.append(_places_of(id)[0])
	by_way.append(_places_of("stone_pontirol")[0])
	for place: Dictionary in by_way:
		var at: Vector2 = _at(place)
		var way: String = JsonUtil.get_string(place, "way")
		var margin: float = _rules().scatter.nearest_road(at.x, at.y, 48.0, PackedStringArray([way]))["margin"]
		assert_true(margin >= OFF_WAY_MIN_M and margin <= OFF_WAY_MAX_M, "%s: %.1f m off %s" % [at, margin, way])
		assert_true(_rules().road_margin(at) >= OFF_WAY_MIN_M - 0.5, "%s: %.1f m off the nearest way" % [at, _rules().road_margin(at)])
		var seen: int = 0
		for from: String in [way, "south_road", "track_se", "track_west"]:
			seen += _rules().viewpoints(from, at, SEEN_FROM_M, SEEN_TO_M).size()
		assert_true(seen > 0, "%s is seen from no point of a way 40 to 60 m off" % at)
		assert_true(_rules().open_from_way(way, at), "%s: the way to it is not open" % at)


func test_sight_lines_are_short_and_few() -> void:
	var lines: Array[Vector4] = NamedStones.load_clearings()
	assert_true(lines.size() <= 4, "one narrow line for each stone by a way, none for Pontirol")
	for line: Vector4 in lines:
		assert_true(Vector2(line.x, line.y).distance_to(Vector2(line.z, line.w)) <= SEEN_TO_M)
	assert_true(NamedStones.cleared(lines, Vector2(lines[0].x, lines[0].y).lerp(Vector2(lines[0].z, lines[0].w), 0.5), 1.0))
	assert_false(NamedStones.cleared(lines, Vector2(0.0, 0.0), 1.0), "the village keeps its trees")
	assert_true(NamedStones.screen_m("fern-1", "small", 0.0, 1.0) > 0.0, "ferns and bushes hide a low stone too")


## The Mule's Back is low and broad: along one line it showed, and a few steps on a single fern hid it. It stays in view while the
## walker comes up the south road, and what the forest gives up for it is a handful of plants.
func test_the_mules_back_stays_in_view_along_the_south_road() -> void:
	var fans: Array[PackedVector2Array] = NamedStones.load_fans()
	assert_eq(fans.size(), 1, "the Mule's Back alone")
	var stone: Vector2 = _at(_places_of("stone_schena_da_mul")[0])
	assert_eq(fans[0][0], stone)
	for corner: int in [1, 2]:
		var margin: float = _rules().scatter.nearest_road(fans[0][corner].x, fans[0][corner].y, 48.0, PackedStringArray(["south_road"]))["margin"]
		assert_true(margin < 1.0, "%s is %.1f m off the road" % [fans[0][corner], margin])
	assert_true(fans[0][1].distance_to(stone) >= SEEN_FROM_M and fans[0][2].distance_to(stone) <= 18.0, "from far to near")
	var lines: Array[Vector4] = NamedStones.load_clearings()
	assert_true(NamedStones.cleared(lines, (fans[0][0] + fans[0][1] + fans[0][2]) / 3.0, 0.0), "the middle of the fan")
	assert_false(NamedStones.cleared(lines, stone + Vector2(-12.0, 0.0), 1.0), "behind it the wood stands")


func test_the_stones_are_spread() -> void:
	var zampa: Vector2 = _at(_places_of("stone_zampa_da_gal")[0])
	var manarot: Vector2 = _at(_places_of("stone_manarot")[0])
	assert_true(zampa.y >= 330.0 and zampa.y <= 390.0, "the first on the south road, z %.0f" % zampa.y)
	assert_true(manarot.y >= 240.0 and manarot.y <= 300.0, "the second on the south road, z %.0f" % manarot.y)
	var schena: Vector2 = _at(_places_of("stone_schena_da_mul")[0])
	assert_true(schena.distance_to(CROSSROADS) <= 30.0, "the Mule's Back is %.0f m from the crossroads" % schena.distance_to(CROSSROADS))
	assert_true(schena.x < 0.0, "coming up the south road, left at the Mule's Back is the west track")
	var pontirol: Array[Dictionary] = _places_of("stone_pontirol")
	for i: int in range(pontirol.size()):
		for j: int in range(i + 1, pontirol.size()):
			assert_true(_at(pontirol[i]).distance_to(_at(pontirol[j])) >= PONTIROL_APART_M, "places %d and %d are near" % [i, j])
	assert_true(_at(pontirol[0]).x < -60.0, "the village's west side")
	assert_true(_at(pontirol[1]).y > 300.0, "the south road")
	assert_true(_at(pontirol[2]).distance_to(GATE) <= 20.0, "near the gate")
	assert_true(_at(pontirol[3]).y < CHURCH.y - 25.0, "north of the church")


func test_start_place_and_draws_come_from_the_seed() -> void:
	var found: Dictionary[int, bool] = {}
	for seed_value: int in range(64):
		var place: int = PontirolRules.start_place(seed_value)
		assert_eq(PontirolRules.start_place(seed_value), place)
		assert_true(place >= 0 and place < PontirolRules.PLACES)
		found[place] = true
	assert_eq(found.size(), PontirolRules.PLACES, "every place is some valley's")
	var a: RandomNumberGenerator = RandomNumberGenerator.new()
	var b: RandomNumberGenerator = RandomNumberGenerator.new()
	a.seed = 7
	b.seed = 7
	var goes: int = 0
	var at: int = 0
	for i: int in range(200):
		var to: int = PontirolRules.draw_move(a, at, 0.5)
		assert_eq(PontirolRules.draw_move(b, at, 0.5), to)
		if to >= 0:
			assert_ne(to, at, "a move goes elsewhere")
			at = to
			goes += 1
	assert_true(goes > 70 and goes < 130, "about half the Complines: %d of 200" % goes)


func test_what_can_be_noticed() -> void:
	var tuning: NamedStonesTuning = load(NamedStonesTuning.PATH) as NamedStonesTuning
	var eye: Transform3D = Transform3D(Basis.IDENTITY, Vector3.ZERO)     # looks to -Z
	var t: float = tan(deg_to_rad(35.0))
	assert_true(PontirolRules.noticed(eye, t, t, Vector3(0.0, 0.0, -60.0), 3.0, tuning), "ahead")
	assert_false(PontirolRules.noticed(eye, t, t, Vector3(0.0, 0.0, 60.0), 3.0, tuning), "behind and far")
	assert_true(PontirolRules.noticed(eye, t, t, Vector3(0.0, 0.0, 10.0), 3.0, tuning), "behind but very near")
	assert_false(PontirolRules.noticed(eye, t, t, Vector3(0.0, 0.0, -400.0), 3.0, tuning), "beyond sight")
	assert_true(PontirolRules.noticed(eye, t, t, Vector3(52.0, 0.0, -60.0), 3.0, tuning), "just off the picture: the margin")
	assert_false(PontirolRules.noticed(eye, t, t, Vector3(80.0, 0.0, -30.0), 3.0, tuning), "well to the side")
