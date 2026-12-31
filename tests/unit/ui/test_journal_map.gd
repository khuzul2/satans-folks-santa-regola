extends TestCase
## M3-17: the map in the player's journal. Every place has its drawings, the land comes with the places and never goes again, everything stands
## in the direction and the order it has in the valley, and the control draws it.

const MAP: String = "res://assets/forged/journal/"
const SQUARE: StringName = &"poi_square"
const START: Array[StringName] = [&"poi_arrival", &"poi_inn"]
const APART_M: float = 20.0                     ## two things nearer to each other than this may change sides on a drawn map
const BEARING_DEG: float = 40.0                 ## how wrong a direction from the square may be: he paced it, he had no compass out
const NEAR_M: float = 60.0                      ## nearer to the square a direction says nothing
const FOLD_CM: float = 0.30                     ## on each side of the fold

var _maps: Array[JournalMap] = []


func after_each() -> void:
	for map: JournalMap in _maps:
		map.queue_free()
	_maps.clear()


func _map(shape: Vector2 = Vector2(1000.0, 700.0), pages: JournalMap.Pages = JournalMap.Pages.BOTH) -> JournalMap:
	var map: JournalMap = JournalMap.new()
	map.pages = pages
	map.size = shape
	(Engine.get_main_loop() as SceneTree).root.add_child(map)
	_maps.append(map)
	return map


static func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Dictionary = parsed
	return out


static func _spot(id: StringName, number: int = -1) -> JournalMap.Spot:
	for spot: JournalMap.Spot in JournalMap.spots():
		if spot.id == id and spot.number == number:
			return spot
	return null


static func _all_places() -> Array[StringName]:
	var out: Array[StringName] = []
	for spot: JournalMap.Spot in JournalMap.spots():
		if not out.has(spot.id):
			out.append(spot.id)
	return out


## Pixels of the picture that carry ink.
static func _inked(image: Image, box: Rect2i) -> int:
	var out: int = 0
	for y: int in range(box.position.y, box.end.y):
		for x: int in range(box.position.x, box.end.x):
			if image.get_pixel(x, y).a > 0.3:
				out += 1
	return out


static func _picture(file: String) -> Image:
	var texture: Texture2D = load(MAP + file)
	var out: Image = texture.get_image()
	if out.is_compressed():
		out.decompress()
	return out


func test_every_place_of_the_journal_and_every_stone_is_drawn() -> void:
	var atlas: Image = _picture("map_places.png")
	var whole: Rect2i = Rect2i(Vector2i.ZERO, atlas.get_size())
	var wanted: int = 0
	for entry: Dictionary in JsonUtil.get_array(_json("res://content_src/journal.json"), "places"):
		var id: StringName = JsonUtil.get_sname(entry, "id")
		var spot: JournalMap.Spot = _spot(id)
		wanted += 1
		assert_not_null(spot, "%s is on the map" % id)
		if spot != null:
			assert_eq(spot.told != null, entry.has("told"), "%s: a guess only where somebody tells of it" % id)
			assert_eq(spot.name_text, JsonUtil.get_string(entry, "short", JsonUtil.get_string(entry, "name")), "%s: its name" % id)
			assert_eq(spot.name_key, "JOURNAL_PLACE_" + String(id).trim_prefix("poi_").to_upper() + ("_SHORT" if entry.has("short") else ""), "%s: its key" % id)
	for stone: Dictionary in JsonUtil.get_array(_json("res://content_src/world/named_stones.json"), "stones"):
		var id: StringName = JsonUtil.get_sname(stone, "id")
		var places: int = JsonUtil.get_array(stone, "places").size()
		for i: int in range(places):
			wanted += 1
			assert_not_null(_spot(id, i if id == JournalMap.PONTIROL else -1), "%s, place %d, is on the map" % [id, i])
	assert_eq(JournalMap.spots().size(), wanted, "and nothing else is")
	for spot: JournalMap.Spot in JournalMap.spots():
		for drawing: JournalMap.Drawing in [spot.seen, spot.told]:
			if drawing == null:
				continue
			var box: Rect2i = Rect2i(drawing.src)
			assert_true(whole.encloses(box), "%s: its drawing lies in the picture" % spot.key)
			var ink: int = _inked(atlas, box)
			assert_true(ink > (300 if drawing == spot.seen else 60), "%s: %d pixels of ink" % [spot.key, ink])


