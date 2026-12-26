class_name SnowLine
extends Node
## The snow line on the valley walls (game-design.md 3). The run keeps the height it has reached; the ring of the
## backdrop is split into SECTORS wedges round the valley, and each wedge takes a new height only while nothing it
## touches is in the camera's view. The backdrop, the trees on its ridges and every material that follows() get the
## heights as uniforms (shaders/inc/snow_line.gdshaderinc): Godot has no global array, so there is no g_snow_line.
## At load, in the Dream's return and in a new run every wedge stands at the run's height at once. Nothing on the
## slice takes snow. Walls are not trusted to hide anything, indoors or out.

const TUNING_PATH: String = "res://content/light/snow_line_tuning.tres"
const SECTORS: int = 16
const FLAG_HEIGHT: StringName = &"snow_line_cm"          # the height reached, centimetres
const FLAG_LEVEL: StringName = &"snow_line_level"        # the Shadow level it is coming down to
const FLAG_FROM: StringName = &"snow_line_from_cm"       # where it was when that level came
const FLAG_NIGHT: StringName = &"snow_line_night"        # the nights begun at that time
const BOX_M: float = 128.0                               # the ring's ground is grouped in squares of this size
const BOX_GROW_M: float = 30.0                           # triangles and ridge trees reach outside their vertices
const BAND_SLACK_M: float = 130.0                        # the edge's wander, gullies, aspect and feather
const FAR_PLANE: int = 1                                 # its place in Camera3D.get_frustum()

static var _boxes: Array[Array] = []                     # per sector: Array[AABB]
static var _heights: PackedFloat32Array = PackedFloat32Array()   # what the materials show now
static var _followers: Array[ShaderMaterial] = []

var host: GameMain                                       # null: no yard and no run's end to watch (tests)
var tuning: SnowLineTuning
var _left: float = 0.0
var _dreamed: bool = false
var _run: RunState


static func make(game: GameMain) -> SnowLine:
	var out: SnowLine = SnowLine.new()
	out.name = "SnowLine"
	out.host = game
	game.add_child(out)
	return out


func _ready() -> void:
	tuning = load(TUNING_PATH) as SnowLineTuning
	Bus.shadow_changed.connect(_on_shadow_changed)
	sector_boxes()                                       # tens of ms once: now, behind the loading screen, not in play
	snap()


func _process(delta: float) -> void:
	if get_tree().get_first_node_in_group(DreamWorld.GROUP) != null:
		_dreamed = true
		return
	if _asleep():
		return
	if _dreamed or Game.state.run != _run:               # the Dream's return, or another run was loaded
		_dreamed = false
		snap()
		return
	_left -= delta
	if _left > 0.0:
		return
	_left = tuning.check_s
	sync()
	step(get_viewport().get_camera_3d())


## The yard, and a run that is over, leave the line alone.
func _asleep() -> bool:
	return host != null and (host.in_yard or host.curtain != null)


## Brings the run's flags up to the present level and night and returns the height reached (world y).
## `level_before`: the level of a run that has no flags yet (a change that has just happened).
func sync(level_before: int = 0) -> float:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	var level: int = Soul.shadow()
	var nights: int = SnowLineRules.nights_begun(Clock.day(), Clock.now_hours(), Clock.tuning)
	if not flags.has(FLAG_HEIGHT):
		var first: int = level_before if level_before > 0 else level
		var y: float = SnowLineRules.height_of(first, tuning.heights)
		_put(flags, first, y, nights)
	var reached: float = _reached(flags, nights)
	if flags[FLAG_LEVEL] != level:
		_put(flags, level, reached, nights)
		reached = _reached(flags, nights)
	flags[FLAG_HEIGHT] = roundi(reached * 100.0)
	return reached


func _put(flags: Dictionary[StringName, int], level: int, from_y: float, nights: int) -> void:
	flags[FLAG_LEVEL] = level
	flags[FLAG_FROM] = roundi(from_y * 100.0)
	flags[FLAG_HEIGHT] = roundi(from_y * 100.0)
	flags[FLAG_NIGHT] = nights


func _reached(flags: Dictionary[StringName, int], nights: int) -> float:
	var level: int = flags[FLAG_LEVEL]
	var y: float = SnowLineRules.reached(float(flags[FLAG_FROM]) / 100.0,
			SnowLineRules.height_of(level, tuning.heights), level, nights - flags[FLAG_NIGHT])
	return minf(y, float(flags[FLAG_HEIGHT]) / 100.0)


## Every wedge at the run's height, at once.
func snap() -> void:
	_run = Game.state.run
	_left = 0.0
	show_all(sync())


func _on_shadow_changed(old_level: int, new_level: int) -> void:
	if _asleep():
		return
	var y: float = sync(old_level)
	if new_level >= SnowLineRules.LAST_LEVEL:
		show_all(y)


