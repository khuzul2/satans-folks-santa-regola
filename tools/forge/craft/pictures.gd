extends CaptureRunner
## Pictures of the brewing bench's things, the herbs and the first rite in the game's own light (tools/forge/craft). The game is not loaded: a bench top in the
## dark with one candle, the crossroads by day and by night, and the player's arms. Shots: `--shots=bench,mortar,fire,pan,vial,pot,leaf,ring,ring_near,root,
## candle,hand,herbs_1,herbs_10,mandrake_day,mandrake_night,pose_<name>`, each with settings of its own after colons (`candle:blue=1`); `--frames-warmup=30` or more,
## else the film pass has not settled.
## `godot --path . res://tools/forge/craft/pictures.tscn -- --out=<dir> --size=1280x720 --shots=bench --hour=23`

const THING: String = "res://scenes/props/craft/%s.tscn"
const BENCH_PLACES: Dictionary[String, Vector3] = {
	"mortar": Vector3(-0.19, 0.0, 0.0), "coals_dish": Vector3(0.05, 0.0, -0.05), "vial": Vector3(0.25, 0.0, 0.06), "paste_pot": Vector3(0.27, 0.0, -0.08), "recipe_leaf": Vector3(-0.40, 0.0, 0.02),
}
## Shot: from where, to where, field of view; all in the bench's frame.
const NEAR: Dictionary[String, Array] = {
	"bench": [Vector3(0.0, 0.5, 0.42), Vector3(0.02, 0.04, -0.02), 62.0],
	"mortar": [Vector3(-0.12, 0.27, 0.24), Vector3(-0.19, 0.07, 0.0), 45.0],
	"grist": [Vector3(-0.17, 0.27, 0.10), Vector3(-0.19, 0.05, 0.0), 40.0],
	"fire": [Vector3(0.12, 0.25, 0.22), Vector3(0.05, 0.07, -0.05), 48.0],
	"pan": [Vector3(0.20, 0.32, 0.26), Vector3(0.05, 0.12, 0.03), 52.0],
	"vial": [Vector3(0.21, 0.13, 0.27), Vector3(0.255, 0.045, 0.06), 36.0],
	"pot": [Vector3(0.24, 0.17, 0.12), Vector3(0.28, 0.03, -0.07), 45.0],
	"leaf": [Vector3(-0.40, 0.25, 0.14), Vector3(-0.40, 0.0, 0.02), 45.0],
}

var _field: HeightField
var _things: Dictionary[String, Node3D] = {}
var _candle: OmniLight3D
var _arms: FpArms


func _build_scene() -> void:
	GraphicsQuality.apply_viewport(viewport, GraphicsQuality.tuning(), arg("quality", "1").to_int())
	_field = HeightField.load_default()
	camera.near = 0.02


func _run_shots() -> void:
	var said: Dictionary = args.duplicate()
	for wish: String in arg("shots", "bench").split(","):
		_clear()
		args = said.duplicate()
		var words: PackedStringArray = wish.split(":")
		var shot: String = words[0]
		for word: String in words.slice(1):                  # `candle:blue=1:gutter=0.5`: only for this one picture
			args[word.get_slice("=", 0)] = word.get_slice("=", 1)
		if NEAR.has(shot):
			_bench(shot)
		elif not has_method("_shot_" + shot):
			fail("no such shot: " + shot)
			continue
		else:
			call("_shot_" + shot)
		await save_shot(wish.replace(":", "_").replace("=", ""))


func _clear() -> void:
	if _arms != null:
		camera.remove_child(_arms)
		_arms.queue_free()
		_arms = null
	for n: Node in world_root.get_children():
		world_root.remove_child(n)
		n.queue_free()
	_things.clear()


func _thing(thing: String, at: Vector3, yaw_deg: float = 0.0) -> Node3D:
	var node: Node3D = instance_subject(THING % thing)
	if node != null:
		node.position = at
		node.rotation.y = deg_to_rad(yaw_deg)
		_things[thing] = node
	return node


func _set_param(thing: String, part: String, key: StringName, value: Variant) -> void:
	var mesh: MeshInstance3D = _things[thing].get_node(part) as MeshInstance3D
	(mesh.material_override as ShaderMaterial).set_shader_parameter(key, value)


