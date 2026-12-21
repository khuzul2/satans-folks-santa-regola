extends CaptureRunner
## 24-hour time-lapse of a fixed camera on the slice terrain with a few lamps (M1-02).
## Args: --step=0.5 (in-game hours between frames) --from=0 --to=24 --weather=clear|fog|rain|storm
##       --shadow=1..3 --cam=x,z,yaw_deg,pitch_deg (default 0,330,0,-3) --ground=fx,fy,fw,fh (frame fractions
##       of the unlit-ground probe; --road= the same for the road probe) --max-step=0.12 (luma jump threshold) --out=DIR
##       --visibility=1 : instead, the fog probe: white pillars at known distances on a flat plane, for the hours of
##       --hours=6,12,19,23, writes visibility.json (distance where contrast falls to 5%). --mist=S (P3-L, with --visibility=1): the
##       ambush mist at strength S (0..1) round the camera, pillars at 2..60 m: the sight in the thick mist, per hour.
## report.json gets "luma_curve" (hour, mean, p10, ground), "luma_jump" and the lamp-shadow count per frame.

const WORLD: String = "res://scenes/world/slice_world_static.tscn"
const LAMP_SPOTS: Array[Vector2] = [Vector2(7.0, 448.0), Vector2(-9.0, 430.0), Vector2(12.0, 410.0), Vector2(-14.0, 390.0),
		Vector2(4.0, 370.0), Vector2(-6.0, 352.0), Vector2(15.0, 336.0), Vector2(-3.0, 318.0)]
const PILLAR_DISTANCES: Array[float] = [6.0, 12.0, 20.0, 30.0, 45.0, 60.0, 90.0, 130.0, 180.0, 250.0]
const MIST_PILLAR_DISTANCES: Array[float] = [2.0, 3.5, 5.0, 6.5, 8.0, 10.0, 12.5, 16.0, 20.0, 26.0, 34.0, 45.0, 60.0]

var _registry: LampRegistry
var _weather_system: WeatherSystem
var _lamps: Array[OmniLight3D] = []
var _glows: Array[StandardMaterial3D] = []
var _field: HeightField
var _step: float = 0.5
var _from: float = 0.0
var _to: float = 24.0
var _ground: Rect2 = Rect2(0.06, 0.78, 0.22, 0.14)
var _road: Rect2 = Rect2(0.62, 0.80, 0.30, 0.15)
var _max_step: float = 0.12
var _visibility_mode: bool = false
var _pillars: Array[float] = PILLAR_DISTANCES
var _mist_strength: float = -1.0
var _pillar_nodes: Array[MeshInstance3D] = []
var _pillar_y: float = 4.0                # the middle of a pillar (the mist is a low layer: its pillars stand at eye height)


func _build_scene() -> void:
	_step = arg("step", "0.5").to_float()
	_from = arg("from", "0").to_float()
	_to = arg("to", "24").to_float()
	_max_step = arg("max-step", "0.12").to_float()
	_visibility_mode = arg("visibility", "0") == "1"
	_mist_strength = arg("mist", "-1").to_float()
	if _mist_strength >= 0.0:
		_pillars = MIST_PILLAR_DISTANCES
		_pillar_y = 1.5
	var g: PackedStringArray = arg("ground", "").split(",", false)
	if g.size() == 4:
		_ground = Rect2(g[0].to_float(), g[1].to_float(), g[2].to_float(), g[3].to_float())
	var r: PackedStringArray = arg("road", "").split(",", false)
	if r.size() == 4:
		_road = Rect2(r[0].to_float(), r[1].to_float(), r[2].to_float(), r[3].to_float())
	if _visibility_mode:
		_build_probe()
		return
	var world: Node3D = instance_subject(WORLD)
	if world == null:
		return
	# The slice scene carries its own environment (one in the game); the capture installs the real one.
	for baked_name: String in ["Environment", "Weather"]:
		var baked: Node = world.get_node_or_null(baked_name)
		if baked != null:
			world.remove_child(baked)
			baked.queue_free()
	_field = HeightField.load_default()
	_weather_system = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	_weather_system.follow_clock = false
	_weather_system.camera_override = camera
	viewport.add_child(_weather_system)
	_weather_system.force_weather(weather)
	_registry = light.get_node("LampRegistry") as LampRegistry
	for spot: Vector2 in LAMP_SPOTS:
		_add_lamp(spot)
	var cam: PackedStringArray = arg("cam", "0,330,0,-3").split(",", false)
	var cx: float = cam[0].to_float()
	var cz: float = cam[1].to_float()
	camera.global_position = Vector3(cx, _field.height_at(cx, cz) + 1.7, cz)
	camera.rotation_degrees = Vector3(cam[3].to_float(), cam[2].to_float(), 0.0)
	camera.fov = 70.0
	camera.far = 600.0


