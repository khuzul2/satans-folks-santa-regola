class_name LivingFlames
extends Node
## MOOD-17: moves the lamps with flames that nobody else writes (street and door lanterns, the smithy), stands a small flame
## on every candle and lets sparks rise at the forge. It takes whatever energy a lamp was last given (NightLights) and writes
## the flame's share round it; range and visibility are not touched. Lamps RoomFlames owns are its business alone.

const CANDLE_SHADER: String = "res://shaders/candle_flame.gdshader"
## Window panes and forge coals move in their shader (glow.gdshader): held still with everything else for captures.
const GLOW_MATERIALS: Array[String] = ["res://scenes/world/buildings/window_glow.tres", "res://scenes/world/buildings/forge_glow.tres",
		"res://scenes/world/buildings/belfry_glow.tres", "res://scenes/world/buildings/clear_window_glow.tres",
		"res://scenes/world/buildings/inn_window_glow.tres"]
## The glass of the lanterns in baked places moves with their lamps through this material (iron_lantern.gdshader).
const LANTERN_GLASS: String = "res://scenes/world/buildings/iron_lantern_glow.tres"
const LANTERN_GLASS_FLAMES: int = 32     # the shader's array length
## The inn's and the gate's lantern is a node of its own beside `Lamps`: its glass is a standard material.
const GLASS_NODE: String = "LanternGlass"
const WAX_SHADER: String = "res://shaders/candle_wax_glow.gdshader"
const WICK_STEM_M: float = 0.006         # triangles wholly this near the wick's axis are the wick itself, not wax
const WICK_SINK_M: float = 0.008         # the card's foot starts a little under the wick's top

class Lamp:
	var light: OmniLight3D
	var kind: FlameMotion.Kind = FlameMotion.Kind.LANTERN
	var seed_value: float = 0.0
	var base: float = 0.0
	var written: float = -1.0
	var color: Color = Color.WHITE
	var home: Vector3 = Vector3.ZERO
	var resting: bool = false
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()
	var glass: StandardMaterial3D       # its own glass, if it has one (the inn, the gate)
	var glass_color: Color = Color.WHITE
	var slot: int = -1

class Candle:
	var card: MeshInstance3D
	var seed_value: float = 0.0
	var lamp: Light3D
	var wax: MeshInstance3D
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()

class Group:
	var light: OmniLight3D
	var candles: Array[Candle] = []
	var weight: float = 0.0
	var distance: float = INF

static var _warmed: Array[Material] = []      # held: a shader nobody holds is freed, and compiled again on its next use
var tuning: LivingFlameTuning
var _rules: RoomFlameTuning
var _lamps: Array[Lamp] = []
var _candles: Array[Candle] = []
var _sparks: Array[CPUParticles3D] = []
var _candle_material: ShaderMaterial
var _wax_material: ShaderMaterial
var _groups: Array[Group] = []
var _groups_t: float = -1.0
var _time_s: float = 0.0
var _glass_material: ShaderMaterial      # held: the lantern panes of every baked place share it


func _init() -> void:
	process_priority = FlameMotion.ORDER_FLAMES


func _enter_tree() -> void:
	if tuning == null:
		tuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
	_rules = load(RoomFlameTuning.PATH) as RoomFlameTuning
	_hold_glow(FlameMotion.FROZEN_TIME if FlameMotion.frozen() else -1.0)
	get_tree().node_added.connect(_on_node_added)
	for n: Node in get_tree().root.find_children("*", "Node3D", true, false):
		_on_node_added(n)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	for l: Lamp in _lamps:
		if is_instance_valid(l.light):
			l.light.light_energy = l.base
			l.light.light_color = l.color
			l.light.position = l.home
			l.light.remove_meta(FlameMotion.HOME)
		_glass_glows(l, 1.0)
	for c: Candle in _candles:
		if is_instance_valid(c.card):
			c.card.queue_free()
		if is_instance_valid(c.wax):
			c.wax.queue_free()
	for g: Group in _groups:
		if is_instance_valid(g.light):
			g.light.queue_free()
	_groups.clear()
	for p: CPUParticles3D in _sparks:
		if is_instance_valid(p):
			p.queue_free()
	_lamps.clear()
	_write_lantern_glass(PackedVector4Array())
	_candles.clear()
	_sparks.clear()


