class_name HearthSmoke
extends Node3D
## The smoke of the village's fires: out of the chimneys and seeping from the ridges of the thatched houses, thicker or thinner
## with the hour of each household's day. All puffs are one MultiMesh and stand still at their mouths; the shader moves them.
## Data: content_src/world/hearths.json. Looks only; nothing in the game reads it. Built by DressingField.

const DATA_PATH: String = "res://content_src/world/hearths.json"
const SHADER_PATH: String = "res://shaders/hearth_smoke.gdshader"
const KIND_CHIMNEY: String = "chimney"
const KIND_THATCH: String = "thatch"
const PREWARM_FRAMES: int = 2
const SEED: int = 4127                            # of its own generator: looks never draw from the game's streams
const RIDGE_JITTER: float = 0.35                  # of the gap between two puffs along a ridge
const RIDGE_STRIDE: int = 5                       # in turns of a life, between neighbours on a ridge; shares no factor with puffs_thatch
const WIND_MOST: float = 1.0                      # the strongest wind the bounds allow for
const RISE_SPREAD: float = 1.2                    # ...and how much higher than the rest a puff climbs

## One hearth: its daily course and which instances are its own.
class Hearth:
	var course: Array = []
	var first: int = 0
	var count: int = 0

static var _shader: Shader                        # held, or the shader and what was compiled for it go with the prewarm's material

var tuning: HearthSmokeTuning
var _hearths: Array[Hearth] = []
var _data: Array[Color] = []                      # by instance: seed, phase, kind, strength (the dummy renderer keeps none to read back)
var _places: PackedVector3Array = PackedVector3Array()
var _mesh: MultiMesh
var _wait: float = 0.0


## `poses`: x, z and yaw in degrees of each place; `origin`: where this node stands in the world.
func build(poses: Dictionary, field: HeightField, origin: Vector3) -> void:
	name = "HearthSmoke"
	tuning = load(HearthSmokeTuning.PATH) as HearthSmokeTuning
	var data: Dictionary = read(DATA_PATH)
	if data.is_empty():
		push_error("HearthSmoke: cannot read %s" % DATA_PATH)
		return
	var fires: Dictionary = JsonUtil.get_dict(data, "fires")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	for entry: Variant in JsonUtil.get_array(data, "hearths"):
		var spec: Dictionary = entry
		var house: String = JsonUtil.get_string(spec, "house")
		var fire: String = JsonUtil.get_string(spec, "fire")
		if not poses.has(house) or not fires.has(fire):
			push_error("HearthSmoke: no house %s or no fire %s" % [house, fire])
			continue
		var pose: Vector3 = poses[house]
		var frame: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(pose.z)), Vector3(pose.x, field.height_at(pose.x, pose.y), pose.y) - origin)
		var at: Array = JsonUtil.get_array(spec, "at")
		var mouth: Vector3 = Vector3(JsonUtil.to_float(at[0]), JsonUtil.to_float(at[1]), JsonUtil.to_float(at[2]))
		var thatch: bool = JsonUtil.get_string(spec, "kind") == KIND_THATCH
		var half: Vector3 = Vector3.ZERO
		if thatch:
			var ends: Array = JsonUtil.get_array(spec, "half")
			half = Vector3(JsonUtil.to_float(ends[0]), 0.0, JsonUtil.to_float(ends[1]))
		var hearth: Hearth = Hearth.new()
		hearth.course = JsonUtil.get_array(fires, fire)
		hearth.first = _data.size()
		hearth.count = tuning.puffs_thatch if thatch else tuning.puffs_chimney
		var offset: float = rng.randf()
		for i: int in range(hearth.count):
			var place: Vector3 = mouth
			if thatch:
				# neighbours along the ridge are far apart in their lives, so no end of it smokes before the other
				var along: float = (float(i) + 0.5 + rng.randf_range(-RIDGE_JITTER, RIDGE_JITTER)) / float(hearth.count) * 2.0 - 1.0
				place += half * along
			var slot: int = (i * RIDGE_STRIDE) % hearth.count if thatch else i
			var phase: float = fposmod(offset + (float(slot) + rng.randf_range(-0.2, 0.2)) / float(hearth.count), 1.0)
			_places.append(frame * place)
			_data.append(Color(rng.randf(), phase, 1.0 if thatch else 0.0, 0.0))
		_hearths.append(hearth)
	_mesh = _make_mesh(_data.size())
	for i: int in range(_data.size()):
		_mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _places[i]))
	var draw: MultiMeshInstance3D = _make_draw(_mesh, tuning)
	draw.custom_aabb = _bounds()
	draw.visibility_range_end = tuning.range_m
	add_child(draw)
	refresh(Clock.now_hours())


func _process(delta: float) -> void:
	if _mesh == null:
		return
	_wait += delta
	if _wait >= tuning.refresh_s:
		_wait = 0.0
		refresh(Clock.now_hours())


## Every fire's strength at `hour`, written into its puffs.
func refresh(hour: float) -> void:
	for hearth: Hearth in _hearths:
		var strength: float = strength_at(hearth.course, hour)
		for i: int in range(hearth.first, hearth.first + hearth.count):
			var data: Color = _data[i]
			data.a = strength
			_data[i] = data
			_mesh.set_instance_custom_data(i, data)


func puff_count() -> int:
	return _data.size()


