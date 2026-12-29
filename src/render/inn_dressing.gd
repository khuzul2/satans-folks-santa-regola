class_name InnDressing
extends Node
## RENDER-side fixes for meshes the inn builder generates (tools/world/build_inn.gd, WORLD role): the hearth fire is
## three flat boxes and the wall mirror is a bright metal quad that reads as a missing texture. Instead of editing the
## generated scene, this node watches the tree, hides the boxes and builds a small fire (logs, coals, flame cards,
## rising embers, a flickering hearth light), and swaps the mirror for a dull tarnished surface.

const FLAME_SHADER: String = "res://shaders/flame.gdshader"
const EMBER_SHADER: String = "res://shaders/hearth_embers.gdshader"
const HEARTH_INSIDE: String = "res://assets/forged/props/hearth_inn.glb"    # tools/forge/hearth: rubble, ash, iron dogs, split logs, the mantel
const HEARTH_FOOT_M: float = 0.11     # the hearthstone lies this far under the foot of the builder's fire boxes
const HEART_AT: Vector3 = Vector3(-0.03, 0.46, 0.0)      # the light inside the flames, from the middle of the hearthstone
const HEART_RANGE_M: float = 1.5
const HEARTH_NAME: StringName = &"HearthFire"
const MIRROR_NAME: StringName = &"Mirror"
const HEARTH_LIGHT_NAME: StringName = &"Hearth"
const CARD_COUNT: int = 9
## The fireplace (firebox, logs, surround, mantel, chimney breast) and the ceiling over the room get a mesh and a render
## layer of their own, each with a shadowless fill lamp that has the hearth lamp's authored values. At night RoomFlames
## takes the room's strong lamp off both: the fireplace keeps its day look, the ceiling goes black (MOOD-3).
const FIREPLACE_NAME: StringName = &"Fireplace"
const CEILING_NAME: StringName = &"Ceiling"
const TRIANGLES: StringName = &"shell_triangles"      # meta on the Shell node: the triangles before the split
## The rented room (VIS-24). The hearth's shadow let amber slivers up through the thin floor, so what belongs to this room
## lies on a render layer the hearth lamp leaves out: the shell's faces that look into it (split at build time), the doors
## and props in it (here) and its dressing (DressingField). Stairwell, landing, loft and corridor keep the usual layer.
const ROOM_NAME: StringName = &"Room"
const ROOM_BOX: AABB = AABB(Vector3(0.05, 2.9, -5.95), Vector3(3.85, 3.2, 5.9))    # from the inn's origin
const ROOM_FACING_M: float = 0.15     # a face is the room's when this far out of it is inside the box
const ROOM_WITHIN_M: float = 0.08     # ... or when it lies this deep in the box, whichever way it looks
const ROOM_REACH_M: float = 0.35      # ... and no corner of it lies farther outside the box than this
const ROOM_FOOT: float = 2.955        # ... nor lower than this: the boards one walks on up there begin at 2.97
const STONE: String = "mat_inn_hearth_stone"            # all of it is the fireplace's
const BY_PLACE: PackedStringArray = ["mat_black", "mat_inn_wood_aged"]   # the soot plate, the mantel
const CEILING_ABOVE_FIRE: Vector2 = Vector2(2.2, 2.8)    # down-facing triangles this far over the fire's foot: the ceiling
const OUTSIDE_LAYER: int = 1 << 11      # the house from outside: the lamps in its rooms leave it out of their shadows
const BEAM_WOOD: String = "mat_house_wood"
const BEAMS_BELOW_M: float = 2.99       # the boards one walks on above start here
const CARD_WIDTH: float = 0.2
const CARD_HEIGHT_MIN: float = 0.38
const CARD_HEIGHT_MAX: float = 0.82

var tuning: LightTuning
class Fire:
	var light: Light3D
	var heart: OmniLight3D     # inside the flames: rakes over the stones behind them; only a hearth with a built inside has one
	var base: float = 0.0
	var written: float = 0.0
	var phase: float = 0.0
	var cards: Array[MeshInstance3D] = []
	var resting: bool = false
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()
	var card_samples: Array[FlameMotion.Sample] = []


