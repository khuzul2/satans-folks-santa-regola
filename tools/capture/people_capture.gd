extends "res://tools/capture/mood_capture.gd"
## The pictures of the people (VIS-29): the mood pictures' cameras and conditions, people only (tools/capture/people_cams.json).
## Run: python tools/gd.py capture people_capture --out <dir> --size=1920x1080 [--only=close_hood] [--measure]
## --measure adds, for tools that count materials: <shot>_pre (the grade and the film off), <shot>_id (red = skin, green =
## belts, bags and brass, blue = cloth and hair, from the class mask; magenta = shoes, the feet that are none of these) and <shot>_none (the same view without the people).
## --gpu=<file> instead times the view "crowd" (twelve people) with master_skin and with the shader in <file> (main's
## master_skin, for the cost of VIS-29), turn and turn about, at 2560x1440 by day. --gpu=self times the build as it is,
## four of the twelve with four wounds each: run it in two trees to compare them.
## --plain takes the switches off every body first: the same views as they looked before VIS-29.
## A view may turn its people round ("back": true, then "yaw" degrees to the side) and name the clip of a walking view
## ("clip", default "walk"); turned people move on the way they face.

const PEOPLE_CAMS: String = "res://tools/capture/people_cams.json"
const ID_SHADER: String = "
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D mask : filter_nearest_mipmap, repeat_enable;
varying flat float foot;
void vertex() {
	int part = int(UV2.x * 16.0);
	foot = float(part == 10 || part == 12);
}
void fragment() {
	vec4 m = texture(mask, UV);
	float skin = step(0.5, m.g);
	float hide = step(0.25, m.b) * (1.0 - skin);
	float cloth = step(0.1, m.r) * (1.0 - skin) * (1.0 - hide);
	float shoe = foot * (1.0 - skin) * (1.0 - hide) * (1.0 - cloth);
	ALBEDO = vec3(max(skin, shoe), hide, max(cloth, shoe));
}
"

var _measure: bool = false
var _plain: bool = false
var _base: String = ""


func _ready() -> void:
	_cams = PEOPLE_CAMS
	_measure = OS.get_cmdline_user_args().has("--measure")
	_plain = OS.get_cmdline_user_args().has("--plain")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--gpu="):
			_base = a.substr(6)
	super()


func _views() -> void:
	if not _base.is_empty():
		await _cost()
		return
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
		for i: Variant in JsonUtil.get_array(spot, "arms_down"):
			_arms_down(people[JsonUtil.to_int(i)])
		if JsonUtil.get_bool(spot, "back", false):
			_turn_round(people, JsonUtil.get_float(spot, "yaw", 0.0))
			await _frames(8)                       # the turn is interpolated: a still view saved at once shows them half round
		if JsonUtil.get_bool(spot, "wounded", false):
			await _wound(people)
		if JsonUtil.get_bool(spot, "dried", false):
			_dry(people)
		if JsonUtil.get_bool(spot, "walk", false):
			await _walk(label, people, StringName(JsonUtil.get_string(spot, "clip", "walk")), JsonUtil.get_bool(spot, "back", false))
			for a: CombatActor in people:
				a.free()
			continue
		if JsonUtil.get_bool(spot, "fifth", false):
			await _fifth(label, people)
			for a: CombatActor in people:
				a.free()
			continue
		if JsonUtil.get_bool(spot, "fists", false):
			await _fists(label, people)
			for a: CombatActor in people:
				a.free()
			continue
		if JsonUtil.get_bool(spot, "ragdoll", false):
			await _fall(label, people)
			for a: CombatActor in people:
				a.free()
			continue
		if _plain:
			_switch_off(people)
			await _frames(4)
		await _save(label)
		if _measure:
			await _measures(label, people)
		for a: CombatActor in people:
			a.free()