func test_no_two_drawings_share_a_place_in_the_picture() -> void:
	var boxes: Array[Rect2] = []
	for spot: JournalMap.Spot in JournalMap.spots():
		for drawing: JournalMap.Drawing in [spot.seen, spot.told]:
			if drawing == null or boxes.has(drawing.src):          # Pontirol is one drawing in four places
				continue
			for other: Rect2 in boxes:
				assert_false(other.intersects(drawing.src), "%s lies over another drawing" % spot.key)
			boxes.append(drawing.src)


func test_places_stand_where_the_world_has_them() -> void:
	var world: Dictionary[StringName, Vector2] = {}
	for entry: Dictionary in JsonUtil.get_array(_json("res://content_src/world/pois.json"), "pois"):
		world[JsonUtil.get_sname(entry, "id")] = Vector2(JsonUtil.get_float(entry, "x"), JsonUtil.get_float(entry, "z"))
	for spot: JournalMap.Spot in JournalMap.spots():
		if world.has(spot.id):
			assert_true(spot.world.distance_to(world[spot.id]) < 1.0, "%s was drawn from the world as it is; run tools/forge/journal/map/build.py" % spot.id)
	for stone: Dictionary in JsonUtil.get_array(_json("res://content_src/world/named_stones.json"), "stones"):
		var id: StringName = JsonUtil.get_sname(stone, "id")
		var places: Array = JsonUtil.get_array(stone, "places")
		for i: int in range(places.size()):
			var place: Dictionary = places[i]
			var at: Vector2 = Vector2(JsonUtil.get_float(place, "x"), JsonUtil.get_float(place, "z"))
			var spot: JournalMap.Spot = _spot(id, i if id == JournalMap.PONTIROL else -1)
			assert_true(spot.world.distance_to(at) < 1.0, "%s was drawn where it stands; run tools/forge/journal/map/build.py" % spot.key)


func test_order_and_direction_are_the_valleys() -> void:
	var spots: Array[JournalMap.Spot] = JournalMap.spots()
	var square: JournalMap.Spot = _spot(SQUARE)
	for a: JournalMap.Spot in spots:
		for b: JournalMap.Spot in spots:
			if a.world.x < b.world.x - APART_M:
				assert_true(a.foot.x < b.foot.x, "%s is west of %s" % [a.key, b.key])
			if a.world.y < b.world.y - APART_M:
				assert_true(a.foot.y < b.foot.y, "%s is north of %s" % [a.key, b.key])
		var way: Vector2 = a.world - square.world
		if way.length() > NEAR_M:
			var off: float = absf(rad_to_deg(way.angle_to(a.foot - square.foot)))
			assert_true(off < BEARING_DEG, "%s: %.0f degrees off, seen from the square" % [a.key, off])


func test_nothing_that_matters_lies_in_the_fold_or_leaves_the_page() -> void:
	var map: JournalMap = _map()
	var shape: Vector2 = map.shape_cm()
	var fold: Rect2 = Rect2(shape.x * 0.5 - FOLD_CM, 0.0, FOLD_CM * 2.0, shape.y)
	var page: Rect2 = Rect2(Vector2.ZERO, shape)
	for spot: JournalMap.Spot in JournalMap.spots():
		var place: Rect2 = Rect2(spot.foot + spot.seen.off, spot.seen.src.size / JournalMap._ppc)
		assert_true(page.encloses(place), "%s stands on the page" % spot.key)
		assert_false(fold.intersects(place), "%s stands in the fold" % spot.key)
		var fs: int = 100
		var cm: float = spot.name_cm / float(fs)
		var lines: PackedStringArray = QuillHand.lines(map._font, map.name_of(spot), fs, PackedFloat32Array([spot.name_wrap / cm]))
		for i: int in range(lines.size()):
			var wide: float = QuillHand.wide(map._font, lines[i], fs) * cm
			var from: float = spot.foot.x + spot.name_at.x - (wide if spot.name_align == "r" else wide * 0.5 if spot.name_align == "c" else 0.0)
			var y: float = spot.foot.y + spot.name_at.y + float(i) * spot.name_cm * JournalMap.LINE_STEP
			var words: Rect2 = Rect2(from, y - spot.name_cm * 0.7, wide, spot.name_cm * 0.9)
			assert_true(page.encloses(words), "the name of %s stands on the page" % spot.key)
			assert_false(fold.intersects(words), "the name of %s stands in the fold" % spot.key)


