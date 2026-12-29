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
			# the owner wants it dancing: wider limits than a flame that merely trembles
			assert_true(s.lean.length() < 0.72 and s.height > 0.45 and s.height < 1.3, "shape")
			# a flash is a swing of a tenth and back (WCAG's measure of a flash)
			if (rising and s.energy < last) or (not rising and s.energy > last):
				if absf(last - turn_at) >= 0.1:
					turns += 1
					turn_at = last
				rising = not rising
			last = s.energy
		assert_almost(sum / float(n), 1.0, 0.015, "mean of kind %d" % kind)
		assert_true(float(turns) / 2.0 / 600.0 < 3.0, "flashes a second: %d turns" % turns)
	assert_true(FlameMotion.SHAPE[FlameMotion.Kind.CANDLE][7] < 0.02, "a candle's light stays within 2 cm (the owner wants it dancing)")
	assert_true(FlameMotion.SHAPE[FlameMotion.Kind.HEARTH][7] <= 0.0501, "a hearth's within a few (stored as 32 bits)")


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
		assert_true(absf(lamp.light_energy - 5.0) < 0.85, "a lantern swings least (the owner wants it dancing)")
	assert_true(moved > 0.0005 and moved <= 0.0061, "moved %f" % moved)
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


## The hearth on screen: its light stays within 5 cm, a flame tip within 0.8 of the card, and nothing jumps (MOOD-17:
## the owner wants it dancing).
func test_the_hearth_travels_little_and_never_jumps() -> void:
	var last: Vector2 = Vector2.ZERO
	var last_at: Vector3 = Vector3.ZERO
	for i: int in range(int(600.0 / DT)):
		var t: float = float(i) * DT
		var s: FlameMotion.Sample = FlameMotion.sample(t, 5.0, FlameMotion.Kind.HEARTH)
		var own: FlameMotion.Sample = FlameMotion.sample(t, 12.3, FlameMotion.Kind.HEARTH)
		var lean: Vector2 = s.lean + own.lean * 0.6      # as InnDressing._move_cards leans a card
		assert_true(lean.length() < 0.8, "tip %f" % lean.length())
		assert_true(s.offset.length() <= 0.0501, "light %f" % s.offset.length())
		if i > 0:
			assert_true(lean.distance_to(last) < 0.05, "the tip jumped %f" % lean.distance_to(last))
			assert_true(s.offset.distance_to(last_at) < 0.007, "the light jumped %f" % s.offset.distance_to(last_at))
		last = lean
		last_at = s.offset


## Every kind at 30 and at 60 frames a second: no step between two frames, and in no single second three flashes
## (WCAG: a flash is a pair of opposing changes of a tenth or more).
func test_no_jump_and_no_three_flashes_in_any_second() -> void:
	for kind: FlameMotion.Kind in KINDS:
		for fps: float in [30.0, 60.0]:
			var dt: float = 1.0 / fps
			var last: FlameMotion.Sample = FlameMotion.sample(0.0, 5.0, kind)
			var rising: bool = true
			var turn_at: float = 1.0
			var turns: PackedFloat64Array = PackedFloat64Array()
			var steps: Vector4 = Vector4.ZERO      # the largest of energy, lean, height, travel
			for i: int in range(1, int(600.0 * fps)):
				var s: FlameMotion.Sample = FlameMotion.sample(float(i) * dt, 5.0, kind)
				steps.x = maxf(steps.x, absf(s.energy - last.energy))
				steps.y = maxf(steps.y, s.lean.distance_to(last.lean))
				steps.z = maxf(steps.z, absf(s.height - last.height))
				steps.w = maxf(steps.w, s.offset.distance_to(last.offset))
				if (rising and s.energy < last.energy) or (not rising and s.energy > last.energy):
					if absf(last.energy - turn_at) >= 0.1:
						turns.append(float(i) * dt)
						turn_at = last.energy
					rising = not rising
				last = s
			assert_true(steps.x < 1.8 * dt and steps.y < 4.5 * dt and steps.z < 2.5 * dt and steps.w < 0.35 * dt,
					"kind %d at %d: %s" % [kind, int(fps), str(steps)])
			var first: int = 0
			for i: int in range(turns.size()):
				while turns[first] < turns[i] - 1.0:
					first += 1
				assert_true((i - first + 1) < 6, "kind %d: three flashes in a second at %f" % [kind, turns[i]])