func _cost() -> void:
	var spot: Dictionary = _entry("views", "crowd")
	await _place(spot, _entry("conditions", "day_clear"))
	var people: Array[CombatActor] = await _people(spot)
	if _base == "self":
		BloodFx.ensure(_main.world)
		for i: int in range(0, people.size(), 3):
			var a: CombatActor = people[i]
			for spot_at: Vector2 in [Vector2(0.0, 1.38), Vector2(0.11, 1.22), Vector2(-0.11, 1.08), Vector2(0.06, 0.9)]:
				BloodFx.stain_at(a, _front_of(a, a.global_position + Vector3(spot_at.x, spot_at.y, 0.0)), 0.6)
		await _frames(30)
	var mats: Array[ShaderMaterial] = []
	for a: CombatActor in people:
		for node: Node in a.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh == null:
				continue
			var mat: ShaderMaterial = mi.get_active_material(0) as ShaderMaterial
			if mat != null and not mats.has(mat):
				mats.append(mat)
	var now: Shader = load(SkinMaterial.SHADER_PATH) as Shader
	var base: Shader = Shader.new()
	base.code = now.code if _base == "self" else FileAccess.get_file_as_string(_base)
	var rid: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var samples: Array[Array] = [[], []]
	for round_i: int in range(GPU_ROUNDS * 2):
		for side: int in range(2):
			for mat: ShaderMaterial in mats if _base != "self" else []:
				mat.shader = now if side == 0 else base
			await _frames(20)
			for i: int in range(GPU_FRAMES):
				await RenderingServer.frame_post_draw
				samples[side].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for side: int in range(2):
		samples[side].sort()
		var n: int = samples[side].size()
		print("[GPU] %s people=%d median_ms=%.3f p25=%.3f size=%s" % [("vis29" if side == 0 else "main") if _base != "self" else "half%d" % side, people.size(),
				samples[side][n / 2], samples[side][n / 4], str(get_viewport().get_texture().get_size())])


## The Revived stand with their arms held out; for the side by side with the living, theirs hang as well (pose only, on a
## body that no longer processes).
func _arms_down(a: CombatActor) -> void:
	var skeletons: Array[Node] = a.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var sk: Skeleton3D = skeletons[0] as Skeleton3D
	for side: String in ["l", "r"]:
		for pair: Array in [["upperarm_", "lowerarm_"], ["lowerarm_", "hand_"]]:
			var bone: int = sk.find_bone(str(pair[0]) + side)
			var next: int = sk.find_bone(str(pair[1]) + side)
			if bone < 0 or next < 0:
				continue
			var pose: Transform3D = sk.get_bone_global_pose(bone)
			var now: Vector3 = (sk.get_bone_global_pose(next).origin - pose.origin).normalized()
			var down: Vector3 = Vector3(signf(pose.origin.x) * 0.12, -1.0, 0.0).normalized()
			pose.basis = Basis(Quaternion(now, down)) * pose.basis
			sk.set_bone_global_pose(bone, pose)


## The stains as they look once dried.
func _dry(people: Array[CombatActor]) -> void:
	for a: CombatActor in people:
		for node: Node in a.find_children("*", "MeshInstance3D", true, false):
			(node as MeshInstance3D).set_instance_shader_parameter(&"blood_dry", 1.0)


## Seen from behind: they were placed facing the camera.
func _turn_round(people: Array[CombatActor], yaw_deg: float) -> void:
	for a: CombatActor in people:
		a.rotation.y += PI + deg_to_rad(yaw_deg)
		a.reset_physics_interpolation()


## Three frames of a body moving toward the camera (turned round: the way it faces), a step apart. The actor stays unprocessed: its animation tree is
## advanced by hand.
func _walk(label: String, people: Array[CombatActor], clip: StringName, turned: bool) -> void:
	for a: CombatActor in people:                  # the update that binds the wounds, at the pose they were set in
		for node: Node in a.find_children("*", "AnimationTree", true, false):
			(node as AnimationTree).advance(0.0)
	await _frames(4)
	for a: CombatActor in people:
		a.play(clip)
	for k: int in range(3):
		for a: CombatActor in people:
			var to_camera: Vector3 = a.global_position.direction_to(Vector3(_cam.global_position.x, a.global_position.y, _cam.global_position.z))
			a.global_position += (-a.global_basis.z if turned else to_camera) * 0.2
			for node: Node in a.find_children("*", "AnimationTree", true, false):
				for i: int in range(8):
					a.animator.tick(0.05)
					(node as AnimationTree).advance(0.05)
		await _frames(6)
		await _save("%s_s%d" % [label, k + 1])


