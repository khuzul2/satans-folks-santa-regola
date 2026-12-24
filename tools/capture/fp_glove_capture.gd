extends "res://tools/capture/fp_tones.gd"
## P3-45: the colour of the player's gloves and fingertips beside a villager and a brigand, in the REAL game through the player's own camera.
## `python tools/gd.py capture fp_glove_capture --out <dir> --fixed-fps=60 [--conds=sun,shade,lantern,...] [--shots=sword,club] [--maps=before:<png>,after:<png>] [--labels=<png>] [--blood]`   (--blood: a wound on the back of the right hand)
## Every shot is taken once per map in the same frozen staging (only the albedo of the arms changes), without --maps once as the game is.
## --labels: the region map of the forge (FP_ARMS_LABELS_OUT, see forge_fp_arms_artist.py); then every shot has an `_id` twin for
## tools/forge/fp_glove_measure.py: glove blue, own bare skin red, sleeve green; the people's faces magenta, their hands yellow, their leather cyan.

const FLAT_MAP: String = """shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
uniform sampler2D labels : filter_nearest;
void vertex() {
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}
void fragment() {
	ALBEDO = step(vec3(0.5), texture(labels, UV).rgb) * 0.3;
}
"""
const FLAT_PEOPLE: String = """shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D mask : filter_nearest_mipmap;
varying flat float part;
void vertex() {
	part = floor(UV2.x * 16.0);
}
void fragment() {
	vec4 m = texture(mask, UV);
	float skin = step(0.5, m.g);
	float hand = float(part == 5.0 || part == 8.0);
	float face = float(part == 1.0);
	float hide = step(0.55, m.b) * (1.0 - skin);
	ALBEDO = (vec3(1.0, 1.0, 0.0) * hand * skin + vec3(1.0, 0.0, 1.0) * face * skin + vec3(0.0, 1.0, 1.0) * hide) * 0.3;
}
"""
## condition -> hour, lantern lit, feet x, z, the point looked at x, z, pitch
const SPOTS: Dictionary[String, Array] = {
	"sun": [12.0, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"road": [12.0, false, Vector2(0.0, 330.0), Vector2(0.0, 300.0), -0.05],
	"shade": [12.0, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],      # the nearest spot in a shadow, see _shaded()
	"daylamp": [12.0, true, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"morning": [7.0, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"evening": [17.4, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"dusk": [18.4, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"lantern": [23.0, true, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
	"night": [23.0, false, Vector2(0.0, 14.0), Vector2(0.0, 0.0), -0.10],
}
## model, metres to the right of the view, metres ahead, variant
const PEOPLE: Array[Array] = [[&"en_villager", -0.42, 1.45, 0], [&"en_brigand", 0.52, 1.55, 0]]

var _maps: Dictionary[String, String] = {}
var _labels: String = ""
var _blood: bool = false
var _near: Array[CombatActor] = []
var _shade_way: Vector2 = Vector2(0.0, -1.0)


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--maps="):
			for pair: String in a.substr(7).split(",", false):
				_maps[pair.get_slice(":", 0)] = pair.substr(pair.find(":") + 1)
		elif a.begins_with("--labels="):
			_labels = a.substr(9)
		elif a == "--blood":
			_blood = true
	_conds = PackedStringArray(["sun", "shade", "lantern"])
	_shots = PackedStringArray(["sword", "club"])
	super()


func _place(cond: String) -> void:
	for a: CombatActor in _near:
		a.free()
	_near.clear()
	var alone: bool = cond.ends_with("_alone")
	var row: Array = SPOTS[cond.trim_suffix("_alone")]
	var hour: float = row[0]
	var at: Vector2 = row[2]
	var to: Vector2 = row[3]
	var pitch: float = row[4]
	Clock.set_hour(hour)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	_env.force_state(Enums.Weather.CLEAR, 0)
	_weather.force_weather(Enums.Weather.CLEAR)
	_p.global_position = Vector3(at.x, _main.ground_y(at.x, at.y) + 0.1, at.y)
	_p.velocity = Vector3.ZERO
	for i: int in range(600):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame
	if cond.begins_with("shade"):
		at = _shaded(at)
		_p.global_position = Vector3(at.x, _main.ground_y(at.x, at.y) + 0.1, at.y)
	var way: Vector2 = (to - at).normalized()
	if cond.begins_with("shade"):
		way = _shade_way
	_p.set_look(atan2(-way.x, -way.y), pitch)
	_p.camera.make_current()
	await _settle(40)
	_env.snap()
	_weather.snap()
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(at, true)
	if not alone:
		await _people(at, way)
	await _settle(30)


## The nearest place round `from` where a building stands between the eyes and the key light, with room for the people in front.
func _shaded(from: Vector2) -> Vector2:
	var sun: DirectionalLight3D = null
	for node: Node in _main.find_children("*", "DirectionalLight3D", true, false):
		var d: DirectionalLight3D = node as DirectionalLight3D
		if d.is_visible_in_tree() and (sun == null or d.light_energy > sun.light_energy):
			sun = d
	var up: Vector3 = sun.global_basis.z
	for ring: int in range(2, 40):
		for k: int in range(24):
			var spot: Vector2 = from + Vector2.from_angle(TAU * float(k) / 24.0) * float(ring)
			var eye: Vector3 = Vector3(spot.x, _main.ground_y(spot.x, spot.y) + 1.6, spot.y)
			var clear: Vector2 = Vector2.ZERO
			for w: int in range(8):
				var way: Vector2 = Vector2.from_angle(TAU * float(w) / 8.0)
				var room: bool = true
				for side: float in [-0.8, 0.0, 0.8]:
					var off: Vector2 = Vector2(-way.y, way.x) * side
					var end: Vector2 = way * 2.6 + off
					room = room and not _hit(eye + Vector3(off.x, -0.9, off.y), eye + Vector3(end.x, -0.9, end.y)) and not _hit(eye + Vector3(off.x, 0.0, off.y), eye + Vector3(end.x, 0.0, end.y))
				if room and _hit(eye + Vector3(way.x, -0.4, way.y) * 1.5, eye + Vector3(way.x, 0.0, way.y) * 1.5 + up * 30.0):
					clear = way
					break
			if clear != Vector2.ZERO and _hit(eye, eye + up * 30.0) and _hit(eye + Vector3(0.0, -0.5, 0.0), eye + up * 30.0):
				_shade_way = clear
				print("[CAPTURE] shade at %s looking %s" % [str(spot), str(clear)])
				return spot
	push_error("fp_glove_capture: no shadow found")
	return from


func _hit(a: Vector3, b: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = [_p.get_rid()]
	return not _p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _people(at: Vector2, way: Vector2) -> void:
	for row: Array in PEOPLE:
		var id: StringName = row[0]
		var side: float = row[1]
		var ahead: float = row[2]
		var spot: Vector2 = at + way * ahead + Vector2(-way.y, way.x) * side
		var a: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		a.variant = row[3]
		a.position = Vector3(spot.x, _main.ground_y(spot.x, spot.y) + 0.05, spot.y)
		_main.add_child(a)                # not under the world, which the id picture hides
		var d: Vector2 = at - spot
		a.rotation.y = atan2(-d.x, -d.y)
		_near.append(a)
	for i: int in range(40):
		await get_tree().process_frame
	for a: CombatActor in _near:
		a.process_mode = Node.PROCESS_MODE_DISABLED
		if is_instance_valid(a.torch_grip):          # his torch would light the player's hand
			a.torch_grip.mount.visible = false


func _take(cond: String, shot: String) -> void:
	var lit: bool = SPOTS[cond.trim_suffix("_alone")][1]
	_p.off_hand.select(OffHand.Kind.LANTERN)
	_p.set_lantern_lit(lit)
	_p.combat.equip_slot(NAMES.find(shot))
	await _settle(75)
	var arms: MeshInstance3D = _arms()
	var mat: ShaderMaterial = arms.get_active_material(FpArms.SURFACE) as ShaderMaterial
	if _blood:
		var rig: FpArms = _rig()
		var hand: Vector3 = rig.skeleton.global_transform * rig.sides[&"r"].hand_tf.origin
		BloodFx.stain_at(arms, hand + _p.camera.global_basis.y * 0.03 - _p.camera.global_basis.z * 0.05, 0.6)
		for i: int in range(30):
			await get_tree().process_frame
	var label: String = "%s_%s" % [cond, shot]
	if _maps.is_empty():
		await _still()
		await _save(label)
	var own: Variant = mat.get_shader_parameter(&"albedo_tex")          # FpArms sets it only when the hour changes
	for map: String in _maps:
		if _maps[map] != "own":
			mat.set_shader_parameter(&"albedo_tex", _texture(_maps[map]))
		else:
			mat.set_shader_parameter(&"albedo_tex", own)
		await _still()
		await _save("%s_%s" % [label, map])
	mat.set_shader_parameter(&"albedo_tex", own)
	if not _labels.is_empty():
		await _id(label + "_id", arms)


func _still() -> void:
	for i: int in range(6):
		await get_tree().process_frame


func _texture(path: String) -> Texture2D:
	var img: Image = Image.load_from_file(path)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _arms() -> MeshInstance3D:
	return _rig().mesh


func _rig() -> FpArms:
	for node: Node in _p.find_children("*", "Node3D", true, false):
		if node is FpArms:
			return node as FpArms
	return null


func _id(label: String, arms: MeshInstance3D) -> void:
	var black: ShaderMaterial = ShaderMaterial.new()
	black.shader = _flat
	black.set_shader_parameter(&"paint", Vector3.ZERO)
	var hands: ShaderMaterial = ShaderMaterial.new()
	hands.shader = Shader.new()
	hands.shader.code = FLAT_MAP
	hands.set_shader_parameter(&"labels", _texture(_labels))
	var kept: Dictionary[MeshInstance3D, Material] = {}
	var all: Array[Node] = _p.find_children("*", "MeshInstance3D", true, false)
	for a: CombatActor in _near:
		all.append_array(a.find_children("*", "MeshInstance3D", true, false))
	var people: Shader = Shader.new()
	people.code = FLAT_PEOPLE
	for node: Node in all:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		kept[mi] = mi.material_override
		mi.material_override = hands if mi == arms else black
		var body: ShaderMaterial = mi.get_active_material(0) as ShaderMaterial if mi.mesh.get_surface_count() > 0 else null
		if _p.is_ancestor_of(mi) or body == null:
			continue
		mi.material_override = null
		body = mi.get_active_material(0) as ShaderMaterial
		var mask: Variant = body.get_shader_parameter(&"mask_tex") if body != null else null
		mi.material_override = black
		if mask is Texture2D:
			var paint: ShaderMaterial = ShaderMaterial.new()
			paint.shader = people
			paint.set_shader_parameter(&"mask", mask)
			mi.material_override = paint
	var strength: float = _env.mood.strength
	_env.mood.strength = 0.0
	_main.world.visible = false
	var film: Array[Node] = get_tree().get_nodes_in_group(&"film_pass")
	for f: Node in film:
		f.set(&"visible", false)
	await _still()
	await _save(label)
	for f: Node in film:
		f.set(&"visible", true)
	_main.world.visible = true
	_env.mood.strength = strength
	for mi: MeshInstance3D in kept:
		mi.material_override = kept[mi]
	await _still()
