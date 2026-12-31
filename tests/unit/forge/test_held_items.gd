extends TestCase
## M0-14: held items are in metres (art-direction.md 8), have grip markers at their origin, lamps are in group `lamp`,
## forged props stay under their triangle budget, the first-person arms keep the 65-bone skeleton.

const HELD_DIR: String = "res://scenes/props/held/"
const PROPS_DIR: String = "res://scenes/props/forged/"
const TOLERANCE: float = 0.03
## item id -> length in metres from the table of art-direction.md 8 (the longest side of the mesh bounds)
const AD_LENGTH: Dictionary[String, float] = {
	"knife": 0.34, "throwing_knife": 0.28, "pitchfork": 1.69, "club": 0.79, "handaxe": 0.52, "crossbow": 0.86,
	"bolt": 0.37, "arming_sword": 0.95, "buckler": 0.50, "hand_lantern": 0.33, "torch": 0.65,
	"watchman_staff": 1.70, "hand_bell": 0.12,
}
const TWO_HANDED: Array[String] = ["pitchfork", "crossbow"]
const MADE_HELD: Array[String] = ["garlic_braid", "relic", "bandage_roll", "watchman_staff", "hand_bell"]
const PROPS: Array[String] = ["washbasin", "pillory", "herb_rows",          # the mandrake was made anew: test_craft_things.gd
		"hanging_bundles", "hanging_chains", "brazier"]

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _spawn(path: String) -> Node3D:
	var ps: PackedScene = load(path) as PackedScene
	assert_not_null(ps, path)
	var n: Node3D = ps.instantiate() as Node3D
	_holder.add_child(n)
	return n


