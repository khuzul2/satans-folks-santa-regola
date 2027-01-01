extends CaptureRunner
## The hands at work (studio/craft/plan.md) played by the real player in the real places, without the rest of the game: the bench of the rented room and the one in
## the herbalist's house, the crossroads at night, the use of a potion. A strip of small pictures, or every picture for a film.
## `--fixed-fps 60 ... hands_film.tscn -- --out=<dir> --size=640x360 --run=brew --place=inn --recipe=rec_poultice --from=0 --to=12 --every=0.5`
## `--fixed-fps 20 ... -- --film=1 ...`: frame_####.jpg of each drawn frame; the time between them is right by itself.
## Runs: brew (`--place=inn|herbalist|bare`); at the crossroads harvest, ring, lay, chant, and rite, which is all of them in a row (`--cup=0`: no hand at the
## flame; `--from`, `--to` in seconds of the run); use (`--item=`, `--weapon=`): a potion used in the open.

const PLACES: Dictionary[String, String] = {"inn": "res://scenes/world/poi/poi_inn.tscn", "herbalist": "res://scenes/world/poi/poi_herbalist.tscn"}
const TICK: float = 1.0 / 60.0

var _player: Player
var _t: float = 0.0
var _angle: float = 0.0
var _bench: BrewBench
var _driver: Callable = Callable()
var _over: bool = false
var _frame: int = 0


func _build_scene() -> void:
	GraphicsQuality.apply_viewport(viewport, GraphicsQuality.tuning(), arg("quality", "1").to_int())
	_draws(false)
	Game.new_game(1)
	hour = arg("hour", "20").to_float()
	apply_hour(hour)
	if light != null:
		light.set_process(false)
	await call("_make_" + arg("run", "brew"))


func _run_shots() -> void:
	get_tree().physics_frame.connect(_tick)
	if args.has("film"):
		await _roll()
	else:
		await _strip()


## Windows and cursors ask for a drawing even while the loop is off: then the valley itself is not in it.
func _draws(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _tick() -> void:
	_t += TICK
	if args.has("clock") and floori(_t) != floori(_t - TICK):
		print("[CLOCK] %.1f %d ms loop %s process %.1f ms physics %.1f ms" % [_t, Time.get_ticks_msec(), RenderingServer.render_loop_enabled,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	if args.has("say") and _player != null and floori(_t * arg("say", "4").to_float()) != floori((_t - TICK) * arg("say", "4").to_float()):
		print("[SAY] %.2f %s %s" % [_t, PlayerFsm.name_of(_player.state_id), _words()])
	if _driver.is_valid():
		_driver.call()


## Pictures `--every` seconds from `--from` to `--to`, each after `--settle` drawn frames.
func _strip() -> void:
	var settle: int = arg("settle", "5").to_int()
	var next: float = arg("from", "0").to_float()
	var to: float = arg("to", "1000").to_float()
	while not _over and next <= to + 0.001:
		await get_tree().process_frame
		if _t < next - float(settle) * TICK:
			continue
		_draws(true)
		for i: int in range(settle):
			await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		image.save_jpg(out_dir.path_join("s_%06.2f.jpg" % _t), 0.93)
		_draws(false)
		print("[FILM] %.2f %s" % [_t, _words()])
		next += arg("every", "0.5").to_float()


func _roll() -> void:
	var to: float = arg("to", "1000").to_float()
	var from: float = arg("from", "0").to_float()
	while _t < from - 0.3:
		await get_tree().process_frame
	_draws(true)
	while not _over and _t <= to:
		await RenderingServer.frame_post_draw
		if _t < from:
			continue
		viewport.get_texture().get_image().save_jpg(out_dir.path_join("frame_%04d.jpg" % _frame), 0.94)
		_frame += 1


func _words() -> String:
	if _bench != null and _bench.session != null and is_instance_valid(_bench.session) and _bench.session.brew != null:
		var b: Brew = _bench.session.brew
		var hands: CraftHands = _bench.session.hands
		var gaps: String = _arms(hands)
		return "%s %s %.2f fine %.2f heat %.2f fill %.2f gaps %s" % [b.step_id(), Brew.Stage.keys()[b.stage], b.clock, b.fine, b.heat, b.fill, gaps]
	var work: RiteWork = RiteWork.current()
	if work != null and work.hands != null:
		return "%s %s drawn %.2f %s gaps %s" % [_acts, RiteWork.Kind.keys()[work.kind], work.drawn, RiteRun.Flame.keys()[_site.circle.flame], _arms(work.hands)]
	var use: UseGesture = _player.get_parent().get_node_or_null(^"UseGesture") as UseGesture
	if use != null and use.hands != null:
		return "%s %s gaps %s" % [_acts, UseGesture.Kind.keys()[use.kind], _arms(use.hands)]
	return "%s" % [_acts]


## Each arm: how far its hand is from where it should be, what it is at, and how far its wrist is bent past what a wrist can (FpWrist, degrees).
func _arms(hands: CraftHands) -> String:
	var out: String = ""
	if hands == null:
		return out
	for s: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = hands.arms.sides[s]
		var bend: Vector3 = hands.bend_of(s)
		out += "%s %.3f %s bent %.0f (%.0f %.0f %.0f)  " % [s, a.grip_gap, hands.key_of(s), FpWrist.excess(bend), bend.x, bend.y, bend.z]
	return out


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _stand(at: Vector3, yaw: float) -> void:
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	world_root.add_child(_player)
	_player.global_position = at
	_player.set_look(yaw, deg_to_rad(-20.0))
	_player.feed(PlayerCommand.new())
	_player.camera.current = true


# --- the bench ----------------------------------------------------------------------------------------------------------------

func _make_brew() -> void:
	var place: String = arg("place", "inn")
	if place == "bare":
		_bare()
		await _open_bench(_bench)
		return
	var poi: Node3D = instance_subject(PLACES[place])
	var field: HeightField = HeightField.load_default()
	var at: Vector2 = Vector2.ZERO
	var pois: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlaceLoader.POIS_PATH))
	for poi_of: Dictionary in JsonUtil.get_array(pois, "pois"):
		if JsonUtil.get_string(poi_of, "id") == "poi_" + place:
			at = Vector2(JsonUtil.get_float(poi_of, "x"), JsonUtil.get_float(poi_of, "z"))
			poi.rotation.y = deg_to_rad(JsonUtil.get_float(poi_of, "yaw"))
	poi.position = Vector3(at.x, field.height_at(at.x, at.y), at.y)
	var view: BrewViewTuning = load(BrewViewTuning.PATH) as BrewViewTuning
	_bench = BrewBench.make(&"FilmBench", place == "inn")
	_bench.position = view.inn_at if place == "inn" else view.herbalist_at
	_bench.rotation.y = deg_to_rad(view.inn_yaw_deg if place == "inn" else view.herbalist_yaw_deg)
	poi.add_child(_bench)
	if args.has("above"):                             # the board from above, as far as it goes: a clear place for the bench
		_bench.things.visible = arg("above") == "1"
		await _frames(3)
		_stand(_bench.global_transform * Vector3(0.0, 1.0, 1.4), _bench.global_rotation.y)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		var eye: Camera3D = Camera3D.new()
		eye.fov = 60.0
		world_root.add_child(eye)
		eye.global_transform = _bench.global_transform * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(arg("x", "-0.4").to_float(), 1.3, 0.0))
		eye.current = true
		return
	await _open_bench(_bench)