var _time_s: float = 0.0
var _far_m: float = (load(LivingFlameTuning.PATH) as LivingFlameTuning).flame_far_m
var _rule_energy: float = (load(RoomFlameTuning.PATH) as RoomFlameTuning).rule_energy
var _fires: Array[Fire] = []
var _flame_shader: Shader
var _ember_shader: Shader


func _init() -> void:
	process_priority = FlameMotion.ORDER_FIRE


func _ready() -> void:
	if tuning == null:
		tuning = load(WorldEnvironmentController.TUNING_PATH) as LightTuning
	_flame_shader = load(FLAME_SHADER) as Shader
	_ember_shader = load(EMBER_SHADER) as Shader
	get_tree().node_added.connect(_on_node_added)
	for n: Node in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		_on_node_added(n)


func _on_node_added(n: Node) -> void:
	var mi: MeshInstance3D = n as MeshInstance3D
	if mi == null or mi.has_meta(&"inn_dressed"):
		return
	if mi.name == MIRROR_NAME:
		mi.set_meta(&"inn_dressed", true)
		mi.material_override = _mirror_material()
	elif mi.name == HEARTH_NAME:
		mi.set_meta(&"inn_dressed", true)
		_build_fire_later.call_deferred(mi.get_instance_id())


## By id, as in RoomFlames: the hearth may be freed before the call arrives.
func _build_fire_later(id: int) -> void:
	var src: MeshInstance3D = instance_from_id(id) as MeshInstance3D
	if src != null:
		_build_fire(src)


func _mirror_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.resource_name = "mat_mirror_tarnished"
	m.albedo_color = tuning.mirror_albedo
	m.metallic = 0.0
	m.roughness = tuning.mirror_roughness
	m.metallic_specular = 0.25
	return m


func _build_fire(src: MeshInstance3D) -> void:
	if not is_instance_valid(src) or not src.is_inside_tree() or src.mesh == null:
		return
	src.visible = false
	var box: AABB = src.mesh.get_aabb()
	var root: Node3D = Node3D.new()
	root.name = "HearthFx"
	root.transform = src.transform
	var centre: Vector3 = box.get_center()
	var floor_y: float = box.position.y
	src.get_parent().add_child(root)
	var foot: Vector3 = Vector3(centre.x, floor_y - HEARTH_FOOT_M, centre.z)
	var built: bool = src.get_parent().get_node_or_null(NodePath(FIREPLACE_NAME)) != null     # build_inn gave the shell parts of their own
	if built:
		_add_inside(root, foot)
	else:
		_add_bed(root, Vector3(centre.x, floor_y, centre.z), box.size.z)
	var phase_seed: float = float(absi(String(src.get_path()).hash()) % 1000) / 1000.0
	_add_glow(root, Vector3(centre.x, floor_y + 0.22, centre.z), box.size.z * (1.5 if built else 1.0), tuning.hearth_halo_alpha if built else tuning.hearth_glow_alpha)
	var cards: Array[MeshInstance3D] = []
	for i: int in CARD_COUNT:
		# A cluster of small flames: the tall ones sit in the middle of the bed, the short ones toward the ends, so the
		# fire has a body instead of three flat sheets. Every card has its own phase, so they never pulse together.
		var along: float = (_hash01(i, 1) * 2.0 - 1.0) * 0.36
		var across: float = (_hash01(i, 2) * 2.0 - 1.0) * 0.1
		var tall: float = 1.0 - absf(along) / 0.36 * 0.55
		var height: float = lerpf(CARD_HEIGHT_MIN, CARD_HEIGHT_MAX, _hash01(i, 3)) * tall
		var width: float = CARD_WIDTH * (0.7 + 0.6 * _hash01(i, 4))
		var card: MeshInstance3D = MeshInstance3D.new()
		card.name = "Flame%d" % i
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2(width, height)
		card.mesh = quad
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = _flame_shader
		mat.set_shader_parameter(&"intensity", tuning.hearth_flame_intensity * 0.62)
		mat.set_shader_parameter(&"turbulence", 0.8)
		mat.set_shader_parameter(&"flicker_speed", 2.4 + 2.0 * _hash01(i, 5))
		mat.set_shader_parameter(&"flicker_amount", 0.25)     # MOOD-17: the fire as a whole breathes with its light
		mat.set_shader_parameter(&"tear", 0.85)
		mat.set_shader_parameter(&"card_height", height)
		card.material_override = mat
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.position = Vector3(centre.x + across, floor_y + 0.1 + height * 0.5, centre.z + along * box.size.z)
		root.add_child(card)
		card.set_instance_shader_parameter(&"flame_phase", fposmod(phase_seed + 0.137 * float(i) + _hash01(i, 6), 1.0))
		if FlameMotion.frozen():
			card.set_instance_shader_parameter(&"flame_time", FlameMotion.FROZEN_TIME)
		cards.append(card)
	_add_embers(root, Vector3(centre.x, floor_y + 0.12, centre.z), box.size.z)
	_add_smoke(root, Vector3(centre.x, floor_y + 0.75, centre.z), box.size.z)
	var parent: Node = src.get_parent()
	var lamp: Light3D = parent.find_child(String(HEARTH_LIGHT_NAME), true, false) as Light3D
	if lamp != null:
		var fire: Fire = Fire.new()
		fire.light = lamp
		fire.base = lamp.light_energy
		fire.written = lamp.light_energy
		fire.phase = FlameMotion.seed_of(RoomFlames.HEARTH_LAMP)
		fire.cards = cards
		for i: int in range(cards.size()):
			fire.card_samples.append(FlameMotion.Sample.new())
		_fires.append(fire)
		if built:
			fire.heart = _add_heart(root, foot, lamp)
			_add_fill(lamp as OmniLight3D, RoomFlames.FIREPLACE_FILL, RoomFlames.FIREPLACE_LAYER)
			_add_fill(lamp as OmniLight3D, RoomFlames.CEILING_FILL, RoomFlames.CEILING_LAYER)
			_put_in_room(parent as Node3D, lamp)