func _mesh_aabb(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var local: AABB = root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box


func _longest(box: AABB) -> float:
	return maxf(box.size.x, maxf(box.size.y, box.size.z))


func _report(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	assert_not_null(f, path)
	var json: JSON = JSON.new()
	assert_eq(json.parse(f.get_as_text()), OK, path)
	var data: Dictionary = json.data
	return data


func _num(rep: Dictionary, key: String) -> float:
	var v: Variant = rep[key]
	assert_true(typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT, key + " is a number")
	return v if typeof(v) == TYPE_FLOAT else 0.0 + v


func test_lengths_match_the_art_direction_table() -> void:
	for id: String in AD_LENGTH:
		var node: Node3D = _spawn(HELD_DIR + id + ".tscn")
		var box: AABB = _mesh_aabb(node)
		var want: float = AD_LENGTH[id]
		var err: float = absf(_longest(box) - want) / want
		assert_true(err <= TOLERANCE, "%s measured %f vs AD %f (%.1f%%)" % [id, _longest(box), want, err * 100.0])


func test_every_item_has_a_grip_marker_at_its_origin_and_a_drop_body() -> void:
	for id: String in AD_LENGTH.keys() + MADE_HELD:
		var node: Node3D = _spawn(HELD_DIR + id + ".tscn")
		assert_true(node is RigidBody3D, id + " is a RigidBody3D")
		assert_eq((node as RigidBody3D).collision_layer, 16, id + " collision layer debris")
		var grip: Marker3D = node.get_node_or_null("grip_main") as Marker3D
		assert_not_null(grip, id + " grip_main")
		if grip != null:
			assert_almost(grip.position.length(), 0.0, 0.001, id + " grip at the origin")
		assert_not_null(node.get_node_or_null("Shape") as CollisionShape3D, id + " shape")
	for id: String in TWO_HANDED + ["watchman_staff"]:
		var node: Node3D = _spawn(HELD_DIR + id + ".tscn")
		assert_not_null(node.get_node_or_null("grip_off") as Marker3D, id + " grip_off")


## The player's hands take the model alone, without the thing's own scene: a stab with the crossbow asks it where the other hand goes.
func test_the_models_of_two_handed_weapons_carry_the_other_hands_place() -> void:
	for id: String in TWO_HANDED:
		var model: Node3D = _spawn("res://assets/forged/held/%s.glb" % id)
		assert_not_null(model.get_node_or_null("grip_off") as Node3D, id + ".glb grip_off")


func test_painted_materials_have_textures() -> void:
	for id: String in ["knife", "club", "crossbow", "pillory"]:
		var path: String = (PROPS_DIR if id == "pillory" else HELD_DIR) + id + ".tscn"
		var node: Node3D = _spawn(path)
		var textured: int = 0
		for n: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			for s: int in range(mi.mesh.get_surface_count()):
				var m: StandardMaterial3D = mi.mesh.surface_get_material(s) as StandardMaterial3D
				if m != null and m.albedo_texture != null and m.normal_texture != null:
					textured += 1
				var sm: ShaderMaterial = mi.mesh.surface_get_material(s) as ShaderMaterial    # M2-U: the metal and wood are external master_world materials
				if sm != null and sm.get_shader_parameter(&"albedo_tex") != null and sm.get_shader_parameter(&"normal_tex") != null:
					textured += 1
		assert_true(textured > 0, id + " has painted (textured) materials")


func test_m2u_metal_is_dark_and_the_torch_flame_is_particles() -> void:
	var steel: ShaderMaterial = load("res://assets/forged/materials/held/mat_held_steel.tres") as ShaderMaterial
	var rust: ShaderMaterial = load("res://assets/forged/materials/held/mat_held_rust.tres") as ShaderMaterial
	assert_not_null(steel, "steel material")
	assert_not_null(rust, "rust material")
	var metal: float = steel.get_shader_parameter(&"metallic")
	assert_true(metal >= 0.7, "steel is metal")
	var rough: float = steel.get_shader_parameter(&"roughness_min")
	assert_true(rough >= 0.45 and rough <= 0.6, "steel roughness floor 0.45-0.6")
	var torch: Node3D = _spawn(HELD_DIR + "torch.tscn")
	var flame: CPUParticles3D = torch.find_child("Flame", true, false) as CPUParticles3D
	assert_not_null(flame, "torch flame is a particle emitter")
	assert_true(flame is TorchFlame, "torch flame has the burn script")
	var cone: bool = false
	for n: Node in torch.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			if mi.mesh.surface_get_material(s).resource_name == "held_flame":
				cone = true
	assert_false(cone, "no opaque flame cone in the torch mesh")


func test_lamps() -> void:
	var lantern: Node3D = _spawn(HELD_DIR + "hand_lantern.tscn")
	var torch: Node3D = _spawn(HELD_DIR + "torch.tscn")
	var l_light: OmniLight3D = lantern.get_node("Light") as OmniLight3D
	var t_light: OmniLight3D = torch.get_node("Light") as OmniLight3D
	assert_true(l_light.is_in_group(GroupNames.LAMP) and t_light.is_in_group(GroupNames.LAMP), "both in group lamp")
	assert_almost(l_light.omni_range, 9.0, 0.001, "lantern radius 9 m")
	assert_almost(t_light.omni_range, 7.0, 0.001, "torch radius 7 m")
	assert_almost(l_light.light_color.r, 0xD9 / 255.0, 0.01, "tallow amber")
	assert_almost(l_light.light_color.g, 0x8A / 255.0, 0.01, "tallow amber")
	assert_true((torch.get_node("Light") as HeldFlame).flicker_depth > 0.0, "torch flickers")
	# MOOD-17: the lantern moves too, but little: depth 0 keeps it the calm flame behind panes (FlameMotion.Kind.LANTERN)
	assert_almost((lantern.get_node("Light") as HeldFlame).flicker_depth, 0.0, 0.0001, "lantern is the calm kind")


func test_flicker_stays_in_its_band() -> void:
	var lo: float = 2.0
	var hi: float = -1.0
	for i: int in range(2000):
		var v: float = HeldFlame.flicker_factor(float(i) * 0.013, 7.0, 0.35)
		lo = minf(lo, v)
		hi = maxf(hi, v)
	assert_true(hi <= 1.0 and lo >= 0.65 - 0.0001, "band %f..%f" % [lo, hi])
	assert_true(hi - lo > 0.1, "it actually moves")


func test_forged_props_are_under_600_triangles() -> void:
	for id: String in PROPS:
		var rep: Dictionary = _report("res://assets/forged/props/%s.json" % id)
		assert_true(int(_num(rep, "triangles")) <= 600, "%s %d triangles" % [id, int(_num(rep, "triangles"))])
		var node: Node3D = _spawn(PROPS_DIR + id + ".tscn")
		assert_true(node is StaticBody3D, id + " StaticBody3D")
	for id: String in MADE_HELD:
		var rep: Dictionary = _report("res://assets/forged/held/%s.json" % id)
		assert_true(int(_num(rep, "triangles")) <= 400, "%s %d triangles" % [id, int(_num(rep, "triangles"))])


func test_props_stand_on_the_ground() -> void:
	for id: String in ["washbasin", "pillory", "herb_rows", "brazier"]:
		var box: AABB = _mesh_aabb(_spawn(PROPS_DIR + id + ".tscn"))
		assert_true(absf(box.position.y) < 0.02, "%s bottom at y=%f" % [id, box.position.y])


## P3-R: the artist's rig, renamed to the bones FpArms reads: two arms of clavicle, upper arm, forearm, hand, three joints per finger and thumb, one
## shared chest; the fourth finger bones (tips without weights) are unused leaves at the fingertips.
func test_first_person_arms_have_the_bones_fparms_reads() -> void:
	var node: Node3D = _spawn(HELD_DIR + "fp_arms.tscn")
	var skels: Array[Node] = node.find_children("*", "Skeleton3D", true, false)
	assert_eq(skels.size(), 1, "one skeleton")
	var sk: Skeleton3D = skels[0] as Skeleton3D
	assert_eq(sk.get_bone_count(), 51, "51 bones: a chest and 25 per arm (the five fingertip leaves included)")
	for side: String in ["_l", "_r"]:
		for b: String in ["clavicle", "upperarm", "lowerarm", "hand", "palm"]:
			assert_true(sk.find_bone(b + side) >= 0, b + side)
		for f: String in ["index", "middle", "ring", "pinky", "thumb"]:
			for k: int in range(1, 4):
				assert_true(sk.find_bone("%s_0%d%s" % [f, k, side]) >= 0, "%s_0%d%s" % [f, k, side])
			assert_true(sk.find_bone("%s_04_leaf%s" % [f, side]) >= 0, "the %s tip leaf" % f)
		assert_eq(sk.get_bone_parent(sk.find_bone("ring_01" + side)), sk.find_bone("hand" + side), "the chains hang on the hand bone")
		assert_eq(sk.get_bone_parent(sk.find_bone("upperarm" + side)), sk.find_bone("clavicle" + side), "the clavicle is the arm's parent")
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	assert_true(meshes.size() >= 1 and (meshes[0] as MeshInstance3D).skin != null, "skinned mesh")


## The forearm and hand mesh is within the first-person budget (as much as one film villager: the hands are the nearest thing in every picture, and
## they cast no shadow), is one surface and has its map set. The hand is forged at its final size: hand_scale is 1.0.
func test_first_person_arms_mesh_budget_and_hand_scale() -> void:
	var rep: Dictionary = _report("res://assets/forged/fp_arms/fp_arms.json")
	assert_true(int(_num(rep, "triangles")) <= int(_num(rep, "budget_triangles")), "fp_arms within its triangle budget")
	assert_true(int(_num(rep, "budget_triangles")) <= 60000, "fp_arms budget is at most 60000")
	assert_almost(CombatFeel.new().hand_scale, 1.0, 0.0001, "the hand is built at its final size")
	for tex: String in ["albedo.webp", "normal.webp", "rough.png", "ao.png", "mask.png"]:
		assert_true(ResourceLoader.exists("res://assets/forged/fp_arms/fp_arms_" + tex), "arms " + tex)
	var node: Node3D = _spawn(HELD_DIR + "fp_arms.tscn")
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	var mi: MeshInstance3D = meshes[0] as MeshInstance3D
	assert_eq(mi.mesh.get_surface_count(), 1, "the arms are one surface")
