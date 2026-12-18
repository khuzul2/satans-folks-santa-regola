extends CaptureRunner
## Look-development room. Args: --scene=res://x.tscn (subject at the origin instead of spheres),
## --hours=7,12,19,23 (one shot per hour; default one shot at --hour), --cam=x,y,z --look=x,y,z [--fov=] (explicit camera with --scene).

var _hours: Array[float] = []


func _build_scene() -> void:
	var hours_text: String = arg("hours", "")
	if hours_text != "":
		for part: String in hours_text.split(",", false):
			_hours.append(part.strip_edges().to_float())
	if _hours.is_empty():
		_hours.append(hour)
	CaptureDemo.ground(world_root, 150.0)
	var wall: BoxMesh = BoxMesh.new()
	wall.size = Vector3(12.0, 4.0, 0.3)
	CaptureDemo.mesh(world_root, wall, CaptureDemo.mat("#8C857A", 0.9), Vector3(0.0, 2.0, -2.6), "Wall")
	var scene_path: String = arg("scene", "")
	if scene_path != "":
		var subject: Node3D = instance_subject(scene_path)
		if subject == null:
			return
		var box: AABB = subject_aabb(subject)
		frame_box(box, Vector3(0.45, 0.25, 1.0), 1.25)
		var cam_text: String = arg("cam", "")
		if cam_text != "":
			# --cam=x,y,z --look=x,y,z [--fov=deg]: explicit camera instead of the framed one
			var look_text: String = arg("look", "0,1,0")
			point_camera(_vec3(cam_text), _vec3(look_text), arg("fov", "55").to_float())
			camera.near = 0.05
	else:
		_add_spheres()
		point_camera(Vector3(0.0, 1.5, 6.5), Vector3(0.0, 0.8, 0.0), 55.0)
	var lantern: OmniLight3D = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = Color.html("#D98A3A")
	lantern.light_energy = 4.0
	lantern.omni_range = 9.0
	lantern.shadow_enabled = true
	lantern.position = Vector3(0.7, 1.9, 1.6)
	world_root.add_child(lantern)
	var glass: SphereMesh = SphereMesh.new()
	glass.radius = 0.09
	glass.height = 0.18
	var glow: StandardMaterial3D = CaptureDemo.mat("#D98A3A", 0.4)
	glow.emission_enabled = true
	glow.emission = Color.html("#D98A3A")
	glow.emission_energy_multiplier = 4.0
	CaptureDemo.mesh(world_root, glass, glow, lantern.position, "LanternBody")


static func _vec3(text: String) -> Vector3:
	var parts: PackedStringArray = text.split(",")
	if parts.size() != 3:
		return Vector3.ZERO
	return Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())


func _add_spheres() -> void:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	var names: PackedStringArray = ["Plaster_rough", "Grey18", "Dielectric_glossy", "Metal_polished", "Metal_rough"]
	var colors: PackedStringArray = ["#8C857A", "#777777", "#5A5A57", "#B8B8B8", "#8C857A"]
	var roughs: PackedFloat32Array = [0.9, 0.6, 0.2, 0.25, 0.7]
	var metals: PackedFloat32Array = [0.0, 0.0, 0.0, 1.0, 1.0]
	for i: int in range(names.size()):
		var m: StandardMaterial3D = CaptureDemo.mat(colors[i], roughs[i], metals[i])
		CaptureDemo.mesh(world_root, ball, m, Vector3(-2.6 + float(i) * 1.3, 0.5, 0.0), names[i])


func _run_shots() -> void:
	for h: float in _hours:
		apply_hour(h)
		var label: String = "look_dev_h%02d" % int(floorf(h))
		if absf(h - floorf(h)) > 0.01:
			label += "_%02d" % int(roundf((h - floorf(h)) * 60.0))
		await save_shot(label)