## The fireplace's inside, all of it on the fireplace's own layer: at night the room's lamp would light it from the front, far too hard.
func _add_inside(root: Node3D, foot: Vector3) -> void:
	var inside: Node3D = (load(HEARTH_INSIDE) as PackedScene).instantiate() as Node3D
	inside.name = "Inside"
	inside.position = foot
	root.add_child(inside)
	var coals: MeshInstance3D = inside.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D     # one mesh: stone, ash, iron, wood
	coals.name = "Coals"
	coals.layers = RoomFlames.FIREPLACE_LAYER
	coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coals.set_instance_shader_parameter(&"ember_phase", fposmod(float(absi(String(root.get_path()).hash()) % 1000) / 1000.0, 1.0))


func _add_heart(root: Node3D, foot: Vector3, lamp: Light3D) -> OmniLight3D:
	var heart: OmniLight3D = OmniLight3D.new()
	heart.name = "HearthHeart"
	heart.position = foot + HEART_AT
	heart.omni_range = HEART_RANGE_M
	heart.omni_attenuation = 1.2
	heart.light_color = lamp.light_color
	heart.light_energy = lamp.light_energy * tuning.hearth_heart_share
	heart.light_specular = 0.2
	heart.light_volumetric_fog_energy = 0.0
	heart.shadow_enabled = false
	heart.light_cull_mask = RoomFlames.FIREPLACE_LAYER
	root.add_child(heart)
	return heart


## A fill beside the room's lamp, out until RoomFlames lights it. It casts no shadow and is in no group.
func _add_fill(lamp: OmniLight3D, key: StringName, layer: int) -> void:
	if lamp == null or lamp.has_meta(key):
		return
	var fill: OmniLight3D = OmniLight3D.new()
	fill.name = String(key).to_pascal_case()
	fill.transform = lamp.transform
	fill.omni_range = lamp.omni_range
	fill.omni_attenuation = lamp.omni_attenuation
	fill.light_color = lamp.light_color
	fill.light_specular = lamp.light_specular
	fill.light_size = lamp.light_size
	fill.light_indirect_energy = lamp.light_indirect_energy
	fill.light_volumetric_fog_energy = 0.0      # the air is the hearth lamp's
	fill.shadow_enabled = false
	fill.light_cull_mask = layer
	fill.visible = false
	lamp.get_parent().add_child(fill)
	lamp.set_meta(key, fill)


