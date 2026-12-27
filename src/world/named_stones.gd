class_name NamedStones
extends Node3D
## The five named stones (game-design.md 3; art-direction.md 7). Delivered as scenes/world/poi/poi_named_stones.tscn
## (PlaceLoader puts its origin on the ground at (0, 0); the data holds world coordinates). Each stone is a body on the
## `world` layer with convex pieces; Zampa da Gal, Schena da Mul, Calcarot and Manarot never move. Pontirol may take
## another of his four places at Compline, never while the player could notice it (PontirolRules).
##
## Until GameMain calls `watch` the node only stands: tools, tests and captures get the stones and nothing moves.
## The navigation bake calls `prepare_nav_bake` so that all four of Pontirol's places are cut from the walkable ground.
## State lives in Game.state.run.flags only, so a save carries it.

signal moved(from: int, to: int)

const GROUP: StringName = &"named_stones"
const DATA_PATH: String = "res://content_src/world/named_stones.json"
const MODEL_DIR: String = "res://assets/forged/props/named_stones/"
const MOVING: StringName = &"stone_pontirol"
const STREAM: StringName = &"pontirol"
const PLACE_FLAG: StringName = &"pontirol_place"              # 0 to 3; missing: PontirolRules.start_place
const SEEN_FLAG: StringName = &"pontirol_seen_place"          # the place the player saw him at last; missing: never
const PENDING_FLAG: StringName = &"pontirol_pending"          # the place he sets out for, plus one
const PENDING_DAY_FLAG: StringName = &"pontirol_pending_day"
const MIDDLE_M: float = 1.4             # over the foot: the middle of the ball that holds a stone
const BALL_EXTRA_M: float = 0.6         # the ball's radius: the foot's reach plus this
const MIN_BALL_M: float = 2.6
const CLEARING_HALF_M: float = 1.2      # beyond a crown's own reach, to each side of a sight line
const SMALL_SIGHT_M: float = 0.9
const PINE_SIGHT_M: float = 2.2         # a spruce's low boughs hide this much round it, times its scale
const BARE_SIGHT_M: float = 0.7         # a bare or a tall trunk, times its scale
const STAND_IN_SIDES: int = 6
const STAND_IN_FOOT_M: float = 1.5      # radius; the stand-in is about 3 m wide and high, its foot under the ground
const STAND_IN_TOP_M: float = 0.8
const STAND_IN_LOW_M: float = -0.8
const STAND_IN_HIGH_M: float = 3.0

static var _fans: Array[PackedVector2Array] = []
static var _fans_read: bool = false

var tuning: NamedStonesTuning = load(NamedStonesTuning.PATH) as NamedStonesTuning
var player: Player
var bodies: Dictionary[StringName, StaticBody3D] = {}
var _places: Dictionary[StringName, Array] = {}      # id -> [Vector3(x, yaw degrees, z), ...]
var _shapes: Dictionary[StringName, Array] = {}      # id -> [Shape3D, ...]
var _reach: Dictionary[StringName, float] = {}       # id -> the farthest a piece reaches from the foot, on the ground
var _shown: int = -1
var _talking: bool = false
var _wait_s: float = 0.0
var _baking: bool = false


static func current(tree: SceneTree) -> NamedStones:
	return tree.get_first_node_in_group(GROUP) as NamedStones


## The game's one line: from now on Pontirol may move, and what the player sees of him is remembered.
static func watch(p_player: Player) -> void:
	var stones: NamedStones = current(p_player.get_tree())
	if stones != null:
		stones.begin_watch(p_player)


static func load_data() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("NamedStones: cannot read %s" % DATA_PATH)
		return []
	var root: Dictionary = parsed
	return JsonUtil.get_array(root, "stones")


## The sight lines kept open through the forest: one per place with "cleared_from" in the data, as (stone x, z, eye x, z).
static func load_clearings() -> Array[Vector4]:
	var out: Array[Vector4] = []
	for entry: Variant in load_data():
		var stone: Dictionary = entry
		for p: Variant in JsonUtil.get_array(stone, "places"):
			var place: Dictionary = p
			var from: Array = JsonUtil.get_array(place, "cleared_from")
			if from.size() == 2:
				out.append(Vector4(JsonUtil.get_float(place, "x"), JsonUtil.get_float(place, "z"),
						JsonUtil.to_float(from[0]), JsonUtil.to_float(from[1])))
	return out