## A board in the open and nothing else: quick, for the moves alone.
func _bare() -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.6, 0.05, 0.7)
	var board: MeshInstance3D = MeshInstance3D.new()
	board.mesh = box
	board.material_override = load("res://assets/forged/materials/mat_planks_worn.tres") as Material
	world_root.add_child(board)
	board.position = Vector3(0.0, 49.975, -0.12)
	var env: WorldEnvironment = null
	for node: Node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		env = node as WorldEnvironment
	if env != null and env.environment != null:
		for what: String in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "sdfgi_enabled", "volumetric_fog_enabled", "fog_enabled"]:
			env.environment.set(what, false)
	_bench = BrewBench.make(&"FilmBench", false)
	_bench.position = Vector3(0.0, 50.0, 0.0)
	world_root.add_child(_bench)
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var plate: BoxShape3D = BoxShape3D.new()
	plate.size = Vector3(8.0, 0.1, 8.0)
	shape.shape = plate
	ground.add_child(shape)
	ground.collision_layer = Layers.WORLD
	ground.position = Vector3(0.0, 49.15, 0.0)
	world_root.add_child(ground)


func _open_bench(bench: BrewBench) -> void:
	_bench = bench
	await _frames(3)
	var recipe: RecipeDef = Content.get_def(StringName(arg("recipe", "rec_poultice"))) as RecipeDef
	Craft.learn(recipe.id)
	for id: StringName in recipe.inputs:
		Game.add_item(id, recipe.inputs[id])
	var frame: Transform3D = _bench.global_transform
	_stand(frame * Vector3(0.0, -0.8, 0.75), frame.basis.get_euler().y)
	_player.set_lantern_lit(arg("lantern", "1") == "1")
	await _frames(40)
	if args.has("fill"):
		(_player.find_child("ArmsFill", true, false) as OmniLight3D).light_energy *= arg("fill").to_float()
	if arg("weapon", "") != "":
		_player.combat.set_loadout([Content.weapon(StringName(arg("weapon")))] as Array[WeaponDef])
		await _frames(40)
	_bench.trigger(_player)
	await _frames(4)
	_bench.session.list.rows[recipe.id].pressed.emit()
	_t = 0.0
	_driver = _brew
	if args.has("say"):
		await _frames(30)
		for n: Node in get_tree().root.find_children("LaidLight", "", true, false):
			for c: Node in n.find_children("*", "Node3D", true, false):
				print("[LAMP] ", c.name, " ", c.get_class(), " ", (c as Node3D).global_position - _bench.global_position, " ", (c as Node3D).is_visible_in_tree(), " ",
						((c as MeshInstance3D).get_aabb() if c is MeshInstance3D else null), " ", (c as Node3D).global_basis.get_scale())