## Of puff `index`: seed, phase through its life, kind (0 chimney, 1 thatch), strength now.
func puff_data(index: int) -> Color:
	return _data[index]


## Where puff `index` leaves its roof, in this node's frame.
func puff_place(index: int) -> Vector3:
	return _places[index]


## The hearths and fires of the file, or nothing if it cannot be read.
static func read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {}
	var data: Dictionary = parsed
	return data


## A course of [hour, strength] keys, hours ascending, read linearly and round midnight.
static func strength_at(course: Array, hour: float) -> float:
	if course.is_empty():
		return 0.0
	var h: float = fposmod(hour, 24.0)
	var last: int = -1
	for i: int in range(course.size()):
		var key: Array = course[i]
		if JsonUtil.to_float(key[0]) <= h:
			last = i
	var from: Array = course[last] if last >= 0 else course[course.size() - 1]
	var to: Array = course[(last + 1) % course.size()]
	var from_h: float = JsonUtil.to_float(from[0])
	var span: float = fposmod(JsonUtil.to_float(to[0]) - from_h, 24.0)
	if span <= 0.0:
		return JsonUtil.to_float(from[1])
	return lerpf(JsonUtil.to_float(from[1]), JsonUtil.to_float(to[1]), fposmod(h - from_h, 24.0) / span)


## Round every mouth, with room for risen and wind-carried smoke.
func _bounds() -> AABB:
	if _places.is_empty():
		return AABB()
	var box: AABB = AABB(_places[0], Vector3.ZERO)
	for place: Vector3 in _places:
		box = box.expand(place)
	var radius: float = maxf(tuning.radius_to_m, tuning.thatch_radius_to_m) * 1.5
	var side: float = tuning.wind_carry * WIND_MOST + tuning.meander_m * 1.5 + radius
	var up: float = maxf(tuning.rise_m, tuning.rise_thatch_m) * RISE_SPREAD + radius
	box.position -= Vector3(side, radius, side)
	box.size += Vector3(side * 2.0, up + radius, side * 2.0)
	return box


static func _shader_held() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


static func _make_mesh(count: int) -> MultiMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)          # the shader scales it by the puff's radius
	var mesh: MultiMesh = MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = quad
	mesh.instance_count = count
	return mesh


static func _make_draw(mesh: MultiMesh, t: HearthSmokeTuning) -> MultiMeshInstance3D:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _shader_held()
	material.set_shader_parameter(&"smoke_color", t.color)
	material.set_shader_parameter(&"thatch_color", t.thatch_color)
	material.set_shader_parameter(&"life_s", t.life_s)
	material.set_shader_parameter(&"life_thatch_s", t.life_thatch_s)
	material.set_shader_parameter(&"rise_m", t.rise_m)
	material.set_shader_parameter(&"rise_thatch_m", t.rise_thatch_m)
	material.set_shader_parameter(&"radius_from_m", t.radius_from_m)
	material.set_shader_parameter(&"radius_to_m", t.radius_to_m)
	material.set_shader_parameter(&"thatch_radius_from_m", t.thatch_radius_from_m)
	material.set_shader_parameter(&"thatch_radius_to_m", t.thatch_radius_to_m)
	material.set_shader_parameter(&"wind_carry", t.wind_carry)
	material.set_shader_parameter(&"meander_m", t.meander_m)
	material.set_shader_parameter(&"opacity", t.opacity)
	material.set_shader_parameter(&"thatch_opacity", t.thatch_opacity)
	material.set_shader_parameter(&"light_base", t.light_base)
	material.set_shader_parameter(&"light_through", t.light_through)
	material.set_shader_parameter(&"noise_cells", t.noise_cells)
	material.set_shader_parameter(&"noise_drift", t.noise_drift)
	material.set_shader_parameter(&"soft_depth_m", t.soft_depth_m)
	material.set_shader_parameter(&"near_m", t.near_m)
	material.set_shader_parameter(&"shade_under", t.shade_under)
	material.set_shader_parameter(&"before_sky", t.before_sky)
	material.set_shader_parameter(&"puffs_differ", t.puffs_differ)
	var draw: MultiMeshInstance3D = MultiMeshInstance3D.new()
	draw.multimesh = mesh
	draw.material_override = material
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return draw


## Draws one puff in a tiny off-screen viewport while the game loads, so that the first roof seen compiles nothing.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var root: Viewport = host.get_tree().root
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 4.0)
	port.add_child(cam)
	cam.current = true
	port.add_child(DirectionalLight3D.new())
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.5, 0.5, 0.5)
	port.add_child(lamp)
	var t: HearthSmokeTuning = load(HearthSmokeTuning.PATH) as HearthSmokeTuning
	var mesh: MultiMesh = _make_mesh(1)
	mesh.set_instance_transform(0, Transform3D.IDENTITY)
	mesh.set_instance_custom_data(0, Color(0.5, 0.5, 0.0, 1.0))
	var draw: MultiMeshInstance3D = _make_draw(mesh, t)
	draw.custom_aabb = AABB(-Vector3.ONE * t.rise_m, Vector3.ONE * t.rise_m * 2.0)      # never culled: the shader carries the puff off
	port.add_child(draw)
	for i: int in range(PREWARM_FRAMES):
		await host.get_tree().process_frame
	port.queue_free()
