extends TestCase
## CR-4: the forged things of the brewing bench and the first rite keep the names, sizes and places the code moves them by (studio/craft/plan.md 4),
## their changing parts take their numbers one instance at a time, and none is over its budget of triangles.

const DIR: String = "res://scenes/props/craft/"
const REPORTS: String = "res://assets/forged/craft/%s.json"
const BUDGET: int = 24000                         # a held thing of art-direction.md 9; a stand of herbs has 30,000 for both of its states
const HERBS: Array[String] = ["plant_hemlock", "plant_yarrow", "plant_dew_herb"]
## Scene: its nodes; behind a slash the shader values a node takes.
const NODES: Dictionary[String, Array] = {
	"mortar": ["Pestle", "Pestle/Grip", "Grist:fineness,tint", "Hold"],
	"coals_dish": ["Coals:glow", "PanSeat"],
	"brew_pan": ["Handle", "Liquid:fill,simmer,tint", "Lip"],
	"vial": ["Liquid:fill,tint", "Mouth", "Cork"],
	"paste_pot": ["Fill:fill,tint", "Mouth"],
	"recipe_leaf": [],
	"plant_hemlock": ["Whole", "Cut"], "plant_yarrow": ["Whole", "Cut"], "plant_dew_herb": ["Whole", "Cut"],
	"mandrake_root": ["Grip"],
	"corpse_candle": ["Wick"],
	"rite_circle": ["Ring:drawn", "Seat1", "Seat2"],
}

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _spawn(thing: String) -> Node3D:
	var packed: PackedScene = load(DIR + thing + ".tscn") as PackedScene
	assert_not_null(packed, thing)
	var node: Node3D = packed.instantiate() as Node3D
	_holder.add_child(node)
	return node