## The fireplace's room round the fire's own box: the surround and breast, from the floor slab to under the ceiling.
static func fireplace_of(fire: AABB) -> AABB:
	var c: Vector3 = fire.get_center()
	return AABB(Vector3(c.x - 0.46, fire.position.y - 0.34, c.z - 1.5), Vector3(0.91, 2.95, 3.0))


static func triangles_of(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: int = points.size()
		if arrays[Mesh.ARRAY_INDEX] != null:
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			corners = indices.size()
		total += corners / 3
	return total


## The shell's triangles in meshes: the rest, the fireplace, the ceiling over the room with the fire, then one for every room
## with a window (DayWindowRoom.all(), in that order). Each part holds only the vertices it uses. `fire` is the fire's box in the shell's frame. tools/world/build_inn.gd saves them.
## `forged` are further surfaces as {arrays, lods, material}, their levels of detail split alike; of their wood all that hangs under the boards
## belongs to the ceiling, beams and joists with it.
static func split_shell(mesh: ArrayMesh, fire: AABB, forged: Array[Dictionary] = []) -> Array[ArrayMesh]:
	var place: AABB = fireplace_of(fire)
	var ceiling: Vector2 = Vector2(fire.position.y, fire.position.y) + CEILING_ABOVE_FIRE
	var rooms: Array[DayWindowRoom] = DayWindowRoom.all()
	var meshes: Array[ArrayMesh] = []
	for i: int in range(3 + rooms.size()):
		meshes.append(ArrayMesh.new())
	var surfaces: Array[Dictionary] = []
	for surface: int in range(mesh.get_surface_count()):
		surfaces.append({"arrays": mesh.surface_get_arrays(surface), "lods": {}, "material": mesh.surface_get_material(surface)})
	surfaces.append_array(forged)
	for number: int in range(surfaces.size()):
		var surface: Dictionary = surfaces[number]
		var material: Material = surface["material"]
		var arrays: Array = surface["arrays"]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		else:
			for i: int in range(points.size()):
				indices.append(i)
		var file: String = material.resource_path.get_file().get_basename() if material != null else ""
		var beams: bool = file == BEAM_WOOD and number >= surfaces.size() - forged.size()
		var level_of: Dictionary = surface["lods"]
		var levels: Array[PackedInt32Array] = [indices]
		for edge: float in level_of:
			levels.append(level_of[edge])
		var split: Array[Array] = []
		for level: PackedInt32Array in levels:
			split.append(_split_level(level, points, normals, file, beams, place, ceiling, rooms))
		for part: int in range(meshes.size()):
			var lods: Dictionary = {}
			for i: int in range(1, levels.size()):
				var coarser: PackedInt32Array = split[i][part]
				if not coarser.is_empty():
					lods[level_of.keys()[i - 1]] = coarser
			var finest: PackedInt32Array = split[0][part]
			_add_part(meshes[part], arrays, finest, material, lods)
	return meshes


## The triangles of `indices` by the part they belong to: the shell, the fireplace, the ceiling, then each room.
static func _split_level(indices: PackedInt32Array, points: PackedVector3Array, normals: PackedVector3Array, file: String, beams: bool,
		place: AABB, ceiling: Vector2, rooms: Array[DayWindowRoom]) -> Array[PackedInt32Array]:
	var parts: Array[PackedInt32Array] = []
	for i: int in range(3 + rooms.size()):
		parts.append(PackedInt32Array())
	for i: int in range(0, indices.size(), 3):
		var mid: Vector3 = (points[indices[i]] + points[indices[i + 1]] + points[indices[i + 2]]) / 3.0
		var down: float = (normals[indices[i]].y + normals[indices[i + 1]].y + normals[indices[i + 2]].y) / 3.0
		var part: int = 0
		if file == STONE or (BY_PLACE.has(file) and place.has_point(mid)):
			part = 1
		elif mid.y > ceiling.x and mid.y < ceiling.y and (down < -0.7 or (beams and down < 0.7 and mid.y < BEAMS_BELOW_M)):
			part = 2
		else:
			var out: Vector3 = (normals[indices[i]] + normals[indices[i + 1]] + normals[indices[i + 2]]).normalized()
			for room: int in range(rooms.size()):
				if _faces_room(points[indices[i]], points[indices[i + 1]], points[indices[i + 2]], out, rooms[room]):
					part = 3 + room
					break
		for k: int in range(3):
			parts[part].append(indices[i + k])
	return parts


static func _faces_room(a: Vector3, b: Vector3, c: Vector3, out: Vector3, room: DayWindowRoom) -> bool:
	var near: AABB = room.box.grow(ROOM_REACH_M)
	if minf(a.y, minf(b.y, c.y)) < ROOM_FOOT or not (near.has_point(a) and near.has_point(b) and near.has_point(c)):
		return false
	var mid: Vector3 = (a + b + c) / 3.0
	return room.holds(mid, -ROOM_WITHIN_M) or room.holds(mid + out * ROOM_FACING_M)


## The inn's own things that lie wholly in a room with a window go on its layer. A door among them gets a layer of its
## own: it keeps the corridor's lamps, and `hearth` leaves it out. The hearth leaves the rented room out too (build_inn).
static func _put_in_room(inn: Node3D, hearth: Light3D) -> void:
	if inn == null or not inn.is_inside_tree():
		return
	for room: DayWindowRoom in DayWindowRoom.all():
		var reach: AABB = room.box.grow(ROOM_REACH_M)
		for n: Node in inn.find_children("*", "GeometryInstance3D", true, false):
			var g: GeometryInstance3D = n as GeometryInstance3D
			if g.layers != 1 or g.get_parent() is DayWindow:
				continue
			var box: AABB = inn.global_transform.affine_inverse() * (g.global_transform * g.get_aabb())
			if not reach.encloses(box) or not room.holds(box.get_center(), ROOM_REACH_M):
				continue
			if _on_a_door(g, inn):
				g.layers = RoomFlames.DOOR_LAYER
				hearth.light_cull_mask &= ~RoomFlames.DOOR_LAYER
			else:
				g.layers = room.layer


static func _on_a_door(node: Node, inn: Node3D) -> bool:
	var at: Node = node
	while at != null and at != inn:
		if at is Door:
			return true
		at = at.get_parent()
	return false


static func _add_part(mesh: ArrayMesh, arrays: Array, indices: PackedInt32Array, material: Material, lods: Dictionary = {}) -> void:
	if indices.is_empty():
		return
	var used: PackedInt32Array = PackedInt32Array()      # old vertex numbers, in the order first met
	var renumber: Dictionary[int, int] = {}
	var packed: PackedInt32Array = PackedInt32Array()
	for i: int in indices:
		if not renumber.has(i):
			renumber[i] = used.size()
			used.append(i)
		packed.append(renumber[i])
	var levels: Dictionary = {}
	for edge: float in lods:
		var from: PackedInt32Array = lods[edge]
		var level: PackedInt32Array = PackedInt32Array()
		for i: int in from:
			if not renumber.has(i):
				renumber[i] = used.size()
				used.append(i)
			level.append(renumber[i])
		levels[edge] = level
	var part: Array = []
	part.resize(Mesh.ARRAY_MAX)
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var from3: PackedVector3Array = arrays[slot]
		var to3: PackedVector3Array = PackedVector3Array()
		for i: int in used:
			to3.append(from3[i])
		part[slot] = to3
	for slot: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arrays[slot] != null:
			var from2: PackedVector2Array = arrays[slot]
			var to2: PackedVector2Array = PackedVector2Array()
			for i: int in used:
				to2.append(from2[i])
			part[slot] = to2
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var from4: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var to4: PackedFloat32Array = PackedFloat32Array()
		for i: int in used:
			to4.append_array(from4.slice(i * 4, i * 4 + 4))
		part[Mesh.ARRAY_TANGENT] = to4
	if arrays[Mesh.ARRAY_COLOR] != null:
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var kept: PackedColorArray = PackedColorArray()
		for i: int in used:
			kept.append(colours[i])
		part[Mesh.ARRAY_COLOR] = kept
	part[Mesh.ARRAY_INDEX] = packed
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], levels)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Deterministic 0..1 hash of (card index, channel): no global random stream is touched by a look-only node.
static func _hash01(i: int, channel: int) -> float:
	var h: int = ((i + 1) * 73856093) ^ ((channel + 1) * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float(absi(h) % 10000) / 10000.0


## A soft additive glow over the flames: the light the fire throws on its own smoke and on the hearth back.
func _add_glow(root: Node3D, at: Vector3, length: float, strength: float) -> void:
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(1.0, 0.62, 0.22, 1.0))
	grad.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	if strength < tuning.hearth_glow_alpha:      # over stones the rim of a plain ramp shows: this one runs out slowly
		grad.add_point(0.3, Color(1.0, 0.52, 0.17, 0.52))
		grad.add_point(0.6, Color(1.0, 0.41, 0.11, 0.14))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = Color(1.0, 1.0, 1.0, strength)
	mat.vertex_color_use_as_albedo = false
	mat.no_depth_test = false
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(length * 1.1, length * 0.9)
	quad.material = mat
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.name = "FlameGlow"
	glow.mesh = quad
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position = at
	root.add_child(glow)