func _slab(at: Vector3, extent: Vector3, material: String) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = extent
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = load("res://assets/forged/materials/%s.tres" % material) as Material
	mi.position = at
	world_root.add_child(mi)


func _bench(shot: String) -> void:
	apply_hour(23.0)
	var up: Vector3 = Vector3(0.0, 30.0, 0.0)
	_slab(up + Vector3(0.0, -0.03, 0.0), Vector3(1.6, 0.06, 0.62), "mat_inn_planks_aged")
	_slab(up + Vector3(0.0, 0.5, -0.36), Vector3(1.6, 1.4, 0.06), "mat_timber_worn")
	for thing: String in BENCH_PLACES:
		_thing(thing, up + BENCH_PLACES[thing], 20.0 if thing == "mortar" else (12.0 if thing == "recipe_leaf" else 0.0))
	var pan_at: Vector3 = up + BENCH_PLACES["coals_dish"] + (_things["coals_dish"].get_node("PanSeat") as Node3D).position
	_thing("brew_pan", pan_at if shot in ["pan", "bench"] else up + Vector3(0.10, 0.0, 0.5), 10.0)
	_set_param("coals_dish", "Coals", &"glow", arg("glow", "0.55").to_float())
	_set_param("mortar", "Grist", &"fineness", arg("fine", "0.2").to_float())
	_set_param("brew_pan", "Liquid", &"simmer", arg("simmer", "0.6").to_float())
	_set_param("vial", "Liquid", &"fill", arg("fill", "0.7").to_float())
	_set_param("paste_pot", "Fill", &"fill", arg("fill", "0.7").to_float())
	if arg("tied", "0") == "1":
		_part("paste_pot", "LidOn").visible = true
		_part("paste_pot", "Lid").visible = false
	if shot == "grist":
		(_things["mortar"].get_node("Pestle") as Node3D).visible = false
	_candle = OmniLight3D.new()
	_candle.light_color = Color(1.0, 0.62, 0.30)
	_candle.omni_range = 4.0
	_candle.omni_attenuation = 1.4
	_candle.light_energy = arg("candle", "0.5").to_float()
	_candle.light_size = 0.01
	_candle.shadow_enabled = true
	_candle.position = up + Vector3(-0.30, 0.30, 0.16)
	world_root.add_child(_candle)
	var look: Array = NEAR[shot]
	var from: Vector3 = look[0]
	var to: Vector3 = look[1]
	var fov: float = look[2]
	point_camera(up + from, up + to, fov)


## Wax, honeycomb, stick and spill (craft.py hand) on the board.
func _shot_hand() -> void:
	_bench("vial")
	for thing: String in BENCH_PLACES:
		_things[thing].visible = false
	_things["brew_pan"].visible = false
	var up: Vector3 = Vector3(0.0, 30.0, 0.0)
	_thing("wax_cake", up + Vector3(-0.05, 0.010, 0.02), 30.0)
	_thing("honeycomb", up + Vector3(0.02, 0.011, 0.03), -20.0)
	var spill: Node3D = _thing("candle_spill", up + Vector3(-0.09, 0.003, 0.09))
	spill.rotation = Vector3(0.0, 0.2, -PI * 0.5)
	var stick: Node3D = _thing("ring_stick", up + Vector3(-0.12, 0.012, -0.05))
	stick.rotation = Vector3(0.0, 0.1, -PI * 0.5)
	_candle.position = up + Vector3(-0.20, 0.25, 0.16)
	point_camera(up + Vector3(-0.02, 0.17, 0.20), up + Vector3(-0.01, 0.0, 0.02), 50.0)


## The ground round a place of the valley with what stands there.
func _valley(at: Vector2, places: Array[String] = []) -> Vector3:
	var half: int = roundi(TerrainConsts.WORLD_HALF / TerrainConsts.CHUNK_SIZE)
	var cx: int = floori(at.x / TerrainConsts.CHUNK_SIZE)
	var cz: int = floori(at.y / TerrainConsts.CHUNK_SIZE)
	for ix: int in range(cx - 1, cx + 2):
		for iz: int in range(cz - 1, cz + 2):
			var path: String = "res://scenes/world/chunks/%s_lod0.res" % TerrainConsts.chunk_name(ix + half, iz + half)
			if not ResourceLoader.exists(path):
				continue
			var ground: MeshInstance3D = MeshInstance3D.new()
			ground.mesh = load(path) as Mesh
			ground.material_override = load("res://scenes/world/terrain_master.tres") as Material
			ground.position = TerrainConsts.chunk_origin(ix + half, iz + half)
			world_root.add_child(ground)
	var here: Vector3 = Vector3(at.x, _field.height_at(at.x, at.y), at.y)
	for place: String in places:
		var node: Node3D = instance_subject("res://scenes/world/poi/%s.tscn" % place)
		if node != null:
			node.position = here
	if arg("grass", "1") != "0":
		world_root.add_child(GrassField.new())
	return here