## Plays each step as a careful brewer would.
func _brew() -> void:
	if _player.state_id != PlayerFsm.Id.BREW:
		if _t > 1.0 and _driver.is_valid():
			_driver = Callable()
			_last(1.0)
		return
	var brew: Brew = _bench.session.brew
	var cmd: PlayerCommand = PlayerCommand.new()
	if brew.stage == Brew.Stage.WORK:
		match brew.step_id():
			Brew.GRIND:
				_angle += TICK * (8.0 + 2.5 * sin(_t * 1.7))
				cmd.look = Vector2.from_angle(_angle) * 0.05
			Brew.HEAT:
				if brew.heat < 0.60 or (brew.blowing and brew.heat < 0.70):
					cmd.held[InputActions.INTERACT] = true
			Brew.POUR:
				if brew.clock > 0.25 and brew.fill < brew.tuning.pour_line - 0.001:
					cmd.held[InputActions.INTERACT] = true
	_player.feed(cmd)


# --- the crossroads -----------------------------------------------------------------------------------------------------------

const CROSSROADS: Vector2 = Vector2(0.0, 196.0)

var _field: HeightField
var _site: RiteSite
var _acts: Array[StringName] = []
var _act_t: float = 0.0
var _held_down: bool = false


func _make_harvest() -> void:
	await _crossroads([&"harvest"])


func _make_ring() -> void:
	await _crossroads([&"ring"])


func _make_lay() -> void:
	await _crossroads([&"lay_root", &"lay_candle", &"take_candle"])


func _make_chant() -> void:
	await _crossroads([&"chant"])


func _make_rite() -> void:
	await _crossroads([&"harvest", &"ring", &"lay_root", &"lay_candle", &"chant"])


func _make_use() -> void:
	Game.add_item(StringName(arg("item", "alc_silver_wax")), 1)
	await _crossroads([&"use"])


func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z), z)


## The crossing with its ground, and the site as the game makes it, for the acts of `todo`: what comes before them is done already.
func _crossroads(todo: Array[StringName]) -> void:
	_field = HeightField.load_default()
	var half: int = roundi(TerrainConsts.WORLD_HALF / TerrainConsts.CHUNK_SIZE)
	var cx: int = floori(CROSSROADS.x / TerrainConsts.CHUNK_SIZE)
	var cz: int = floori(CROSSROADS.y / TerrainConsts.CHUNK_SIZE)
	for ix: int in range(cx - 1, cx + 1):
		for iz: int in range(cz - 1, cz + 1):
			var path: String = "res://scenes/world/chunks/%s_lod0.res" % TerrainConsts.chunk_name(ix + half, iz + half)
			var body: StaticBody3D = StaticBody3D.new()
			body.collision_layer = Layers.WORLD
			var shape: CollisionShape3D = CollisionShape3D.new()
			shape.shape = _field.collision_shape(ix + half, iz + half)
			body.position = TerrainConsts.chunk_origin(ix + half, iz + half) + Vector3(TerrainConsts.CHUNK_SIZE, 0.0, TerrainConsts.CHUNK_SIZE) * 0.5
			body.add_child(shape)
			world_root.add_child(body)
			if ResourceLoader.exists(path):
				var ground: MeshInstance3D = MeshInstance3D.new()
				ground.mesh = load(path) as Mesh
				ground.material_override = load("res://scenes/world/terrain_master.tres") as Material
				ground.position = TerrainConsts.chunk_origin(ix + half, iz + half)
				world_root.add_child(ground)
	var here: Vector3 = _on_ground(CROSSROADS.x, CROSSROADS.y)
	var poi: Node3D = instance_subject("res://scenes/world/poi/poi_crossroads.tscn")
	poi.position = here
	if arg("grass", "1") != "0":
		world_root.add_child(GrassField.new())
	Clock.set_hour(hour)
	Rites.learn(Rites.SMALL_HOURS)
	Game.add_item(&"ing_candle", 1)
	if not todo.has(&"harvest"):
		Game.add_item(&"ing_mandrake", 1)
	await _frames(3)
	var plant: Node3D = poi.get_node(^"Mandrake") as Node3D
	plant.global_position.y = _field.height_at(plant.global_position.x, plant.global_position.z)
	_stand(_on_ground(here.x + 0.25, here.z + 1.5) + Vector3.UP * 0.02, 0.0)
	_player.set_lantern_lit(arg("lantern", "1") == "1")
	_player.scripted = true
	_site = RiteSite.new()
	_site.name = "RiteSite"
	_site.player = _player
	_site.at = here
	_site.plant = plant
	world_root.add_child(_site)
	await _frames(30)
	if arg("weapon", "") != "":
		_player.combat.set_loadout([Content.weapon(StringName(arg("weapon")))] as Array[WeaponDef])
		await _frames(40)
	if not todo.has(&"ring"):
		_site.circle.rotation.y = PI
		_site.circle.draw_ring()
	if todo[0] == &"chant":
		_site.circle.lay(&"ing_mandrake")
		_site.circle.lay(&"ing_candle")
		_site.circle.house = &"plc_home_house_1"
		await _frames(3)
	_acts = todo
	await _face_act()
	_t = 0.0
	_driver = _play