func _hold_glow(at: float) -> void:
	for path: String in GLOW_MATERIALS:
		var material: ShaderMaterial = load(path) as ShaderMaterial
		material.set_shader_parameter(&"hold_time", at)


func _on_node_added(n: Node) -> void:
	# a place's children and owner links are complete a little later: look again then
	if n is OmniLight3D:
		_adopt_later.call_deferred(n.get_instance_id())
	elif n is Node3D and tuning.candles.has(n.scene_file_path):
		_place_candles_later.call_deferred(n.get_instance_id())


## By id, as in RoomFlames: the node may be freed before the call arrives.
func _adopt_later(id: int) -> void:
	var light: OmniLight3D = instance_from_id(id) as OmniLight3D
	if light != null:
		_adopt(light)


func _place_candles_later(id: int) -> void:
	var place: Node3D = instance_from_id(id) as Node3D
	if place != null:
		_place_candles(place)


## The label of a lamp: its name without the `_NN` the village builder appends.
static func label_of(light: Node) -> String:
	var lamp: String = String(light.name)
	var cut: int = lamp.rfind("_")
	if cut > 0 and lamp.substr(cut + 1).is_valid_int():
		lamp = lamp.substr(0, cut)
	return lamp


func _adopt(light: OmniLight3D) -> void:
	if not is_instance_valid(light) or not light.is_inside_tree() or light.has_meta(RoomFlames.OWNED):
		return
	var label: String = label_of(light)
	if not tuning.lamps.has(label):
		return
	for l: Lamp in _lamps:
		if l.light == light:
			return
	var lamp: Lamp = Lamp.new()
	lamp.light = light
	lamp.kind = tuning.lamps[label] as FlameMotion.Kind
	lamp.seed_value = _lamp_seed(light, label)
	lamp.base = light.light_energy
	lamp.color = light.light_color
	lamp.home = light.position
	light.set_meta(FlameMotion.HOME, lamp.home)
	_find_glass(lamp)
	_lamps.append(lamp)
	if label == tuning.forge_lamp and tuning.sparks > 0 and not FlameMotion.frozen():
		_add_sparks(light)


static func _lamp_seed(light: Light3D, label: String) -> float:
	return FlameMotion.seed_of("%s %s" % [str(light.global_position.snappedf(0.1)), label])


## The seed of the flame that moves `lamp`, whoever writes it: the candle at its foot takes the same, so that they agree.
func _seed_behind(lamp: Light3D) -> float:
	var key: String = RoomFlames.key_of(lamp)
	var rooms: RoomFlameTuning = _rules if _rules != null else load(RoomFlameTuning.PATH) as RoomFlameTuning
	if rooms.main.has(key):
		return FlameMotion.seed_of(key)
	return _lamp_seed(lamp, label_of(lamp))


func _place_candles(place: Node3D) -> void:
	if not is_instance_valid(place) or not place.is_inside_tree():
		return
	for c: Candle in _candles:
		if is_instance_valid(c.card) and c.card.get_parent() == place:
			return
	var lamp: Light3D = null
	if tuning.candle_lamp.has(place.scene_file_path):
		lamp = place.find_child(tuning.candle_lamp[place.scene_file_path], true, false) as Light3D
	var wicks: PackedVector3Array = tuning.candles[place.scene_file_path]
	var wax: Array[ArrayMesh] = _wax_for(place, wicks)      # before any card stands
	var made: Array[Candle] = []
	for i: int in range(wicks.size()):
		var candle: Candle = Candle.new()
		candle.lamp = lamp
		candle.seed_value = FlameMotion.seed_of("%s %d" % [place.scene_file_path, i])
		if i == 0 and lamp != null:
			candle.seed_value = _seed_behind(lamp)      # the first wick is the lamp's own flame
		candle.card = _make_card(candle.seed_value)
		candle.card.position = wicks[i] + Vector3(0.0, tuning.candle_size.y * 0.5 - WICK_SINK_M, 0.0)
		place.add_child(candle.card)
		if wax[i] != null:
			candle.wax = _make_wax(wax[i])
			candle.wax.position = wicks[i]
			place.add_child(candle.wax)
		_candles.append(candle)
		made.append(candle)
	if tuning.candle_light_places.has(place.scene_file_path):
		_add_group_lights(place, wicks, made)