func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z), z)


func _look_down(at: Vector3, from: Vector3, fov: float = 60.0) -> void:
	point_camera(at + from, at, fov)


func _rite(drawn: float, lit: bool) -> Vector3:
	apply_hour(arg("hour", "2").to_float())
	var here: Vector3 = _valley(Vector2(0.0, 196.0), ["poi_crossroads"])
	_thing("rite_circle", here)
	_set_param("rite_circle", "Ring", &"drawn", drawn)
	if drawn >= 1.0:
		var ring: Node3D = _things["rite_circle"]
		for pair: Array in [["Seat1", "mandrake_root"], ["Seat2", "corpse_candle"]]:
			var seat_name: String = pair[0]
			var thing: String = pair[1]
			var at: Vector3 = (ring.get_node(seat_name) as Node3D).global_position
			_thing(thing, _on_ground(at.x, at.z))
		if lit:
			_light_candle()
	return here


func _light_candle() -> void:
	var candle: CorpseCandle = _things["corpse_candle"] as CorpseCandle
	candle.light_up(true)
	candle.gutter = arg("gutter", "0").to_float()
	candle.blue = arg("blue", "0").to_float()
	candle.wind = Vector3(arg("wind", "0").to_float(), 0.0, 0.0)


func _shot_ring() -> void:
	var here: Vector3 = _rite(arg("drawn", "1").to_float(), true)
	_look_down(here + Vector3(0.0, 0.0, 0.2), Vector3(0.0, 1.62, 2.3), 72.0)


func _shot_ring_day() -> void:
	args["hour"] = "11"
	var here: Vector3 = _rite(arg("drawn", "1").to_float(), false)
	_look_down(here + Vector3(0.0, 0.0, 0.2), Vector3(0.0, 1.62, 2.3), 72.0)


func _shot_candle() -> void:
	_rite(1.0, true)
	_look_down(_things["corpse_candle"].global_position + Vector3(0.0, 0.11, 0.0), Vector3(0.10, 0.12, 0.44), 45.0)


func _shot_root() -> void:
	_rite(1.0, true)
	_look_down(_things["mandrake_root"].global_position + Vector3(0.0, 0.03, 0.0), Vector3(0.12, 0.42, 0.30), 45.0)


func _shot_root_day() -> void:
	args["hour"] = "12"
	_rite(1.0, false)
	_look_down(_things["mandrake_root"].global_position + Vector3(0.0, 0.03, 0.0), Vector3(0.06, 0.40, 0.26), 45.0)


func _herbs(from: float, high: float, fov: float) -> void:
	apply_hour(arg("hour", "11").to_float())
	var x: float = arg("x", "6").to_float()
	var z: float = arg("z", "160").to_float()
	_valley(Vector2(x, z))
	var wanted: String = arg("herb", "all")
	var i: int = 0
	for herb: String in ["hemlock", "yarrow", "dew_herb"]:
		if wanted != "all" and wanted != herb:
			continue
		var side: float = (float(i) - 1.0) * 0.75 if wanted == "all" else 0.0
		var node: Node3D = _thing("plant_" + herb, _on_ground(x + side, z), 25.0 * float(i))
		if arg("cut", "0") == "1":
			(node.get_node("Whole") as Node3D).visible = false
			(node.get_node("Cut") as Node3D).visible = true
		i += 1
	_look_down(_on_ground(x, z) + Vector3(0.0, arg("look", "0.35").to_float(), 0.0), Vector3(0.0, high, from), fov)


func _shot_herbs_1() -> void:
	_herbs(1.15, 1.0, 75.0)


func _shot_herbs_10() -> void:
	_herbs(10.0, 1.3, 40.0)


