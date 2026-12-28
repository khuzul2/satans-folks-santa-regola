extends TestCase
## The graves of the village, their dead and the clips of those who bury them (scenes/props/burial/, tools/forge/forge_graves.py,
## forge_wrapped_dead.py, burial_clips.py): the names and properties the game works with.

const DIR: String = "res://scenes/props/burial/"
const LIBRARY: String = "res://assets/forged/characters/clips/villager_clips.res"
const LOOPS: Array[StringName] = [&"Dig", &"Dig_In_Pit", &"Dig_Lean", &"Fill_In", &"Carry_Head", &"Carry_Feet"]
const ONCE: Array[StringName] = [&"Pit_Climb_Out", &"Lift_Head", &"Lift_Feet", &"Lower_Head", &"Lower_Feet", &"Swing_Head", &"Swing_Feet"]
const MARKERS: Dictionary[StringName, Array] = {&"Dig": [&"bite", &"throw"], &"Dig_In_Pit": [&"bite", &"throw"], &"Fill_In": [&"bite", &"throw"],
		&"Lower_Head": [&"down"], &"Lower_Feet": [&"down"], &"Swing_Head": [&"release"], &"Swing_Feet": [&"release"]}

var _tree: SceneTree


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree


func _add(file: String) -> Node3D:
	var out: Node3D = (load(DIR + file) as PackedScene).instantiate() as Node3D
	_tree.root.add_child(out)
	return out


func test_the_clips_are_there() -> void:
	var library: AnimationLibrary = load(LIBRARY) as AnimationLibrary
	for clip: StringName in LOOPS + ONCE:
		assert_true(library.has_animation(clip), String(clip))
		var a: Animation = library.get_animation(clip)
		assert_eq(a.loop_mode, Animation.LOOP_LINEAR if LOOPS.has(clip) else Animation.LOOP_NONE, "%s loops" % clip)
		for marker: StringName in MARKERS.get(clip, []):
			assert_true(a.has_marker(marker) and a.get_marker_time(marker) < a.length, "%s: %s" % [clip, marker])
	for act: StringName in BurialPair.ACTS:
		var head: Animation = library.get_animation(BurialPair.clip_of(act, BurialPair.End.HEAD))
		var feet: Animation = library.get_animation(BurialPair.clip_of(act, BurialPair.End.FEET))
		assert_almost(head.length, feet.length, 0.0001, "%s: both take as long" % act)
		assert_eq(head.get_marker_names(), feet.get_marker_names(), "%s: the same markers" % act)


func test_the_grave_gives_what_the_game_needs() -> void:
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	assert_false(pit.visible, "untouched ground")
	assert_eq(pit.cut_rect(), Rect2())
	pit.depth = 1.0
	assert_true(pit.visible)
	assert_almost(pit.floor_y(), -1.5, 0.001)
	assert_true(pit.cut_rect().encloses(Rect2(-0.5, -1.1, 1.0, 2.2)), str(pit.cut_rect()))
	pit.dead = 1
	pit.fill = 1.0
	assert_eq(pit.cut_rect(), Rect2(), "the mound needs no hole")
	pit.queue_free()
	var common: CommonGrave = _add("common_grave.tscn") as CommonGrave
	assert_eq(common.cut_rect(), Rect2())
	common.depth = 1.0
	assert_true(common.cut_rect().encloses(Rect2(-2.25, -1.1, 4.5, 2.2)), str(common.cut_rect()))
	assert_almost(common.floor_y(), -1.6, 0.001)
	for n: int in [0, 3, 12, 40, 60] as Array[int]:
		common.dead = n
		assert_eq(common.dead, n)
	for i: int in range(CommonGrave.MOST):
		var lies: Transform3D = common.landing(i)
		var top: float = lies.origin.y
		for s: int in range(CommonGrave.LYING.slice_z.size()):
			top = maxf(top, (lies * Vector3(0.0, CommonGrave.LYING.slice_top[s], CommonGrave.LYING.slice_z[s])).y)
		assert_true(top <= -CommonGrave.TOP_M and top > -CommonGrave.DEEP_M, "dead %d: %.2f, never nearer to the rim" % [i, top])
	assert_true(common.floor_y() < -CommonGrave.TOP_M and common.floor_y() > -1.1, "a man stands on the layer: %.2f" % common.floor_y())
	common.earth = 1.0
	common.queue_free()
	await _tree.process_frame


func test_the_rest_is_there() -> void:
	var dead: WrappedDead = _add("wrapped_dead.tscn") as WrappedDead
	for v: int in range(3):
		dead.variant = v
	dead.sag = 1.0
	var bier: HandBier = _add("hand_bier.tscn") as HandBier
	for i: int in range(HandBier.ROOM):
		assert_true(bier.place_of(i).origin.y > 0.2)
	var spade: SpadeHeld = _add("spade_held.tscn") as SpadeHeld
	spade.rest = SpadeHeld.Rest.STUCK
	var pair: BurialPair = _add("burial_pair.tscn") as BurialPair
	for n: Node in [dead, bier, spade, pair] as Array[Node]:
		n.queue_free()
	await _tree.process_frame