func _make_card(seed_value: float) -> MeshInstance3D:
	if _candle_material == null:
		_candle_material = ShaderMaterial.new()
		_candle_material.shader = load(CANDLE_SHADER) as Shader
		_candle_material.set_shader_parameter(&"intensity", tuning.candle_intensity)
		_candle_material.set_shader_parameter(&"card_height", tuning.candle_size.y)
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "CandleFlame%d" % _candles.size()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = tuning.candle_size
	card.mesh = quad
	card.material_override = _candle_material
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visibility_range_end = tuning.candle_seen_m
	card.set_instance_shader_parameter(&"flame_phase", fposmod(seed_value * 0.137, 1.0))
	return card


## The wax cut when the places were built; without it (or with other wicks) it is cut now, at a cost of a long frame.
func _wax_for(place: Node3D, wicks: PackedVector3Array) -> Array[ArrayMesh]:
	if ResourceLoader.exists(CandleWaxPieces.PATH):
		var stored: CandleWaxPieces = load(CandleWaxPieces.PATH) as CandleWaxPieces
		var found: Array[ArrayMesh] = stored.matching(place.scene_file_path, wicks, tuning.wax_radius_m, tuning.wax_fade_m)
		if found.size() == wicks.size():
			return found
	return wax_meshes(place, wicks, tuning.wax_radius_m, tuning.wax_fade_m)


## For each wick the triangles of the place's own meshes round it: all corners within `radius_m` of its axis, reaching to
## within `depth_m` below its top. In the wick's frame; null where there is nothing (no candle modelled there).
static func wax_meshes(place: Node3D, wicks: PackedVector3Array, radius_m: float, depth_m: float) -> Array[ArrayMesh]:
	var points: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var box: AABB = AABB(wicks[0], Vector3.ZERO)
	for w: Vector3 in wicks:
		points.append(PackedVector3Array())
		normals.append(PackedVector3Array())
		box = box.expand(w)
	box = box.grow(maxf(radius_m, 0.5))      # a tall side's lower corner lies well under the wick
	for node: Node in place.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.mesh is QuadMesh or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var frame: Transform3D = Transform3D.IDENTITY
		var up: Node = mi
		while up != place:
			var spatial: Node3D = up as Node3D
			if spatial != null:
				frame = spatial.transform * frame
			up = up.get_parent()
		if not (frame * mi.mesh.get_aabb()).intersects(box):
			continue
		for surface: int in range(mi.mesh.get_surface_count()):
			_cut_wax(mi.mesh.surface_get_arrays(surface), frame, box, wicks, radius_m, depth_m, points, normals)
	var out: Array[ArrayMesh] = []
	for i: int in range(wicks.size()):
		if points[i].is_empty():
			out.append(null)
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points[i]
		arrays[Mesh.ARRAY_NORMAL] = normals[i]
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.append(mesh)
	return out


static func _cut_wax(arrays: Array, frame: Transform3D, box: AABB, wicks: PackedVector3Array, radius_m: float,
		depth_m: float, points: Array[PackedVector3Array], normals: Array[PackedVector3Array]) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = PackedVector3Array()
	if arrays[Mesh.ARRAY_NORMAL] != null:
		norms = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	var count: int = verts.size() if index.is_empty() else index.size()
	for t: int in range(0, count - 2, 3):
		var ia: int = t if index.is_empty() else index[t]
		var a: Vector3 = frame * verts[ia]
		if not box.has_point(a):
			continue
		var ib: int = t + 1 if index.is_empty() else index[t + 1]
		var ic: int = t + 2 if index.is_empty() else index[t + 2]
		var b: Vector3 = frame * verts[ib]
		var c: Vector3 = frame * verts[ic]
		for i: int in range(wicks.size()):
			var w: Vector3 = wicks[i]
			if absf(a.x - w.x) > radius_m or absf(a.z - w.z) > radius_m:
				continue      # most triangles are nowhere near a candle
			var ra: float = Vector2(a.x - w.x, a.z - w.z).length()
			var rb: float = Vector2(b.x - w.x, b.z - w.z).length()
			var rc: float = Vector2(c.x - w.x, c.z - w.z).length()
			var top: float = maxf(a.y, maxf(b.y, c.y))
			var far: float = maxf(ra, maxf(rb, rc))
			if far > radius_m or far <= WICK_STEM_M or top < w.y - depth_m or top > w.y + depth_m:
				continue
			points[i].append_array(PackedVector3Array([a - w, b - w, c - w]))
			for corner: int in [ia, ib, ic]:
				var n: Vector3 = frame.basis * norms[corner] if corner < norms.size() else Vector3.UP
				normals[i].append(n.normalized())