## How far round it a plant or rock of this species hides what stands behind. Ferns and bushes count too:
## the low stones are not seen over them.
static func screen_m(species: String, kind: String, footprint: float, scale_value: float) -> float:
	if kind == "rock":
		return footprint * scale_value
	if kind != "tree":
		return maxf(footprint, SMALL_SIGHT_M) * scale_value   # the recipe gives ferns and bushes no footprint
	var full: bool = species.begins_with("pine-") and not species.begins_with("pine-tall")
	return (PINE_SIGHT_M if full else BARE_SIGHT_M) * scale_value


## Where a stone has to stay in view while the walker comes on: per place with "in_view_to" in the data the ground between the
## stone, the point "cleared_from" and that nearer point of the way.
static func load_fans() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for entry: Variant in load_data():
		var stone: Dictionary = entry
		for p: Variant in JsonUtil.get_array(stone, "places"):
			var place: Dictionary = p
			var from: Array = JsonUtil.get_array(place, "cleared_from")
			var to: Array = JsonUtil.get_array(place, "in_view_to")
			if from.size() == 2 and to.size() == 2:
				out.append(PackedVector2Array([Vector2(JsonUtil.get_float(place, "x"), JsonUtil.get_float(place, "z")),
						Vector2(JsonUtil.to_float(from[0]), JsonUtil.to_float(from[1])), Vector2(JsonUtil.to_float(to[0]), JsonUtil.to_float(to[1]))]))
	return out


## True when a tree or rock at `at` that hides `reach` metres round it stands in one of the sight lines or in a fan of them:
## the vegetation leaves it out (VegetationField), so that the stone is seen along its way.
static func cleared(clearings: Array[Vector4], at: Vector2, reach: float) -> bool:
	for line: Vector4 in clearings:
		var stone: Vector2 = Vector2(line.x, line.y)
		var eye: Vector2 = Vector2(line.z, line.w)
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, stone, eye)) < reach + CLEARING_HALF_M:
			return true
	if not _fans_read:
		_fans = load_fans()
		_fans_read = true
	for fan: PackedVector2Array in _fans:
		if Geometry2D.is_point_in_polygon(at, fan):
			return true
		for i: int in range(fan.size()):
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, fan[i], fan[(i + 1) % fan.size()])) < reach:
				return true
	return false


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_physics_process(false)
	for entry: Variant in load_data():
		var stone: Dictionary = entry
		var id: StringName = StringName(JsonUtil.get_string(stone, "id"))
		var spots: Array[Vector3] = []
		for p: Variant in JsonUtil.get_array(stone, "places"):
			var place: Dictionary = p
			spots.append(Vector3(JsonUtil.get_float(place, "x"), JsonUtil.get_float(place, "yaw"), JsonUtil.get_float(place, "z")))
		_places[id] = spots
		_load_solids(id)
		bodies[id] = _make_body(id)
		add_child(bodies[id])
		_stand(bodies[id], spots[0])
	_sync()


func begin_watch(p_player: Player) -> void:
	player = p_player
	if not Bus.bell_rang.is_connected(_on_bell):
		Bus.bell_rang.connect(_on_bell)
		Bus.dialogue_started.connect(_on_talk.bind(true))
		Bus.dialogue_ended.connect(_on_talk.bind(false))
	set_physics_process(true)


## Pontirol's present place, 0 to 3.
func place_index() -> int:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	if flags.has(PLACE_FLAG):
		return clampi(flags[PLACE_FLAG], 0, PontirolRules.PLACES - 1)
	return PontirolRules.start_place(Game.state.valley.world_seed)


## The place he waits to set out for, or -1.
func pending_place() -> int:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	return flags[PENDING_FLAG] - 1 if flags.has(PENDING_FLAG) else -1


## The middle of the ball that holds Pontirol at his place `index`, in world coordinates.
func middle_of(index: int) -> Vector3:
	var spot: Vector3 = _places[MOVING][index]
	return Vector3(spot.x, HeightField.shared().height_at(spot.x, spot.z) + MIDDLE_M, spot.z)


func ball_m() -> float:
	return maxf(_reach[MOVING] + BALL_EXTRA_M, MIN_BALL_M)