## In reach of the next act's thing, looking at it. In a row the feet have walked there: the film cuts.
func _face_act() -> void:
	_act_t = 0.0
	_held_down = false
	if _acts.is_empty():
		return
	var circle: RiteCircle = _site.circle
	var thing: Node3D = circle.heart
	var back: float = 1.35
	match _acts[0]:
		&"harvest":
			thing = _site.mandrake.interactable
			back = 1.1
		&"lay_root":
			thing = circle.seats[0]
			back = 0.95
		&"lay_candle", &"take_candle":
			thing = circle.seats[1]
			back = 0.95
		&"chant":
			back = 0.95
	var at: Vector3 = (thing.get_child(0) as Node3D).global_position
	if _acts[0] == &"use":                             # looking down the road
		_player.global_position = _on_ground(-1.5, CROSSROADS.y + 6.0) + Vector3.UP * 0.02
		await _frames(30)
		_player.set_look(0.35, deg_to_rad(-14.0))
		await _frames(4)
		return
	if _acts[0] != &"lay_candle" and _acts[0] != &"take_candle":
		_player.velocity = Vector3.ZERO
		_player.global_position = _on_ground(at.x + 0.12, at.z + back) + Vector3.UP * 0.02
	await _frames(30)
	var to: Vector3 = at - _player.camera.global_position
	_player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _frames(4)


func _play() -> void:
	if _acts.is_empty():
		return
	_act_t += TICK
	var use: Array[StringName] = [InputActions.INTERACT]
	var none: Array[StringName] = []
	var circle: RiteCircle = _site.circle
	var held: Array[StringName] = none
	var pressed: Array[StringName] = none
	var done: bool = false
	var at_it: bool = _player.state_id == PlayerFsm.Id.RITUAL
	match _acts[0]:
		&"harvest":
			held = use if (_act_t > 0.35 and not _site.mandrake.dug and not Game.has_item(&"ing_mandrake")) or (_site.mandrake.dug and _act_t > 6.2) else none
			done = Game.has_item(&"ing_mandrake") and not at_it
		&"ring":
			held = use if _act_t > 0.35 and not circle.is_drawn() else none
			done = circle.is_drawn() and _act_t > Rites.tuning().scratch_s + 1.2
		&"lay_root", &"lay_candle", &"take_candle":
			held = use if _act_t > 0.35 and _act_t < 0.45 else none
			done = _act_t > 1.0 and not at_it
		&"use":
			if _act_t > 0.4 and _act_t < 0.42:
				_player.begin_use(StringName(arg("item", "alc_silver_wax")))
			done = _act_t > 1.0 and _player.state_id == PlayerFsm.Id.FREE
		&"chant":
			held = use if _act_t > 0.3 else none
			if _act_t > 0.3 and _act_t < 0.32:
				if circle.house == &"":
					circle.house = &"plc_home_house_1"
				circle.begin_chant()
			if circle.run != null and circle.run.gust_left_s > 0.0 and circle.run.gust_left_s < 0.75 and arg("cup", "1") == "1":
				pressed = [InputActions.BLOCK] as Array[StringName]
			done = _act_t > 1.0 and not circle.chanting
	if held == use and not _held_down:
		pressed = use
	_held_down = held == use
	_player.feed(PlayerCommand.make(Vector2.ZERO, held, pressed))
	if done:
		_acts.remove_at(0)
		if _acts.is_empty():
			_last(2.5 if circle.flame == RiteRun.Flame.BLUE else 1.0)
		else:
			_driver = Callable()
			await _face_act()
			_driver = _play


func _last(seconds: float) -> void:
	await _frames(roundi(seconds / TICK))
	_over = true
