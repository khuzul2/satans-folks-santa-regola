extends TestCase
## MOOD-17: the shared flame motion, the lamps it moves and the candles it lights.

const DT: float = 1.0 / 60.0
const KINDS: Array[FlameMotion.Kind] = [FlameMotion.Kind.CANDLE, FlameMotion.Kind.HEARTH, FlameMotion.Kind.FORGE,
		FlameMotion.Kind.TORCH, FlameMotion.Kind.LANTERN]


func before_each() -> void:
	FlameMotion.set_frozen(false)


func _tuning() -> LivingFlameTuning:
	return load(LivingFlameTuning.PATH) as LivingFlameTuning


func test_the_same_time_and_seed_give_the_same_flame() -> void:
	for kind: FlameMotion.Kind in KINDS:
		for t: float in [0.0, 3.7, 912.4]:
			var a: FlameMotion.Sample = FlameMotion.sample(t, 5.0, kind)
			var b: FlameMotion.Sample = FlameMotion.sample(t, 5.0, kind)
			assert_eq([a.energy, a.lean, a.height, a.offset], [b.energy, b.lean, b.height, b.offset])


## Ten minutes of every kind: in its bounds, mean energy 1, under three flashes a second, a travel of centimetres.
func test_bounds_mean_and_no_strobing() -> void:
	for kind: FlameMotion.Kind in KINDS:
		var sum: float = 0.0
		var n: int = int(600.0 / DT)
		var turns: int = 0
		var rising: bool = true
		var turn_at: float = 1.0
		var last: float = 1.0
		for i: int in range(n):
			var s: FlameMotion.Sample = FlameMotion.sample(float(i) * DT, 5.0, kind)
			sum += s.energy
			assert_true(absf(s.energy - 1.0) <= FlameMotion.reach(kind) * 1.2, "energy %f kind %d" % [s.energy, kind])
			assert_true(s.offset.length() <= FlameMotion.SHAPE[kind][7] + 0.0001, "travel")
			assert_true(s.lean.length() < 0.6 and s.height > 0.6 and s.height < 1.4, "shape")
			# a flash is a swing of a tenth and back (WCAG's measure of a flash)
			if (rising and s.energy < last) or (not rising and s.energy > last):
				if absf(last - turn_at) >= 0.1:
					turns += 1
					turn_at = last
				rising = not rising
			last = s.energy
		assert_almost(sum / float(n), 1.0, 0.015, "mean of kind %d" % kind)
		assert_true(float(turns) / 2.0 / 600.0 < 3.0, "flashes a second: %d turns" % turns)
	assert_true(FlameMotion.SHAPE[FlameMotion.Kind.CANDLE][7] < 0.01, "a candle's light stays within a centimetre")
	assert_true(FlameMotion.SHAPE[FlameMotion.Kind.HEARTH][7] <= 0.05, "a hearth's within a few")


func test_a_frozen_flame_rests() -> void:
	FlameMotion.set_frozen(true)
	var s: FlameMotion.Sample = FlameMotion.sample(31.0, 5.0, FlameMotion.Kind.TORCH)
	assert_eq([s.energy, s.lean, s.height, s.offset], [1.0, Vector2.ZERO, 1.0, Vector3.ZERO])
	assert_almost(HeldFlame.flicker_of(s, 0.35), 0.825, 0.0001, "a torch rests at its average")
	FlameMotion.set_frozen(false)


func test_the_rules_see_no_flicker() -> void:
	var rule: float = (load(RoomFlameTuning.PATH) as RoomFlameTuning).rule_energy
	for base: float in [0.0, 0.03, rule]:
		assert_eq(FlameMotion.lamp_energy(base, 0.5, rule), base, "an unlit lamp is left alone")
	for base: float in [0.052, 0.07, 3.0]:
		for factor: float in [0.6, 1.0, 1.3]:
			assert_true(FlameMotion.lamp_energy(base, factor, rule) > rule, "a burning lamp stays one")


func test_dim_is_redder_and_the_hue_stays_amber() -> void:
	for color: Color in [Color(0.851, 0.541, 0.227), Color(1.0, 0.64, 0.3), Color(1.0, 0.55, 0.22)]:
		var low: float = FlameMotion.tint(color, 0.75).h * 360.0
		var high: float = FlameMotion.tint(color, 1.2).h * 360.0
		assert_true(low < color.h * 360.0 and high > color.h * 360.0, "redder when dim")
		assert_true(low >= color.h * 360.0 - 4.0 and high <= color.h * 360.0 + 4.0, "a small shift: %f %f" % [low, high])