## One look: each wedge that is out of `camera`'s view takes the run's height. Returns the wedges that stepped.
func step(camera: Camera3D) -> Array[int]:
	var stepped: Array[int] = []
	if camera == null or _heights.size() != SECTORS:
		return stepped
	var target: float = float(Game.state.run.flags[FLAG_HEIGHT]) / 100.0
	var planes: Array[Plane] = camera.get_frustum()
	var eye: Vector3 = camera.global_position
	for i: int in SECTORS:
		var now: float = _heights[i]
		if target >= now - 0.01:
			continue
		if not _sector_seen(i, target - BAND_SLACK_M, now + BAND_SLACK_M, planes, eye):
			_heights[i] = target
			stepped.append(i)
	if not stepped.is_empty():
		_feed()
	return stepped


## Whether any ground that wedge `sector` shades, between the two world heights, is inside the grown frustum.
func _sector_seen(sector: int, low: float, high: float, planes: Array[Plane], eye: Vector3) -> bool:
	for box: AABB in sector_boxes()[sector]:
		if box.end.y < low or box.position.y > high:
			continue
		var half: Vector3 = box.size * 0.5
		var centre: Vector3 = box.position + half
		var margin: float = tuning.margin_m + tuning.margin_ratio * eye.distance_to(centre)
		var outside: bool = false
		for p: int in planes.size():
			if p == FAR_PLANE:
				continue
			if planes[p].distance_to(centre) - planes[p].normal.abs().dot(half) > margin:
				outside = true
				break
		if not outside:
			return true
	return false


## The wedges' boxes, from the vertices of the drawn backdrop. A vertex at angle a is shaded by the wedges on both
## sides of it.
static func sector_boxes() -> Array[Array]:
	if not _boxes.is_empty():
		return _boxes
	var grouped: Dictionary = {}                         # Vector3i(square x, square z, sector) -> AABB
	for path: String in FarHaze.BACKDROP_MESHES:
		var verts: PackedVector3Array = (load(path) as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var a: float = sector_of(Vector2(v.x, v.z))
			for k: int in [floori(a) % SECTORS, (floori(a) + 1) % SECTORS]:
				var key: Vector3i = Vector3i(floori(v.x / BOX_M), floori(v.z / BOX_M), k)
				var box: AABB = grouped[key] if grouped.has(key) else AABB(v, Vector3.ZERO)
				grouped[key] = box.expand(v)
	var out: Array[Array] = []
	for k: int in SECTORS:
		out.append([] as Array[AABB])
	for key: Vector3i in grouped:
		var box: AABB = grouped[key]
		out[key.z].append(box.grow(BOX_GROW_M))
	_boxes = out
	return _boxes


## 0 .. SECTORS: the angle of a place round the valley, as the shader reads it (0 = north, rising eastwards).
static func sector_of(at: Vector2) -> float:
	return fposmod(atan2(at.x, -at.y) / TAU, 1.0) * float(SECTORS)


## The heights the materials show now, by wedge (empty before any snow line was set).
static func shown() -> PackedFloat32Array:
	return _heights.duplicate()


static func show_all(y: float) -> void:
	_heights.resize(SECTORS)
	_heights.fill(y)
	_feed()


## Captures: every wedge at the height of `level`.
static func apply_level(level: int) -> void:
	var t: SnowLineTuning = load(TUNING_PATH) as SnowLineTuning
	show_all(SnowLineRules.height_of(level, t.heights))


## A material of something outside the slice that takes the snow line too (the Nardis cliff).
static func follow(material: ShaderMaterial) -> void:
	if not _followers.has(material):
		_followers.append(material)
	if not _heights.is_empty():
		_feed()


static func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for path: String in FarHaze.BACKDROP_MESHES:
		var own: ShaderMaterial = (load(path) as Mesh).surface_get_material(0) as ShaderMaterial
		if not out.has(own):
			out.append(own)
	out.append(FarHaze.tree_material(false))             # the ridge trees; the slice's own trees take none
	out.append_array(_followers)
	return out


static func _feed() -> void:
	var t: SnowLineTuning = load(TUNING_PATH) as SnowLineTuning
	FarHaze.south_tree_material().set_shader_parameter(&"snow_on", 0.0)     # a copy of the ridge trees' material
	for material: ShaderMaterial in materials():
		material.set_shader_parameter(&"snow_on", 1.0)
		material.set_shader_parameter(&"snow_sector", _heights)
		material.set_shader_parameter(&"snow_edge", Vector4(t.wander_m, t.gully_m, t.aspect_m, t.feather_m))
		material.set_shader_parameter(&"snow_limits", Vector4(t.lowest_m, t.fade_m, t.rock_share, t.dust_share))
		material.set_shader_parameter(&"snow_colour", t.colour)