func test_the_land_comes_with_the_places_and_never_goes_again() -> void:
	var regions: Array[JournalMap.Region] = JournalMap.regions()
	assert_true(regions.size() > 20 and regions.size() < JournalMap.REGIONS, "%d regions" % regions.size())
	var places: Array[StringName] = _all_places()
	var hand: RandomNumberGenerator = RandomNumberGenerator.new()
	for round_of: int in range(12):
		hand.seed = round_of + 1
		var left: Array[StringName] = places.duplicate()
		var seen: Array[StringName] = []
		var was: PackedInt32Array = JournalMap.shown_with(seen)
		while not left.is_empty():
			seen.append(left.pop_at(hand.randi_range(0, left.size() - 1)))
			var now: PackedInt32Array = JournalMap.shown_with(seen)
			for i: int in range(now.size()):
				assert_true(now[i] >= was[i], "region %d went when %s came" % [i + 1, seen[-1]])
			was = now
		assert_eq(was.count(1), regions.size(), "all of the land once everything is seen")


func test_the_picture_and_the_list_of_regions_agree() -> void:
	var reveal: Image = _picture("map_land_reveal.png")
	var found: Dictionary[int, int] = {}
	for y: int in range(0, reveal.get_height()):
		for x: int in range(0, reveal.get_width()):
			var region: int = reveal.get_pixel(x, y).r8
			found[region] = JsonUtil.to_int(found.get(region, 0)) + 1
	for region: int in found:
		assert_true(region <= JournalMap.regions().size(), "a stroke of region %d, which no place shows" % region)
	for i: int in range(JournalMap.regions().size()):
		assert_true(found.has(i + 1), "region %d has no stroke" % (i + 1))


func test_it_begins_with_the_south_road_and_the_inn() -> void:
	var none: PackedInt32Array = JournalMap.shown_with([])
	assert_eq(none.count(1), 0, "a page nobody has drawn on")
	var on: PackedInt32Array = JournalMap.shown_with(START)
	var arrival: JournalMap.Spot = _spot(START[0])
	var inn: JournalMap.Spot = _spot(START[1])
	var reveal: Image = _picture("map_land_reveal.png")
	var cm: float = JournalMap._page.x * 2.0 / float(reveal.get_width())
	var strokes: int = 0
	var road: int = 0
	var stray: int = 0
	for y: int in range(0, reveal.get_height(), 2):
		for x: int in range(0, reveal.get_width(), 2):
			var region: int = reveal.get_pixel(x, y).r8
			if region == 0 or on[region - 1] == 0:
				continue
			var at: Vector2 = Vector2(float(x), float(y)) * cm
			strokes += 1
			if at.y > inn.foot.y and at.y < arrival.foot.y and absf(at.x - arrival.foot.x) < 2.5:
				road += 1
			elif at.distance_to(arrival.foot) > 4.0 and at.distance_to(inn.foot) > 4.0 and at.distance_to(Vector2(JournalMap._page.x * 2.0, 0.0)) > 5.0:
				stray += 1
	assert_true(road > 200, "the south road is drawn (%d)" % road)
	assert_eq(stray, 0, "nothing beyond the road, the inn and the rose in its corner (%d of %d)" % [stray, strokes])