## For the navigation bake: a solid at every place Pontirol has, whichever he stands at.
func prepare_nav_bake() -> void:
	if _baking:
		return
	_baking = true
	var spots: Array = _places[MOVING]
	for i: int in range(spots.size()):
		if i == _shown:
			continue
		var body: StaticBody3D = _make_body(MOVING)
		body.name = "%s_nav_%d" % [MOVING, i]
		add_child(body)
		var spot: Vector3 = spots[i]
		_stand(body, spot)


func _on_talk(_npc_id: StringName, talking: bool) -> void:
	_talking = talking


func _on_bell(bell: Enums.Bell) -> void:
	if bell != Enums.Bell.COMPLINE:
		return
	var target: int = PontirolRules.draw_move(Rng.stream(STREAM), place_index(), tuning.move_chance)
	if target < 0:
		_drop_pending()
		return
	Game.state.run.flags[PENDING_FLAG] = target + 1
	Game.state.run.flags[PENDING_DAY_FLAG] = Clock.day()


func _drop_pending() -> void:
	Game.state.run.flags.erase(PENDING_FLAG)
	Game.state.run.flags.erase(PENDING_DAY_FLAG)


func _physics_process(delta: float) -> void:
	_wait_s -= delta
	if _wait_s > 0.0 or player == null or not player.is_inside_tree():
		return
	_wait_s = tuning.tick_s
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		camera = player.camera
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var tan_v: float = tan(deg_to_rad(camera.fov) * 0.5)
	step(camera.global_transform, tan_v * size.x / maxf(size.y, 1.0), tan_v, is_blocked())


## One look: remembers what the player sees, and makes a waiting move as soon as nobody could notice it.
func step(eye: Transform3D, tan_h: float, tan_v: float, blocked: bool) -> void:
	if Game.state.run.ending >= 0 or Game.state.run.flags.has(NextRun.RUN_OVER):
		return
	_sync()
	var target: int = pending_place()
	if target >= 0:
		var day: int = Game.state.run.flags.get(PENDING_DAY_FLAG, -1)
		if day != Clock.day() or Clock.phase() != Enums.Phase.NIGHT or target == place_index():
			_drop_pending()
		elif not blocked and not PontirolRules.noticed(eye, tan_h, tan_v, middle_of(place_index()), ball_m(), tuning) \
				and not PontirolRules.noticed(eye, tan_h, tan_v, middle_of(target), ball_m(), tuning) and not is_occupied(target):
			var from: int = place_index()
			Game.state.run.flags[PLACE_FLAG] = target
			_drop_pending()
			_sync()
			moved.emit(from, target)
	if not blocked:
		var here: Vector3 = middle_of(place_index())
		if eye.origin.distance_to(here) <= tuning.seen_max_m and PontirolRules.in_frustum(eye, tan_h, tan_v, here, 0.0, 0.0):
			Game.state.run.flags[SEEN_FLAG] = place_index()


## During a tell, an ambush or a fight, in a talk, in the Dream and while the clock is held.
func is_blocked() -> bool:
	if Clock.is_held() or _talking:
		return true
	if player != null and player.wounds != null and player.wounds.in_combat():
		return true
	if Audio.combat != null and Audio.combat.in_combat:
		return true
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done():
			return true
	for n: Node in get_tree().get_nodes_in_group(DreamWorld.GROUP):
		var dream: DreamWorld = n as DreamWorld
		if dream != null and dream.inside and not dream.is_queued_for_deletion():
			return true
	return false


## True when somebody, a body or a dropped thing is where he would stand.
func is_occupied(index: int) -> bool:
	var at: Vector3 = middle_of(index)
	var clear: float = _reach[MOVING] + tuning.body_clear_m
	var found: Array[Vector3] = []
	for group: StringName in [&"combat_actor", &"pickup", GroupNames.PLAYER]:
		for n: Node in get_tree().get_nodes_in_group(group):
			if n is Node3D:
				found.append((n as Node3D).global_position)
	if player != null and player.off_hand != null:
		for light: DroppedLight in player.off_hand.dropped:
			if is_instance_valid(light) and light.is_inside_tree():
				found.append(light.global_position)
	for list: Array[Dictionary] in [Game.state.world.stuck_projectiles, Game.state.world.dropped_lights]:
		for thing: Dictionary in list:
			var p: Array = JsonUtil.get_array(thing, "position")
			if p.size() == 3:
				found.append(Vector3(JsonUtil.to_float(p[0]), JsonUtil.to_float(p[1]), JsonUtil.to_float(p[2])))
	for p: Vector3 in found:
		if Vector2(p.x - at.x, p.z - at.z).length() < clear:
			return true
	# whatever else has a body: a severed limb, a fallen body's bones, a thrown thing
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = clear
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = 0x7FFFFFFF & ~(Layers.WORLD | Layers.DOOR | Layers.WATER | Layers.SIGHT)
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Pontirol's body stands where the flags say (a move, a load, a run put back after the yard).
func _sync() -> void:
	if not bodies.has(MOVING) or _shown == place_index():
		return
	_shown = place_index()
	var spot: Vector3 = _places[MOVING][_shown]
	_stand(bodies[MOVING], spot)