static func wax_material(t: LivingFlameTuning) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(WAX_SHADER) as Shader
	material.set_shader_parameter(&"glow_color", t.wax_color)
	material.set_shader_parameter(&"strength", t.wax_strength)
	material.set_shader_parameter(&"fade_m", t.wax_fade_m)
	return material


func _make_wax(mesh: ArrayMesh) -> MeshInstance3D:
	if _wax_material == null:
		_wax_material = wax_material(tuning)
	var wax: MeshInstance3D = MeshInstance3D.new()
	wax.name = "CandleWaxGlow%d" % _candles.size()
	wax.mesh = mesh
	wax.material_override = _wax_material
	wax.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wax.visibility_range_end = tuning.candle_seen_m
	return wax


func _add_group_lights(place: Node3D, wicks: PackedVector3Array, made: Array[Candle]) -> void:
	var firsts: PackedVector3Array = PackedVector3Array()
	var members: Array[Array] = []
	for i: int in range(wicks.size()):
		var at: int = -1
		for k: int in range(firsts.size()):
			if firsts[k].distance_to(wicks[i]) < tuning.group_m:
				at = k
				break
		if at < 0:
			at = firsts.size()
			firsts.append(wicks[i])
			members.append([])
		members[at].append(i)
	for list: Array in members:
		var group: Group = Group.new()
		var middle: Vector3 = Vector3.ZERO
		for i: int in list:
			group.candles.append(made[i])
			middle += wicks[i] / float(list.size())
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "CandleGlow%d" % _groups.size()
		light.position = middle + Vector3(0.0, tuning.group_light_height_m, 0.0)
		light.light_color = tuning.group_light_color
		light.light_energy = 0.0
		light.light_specular = tuning.group_light_specular
		light.omni_range = tuning.group_light_range_m
		light.omni_attenuation = tuning.group_light_attenuation
		light.shadow_enabled = false
		light.light_volumetric_fog_energy = 0.0      # no haze round it
		light.visible = false
		place.add_child(light)
		group.light = light
		_groups.append(group)


## The nearest groups' lights come up and the others go down, both over `group_fade_s`; a group whose candles are out is
## dark at once, with its flames.
func _update_groups(t: float, camera: Camera3D) -> void:
	var dt: float = 0.0 if _groups_t < 0.0 else clampf(t - _groups_t, 0.0, 0.1)
	_groups_t = t
	var near: Array[Group] = []
	for i: int in range(_groups.size() - 1, -1, -1):
		var g: Group = _groups[i]
		if not is_instance_valid(g.light):
			_groups.remove_at(i)
			continue
		g.distance = g.light.global_position.distance_to(camera.global_position) if camera != null else INF
		if g.distance <= tuning.group_near_m and _burns(g.candles[0]):
			near.append(g)
	near.sort_custom(func(a: Group, b: Group) -> bool: return a.distance < b.distance)
	var wanted: Array[Group] = near.slice(0, tuning.group_lights)
	var step: float = dt / maxf(tuning.group_fade_s, 0.001)
	var lit: int = 0
	for g: Group in _groups:
		if not _burns(g.candles[0]):
			g.weight = 0.0
		elif not wanted.has(g):
			g.weight = move_toward(g.weight, 0.0, step)
		lit += int(g.weight > 0.0)
	for g: Group in wanted:      # nearest first; one comes up only when a light is free, so there are never more
		if g.weight > 0.0:
			g.weight = move_toward(g.weight, 1.0, step)
		elif lit < tuning.group_lights and step > 0.0:
			g.weight = minf(step, 1.0)
			lit += 1
	for g: Group in _groups:
		var flame: float = 0.0
		for c: Candle in g.candles:
			flame += c.sample.energy / float(g.candles.size())
		g.light.visible = g.weight > 0.0
		g.light.light_energy = tuning.group_light_energy * g.weight * flame


static func _burns(c: Candle) -> bool:
	return c.lamp == null or not is_instance_valid(c.lamp) or c.lamp.is_visible_in_tree()


