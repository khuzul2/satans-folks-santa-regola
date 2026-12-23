extends "res://tools/capture/mood_capture.gd"
## The pictures of the people (VIS-29): the mood pictures' cameras and conditions, people only (tools/capture/people_cams.json).
## Run: python tools/gd.py capture people_capture --out <dir> --size=1920x1080 [--only=close_hood] [--measure]
## --measure adds, for tools that count materials: <shot>_pre (the grade and the film off), <shot>_id (red = skin, green =
## leather and brass, blue = cloth and hair, from the class mask) and <shot>_none (the same view without the people).
## --plain takes the switches off every body first: the same views as they looked before VIS-29.

const PEOPLE_CAMS: String = "res://tools/capture/people_cams.json"
const ID_SHADER: String = "
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D mask : filter_nearest_mipmap, repeat_enable;
void fragment() {
	vec4 m = texture(mask, UV);
	float skin = step(0.5, m.g);
	float hide = step(0.25, m.b) * (1.0 - skin);
	ALBEDO = vec3(skin, hide, step(0.1, m.r) * (1.0 - skin) * (1.0 - hide));
}
"

var _measure: bool = false
var _plain: bool = false


func _ready() -> void:
	_cams = PEOPLE_CAMS
	_measure = OS.get_cmdline_user_args().has("--measure")
	_plain = OS.get_cmdline_user_args().has("--plain")
	super()


func _views() -> void:
	for pair: Variant in JsonUtil.get_array(_data, "shots"):
		var row: Array = pair
		var view: String = row[0]
		var cond: String = row[1]
		var label: String = "%s__%s" % [view, cond]
		if not _wanted(label):
			continue
		var spot: Dictionary = _entry("views", view)
		await _place(spot, _entry("conditions", cond))
		var people: Array[CombatActor] = await _people(spot)
		if JsonUtil.get_bool(spot, "wounded", false):
			await _wound(people)
		if _plain:
			_switch_off(people)
			await _frames(4)
		await _save(label)
		if _measure:
			await _measures(label, people)
		for a: CombatActor in people:
			a.free()


## The bodies' materials are shared resources: switched off once, they stay off for the run.
func _switch_off(people: Array[CombatActor]) -> void:
	for a: CombatActor in people:
		for node: Node in a.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			var mat: ShaderMaterial = null
			if mi.mesh != null:
				mat = mi.get_active_material(0) as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter(&"day_cloth", 0.0)
				mat.set_shader_parameter(&"day_warmth", 0.0)


func _measures(label: String, people: Array[CombatActor]) -> void:
	var env: Environment = _env.environment
	var film: Array[Node] = get_tree().get_nodes_in_group(FILM_GROUP)
	env.adjustment_enabled = false
	for n: Node in film:
		(n as CanvasLayer).visible = false
	await _frames(4)
	await _save(label + "_pre")
	var shader: Shader = Shader.new()
	shader.code = ID_SHADER
	var swapped: Array[MeshInstance3D] = []
	for a: CombatActor in people:
		for node: Node in a.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh == null:
				continue
			var mat: ShaderMaterial = mi.get_active_material(0) as ShaderMaterial
			if mat == null:
				continue
			var found: Variant = mat.get_shader_parameter(&"albedo_tex")
			if not found is Texture2D:
				continue
			var albedo: Texture2D = found
			var path: String = albedo.resource_path.replace("_albedo.png", "_mask.png")
			if not ResourceLoader.exists(path):
				continue
			var id_mat: ShaderMaterial = ShaderMaterial.new()
			id_mat.shader = shader
			id_mat.set_shader_parameter(&"mask", load(path) as Texture2D)
			mi.material_override = id_mat
			swapped.append(mi)
	await _frames(4)
	await _save(label + "_id")
	for mi: MeshInstance3D in swapped:
		mi.material_override = null
	env.adjustment_enabled = true
	for n: Node in film:
		(n as CanvasLayer).visible = true
	for a: CombatActor in people:
		a.visible = false
	await _frames(4)
	await _save(label + "_none")