## A lantern moves, keeps its range, and goes back to its place and base when its writer is gone.
func test_a_lantern_moves_near_the_eye_and_is_given_back() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var flames: LivingFlames = LivingFlames.new()
	root.add_child(flames)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "street_lamp_2"
	lamp.position = Vector3(1.0, 2.0, -3.0)
	lamp.light_energy = 5.0
	lamp.omni_range = 18.0
	root.add_child(lamp)
	flames._adopt(lamp)
	var home: Vector3 = lamp.position
	var moved: float = 0.0
	for i: int in range(200):
		flames.update(float(i) * 0.05)
		moved = maxf(moved, lamp.position.distance_to(home))
		assert_eq(lamp.omni_range, 18.0, "the range is the rules'")
		assert_true(FlameMotion.home_of(lamp).is_equal_approx(home), "the rules see it stand")
		assert_true(absf(lamp.light_energy - 5.0) < 0.5, "a lantern swings little")
	assert_true(moved > 0.0005 and moved <= 0.0041, "moved %f" % moved)
	camera.global_position = Vector3(0.0, 0.0, 100.0)
	flames.update(3.0)
	assert_true(lamp.position.is_equal_approx(home), "far away it stands")
	root.remove_child(flames)
	flames.free()
	assert_almost(lamp.light_energy, 5.0, 0.0001)
	for node: Node in [lamp, camera]:
		root.remove_child(node)
		node.free()


## The motion is look only: what the rules read of a held or dropped light, its range, is the tuning's, flame or no flame.
func test_held_and_dropped_lights_keep_their_range() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var tuning: PlayerTuning = load(PlayerLantern.TUNING_PATH) as PlayerTuning
	for kind: StringName in [PlayerLantern.KIND_LANTERN, PlayerLantern.KIND_TORCH]:
		var want: float = tuning.torch_range if kind == PlayerLantern.KIND_TORCH else tuning.lantern_range
		var held: PlayerLantern = PlayerLantern.new()
		root.add_child(held)
		held.setup(null, true, kind)
		var dropped: DroppedLight = DroppedLight.make(kind, true, 300.0, tuning, Callable())
		root.add_child(dropped)
		for i: int in range(120):
			held._process(0.1)
			held.flame._process(0.1)
			dropped.flame._process(0.1)
			assert_almost(held.current_range(), want, 0.0001, "the hand's %s" % kind)
			assert_almost(dropped.flame.omni_range, want, 0.0001, "the dropped %s" % kind)
		for node: Node in [held, dropped]:
			root.remove_child(node)
			node.free()


## The hearth on screen: its light stays within 3 cm, a flame tip within half the card's height, and nothing jumps.
func test_the_hearth_travels_little_and_never_jumps() -> void:
	var last: Vector2 = Vector2.ZERO
	var last_at: Vector3 = Vector3.ZERO
	for i: int in range(int(600.0 / DT)):
		var t: float = float(i) * DT
		var s: FlameMotion.Sample = FlameMotion.sample(t, 5.0, FlameMotion.Kind.HEARTH)
		var own: FlameMotion.Sample = FlameMotion.sample(t, 12.3, FlameMotion.Kind.HEARTH)
		var lean: Vector2 = s.lean + own.lean * 0.6      # as InnDressing._move_cards leans a card
		assert_true(lean.length() < 0.5, "tip %f" % lean.length())
		assert_true(s.offset.length() <= 0.0301, "light %f" % s.offset.length())
		if i > 0:
			assert_true(lean.distance_to(last) < 0.05, "the tip jumped %f" % lean.distance_to(last))
			assert_true(s.offset.distance_to(last_at) < 0.005, "the light jumped %f" % s.offset.distance_to(last_at))
		last = lean
		last_at = s.offset


## The altar's modelled flames are not in the baked church (bake_buildings): only the moving cards burn there.
func test_no_static_flame_under_the_altar_candles() -> void:
	var t: LivingFlameTuning = _tuning()
	var path: String = "res://scenes/world/buildings/poi_church.tscn"
	var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	var mesh: Mesh = (place.get_node("Mesh") as MeshInstance3D).mesh
	for surface: int in range(mesh.get_surface_count()):
		var mat: Material = mesh.surface_get_material(surface)
		if mat == null or mat.resource_path.get_file() != "mat_ember.tres":
			continue
		var verts: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			for wick: Vector3 in t.candles[path]:
				assert_true(v.distance_to(wick) > 0.05, "a modelled flame at %s" % str(wick))
	place.free()


func test_every_candle_has_a_flame() -> void:
	var t: LivingFlameTuning = _tuning()
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var flames: LivingFlames = LivingFlames.new()
	root.add_child(flames)
	for path: String in t.candles:
		var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		assert_eq(place.scene_file_path, path)
		root.add_child(place)
		flames._place_candles(place)
		var cards: Array[Node] = place.find_children("CandleFlame*", "MeshInstance3D", true, false)
		assert_eq(cards.size(), t.candles[path].size(), path)
		if t.candle_lamp.has(path):
			assert_true(place.find_child(t.candle_lamp[path], true, false) is Light3D, "%s has its lamp" % path)
		root.remove_child(place)
		place.free()
	root.remove_child(flames)
	flames.free()