func _add_lamp(spot: Vector2) -> void:
	var y: float = _field.height_at(spot.x, spot.y)
	var post: CylinderMesh = CylinderMesh.new()
	post.top_radius = 0.06
	post.bottom_radius = 0.08
	post.height = 2.6
	CaptureDemo.mesh(world_root, post, CaptureDemo.mat("#1E1C1D", 0.8), Vector3(spot.x, y + 1.3, spot.y), "LampPost")
	var glass: SphereMesh = SphereMesh.new()
	glass.radius = 0.12
	glass.height = 0.24
	var glow: StandardMaterial3D = CaptureDemo.mat("#D98A3A", 0.4)
	glow.emission_enabled = true
	glow.emission = Color.html("#D98A3A")
	var bulb: MeshInstance3D = CaptureDemo.mesh(world_root, glass, glow, Vector3(spot.x, y + 2.75, spot.y), "LampGlass")
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.light_color = Color.html("#D98A3A")
	lamp.omni_range = 9.0
	lamp.position = Vector3(spot.x, y + 2.75, spot.y)
	lamp.add_to_group(GroupNames.LAMP)
	world_root.add_child(lamp)
	_lamps.append(lamp)
	_glows.append(glow)


## Lamps burn when the sun is gone (the real lamp logic belongs to the world; this is the tool's own).
func _set_lamps(sun_energy: float) -> void:
	var burn: float = 1.0 - clampf(sun_energy / 0.5, 0.0, 1.0)
	for i: int in range(_lamps.size()):
		_lamps[i].light_energy = 4.0 * burn
		_lamps[i].visible = burn > 0.01
		_glows[i].emission_energy_multiplier = 4.0 * burn + 0.2


func _run_shots() -> void:
	if _visibility_mode:
		await _run_visibility()
		return
	var curve: Array[Dictionary] = []
	var h: float = _from
	while h < _to - 0.0001:
		apply_hour(h)
		_weather_system.snap()
		_set_lamps(light.last.sun_energy)
		_registry.update(1.0)
		_weather_system.update(0.0)
		var label: String = "tl_%02d%02d" % [floori(h), roundi((h - floorf(h)) * 60.0)]
		var image: Image = await capture_image(label)
		var eff: LightKey = light.last
		print("[TIMELAPSE] h=%.2f sun=%.3f moon=%.4f amb=%.3f exp=%.2f vis=%.0f fogE=%.3f volu=%.4f sunEl=%.1f moonEl=%.1f" % [h, eff.sun_energy,
				eff.moon_energy, eff.ambient_energy, eff.exposure, eff.visibility, eff.fog_energy, eff.volumetric_density,
				light.last_sun_elevation_deg, light.last_moon_elevation_deg])
		var shot: Dictionary = shots[shots.size() - 1]
		var casters: int = _registry.shadow_lamps().size()
		curve.append({
			"hour": snappedf(h, 0.01),
			"mean": shot["mean_luma"],
			"p10": shot["p10_luma"],
			"ground": region_luma(image, _ground),
			"road": region_luma(image, _road),
			"lamp_shadows": casters,
			"visibility_m": snappedf(light.last.visibility, 0.1),
			"sun_energy": snappedf(light.last.sun_energy, 0.0001),
			"moon_energy": snappedf(light.last.moon_energy, 0.0001),
		})
		h += _step
	_report_curve(curve)


func region_luma(image: Image, frac: Rect2) -> float:
	var x0: int = floori(frac.position.x * image.get_width())
	var y0: int = floori(frac.position.y * image.get_height())
	var x1: int = floori((frac.position.x + frac.size.x) * image.get_width())
	var y1: int = floori((frac.position.y + frac.size.y) * image.get_height())
	var total: float = 0.0
	var n: int = 0
	for y: int in range(y0, y1, 2):
		for x: int in range(x0, x1, 2):
			var c: Color = image.get_pixel(x, y)
			total += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return snappedf(total / maxf(float(n), 1.0), 0.0001)


