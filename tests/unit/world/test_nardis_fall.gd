extends TestCase
## LORE-3: the Nardis Waterfall. The roar's level at five places, no far tree on the spur, and one place of its own.

const EAR: float = 1.7

var _nodes: Array[Node] = []


func after_each() -> void:
	for n: Node in _nodes:
		n.get_parent().remove_child(n)
		n.free()
	_nodes.clear()


func _cue() -> AudioCue:
	return Content.get_def(NardisFall.SOUND_CUE) as AudioCue


func _level(at: Vector2) -> float:
	var ear: Vector3 = Vector3(at.x, HeightField.shared().height_at(at.x, at.y) + EAR, at.y)
	return NardisFall.level_db(ear.distance_to(NardisFall.point("sound")), _cue())


func test_the_roar_at_five_places() -> void:
	var middle: float = _level(Vector2(0.0, 0.0))
	var square_edge: float = _level(Vector2(-40.0, 0.0))
	var west_edge: float = _level(Vector2(-95.0, 0.0))
	var woods: float = _level(Vector2(-126.0, -80.0))
	var near: float = _level(Vector2(-190.0, -90.0))
	print("[FALL] dB middle=%.1f square_edge=%.1f west_edge=%.1f woods=%.1f near=%.1f" % [middle, square_edge, west_edge, woods, near])
	assert_almost(middle, NardisFall.SILENT_DB, 0.01, "nothing in the village's middle")
	assert_true(square_edge <= -35.0, "as good as nothing on the square's side of the village")
	assert_true(west_edge > -35.0 and west_edge < -10.0, "a faint low roar at the west edge")
	assert_true(woods > -6.0, "clear in the western woods at the slice's border")
	assert_true(near >= woods, "and no quieter nearer")


func test_nothing_under_a_roof_or_in_the_dream() -> void:
	var fall: NardisFall = (load("res://scenes/world/poi/poi_waterfall.tscn") as PackedScene).instantiate() as NardisFall
	(Engine.get_main_loop() as SceneTree).root.add_child(fall)
	fall.set_process(false)
	_nodes.append(fall)
	var woods: Vector3 = Vector3(-126.0, 40.0, -80.0)
	fall.advance(10.0, woods, false, false)
	assert_true(fall.sound_db() > -10.0, "heard in the woods")
	fall.advance(10.0, woods, true, false)
	assert_true(fall.sound_db() <= -30.0, "hardly anything through a roof")
	fall.advance(10.0, woods, false, true)
	assert_almost(fall.sound_db(), NardisFall.SILENT_DB, 0.01, "silent in the Dream")
	assert_eq(_cue().bus, &"World")
	assert_true((_cue().streams[0] as AudioStreamOggVorbis).loop, "it loops")


func test_building_it_again_adds_no_followers() -> void:
	var sizes: Array[Vector2i] = []
	for i: int in 3:
		var fall: NardisFall = (load("res://scenes/world/poi/poi_waterfall.tscn") as PackedScene).instantiate() as NardisFall
		(Engine.get_main_loop() as SceneTree).root.add_child(fall)
		sizes.append(Vector2i(FarHaze._followers.size(), SnowLine._followers.size()))
		fall.get_parent().remove_child(fall)
		fall.free()
	assert_true(sizes[0].x > 0 and sizes[0].y > 0, "the fall's materials follow: %s" % sizes[0])
	assert_eq(sizes[1], sizes[0], "second build (haze, snow)")
	assert_eq(sizes[2], sizes[0], "third build")


func test_no_far_tree_in_the_outline() -> void:
	var outline: PackedVector2Array = NardisFall.outline()
	assert_true(outline.size() > 10)
	var tuning: FarLandTuning = load(FarHaze.TUNING_PATH) as FarLandTuning
	var cells: Dictionary = FarForest.ring_cells(BackdropGround.load_near(), tuning)
	var inside: int = 0
	var total: int = 0
	for key: Vector2i in cells:
		for xf: Transform3D in cells[key]:
			total += 1
			if Geometry2D.is_point_in_polygon(Vector2(xf.origin.x, xf.origin.z), outline):
				inside += 1
	assert_eq(inside, 0, "ridge trees on the spur (of %d)" % total)
	assert_true(total > 1000, "the ridges keep their forest")


## The worker threads that place the far trees find the outline ready. When the first of them had to fill it, several filled the same
## list at once and the game crashed on some starts (damaged memory, thirteenth build, 2026-12-27).
func test_the_outline_is_read_before_the_worker_threads_start() -> void:
	var whole: int = NardisFall.outline().size()
	NardisFall._outline = PackedVector2Array()
	var seen: Dictionary = FarForest._by_columns(0, 16, func(i: int) -> Dictionary: return {Vector2i(i, 0): [NardisFall._outline.size()]})
	assert_eq(seen.size(), 16)
	for key: Vector2i in seen:
		assert_eq(seen[key], [whole], "column %d finds the whole outline" % key.x)
	assert_eq(NardisFall.outline().size(), whole)


func test_the_place_exists_once() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlaceLoader.POIS_PATH))
	var found: Array[Dictionary] = []
	for entry: Variant in JsonUtil.get_array(data, "pois"):
		var poi: Dictionary = entry
		if JsonUtil.get_string(poi, "id") == "poi_waterfall":
			found.append(poi)
	assert_eq(found.size(), 1, "one entry")
	var at: Vector3 = NardisFall.point("position")
	assert_almost(JsonUtil.get_float(found[0], "x"), at.x, 1.0)
	assert_almost(JsonUtil.get_float(found[0], "z"), at.z, 1.0)
	assert_almost(JsonUtil.get_float(found[0], "radius"), 0.0, 0.001, "it stamps nothing on the ground")
	var loader: PlaceLoader = PlaceLoader.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(loader)
	_nodes.append(loader)
	var placed: Node3D = loader.place(&"poi_waterfall")
	assert_not_null(placed)
	assert_true(placed.global_position.distance_to(at) < 0.01, "it stands where nardis.json says")