func _bounds(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var here: AABB = root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = here if first else box.merge(here)
		first = false
	return box


func _param(node: Node3D, key: StringName) -> Variant:
	return ((node as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter(key)


func test_every_scene_has_the_nodes_and_shader_values_of_the_plan() -> void:
	for thing: String in NODES:
		var node: Node3D = _spawn(thing)
		assert_true(node.transform.is_equal_approx(Transform3D.IDENTITY), thing + " stands at its origin")
		for entry: String in NODES[thing]:
			var part: Node3D = node.get_node_or_null(entry.get_slice(":", 0)) as Node3D
			assert_not_null(part, "%s has %s" % [thing, entry])
			if part == null or not entry.contains(":"):
				continue
			var material: ShaderMaterial = (part as MeshInstance3D).material_override as ShaderMaterial
			assert_not_null(material, "%s/%s has a material of its own" % [thing, part.name])
			var known: Array[String] = []
			for u: Dictionary in material.shader.get_shader_uniform_list():
				known.append(str(u["name"]))
			for key: String in entry.get_slice(":", 1).split(","):
				assert_true(known.has(key), "%s/%s takes %s" % [thing, part.name, key])


func test_two_instances_do_not_share_what_code_changes() -> void:
	var a: Node3D = _spawn("vial")
	var b: Node3D = _spawn("vial")
	((a.get_node("Liquid") as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter(&"fill", 0.7)
	assert_almost(float(str(_param(a.get_node("Liquid") as Node3D, &"fill"))), 0.7, 0.001, "the one is filled")
	assert_almost(float(str(_param(b.get_node("Liquid") as Node3D, &"fill"))), 0.0, 0.001, "the other stays empty")


func test_sizes() -> void:
	# thing: least and most of its height, of its longest side on the ground (metres)
	var want: Dictionary[String, PackedFloat32Array] = {
		"mortar": PackedFloat32Array([0.16, 0.24, 0.14, 0.20]), "coals_dish": PackedFloat32Array([0.10, 0.14, 0.18, 0.26]), "brew_pan": PackedFloat32Array([0.06, 0.10, 0.28, 0.38]), "vial": PackedFloat32Array([0.09, 0.11, 0.04, 0.09]), "paste_pot": PackedFloat32Array([0.05, 0.07, 0.07, 0.20]),
		"recipe_leaf": PackedFloat32Array([0.002, 0.04, 0.15, 0.20]), "corpse_candle": PackedFloat32Array([0.18, 0.21, 0.05, 0.09]), "plant_hemlock": PackedFloat32Array([0.90, 1.25, 0.3, 0.9]), "plant_yarrow": PackedFloat32Array([0.40, 0.65, 0.2, 0.7]),
		"plant_dew_herb": PackedFloat32Array([0.20, 0.42, 0.25, 0.6]), "mandrake_root": PackedFloat32Array([0.05, 0.14, 0.26, 0.42]),
	}
	for thing: String in want:
		var box: AABB = _bounds(_spawn(thing))
		var row: PackedFloat32Array = want[thing]
		var long: float = maxf(box.size.x, box.size.z)
		assert_true(box.size.y >= row[0] and box.size.y <= row[1], "%s is %.3f m high" % [thing, box.size.y])
		assert_true(long >= row[2] and long <= row[3], "%s is %.3f m long" % [thing, long])
		assert_true(box.position.y < 0.012, "%s stands on what it stands on (%.3f)" % [thing, box.position.y])


func test_things_fit_each_other() -> void:
	var coals: Node3D = _spawn("coals_dish")
	var seat: float = (coals.get_node("PanSeat") as Node3D).position.y
	assert_almost(_bounds(coals).end.y, seat, 0.006, "the pan stands on the dish's straps, not in the air")
	var vial: Node3D = _spawn("vial")
	var mouth: Node3D = vial.get_node("Mouth") as Node3D
	assert_almost(mouth.position.y, _bounds(vial).end.y, 0.003, "the mouth is the vial's rim")
	var ring: Node3D = _spawn("rite_circle")
	for seat_name: String in ["Seat1", "Seat2"]:
		assert_true((ring.get_node(seat_name) as Node3D).position.length() < 1.5 - 0.35, seat_name + " lies inside the ring")


func test_plants_are_whole_until_they_are_cut() -> void:
	for thing: String in HERBS:
		var node: Node3D = _spawn(thing)
		assert_true((node.get_node("Whole") as Node3D).visible and not (node.get_node("Cut") as Node3D).visible, thing)


func test_triangles_are_within_budget() -> void:
	for thing: String in NODES:
		if thing == "rite_circle":
			continue                                  # a box: its furrow is the shader's
		var json: JSON = JSON.new()
		assert_eq(json.parse(FileAccess.get_file_as_string(REPORTS % thing)), OK, thing)
		var report: Dictionary = json.data
		var count: int = str(report["triangles"]).to_int()
		assert_true(count > 100 and count <= (30000 if HERBS.has(thing) else BUDGET), "%s has %d triangles" % [thing, count])


func test_the_candle_burns_leans_turns_blue_and_goes_out() -> void:
	var candle: CorpseCandle = _spawn("corpse_candle") as CorpseCandle
	assert_null(candle.get_node_or_null("Flame"), "unlit it has no flame at all")
	var tallow: ShaderMaterial = (candle.get_node("Tallow") as MeshInstance3D).material_override as ShaderMaterial
	for sheet: String in ["albedo", "normal", "roughness", "ao"]:
		var map: Texture2D = tallow.get_shader_parameter(sheet + "_tex")
		assert_true(map != null and map.resource_path.get_file().get_basename() == sheet, "its %s sheet is the %s" % [sheet, sheet])
	candle.light_up(true)
	var flame: Node3D = candle.get_node("Flame") as Node3D
	var light: OmniLight3D = candle.get_node("FlameLight") as OmniLight3D
	assert_true(flame.visible and light.visible, "it burns")
	assert_true(flame.position.is_equal_approx((candle.get_node("Wick") as Node3D).position), "on its wick")
	var calm: float = flame.scale.y
	var warm: Color = light.light_color
	candle.wind = Vector3(1.2, 0.0, 0.0)
	candle.gutter = 1.0
	for i: int in range(60):
		candle._process(1.0 / 60.0)
	assert_true(flame.scale.y < calm * 0.85, "drowning it sinks")
	candle.wind = Vector3.ZERO
	candle.gutter = 0.0
	candle.blue = 1.0
	for i: int in range(180):
		candle._process(1.0 / 60.0)
	assert_true(flame.scale.y < calm * 0.75, "the blue flame is small")
	assert_true(light.light_color.b > light.light_color.r and warm.r > warm.b, "and blue")
	candle.snuff()
	assert_true(not flame.visible and not light.visible and (candle.get_node("Smoke") as Node3D).visible, "out, with a thread of smoke")
	for i: int in range(240):
		candle._process(1.0 / 60.0)
	assert_false((candle.get_node("Smoke") as Node3D).visible, "the smoke is gone")


func test_the_mandrake_of_the_crossroads_has_its_three_looks() -> void:
	var node: Node3D = (load("res://scenes/props/forged/mandrake.tscn") as PackedScene).instantiate() as Node3D
	_holder.add_child(node)
	assert_true(node is StaticBody3D, "it can be found by a ray")
	for look: String in ["Whole", "Withered", "Dug"]:
		var part: MeshInstance3D = node.get_node_or_null("Mesh/" + look) as MeshInstance3D
		assert_not_null(part, look)
		assert_eq(part.visible, look == "Whole", look)
		var ground: MeshInstance3D = part.get_node(look + "Ground") as MeshInstance3D
		var box: AABB = part.get_aabb().merge(ground.get_aabb())
		assert_true(box.position.y > -0.14 and box.position.y < 0.0, "%s has its foot in the ground (%.3f)" % [look, box.position.y])
		assert_true(box.end.y > 0.03 and box.end.y < 0.30, "%s is %.3f m high" % [look, box.end.y])
	var json: JSON = JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string("res://assets/forged/props/mandrake.json")), OK, "report")
	var report: Dictionary = json.data
	var by_node: Dictionary = report["triangles_by_node"]
	for look: String in ["Whole", "Withered", "Dug"]:
		var count: int = str(by_node[look]).to_int() + str(by_node[look + "Ground"]).to_int()
		assert_true(count > 600 and count <= 12000, "%s has %d triangles" % [look, count])