## The glass follows the lamp's own motion: baked lanterns through their shared material, the inn's through its own.
func test_the_lantern_glass_moves_with_its_lamp() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var flames: LivingFlames = LivingFlames.new()
	root.add_child(flames)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "street_lamp_3"
	lamp.position = Vector3(4.0, 3.0, 2.0)
	lamp.light_energy = 2.0
	root.add_child(lamp)
	flames._adopt(lamp)
	var inn: Node3D = (load("res://scenes/world/poi/poi_inn.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(inn)
	var pole: OmniLight3D = inn.get_node("Lamps/LanternPole") as OmniLight3D
	var glass: StandardMaterial3D = (inn.get_node("LanternGlass") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	var steady: Color = glass.emission
	pole.light_energy = 3.0
	flames._adopt(pole)
	flames.update(2.3)
	var shared: ShaderMaterial = load(LivingFlames.LANTERN_GLASS) as ShaderMaterial
	assert_eq(shared.get_shader_parameter(&"flame_count"), 1, "the post's, not the inn's")
	var written: PackedVector4Array = shared.get_shader_parameter(&"flames")
	assert_almost(written[0].w, lamp.light_energy / 2.0, 0.0001)
	assert_almost(written[0].y, 3.0, 0.01)
	assert_almost(glass.emission.srgb_to_linear().r, steady.srgb_to_linear().r * pole.light_energy / 3.0, 0.002)
	root.remove_child(flames)
	flames.free()
	assert_eq(shared.get_shader_parameter(&"flame_count"), 0)
	assert_true(glass.emission.is_equal_approx(steady), "the glass is given back")
	for node: Node in [lamp, inn]:
		root.remove_child(node)
		node.free()


## A dropped torch burns down by the clock alone, however its flame moves.
func test_the_flame_does_not_touch_the_burn_time() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var tuning: PlayerTuning = load(PlayerLantern.TUNING_PATH) as PlayerTuning
	var dropped: DroppedLight = DroppedLight.make(PlayerLantern.KIND_TORCH, true, 300.0, tuning, Callable())
	root.add_child(dropped)
	for i: int in range(100):
		dropped.flame._process(0.1)
	assert_almost(dropped.burn_left_s, 300.0, 0.0001, "the flame's frames burn nothing")
	root.remove_child(dropped)
	dropped.free()


## NightLights writes a lamp's share of the evening four times a second on the ramp. With both nodes in the tree as in the
## slice (the flames before the places), every frame still shows the lamp with its flame on it: no blink at dusk.
func test_no_blink_while_night_lights_ramp() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var flames: LivingFlames = LivingFlames.new()
	tree.root.add_child(flames)
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var place: Node3D = Node3D.new()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "street_lamp_4"
	lamp.light_energy = 4.0
	lamp.position = Vector3(0.0, 2.0, -3.0)
	place.add_child(lamp)
	var night: NightLights = NightLights.new()
	night.lights = [lamp] as Array[Light3D]
	night.hour_override = 18.5
	place.add_child(night)
	tree.root.add_child(place)
	flames._adopt(lamp)
	var rule: float = (load(RoomFlameTuning.PATH) as RoomFlameTuning).rule_energy
	await tree.process_frame
	var writes: int = 0
	var level: float = night.level
	for i: int in range(60):
		night.hour_override = 18.5 + float(i) * 0.05
		if i % 2 == 0:
			night._left = 0.0      # as its quarter second: some frames it writes, some it does not
		await tree.process_frame      # one frame: every _process in the engine's own order, the write frame included
		if not is_equal_approx(night.level, level):
			writes += 1
			level = night.level
		var seed_value: float = LivingFlames._lamp_seed(lamp, LivingFlames.label_of(lamp))
		var s: FlameMotion.Sample = FlameMotion.sample(flames._time_s, seed_value, FlameMotion.Kind.LANTERN)
		var want: float = FlameMotion.lamp_energy(4.0 * night.level, s.energy, rule)
		assert_almost(lamp.light_energy, want, 0.001, "frame %d at level %f" % [i, night.level])
	assert_true(writes > 4, "the ramp was run: %d writes" % writes)
	for writer: Node in [RoomFlames.new(), LivingFlames.new()]:
		assert_true(writer.process_priority > night.process_priority, "a flame writes after the clock")
		writer.free()
	for node: Node in [flames, place, camera]:
		tree.root.remove_child(node)
		node.free()


## A shadow lamp's moves can be held to a rate (off by default); its energy still changes every frame.
func test_a_shadow_lamp_can_move_less_often() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	assert_eq(_tuning().shadow_move_hz, 0.0, "off by default")
	var flames: LivingFlames = LivingFlames.new()
	flames.tuning = _tuning().duplicate() as LivingFlameTuning
	tree.root.add_child(flames)
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "street_lamp_5"
	lamp.light_energy = 5.0
	lamp.position = Vector3(0.0, 2.0, -3.0)
	lamp.shadow_enabled = true
	tree.root.add_child(lamp)
	flames._adopt(lamp)
	for hz: float in [0.0, 10.0]:
		flames.tuning.shadow_move_hz = hz
		var moves: int = 0
		var changes: int = 0
		for i: int in range(60):
			var at: Vector3 = lamp.position
			var was: float = lamp.light_energy
			flames.update(20.0 + float(i) / 60.0)
			moves += int(not lamp.position.is_equal_approx(at))
			changes += int(not is_equal_approx(lamp.light_energy, was))
		assert_true(changes > 50, "energy every frame at %f Hz: %d" % [hz, changes])
		assert_true(moves > 30 if hz == 0.0 else moves <= 11, "%d moves at %f Hz" % [moves, hz])
	for node: Node in [flames, lamp, camera]:
		tree.root.remove_child(node)
		node.free()


## The rules that ask whether a spot is lit use the lamp's resting place, not where its flame has it this frame.
func test_the_lit_queries_use_the_resting_place() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var arena: Node3D = Node3D.new()
	tree.root.add_child(arena)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.omni_range = 4.0
	lamp.light_energy = 2.0
	lamp.add_to_group(GroupNames.LAMP)
	arena.add_child(lamp)
	lamp.set_meta(FlameMotion.HOME, Vector3.ZERO)
	lamp.position = Vector3(0.05, 0.0, 0.0)      # the flame has it a little nearer
	var margin: float = 1.0
	assert_false(AmbushLight.lamp_lit(tree, Vector3(4.0 + margin + 0.02, 0.0, 0.0), margin), "ambush: outside")
	assert_true(AmbushLight.lamp_lit(tree, Vector3(4.0 + margin - 0.02, 0.0, 0.0), margin), "ambush: inside")
	var director: WaveDirector = WaveDirector.new()
	director.arena = arena
	var edge: float = 4.0 + WaveDirector.LAMP_MARGIN_M
	assert_false(director._lit(Vector3(edge + 0.02, 0.0, 0.0)), "wave: outside")
	assert_true(director._lit(Vector3(edge - 0.02, 0.0, 0.0)), "wave: inside")
	director.free()
	tree.root.remove_child(arena)
	arena.free()


## The height of each candle's modelled wick, in the order of the tuning's wicks. The inn's candelabra are the same model
## three times (middle, left, right). The church's: six on the altar, five votive lights, five on the wheel, the oil lamp.
var _wick_heights: Dictionary[String, PackedFloat32Array] = {
	"res://scenes/world/poi/poi_inn.tscn": [0.0204, 0.0204, 0.0204, 0.0204, 0.0204, 0.0204, 0.0204, 0.0204, 0.0204],
	"res://scenes/world/buildings/poi_church.tscn": [0.0205, 0.0207, 0.0213, 0.0233, 0.0221, 0.0205, 0.0213, 0.0205, 0.024, 0.0207, 0.0221,
			0.0185, 0.0183, 0.0184, 0.0182, 0.0181, 0.0149],
}


## The wicks of the models: the small upright parts of the built meshes round `at` (upright: 1 to 3 cm tall, its box at most
## 0.7 as wide as tall; the wax and the holders are squat or far bigger).
func _wick_boxes(place: Node3D, at: Vector3) -> Array[AABB]:
	var around: AABB = AABB(at, Vector3.ZERO).grow(0.04)
	var parent: Dictionary[Vector3i, Vector3i] = {}
	for node: Node in place.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.mesh is QuadMesh:
			continue
		var frame: Transform3D = Transform3D.IDENTITY
		var up: Node = mi
		while up != place:
			var spatial: Node3D = up as Node3D
			if spatial != null:
				frame = spatial.transform * frame
			up = up.get_parent()
		for surface: int in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				index = arrays[Mesh.ARRAY_INDEX]
			var count: int = verts.size() if index.is_empty() else index.size()
			for t: int in range(0, count - 2, 3):
				var keys: Array[Vector3i] = []
				for corner: int in range(3):
					var v: Vector3 = frame * verts[t + corner if index.is_empty() else index[t + corner]]
					if around.has_point(v):
						keys.append(Vector3i((v * 10000.0).round()))
				if keys.size() < 3:
					continue
				for key: Vector3i in keys:
					if not parent.has(key):
						parent[key] = key
				for key: Vector3i in keys.slice(1):
					parent[_root_of(parent, key)] = _root_of(parent, keys[0])
	var parts: Dictionary[Vector3i, AABB] = {}
	for key: Vector3i in parent:
		var root: Vector3i = _root_of(parent, key)
		var point: Vector3 = Vector3(key) / 10000.0
		parts[root] = parts[root].expand(point) if parts.has(root) else AABB(point, Vector3.ZERO)
	var wicks: Array[AABB] = []
	for part: AABB in parts.values():
		if part.size.y >= 0.008 and part.size.y <= 0.03 and maxf(part.size.x, part.size.z) <= part.size.y * 0.7:
			wicks.append(part)
	return wicks


func _root_of(parent: Dictionary[Vector3i, Vector3i], key: Vector3i) -> Vector3i:
	while parent[key] != key:
		parent[key] = parent[parent[key]]
		key = parent[key]
	return key


## Every flame's foot stands on its candle's modelled wick (the crossroads candle is a plain cylinder without one): the wick
## of that candle's own height, its top where the tuning has it.
func test_every_flame_stands_on_its_wick() -> void:
	var t: LivingFlameTuning = _tuning()
	for path: String in _wick_heights:
		var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		var wicks: PackedVector3Array = t.candles[path]
		assert_eq(wicks.size(), _wick_heights[path].size(), path)
		for i: int in range(wicks.size()):
			var foot: Vector3 = wicks[i] - Vector3(0.0, LivingFlames.WICK_SINK_M, 0.0)
			var found: String = "none"
			var good: bool = false
			for part: AABB in _wick_boxes(place, wicks[i]):
				var centre: Vector3 = part.get_center()
				var off: float = Vector2(foot.x - centre.x, foot.z - centre.z).length()      # from the wick's axis
				found = "%f m off, %f m tall, top at %f" % [off, part.size.y, part.end.y]
				good = good or (off <= 0.005 and foot.y >= part.position.y and foot.y <= part.end.y and absf(part.size.y - _wick_heights[path][i]) <= 0.002
						and absf(part.end.y - wicks[i].y) <= 0.002)
			assert_true(good, "%s candle %d %s: wick %s" % [path.get_file(), i, str(wicks[i]), found])
		var started: int = Time.get_ticks_usec()
		var cut: Array[ArrayMesh] = LivingFlames.wax_meshes(place, wicks, t.wax_radius_m, t.wax_fade_m)
		print("[test] candle wax cut at run time, %s: %.1f ms" % [path.get_file(), float(Time.get_ticks_usec() - started) / 1000.0])
		for wax: ArrayMesh in cut:
			assert_true(wax != null, "%s: wax to glow under every flame" % path.get_file())
		place.free()


## The room cards (RoomFlames) stand on a wick too, and a single holder with a flame has its candle under it.
func test_every_room_flame_stands_on_a_candle() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var rooms: RoomFlameTuning = load(RoomFlameTuning.PATH) as RoomFlameTuning
	var flames: RoomFlames = RoomFlames.new()
	tree.root.add_child(flames)
	for key: String in rooms.flame_cards:
		assert_true(rooms.stubs.has(key), "%s: a candle in the holder" % key)
		var path: String = "res://scenes/world/poi/%s.tscn" % key.get_slice("/", 0)
		var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		tree.root.add_child(place)
		for lamp: Node in place.find_children("*", "OmniLight3D", true, false):
			flames._adopt(lamp as OmniLight3D)
		var stub: Node3D = place.find_child("CandleStub", false, false) as Node3D
		assert_true(stub != null, "%s: the candle" % key)
		if stub != null:
			var candle: MeshInstance3D = stub.get_child(0) as MeshInstance3D
			var box: AABB = candle.transform * candle.mesh.get_aabb()
			assert_true(box.size.y >= 0.05 and box.size.y <= 0.122 and absf(box.position.y) <= 0.003, "a stub in the cup: %s" % str(box))
			assert_true(stub.find_child("StubWaxGlow", false, false) != null, "its wax glows")
		var foot: Vector3 = rooms.flame_cards[key] - Vector3(0.0, rooms.flame_card_size.y * 0.5, 0.0)
		var wick_top: float = foot.y + LivingFlames.WICK_SINK_M
		var good: bool = false
		for part: AABB in _wick_boxes(place, Vector3(foot.x, wick_top, foot.z)):
			var centre: Vector3 = part.get_center()
			good = good or (Vector2(foot.x - centre.x, foot.z - centre.z).length() <= 0.005 and foot.y >= part.position.y
					and foot.y <= part.end.y and absf(part.end.y - wick_top) <= 0.002)
		assert_true(good, "%s: the flame stands on a wick" % key)
		tree.root.remove_child(place)
		place.free()
	tree.root.remove_child(flames)
	flames.free()


## The holder candle's wax glows only with its flame, and the candle goes with its place.
func test_the_holder_candle_glows_only_when_lit() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var flames: RoomFlames = RoomFlames.new()
	tree.root.add_child(flames)
	var place: Node3D = (load("res://scenes/world/poi/poi_inn.tscn") as PackedScene).instantiate() as Node3D
	tree.root.add_child(place)
	var bed: OmniLight3D = place.find_child("RoomBed*", true, false) as OmniLight3D
	flames._adopt(bed)
	var stub: Node3D = place.find_child("CandleStub", false, false) as Node3D
	var glow: MeshInstance3D = stub.find_child("StubWaxGlow", false, false) as MeshInstance3D
	flames.update(12.0)
	assert_false(glow.visible, "by day")
	flames.update(23.0)
	assert_true(glow.visible, "at night, with the flame")
	bed.visible = false
	flames.update(23.0)
	assert_false(glow.visible, "snuffed")
	tree.root.remove_child(place)
	place.free()
	assert_false(is_instance_valid(stub), "gone with its place")
	flames.update(23.0)
	tree.root.remove_child(flames)
	flames.free()


## The stored wax is what the places would give now (run tools/world/bake_candle_wax.tscn after a rebuild).
func test_the_stored_wax_matches_the_places() -> void:
	var t: LivingFlameTuning = _tuning()
	assert_true(ResourceLoader.exists(CandleWaxPieces.PATH), "candle_wax.res is built")
	if not ResourceLoader.exists(CandleWaxPieces.PATH):
		return
	var started: int = Time.get_ticks_usec()
	var stored: CandleWaxPieces = load(CandleWaxPieces.PATH) as CandleWaxPieces
	print("[test] stored candle wax loaded: %.1f ms" % [float(Time.get_ticks_usec() - started) / 1000.0])
	for path: String in t.candles:
		var kept: Array[ArrayMesh] = stored.matching(path, t.candles[path], t.wax_radius_m, t.wax_fade_m)
		assert_eq(kept.size(), t.candles[path].size(), "%s: stored for these wicks" % path)
		var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		var fresh: Array[ArrayMesh] = LivingFlames.wax_meshes(place, t.candles[path], t.wax_radius_m, t.wax_fade_m)
		for i: int in range(mini(kept.size(), fresh.size())):
			assert_eq(_vertex_count(kept[i]), _vertex_count(fresh[i]), "%s candle %d" % [path, i])
		place.free()


func _vertex_count(mesh: ArrayMesh) -> int:
	return 0 if mesh == null else mesh.surface_get_array_len(0)


## The candles' own light is look only, fades, goes to the nearest groups and goes out with the candles.
func test_the_candle_lights_are_look_only() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var t: LivingFlameTuning = _tuning()
	assert_true(t.group_light_range_m >= 1.0 and t.group_light_range_m <= 1.5 and t.group_lights <= 3, "small and few")
	var flames: LivingFlames = LivingFlames.new()
	tree.root.add_child(flames)
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var path: String = "res://scenes/world/poi/poi_inn.tscn"
	var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	tree.root.add_child(place)
	flames._place_candles(place)
	camera.global_position = Vector3(-1.7, 1.7, -2.0)
	var lights: Array[Node] = place.find_children("CandleGlow*", "OmniLight3D", true, false)
	assert_eq(lights.size(), 3, "one for each candelabrum")
	var first: OmniLight3D = lights[0] as OmniLight3D
	assert_false(first.is_in_group(GroupNames.LAMP), "not a lamp")
	assert_false(first.shadow_enabled)
	var last: float = 0.0
	for i: int in range(90):
		flames.update(float(i) / 60.0)
		assert_true(absf(first.light_energy - last) <= t.group_light_energy * 0.08, "it fades, never pops")
		last = first.light_energy
	assert_true(last > t.group_light_energy * 0.5, "it is on near the eye: %f" % last)
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		assert_false(String(node.name).begins_with("CandleGlow"), "the rules' lamps hold no candle glow")
	# a fourth group, the church's altar, beyond the three: dark; then brought nearest, it takes the farthest one's place
	var church: Node3D = (load("res://scenes/world/buildings/poi_church.tscn") as PackedScene).instantiate() as Node3D
	tree.root.add_child(church)
	var altar: Light3D = church.find_child("altar_light*", true, false) as Light3D
	altar.visible = true      # whatever hour the clock shows
	flames._place_candles(church)
	var in_church: Array[Node] = church.find_children("CandleGlow*", "OmniLight3D", true, false)
	var fourth: OmniLight3D = in_church[0] as OmniLight3D
	for other: Node in in_church.slice(1):
		other.free()      # its other candles, votive lights and candle wheel: one group more is asked here
	lights.append(fourth)
	church.position += camera.global_position + Vector3(0.0, 0.0, 8.0) - fourth.global_position
	assert_eq(_run_lights(flames, lights, 90, 90), 3, "three lit")
	assert_false(fourth.visible, "the fourth is the farthest")
	church.position += camera.global_position + Vector3(0.0, 0.0, 0.5) - fourth.global_position
	var far_one: OmniLight3D = lights[0] as OmniLight3D
	for i: int in range(3):
		var other: OmniLight3D = lights[i] as OmniLight3D
		if other.global_position.distance_to(camera.global_position) > far_one.global_position.distance_to(camera.global_position):
			far_one = other
	assert_eq(_run_lights(flames, lights, 180, 90), 3)
	assert_true(fourth.visible, "the nearest has its light")
	assert_false(far_one.visible, "the farthest gave its up")
	altar.visible = false      # the altar's candles go out
	flames.update(270.0 / 60.0)
	assert_false(fourth.visible, "out with its candles, at once")
	assert_eq(_run_lights(flames, lights, 271, 90), 3)
	assert_true(far_one.visible, "the free light goes back")
	tree.root.remove_child(church)
	church.free()
	camera.global_position = Vector3(0.0, 1.7, 60.0)
	for i: int in range(361, 460):
		flames.update(float(i) / 60.0)
	assert_false(first.visible, "far: none")
	tree.root.remove_child(flames)
	flames.free()
	for node: Node in [place, camera]:
		tree.root.remove_child(node)
		node.free()


## Runs `frames` frames from frame `from`, holding at most three lights lit in every one; returns how many are lit at the end.
func _run_lights(flames: LivingFlames, lights: Array[Node], from: int, frames: int) -> int:
	var count: int = 0
	for i: int in range(from, from + frames):
		flames.update(float(i) / 60.0)
		count = 0
		for node: Node in lights:
			count += int((node as OmniLight3D).visible)
		assert_true(count <= 3, "frame %d: %d lit" % [i, count])
	return count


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