func _report_curve(curve: Array[Dictionary]) -> void:
	var worst: float = 0.0
	var worst_hour: float = 0.0
	var jumps: Array[Dictionary] = []
	for i: int in range(1, curve.size()):
		var a: float = curve[i - 1]["mean"]
		var b: float = curve[i]["mean"]
		var d: float = absf(b - a)
		if d > worst:
			worst = d
			worst_hour = curve[i]["hour"]
		if d > _max_step:
			jumps.append({"from": curve[i - 1]["hour"], "to": curve[i]["hour"], "delta": snappedf(d, 0.0001)})
	var max_casters: int = 0
	for entry: Dictionary in curve:
		var casters: int = entry["lamp_shadows"]
		max_casters = maxi(max_casters, casters)
	extra_report["luma_curve"] = curve
	extra_report["luma_jump"] = {
		"threshold": _max_step, "max_delta": snappedf(worst, 0.0001), "at_hour": worst_hour,
		"over_threshold": jumps,
	}
	extra_report["max_lamp_shadows"] = max_casters
	extra_report["ground_region"] = [_ground.position.x, _ground.position.y, _ground.size.x, _ground.size.y]
	print("[TIMELAPSE] frames=%d max_luma_step=%.4f at %.2f h, over %.3f: %d, max lamp shadows %d" % [
			curve.size(), worst, worst_hour, _max_step, jumps.size(), max_casters])


# ------------------------------------------------------------------------------------------ fog probe
func _build_probe() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(1200.0, 1200.0)
	CaptureDemo.mesh(world_root, plane, CaptureDemo.mat("#3A2F26", 0.95), Vector3.ZERO, "Ground")
	var white: StandardMaterial3D = StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color.WHITE
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.2 if _mist_strength < 0.0 else 0.6, _pillar_y * 2.0, 1.2 if _mist_strength < 0.0 else 0.6)
	var count: int = _pillars.size()
	for i: int in range(count):
		var d: float = _pillars[i]
		var bearing: float = deg_to_rad(-30.0 + 60.0 * float(i) / float(count - 1)) if _mist_strength < 0.0 else 0.0
		var pillar: MeshInstance3D = CaptureDemo.mesh(world_root, box, white, Vector3(sin(bearing) * d, _pillar_y, -cos(bearing) * d), "Pillar%d" % i)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pillar_nodes.append(pillar)
	camera.global_position = Vector3(0.0, 1.7, 0.0)
	camera.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	camera.fov = 70.0
	camera.far = 600.0
	if _mist_strength >= 0.0:
		var m: AmbushMist = AmbushMist.make(world_root, null, AmbushTuning.load_default())
		m.global_position = Vector3(0.0, m.tuning.mist_height_m * 0.4, 0.0)
		m.set_physics_process(false)
		m.set_strength(_mist_strength)


func _run_visibility() -> void:
	var hours_text: String = arg("hours", "6,12,19,23")
	var results: Array[Dictionary] = []
	for part: String in hours_text.split(",", false):
		apply_hour(part.to_float())
		var image: Image = await capture_image("fog_h%02d" % part.to_int())
		var contrasts: Array[float] = []
		for i: int in range(_pillars.size()):
			if _mist_strength >= 0.0:
				# one pillar at a time, dead ahead: a nearer one never hides a farther one
				for k: int in range(_pillar_nodes.size()):
					_pillar_nodes[k].visible = k == i
				image = await capture_image("fog_h%02d_%02d" % [part.to_int(), i])
			var d: float = _pillars[i]
			var bearing: float = deg_to_rad(-30.0 + 60.0 * float(i) / float(_pillars.size() - 1)) if _mist_strength < 0.0 else 0.0
			var centre: Vector3 = Vector3(sin(bearing) * d, _pillar_y, -cos(bearing) * d)
			var beside: Vector3 = centre + Vector3(cos(bearing) * (2.5 if _mist_strength < 0.0 else 1.3), 0.0, sin(bearing) * (2.5 if _mist_strength < 0.0 else 1.3))
			contrasts.append(absf(_luma_at(image, centre) - _luma_at(image, beside)))
		var near: float = maxf(contrasts[0], 0.0001)
		var vis: float = _pillars[_pillars.size() - 1]
		for i: int in range(1, contrasts.size()):
			if contrasts[i] / near <= 0.05:
				var a: float = contrasts[i - 1] / near
				var b: float = contrasts[i] / near
				var t: float = clampf((a - 0.05) / maxf(a - b, 0.0001), 0.0, 1.0)
				vis = lerpf(_pillars[i - 1], _pillars[i], t)
				break
		var entry: Dictionary = {
			"hour": part.to_float(), "set_visibility_m": snappedf(light.last.visibility, 0.1),
			"measured_visibility_m": snappedf(vis, 0.1), "contrast_ratio": contrasts.map(func(c: float) -> float: return snappedf(c / near, 0.001)),
		}
		results.append(entry)
		print("[TIMELAPSE] fog hour %s set %.0f m measured %.1f m" % [part, light.last.visibility, vis])
	extra_report["visibility"] = results


func _luma_at(image: Image, world_point: Vector3) -> float:
	var p: Vector2 = camera.unproject_position(world_point)
	var x: int = clampi(roundi(p.x), 0, image.get_width() - 1)
	var y: int = clampi(roundi(p.y), 0, image.get_height() - 1)
	var c: Color = image.get_pixel(x, y)
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