func _mandrake(state: String, from: Vector3) -> void:
	var here: Vector3 = _valley(Vector2(0.0, 196.0), ["poi_crossroads"])
	var plant: Node3D = world_root.find_child("Mandrake", true, false) as Node3D
	for look: String in ["Whole", "Withered", "Dug"]:
		(plant.get_node("Mesh/" + look) as Node3D).visible = look == state
	plant.global_position.y = here.y + arg("up", "0").to_float()
	_look_down(plant.global_position + Vector3(0.0, 0.06, 0.0), from, 50.0)


func _shot_mandrake_night() -> void:
	apply_hour(23.0)
	_mandrake("Whole", Vector3(0.2, 0.75, 0.85))


func _shot_mandrake_day() -> void:
	apply_hour(12.0)
	_mandrake("Withered", Vector3(0.2, 0.75, 0.85))


func _shot_mandrake_dug() -> void:
	apply_hour(arg("hour", "12").to_float())
	_mandrake("Dug", Vector3(0.15, 0.65, 0.60))


func _shot_mandrake_noon() -> void:
	apply_hour(12.0)
	_mandrake("Whole", Vector3(0.2, 0.75, 0.85))


# --- the hands ------------------------------------------------------------------------------------------------------------------

## The player's arms before the camera; {side: [pose, the handle frame in the world]}. A side that is not named hangs out of the picture.
func _hands(wanted: Dictionary[StringName, Array]) -> void:
	_arms = FpArms.new()
	camera.add_child(_arms)
	_arms.setup(load(FpRig.FEEL_PATH) as CombatFeel)
	for s: StringName in FpArms.SIDES:
		if not wanted.has(s):
			_arms.set_arm_shown(s, false)
			continue
		var pose: StringName = wanted[s][0]
		var frame: Transform3D = wanted[s][1]
		_arms.set_pose(s, pose)
		_arms.advance(5.0)
		var pole: Vector3 = camera.global_basis * (_arms.feel.pole_right if s == &"r" else _arms.feel.pole_left)
		var side: FpArms.ArmSide = _arms.aim_frame(s, frame, _arms.wrist_pole(s, frame, pole))
		print("[CRAFT] %s %s gap %.1f mm, elbow swung %.0f deg" % [pose, s, side.grip_gap * 1000.0, _elbow_swing(s, frame, pole)])


func _elbow_swing(s: StringName, frame: Transform3D, pole: Vector3) -> float:
	var side: FpArms.ArmSide = _arms.sides[s]
	var inv: Transform3D = _arms.skeleton.global_transform.affine_inverse()
	var want: Transform3D = Transform3D(inv.basis.orthonormalized() * frame.basis.orthonormalized(), inv * frame.origin) * side.socket.affine_inverse()
	var up: Vector3 = (inv.basis * _arms.global_transform.basis.y).normalized()
	var swung: float = FpWrist.best_swivel(side.rest_upper.origin, want.origin, side.upper_len, side.lower_len, inv.basis * pole, _arms.feel.reach_margin, want.basis, FpWrist.hand_axes(side), up)
	return rad_to_deg(absf(swung))