func _stand(body: StaticBody3D, spot: Vector3) -> void:
	var field: HeightField = HeightField.shared()
	var y: float = field.height_at(spot.x, spot.z) - tuning.sink_m
	var normal: Vector3 = Vector3(field.height_at(spot.x - 1.0, spot.z) - field.height_at(spot.x + 1.0, spot.z), 2.0,
			field.height_at(spot.x, spot.z - 1.0) - field.height_at(spot.x, spot.z + 1.0)).normalized()
	var basis_now: Basis = Basis(Vector3.UP, deg_to_rad(spot.y))
	var axis: Vector3 = Vector3.UP.cross(normal)
	if axis.length() > 0.001:
		var lean: float = minf(Vector3.UP.angle_to(normal) * tuning.tilt_share, deg_to_rad(tuning.tilt_max_deg))
		basis_now = Basis(axis.normalized(), lean) * basis_now
	body.global_transform = Transform3D(basis_now, Vector3(spot.x, y, spot.z))


func _make_body(id: StringName) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = String(id)
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shapes: Array = _shapes[id]
	for i: int in range(shapes.size()):
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.name = "Solid_%d" % i
		shape.shape = shapes[i]
		body.add_child(shape)
	body.add_child(_make_model(id))
	return body


func _make_model(id: StringName) -> Node3D:
	var path: String = MODEL_DIR + String(id) + ".glb"
	var packed: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed != null:
		var model: Node3D = packed.instantiate() as Node3D
		model.name = "Model"
		return model
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.bottom_radius = STAND_IN_FOOT_M
	mesh.top_radius = STAND_IN_TOP_M
	mesh.height = STAND_IN_HIGH_M - STAND_IN_LOW_M
	mesh.radial_segments = STAND_IN_SIDES
	mesh.rings = 1
	var rock: StandardMaterial3D = StandardMaterial3D.new()
	rock.albedo_color = Color(0.35, 0.35, 0.33)
	rock.roughness = 1.0
	mesh.material = rock
	var stand_in: MeshInstance3D = MeshInstance3D.new()
	stand_in.name = "StandIn"
	stand_in.mesh = mesh
	stand_in.position.y = (STAND_IN_HIGH_M + STAND_IN_LOW_M) * 0.5
	return stand_in


func _load_solids(id: StringName) -> void:
	var pieces: Array[PackedVector3Array] = []
	var path: String = MODEL_DIR + String(id) + ".json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var root: Dictionary = parsed
			for piece: Variant in JsonUtil.get_array(root, "solids"):
				var points: PackedVector3Array = PackedVector3Array()
				for v: Variant in piece:
					var p: Array = v
					points.append(Vector3(JsonUtil.to_float(p[0]), JsonUtil.to_float(p[1]), JsonUtil.to_float(p[2])))
				pieces.append(points)
	if pieces.is_empty():
		var points: PackedVector3Array = PackedVector3Array()
		for k: int in range(STAND_IN_SIDES):
			var round_dir: Vector2 = Vector2.from_angle(TAU * float(k) / float(STAND_IN_SIDES))
			points.append(Vector3(round_dir.x * STAND_IN_FOOT_M, STAND_IN_LOW_M, round_dir.y * STAND_IN_FOOT_M))
			points.append(Vector3(round_dir.x * STAND_IN_TOP_M, STAND_IN_HIGH_M, round_dir.y * STAND_IN_TOP_M))
		pieces.append(points)
	var reach: float = 0.0
	var shapes: Array[Shape3D] = []
	for points: PackedVector3Array in pieces:
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		shape.points = points
		shapes.append(shape)
		for p: Vector3 in points:
			reach = maxf(reach, Vector2(p.x, p.z).length())
	_shapes[id] = shapes
	_reach[id] = reach