## A little dark smoke that climbs from the flame tips into the chimney and thins out.
func _add_smoke(root: Node3D, at: Vector3, length: float) -> void:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = "Smoke"
	p.amount = tuning.hearth_smoke
	p.lifetime = tuning.hearth_smoke_life_s
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 4, 2))
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.08, 0.02, length * 0.2)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0.0, 0.05, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.25
	pm.scale_min = 0.6
	pm.scale_max = 1.1
	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.5))
	scale_curve.add_point(Vector2(1.0, 1.8))
	var scale_tex: CurveTexture = CurveTexture.new()
	scale_tex.curve = scale_curve
	pm.scale_curve = scale_tex
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(0.16, 0.13, 0.11, 0.0))
	ramp.add_point(0.2, Color(0.16, 0.13, 0.11, tuning.hearth_smoke_alpha))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.1, 0.09, 0.08, 0.0))
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	var soft: Gradient = Gradient.new()
	soft.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var soft_tex: GradientTexture2D = GradientTexture2D.new()
	soft_tex.gradient = soft
	soft_tex.fill = GradientTexture2D.FILL_RADIAL
	soft_tex.fill_from = Vector2(0.5, 0.5)
	soft_tex.fill_to = Vector2(1.0, 0.5)
	soft_tex.width = 64
	soft_tex.height = 64
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = soft_tex
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = at
	root.add_child(p)