func test_inking_a_place_in_only_ever_adds_ink() -> void:
	var map: JournalMap = _map()
	map.seen = START
	map.told = [&"poi_smith"]
	var dry: PackedFloat32Array = map._progress()
	var done: Array[StringName] = []
	map.inked.connect(func(id: StringName) -> void: done.append(id))
	map.ink_in(&"poi_smith")
	map.set_process(false)
	map.ink_in(&"poi_gate")                         # asked for meanwhile: it waits
	assert_true(map.is_inking())
	assert_eq(map._state(_spot(&"poi_gate")).x, 0.0, "the gate waits for its turn")
	var was: PackedFloat32Array = map._progress()
	var last: Vector2 = map._state(_spot(&"poi_smith"))
	assert_eq(last, Vector2(0.0, 1.0), "at first there is only the guess")
	for i: int in range(dry.size()):
		assert_almost(was[i], dry[i], 0.0001, "region %d before the first stroke" % i)
	for step: int in range(1, 20):
		map._ink_time = float(step) / 20.0
		var now: PackedFloat32Array = map._progress()
		var state: Vector2 = map._state(_spot(&"poi_smith"))
		for i: int in range(now.size()):
			assert_true(now[i] >= was[i], "region %d loses ink at step %d" % [i, step])
		assert_true(state.x >= last.x and state.y <= last.y, "the place comes, the guess goes")
		was = now
		last = state
	assert_eq(last.y, 0.0, "the guess is gone")
	map._process(JournalMap.INK_S)
	assert_eq(done, [&"poi_smith"] as Array[StringName])
	assert_true(map.is_inking(), "now the gate")
	map.finish_inking()
	assert_eq(done, [&"poi_smith", &"poi_gate"] as Array[StringName])
	assert_false(map.is_inking())
	assert_true(map.seen.has(&"poi_smith") and map.seen.has(&"poi_gate"))
	var on: PackedInt32Array = JournalMap.shown_with(map.seen)
	var end: PackedFloat32Array = map._progress()
	for i: int in range(on.size()):
		assert_almost(end[i + 1], JournalMap.DRAWN * float(on[i]), 0.0001, "region %d stays as the place has drawn it" % (i + 1))


func test_pontirol_stands_only_where_he_saw_it() -> void:
	var map: JournalMap = _map()
	map.seen = START
	for at: int in range(-1, 4):
		map.pontirol = at
		for i: int in range(4):
			assert_eq(map._state(_spot(JournalMap.PONTIROL, i)).x, 1.0 if i == at else 0.0, "Pontirol %d while it was seen at %d" % [i, at])


func test_it_draws_on_both_pages_and_on_one() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var drawn: Dictionary[int, int] = {}
	for pages: JournalMap.Pages in [JournalMap.Pages.BOTH, JournalMap.Pages.LEFT, JournalMap.Pages.RIGHT]:
		var map: JournalMap = _map(Vector2(1000.0 if pages == JournalMap.Pages.BOTH else 500.0, 700.0), pages)
		assert_almost(map.shape_cm().x / map.shape_cm().y, map.size.x / map.size.y, 0.001)
		for layer: Control in [map._land, map._marks, map._names]:
			layer.draw.connect(func() -> void: drawn[pages] = JsonUtil.to_int(drawn.get(pages, 0)) + 1)
		map.seen = _all_places()
		map.told = [&"poi_manor", &"poi_hunter"]
		map.pontirol = 3
		await tree.process_frame
		await tree.process_frame
		assert_true(JsonUtil.to_int(drawn.get(pages, 0)) >= 3, "pages %d: land, places and names are drawn" % pages)
		map.ink_in(&"poi_manor")
		await tree.process_frame
		map.size *= 0.5
		await tree.process_frame
		map.finish_inking()


func test_the_ink_is_brown_black_and_the_small_pictures_are_there() -> void:
	var marks: Dictionary = JsonUtil.get_dict(_json(MAP + "marks.json"), "marks")
	for wanted: String in ["sun_1", "sun_2", "sun_3", "sun_4", "sun_5", "sun_6", "cross", "divider", "cave", "folded_page", "chain", "jug", "bird_foot", "open_mouth"]:
		assert_true(marks.has(wanted), wanted)
	for mark: String in marks:
		var image: Image = _picture(JsonUtil.get_string(JsonUtil.get_dict(marks, mark), "file"))
		var ink: int = 0
		var bad: int = 0
		for y: int in range(0, image.get_height(), 3):
			for x: int in range(0, image.get_width(), 3):
				var c: Color = image.get_pixel(x, y)
				if c.a > 0.3:
					ink += 1
					if c.v > 0.45 or c.r < c.g or c.g < c.b or c.r - c.g > 0.16:
						bad += 1
		assert_true(ink > 40, "%s has ink on it (%d)" % [mark, ink])
		assert_eq(bad, 0, "%s: brown-black ink, no red" % mark)