## Four wounds, a second apart, then a fifth: it takes the oldest slot and the other three keep place and shape.
func _fifth(label: String, people: Array[CombatActor]) -> void:
	var fx: BloodFx = BloodFx.ensure(_main.world)
	var a: CombatActor = people[0]
	var spots: Array[Vector2] = [Vector2(0.0, 1.38), Vector2(0.13, 1.22), Vector2(-0.13, 1.08), Vector2(0.08, 0.86),
			Vector2(-0.11, 1.34)]
	for i: int in range(spots.size()):
		if i == 4:
			await _frames(20)
			await _save(label + "_four")
		var at: Vector3 = a.global_position + Vector3(0.0, spots[i].y, 0.0) + a.global_basis.x * spots[i].x
		BloodFx.stain_at(a, _front_of(a, at), 0.5)
		fx.simulate(1.0)
	await _frames(20)
	await _save(label + "_five")


## A wounded body as a ragdoll: falling and lying.
func _fall(label: String, people: Array[CombatActor]) -> void:
	await _wound(people)
	var a: CombatActor = people[0]
	for node: Node in a.find_children("*", "AnimationTree", true, false):
		(node as AnimationTree).advance(0.0)        # the update that binds the wounds
	await _frames(4)
	await _save(label + "_stand")
	a.process_mode = Node.PROCESS_MODE_INHERIT
	a.animator.stop()
	a.set_physics_process(false)
	a.set_process(false)
	var rag: ActorRagdoll = ActorRagdoll.new()
	rag.start(a.skeleton, RagdollBlow.make(null, RagdollTuning.NONE, Enums.BodyPart.TORSO, a.global_position - a.forward(), a.global_position, a.forward()), [], 0.0, a.animator.stop)
	await get_tree().create_timer(0.35).timeout
	await _save(label + "_falling")
	await get_tree().create_timer(2.0).timeout
	await _save(label + "_lying")


## Each hand with what it holds, from the front and from its own side.
func _fists(label: String, people: Array[CombatActor]) -> void:
	var a: CombatActor = people[0]
	var front: Vector3 = (_cam.global_position - a.global_position) * Vector3(1.0, 0.0, 1.0)
	front = front.normalized()
	var side: Vector3 = front.cross(Vector3.UP)
	_cam.fov = 32.0
	for hand: String in ["r", "l"]:
		var bone: int = a.skeleton.find_bone("hand_" + hand)
		var at: Vector3 = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(bone).origin
		var out: Vector3 = side if (at - a.global_position).dot(side) > 0.0 else -side
		for pair: Array in [["front", front], ["side", out]]:
			var from: Vector3 = pair[1]
			_cam.look_at_from_position(at + from * 0.7 + Vector3(0.0, 0.12, 0.0), at, Vector3.UP)
			await _frames(6)
			await _save("%s_%s_%s" % [label, hand, pair[0]])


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
	_env.process_mode = Node.PROCESS_MODE_DISABLED     # it would set the grade again every frame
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
			if not albedo.resource_path.get_basename().ends_with("_albedo"):
				continue
			var path: String = MakeWorldMaterial.stored_path(albedo.resource_path.get_basename().trim_suffix("_albedo") + "_mask.png")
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
	_env.process_mode = Node.PROCESS_MODE_INHERIT
	for n: Node in film:
		(n as CanvasLayer).visible = true
	for a: CombatActor in people:
		a.visible = false
	await _frames(4)
	await _save(label + "_none")