func _add_bed(root: Node3D, base: Vector3, length: float) -> void:
	var coal_mat: ShaderMaterial = ShaderMaterial.new()
	coal_mat.shader = _ember_shader
	coal_mat.set_shader_parameter(&"half_extent", Vector2(0.21, length * 0.4))
	var bed: MeshInstance3D = MeshInstance3D.new()
	bed.name = "Coals"
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.42, 0.07, length * 0.8)
	box.subdivide_width = 14
	box.subdivide_height = 1
	box.subdivide_depth = 28
	bed.mesh = box
	bed.material_override = coal_mat
	bed.position = base + Vector3(0.0, 0.07, 0.0)
	bed.layers = RoomFlames.FIREPLACE_LAYER      # at night the hearth lamp would light the tray it sits in far too hard
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bed)
	bed.set_instance_shader_parameter(&"ember_phase", fposmod(float(absi(String(root.get_path()).hash()) % 1000) / 1000.0, 1.0))
	var log_mat: StandardMaterial3D = StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.06, 0.04, 0.03, 1.0)
	log_mat.roughness = 1.0
	for i: int in 2:
		var log_mesh: MeshInstance3D = MeshInstance3D.new()
		log_mesh.name = "Log%d" % i
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.065
		cyl.bottom_radius = 0.075
		cyl.height = length * 0.72
		cyl.radial_segments = 8
		cyl.rings = 1
		log_mesh.mesh = cyl
		log_mesh.material_override = log_mat
		log_mesh.layers = RoomFlames.FIREPLACE_LAYER
		log_mesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		log_mesh.position = base + Vector3(-0.09 + 0.18 * float(i), 0.16 + 0.07 * float(i), 0.0)
		root.add_child(log_mesh)