static func _frame(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


func _part(thing: String, part: String) -> Node3D:
	return _things[thing].find_child(part, true, false) as Node3D


## Where the brewer's eye is over the bench.
func _brewer(to: Vector3 = Vector3(0.0, 0.06, 0.0)) -> void:
	var from: Vector3 = Vector3(0.0, 0.5, 0.42)
	if arg("near", "0") == "1":
		from = Vector3(-0.02, 0.30, 0.30)
	point_camera(Vector3(0.0, 30.0, 0.0) + from, Vector3(0.0, 30.0, 0.0) + to, 62.0)


func _shot_pose_pestle() -> void:
	_bench("bench")
	var mortar: Node3D = _things["mortar"]
	mortar.position += Vector3(0.21, 0.0, 0.05)
	mortar.rotation = Vector3.ZERO
	var coals: Node3D = _things["coals_dish"]
	coals.position += Vector3(0.24, 0.0, -0.08)
	(_things["brew_pan"] as Node3D).position = Vector3(0.0, 0.0, 0.0)
	var pestle: Node3D = _part("mortar", "Pestle")
	pestle.transform = Transform3D(Basis(Vector3(0.3, 0.0, -1.0).normalized(), deg_to_rad(14.0)), Vector3(0.012, 0.045, 0.006))
	_brewer(Vector3(0.02, 0.08, 0.04))
	var grip: Transform3D = _part("mortar", "Grip").global_transform
	_hands({&"r": [&"pestle", _frame(grip.origin, grip.basis.y, Vector3(1.0, 0.0, 0.45))], &"l": [&"mortar_hold", _part("mortar", "Hold").global_transform]})


func _shot_pose_pan_handle() -> void:
	_bench("bench")
	_brewer(Vector3(0.05, 0.08, 0.04))
	_hands({&"r": [&"pan_handle", _part("brew_pan", "Handle").global_transform]})


func _shot_pose_vial_hold() -> void:
	_bench("bench")
	var vial: Node3D = _things["vial"]
	vial.position = Vector3(0.0, 30.0, 0.12)
	var pan: Node3D = _things["brew_pan"]
	pan.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(38.0)), Vector3(0.0, 30.0, 0.0))
	pan.position += _part("vial", "Mouth").global_position + Vector3(0.0, 0.02, 0.0) - _part("brew_pan", "Lip").global_position
	_things["coals_dish"].position += Vector3(-0.10, 0.0, -0.09)
	_things["mortar"].position += Vector3(0.36, 0.0, -0.10)
	_brewer(Vector3(0.02, 0.08, 0.06))
	_hands({&"r": [&"pan_handle", _part("brew_pan", "Handle").global_transform],
			&"l": [&"vial_hold", _frame(vial.global_position + Vector3(0.0, 0.044, 0.0), Vector3.UP, Vector3(-1.0, 0.0, 0.35))]})


func _shot_pose_pinch() -> void:
	_bench("bench")
	(_things["brew_pan"] as Node3D).position = Vector3.ZERO
	(_things["mortar"] as Node3D).position += Vector3(0.21, 0.0, 0.05)
	(_things["coals_dish"] as Node3D).position += Vector3(0.24, 0.0, -0.08)
	_brewer(Vector3(0.02, 0.10, 0.04))
	var at: Vector3 = Vector3(0.06, 30.20, 0.07)
	var sprig: Node3D = _thing("plant_yarrow", at - Vector3(0.0, 0.10, 0.0))
	sprig.scale = Vector3.ONE * 0.35
	_hands({&"r": [&"pinch", _frame(at, Vector3(-0.2, 1.0, -0.1), Vector3(0.8, 0.5, 0.6))]})


func _shot_pose_cup_flame() -> void:
	_rite(1.0, true)
	var candle: Node3D = _things["corpse_candle"]
	var flame: Vector3 = _part("corpse_candle", "Wick").global_position + Vector3(0.0, 0.028, 0.0)
	point_camera(candle.global_position + Vector3(0.02, 0.62, 0.42), candle.global_position + Vector3(0.0, 0.16, 0.0), 68.0)
	_hands({&"l": [&"cup_flame", _frame(flame, Vector3(0.1, 1.0, 0.1), Vector3(-1.0, 0.15, -0.25))]})


func _shot_pose_dig() -> void:
	apply_hour(arg("hour", "23").to_float())
	_mandrake("Whole", Vector3(0.0, 0.75, 0.42))
	var at: Vector3 = (world_root.find_child("Mandrake", true, false) as Node3D).global_position
	_hands({&"r": [&"dig", _frame(at + Vector3(0.085, 0.025, 0.05), Vector3(-0.8, -0.1, -0.6), Vector3(0.35, 0.75, 0.55))],
			&"l": [&"dig", _frame(at + Vector3(-0.085, 0.030, 0.03), Vector3(0.8, -0.1, -0.6), Vector3(-0.35, 0.75, 0.55))]})


func _shot_pose_pull() -> void:
	apply_hour(arg("hour", "23").to_float())
	var here: Vector3 = _valley(Vector2(0.0, 196.0), ["poi_crossroads"])
	point_camera(here + Vector3(0.0, 1.55, 1.2), here + Vector3(0.0, 1.05, 0.0), 68.0)
	var root: Node3D = _thing("mandrake_root", Vector3.ZERO)
	var want: Transform3D = _frame(camera.global_transform * Vector3(0.08, 0.02, -0.44), Vector3(0.05, 1.0, 0.0), Vector3(1.0, 0.0, -0.3))
	root.global_transform = want * _part("mandrake_root", "Grip").transform.affine_inverse()
	_hands({&"r": [&"pull", want]})
