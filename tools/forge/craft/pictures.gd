extends CaptureRunner
## Pictures of the brewing bench's things, the herbs and the first rite in the game's own light (tools/forge/craft). The game is not loaded: a bench top in the
## dark with one candle, the crossroads by day and by night, and the player's arms. Shots: `--shots=bench,mortar,fire,pan,vial,pot,leaf,ring,ring_near,root,
## candle,herbs_1,herbs_10,mandrake_day,mandrake_night,pose_<name>`; `--frames-warmup=30` or more, else the film pass has not settled.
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


func _build_scene() -> void:
	GraphicsQuality.apply_viewport(viewport, GraphicsQuality.tuning(), 1)
	_field = HeightField.load_default()
	camera.near = 0.02


func _run_shots() -> void:
	for shot: String in arg("shots", "bench").split(","):
		_clear()
		if NEAR.has(shot):
			_bench(shot)
		elif not has_method("_shot_" + shot):
			fail("no such shot: " + shot)
			continue
		else:
			call("_shot_" + shot)
		await save_shot(shot + arg("suffix", ""))


func _clear() -> void:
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