func _add_embers(root: Node3D, at: Vector3, length: float) -> void:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = "Embers"
	p.amount = tuning.hearth_embers
	p.lifetime = tuning.hearth_ember_life_s
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.12, 0.02, length * 0.3)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(0.0, 0.12, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 0.55, 0.15, 1.0))
	ramp.set_color(1, Color(0.6, 0.1, 0.02, 0.0))
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.016, 0.016)
	var spark: GradientTexture2D = GradientTexture2D.new()      # round and soft: without it a spark near the eye is a square
	spark.width = 32
	spark.height = 32
	spark.fill = GradientTexture2D.FILL_RADIAL
	spark.fill_from = Vector2(0.5, 0.5)
	spark.fill_to = Vector2(0.5, 0.0)
	spark.gradient = Gradient.new()
	spark.gradient.set_color(0, Color.WHITE)
	spark.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = spark
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.0, 1.2, 0.5, 1.0)
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = at
	root.add_child(p)


func _process(delta: float) -> void:
	_time_s += delta
	if _fires.is_empty():
		return
	# A re-instanced inn frees its old hearth light: drop that entry so the list does not grow.
	for i: int in range(_fires.size() - 1, -1, -1):
		if not is_instance_valid(_fires[i].light):
			_fires.remove_at(i)
	for f: Fire in _fires:
		# a fire whose lamp is hidden or far from the eye rests: it hands over a still flame once and is left alone
		if not f.light.is_visible_in_tree() or f.light.light_energy <= _rule_energy or FlameMotion.unseen(f.light, _far_m):
			if not f.resting:
				_rest(f)
			continue
		f.resting = false
		var s: FlameMotion.Sample = FlameMotion.sample(_time_s, f.phase, FlameMotion.Kind.HEARTH, f.sample)
		_move_cards(f, s)
		if is_instance_valid(f.heart):
			f.heart.light_energy = f.light.light_energy * tuning.hearth_heart_share     # it flickers with the lamp in the room
		var factor: float = 1.0 + clampf(s.energy - 1.0, -tuning.hearth_flicker_amount, tuning.hearth_flicker_amount)
		if f.light.has_meta(RoomFlames.OWNED):
			# a room's main flame has one writer, RoomFlames (MOOD-3): hand it the fire's flicker
			f.light.set_meta(RoomFlames.FLICKER, factor)
			f.light.set_meta(RoomFlames.SAMPLE, s)
			continue
		if not is_equal_approx(f.light.light_energy, f.written):
			f.base = f.light.light_energy      # NightLights or the weather moved it: that is the new base
		f.light.light_energy = f.base * factor
		f.written = f.light.light_energy


func _rest(f: Fire) -> void:
	f.resting = true
	FlameMotion.rest(f.sample)
	if f.light.has_meta(RoomFlames.OWNED):
		f.light.set_meta(RoomFlames.FLICKER, 1.0)
		f.light.set_meta(RoomFlames.SAMPLE, f.sample)
	elif is_equal_approx(f.light.light_energy, f.written):
		f.light.light_energy = f.base
		f.written = f.base


## Every card leans with the fire's draught and a little on its own.
func _move_cards(f: Fire, s: FlameMotion.Sample) -> void:
	for i: int in range(f.cards.size()):
		var card: MeshInstance3D = f.cards[i]
		if not is_instance_valid(card):
			continue
		var own: FlameMotion.Sample = FlameMotion.sample(_time_s, f.phase + 7.3 * float(i + 1), FlameMotion.Kind.HEARTH, f.card_samples[i])
		card.set_instance_shader_parameter(&"flame_lean", s.lean + own.lean * 0.6)
		card.set_instance_shader_parameter(&"flame_stretch", (s.height + own.height) * 0.5)