## Draws the flames' materials once in a tiny off-screen viewport while the game loads, so that the first candle seen,
## the first forge and the first torch lit compile nothing: the candle card (RoomFlames' too), the wax glow, the forge's
## sparks and the torch's flame.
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
	cam.position = Vector3(0.0, 0.0, 1.5)
	port.add_child(cam)
	cam.current = true
	for node: GeometryInstance3D in warm_nodes(load(LivingFlameTuning.PATH) as LivingFlameTuning):
		port.add_child(node)
		_keep(node)
	for i: int in range(4):
		await host.get_tree().process_frame
	port.queue_free()


static func _keep(node: GeometryInstance3D) -> void:
	var particles: CPUParticles3D = node as CPUParticles3D
	var material: Material = node.material_override if particles == null else particles.mesh.surface_get_material(0)
	if material != null:
		_warmed.append(material)


## One of each thing the flames draw, at the origin.
static func warm_nodes(t: LivingFlameTuning) -> Array[GeometryInstance3D]:
	var card: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = t.candle_size
	card.mesh = quad
	var flame: ShaderMaterial = ShaderMaterial.new()
	flame.shader = load(CANDLE_SHADER) as Shader
	card.material_override = flame
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.1, 0.0, 0.0), Vector3(0.0, 0.1, 0.0), Vector3(0.1, 0.0, 0.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var triangle: ArrayMesh = ArrayMesh.new()
	triangle.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var wax: MeshInstance3D = MeshInstance3D.new()
	wax.mesh = triangle
	var glow: ShaderMaterial = ShaderMaterial.new()
	glow.shader = load(WAX_SHADER) as Shader
	wax.material_override = glow
	var sparks: CPUParticles3D = CPUParticles3D.new()
	sparks.mesh = _spark_mesh(t)
	var torch: Node = (load(PlayerLantern.TORCH_SCENE) as PackedScene).instantiate()
	var tongues: CPUParticles3D = torch.get_node("Mesh/Flame") as CPUParticles3D
	tongues.get_parent().remove_child(tongues)
	tongues.owner = null
	tongues.position = Vector3.ZERO
	torch.free()
	for particles: CPUParticles3D in [sparks, tongues]:
		particles.preprocess = particles.lifetime      # there on the first frame
	return [card, wax, sparks, tongues]


static func _spark_mesh(t: LivingFlameTuning) -> QuadMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * t.spark_size_m
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = t.spark_color
	quad.material = mat
	return quad


func _add_sparks(light: OmniLight3D) -> void:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "ForgeSparks"
	p.amount = tuning.sparks
	p.lifetime = tuning.spark_lifetime_s
	p.explosiveness = 0.55
	p.randomness = 1.0
	p.direction = Vector3.UP
	p.spread = tuning.spark_spread_deg
	p.initial_velocity_min = tuning.spark_speed.x
	p.initial_velocity_max = tuning.spark_speed.y
	p.gravity = Vector3(0.0, -tuning.spark_fall, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = tuning.spark_bed_m
	p.mesh = _spark_mesh(tuning)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = tuning.candle_seen_m
	p.position = light.position + tuning.spark_offset
	light.get_parent().add_child(p)
	_sparks.append(p)


func _find_glass(l: Lamp) -> void:
	var lamps: Node = l.light.get_parent()
	if l.kind != FlameMotion.Kind.LANTERN or lamps == null or lamps.name != &"Lamps" or lamps.get_parent() == null:
		return
	var node: MeshInstance3D = lamps.get_parent().get_node_or_null(GLASS_NODE) as MeshInstance3D
	if node == null or node.mesh == null or node.mesh.get_surface_count() == 0:
		return
	l.glass = node.mesh.surface_get_material(0) as StandardMaterial3D
	if l.glass != null:
		l.glass_color = l.glass.emission


## NightLights owns the glass's emission energy; the flame has its colour, scaled in linear light.
func _glass_glows(l: Lamp, flame: float) -> void:
	if l.glass == null:
		return
	var color: Color = l.glass_color
	if not is_equal_approx(flame, 1.0):
		color = (l.glass_color.srgb_to_linear() * flame).linear_to_srgb()
		color.a = l.glass_color.a
	l.glass.emission = color


func _write_lantern_glass(flames: PackedVector4Array) -> void:
	if _glass_material == null:
		_glass_material = load(LANTERN_GLASS) as ShaderMaterial
	_glass_material.set_shader_parameter(&"flame_count", flames.size())
	if not flames.is_empty():
		flames.resize(LANTERN_GLASS_FLAMES)
		_glass_material.set_shader_parameter(&"flames", flames)


## How much a lamp at `at` moves its light for an eye at `eye`: all near, nothing far, blended between.
static func move_share(at: Vector3, eye: Vector3, near_m: float, far_m: float) -> float:
	return 1.0 - smoothstep(near_m, far_m, at.distance_to(eye))


func _process(delta: float) -> void:
	_time_s += delta
	update(_time_s)


## Writes every adopted lamp and candle for the flame time `t` (tests call it directly). A lamp that is out, as good as out
## (by day), hidden or far from the eye rests: it is put back once and then left alone.
func update(t: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var glass: PackedVector4Array = PackedVector4Array()
	for i: int in range(_lamps.size() - 1, -1, -1):
		var l: Lamp = _lamps[i]
		if not is_instance_valid(l.light) or l.light.has_meta(RoomFlames.OWNED):
			_lamps.remove_at(i)
			continue
		if not is_equal_approx(l.light.light_energy, l.written):
			l.base = l.light.light_energy      # NightLights set it: that is the new base
			l.written = l.base
			l.resting = false
		if l.base <= _rules.rule_energy or not l.light.is_visible_in_tree() or FlameMotion.unseen(l.light, tuning.flame_far_m):
			if not l.resting:
				_give_back(l)
			continue
		l.resting = false
		var s: FlameMotion.Sample = FlameMotion.sample(t, l.seed_value, l.kind, l.sample)
		l.light.light_energy = FlameMotion.lamp_energy(l.base, s.energy, _rules.rule_energy)
		l.written = l.light.light_energy
		l.light.light_color = FlameMotion.tint(l.color, s.energy)
		var flame: float = l.written / l.base
		_glass_glows(l, flame)
		if l.kind == FlameMotion.Kind.LANTERN and l.glass == null and glass.size() < LANTERN_GLASS_FLAMES:
			var at: Vector3 = FlameMotion.home_of(l.light)
			glass.append(Vector4(at.x, at.y, at.z, flame))
		var share: float = 0.0
		if camera != null:
			share = move_share(l.light.global_position, camera.global_position, tuning.move_near_m, tuning.move_far_m)
		var to: Vector3 = l.home + FlameMotion.pulled_offset(FlameMotion.home_of(l.light), s.offset * share,
				l.light.get_parent() as Node3D) if l.kind != FlameMotion.Kind.FORGE else l.home + s.offset * share
		var slot: int = FlameMotion.move_slot(l.light, t, l.seed_value, tuning.shadow_move_hz)
		if (slot < 0 or slot != l.slot) and not l.light.position.is_equal_approx(to):
			l.light.position = to      # written only when it moves: a still lamp keeps its cached shadow
		l.slot = slot
	_write_lantern_glass(glass)
	for i: int in range(_candles.size() - 1, -1, -1):
		var c: Candle = _candles[i]
		if not is_instance_valid(c.card):
			_candles.remove_at(i)
			continue
		var burns: bool = _burns(c)
		if c.card.visible != burns:
			c.card.visible = burns
			if is_instance_valid(c.wax):
				c.wax.visible = burns
		if not burns or FlameMotion.unseen(c.card, tuning.candle_seen_m):
			continue
		var s: FlameMotion.Sample = FlameMotion.sample(t, c.seed_value, FlameMotion.Kind.CANDLE, c.sample)
		c.card.set_instance_shader_parameter(&"flame_lean", FlameMotion.pulled_lean(c.card.global_position, s.lean))
		c.card.set_instance_shader_parameter(&"flame_stretch", s.height)
		if is_instance_valid(c.wax):
			c.wax.set_instance_shader_parameter(&"flame_energy", s.energy)
	_update_groups(t, camera)


func _give_back(l: Lamp) -> void:
	l.resting = true
	l.slot = -1
	l.light.light_energy = l.base
	l.written = l.base
	l.light.light_color = l.color
	l.light.position = l.home
	_glass_glows(l, 1.0)
