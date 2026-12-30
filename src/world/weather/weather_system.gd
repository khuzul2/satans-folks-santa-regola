class_name WeatherSystem
extends Node3D
## Weather as the player sees it (M1-15; game-design.md 2, 6; art-direction.md 2.2, 3): rain and storm
## particles (and the light drizzle's) in a box that follows the camera, splashes where drops hit the ground, drifting local fog
## volumes in fog weather, lightning flashes in storms, wetness of surfaces, shorter lamp ranges, and an
## indoors test for the audio. The weather itself is the Clock's (Game.state.time.weather).
##
## The WorldEnvironmentController stays the only writer of the environment and the shader globals; this
## node writes g_wetness through set_wetness() and asks for lightning through flash(). Wind gusts bend
## the rain here; g_wind itself is the controller's.
##
## Washing and wet are apart (MOOD-6): is_raining() is rain that washes (rain and storm: blood, lights lying in the open,
## rain_tick, the shorter lamp range); washing_water() is what blood reads. A drizzle only wets surfaces (wetness()).

signal rain_tick(delta: float)
signal indoors_changed(indoors: bool)

const TUNING_PATH: String = "res://content/rules/weather_tuning.tres"
const META_BASE_RANGE: StringName = &"weather_base_range"
const AMBIENCE_GROUP: StringName = &"ambience_director"
const STREAK_SHADER: String = "res://src/world/weather/rain_streak.gdshader"
const TERRAIN_MATERIAL: String = "res://scenes/world/terrain_master.tres"   # the ground's mud and water, for the rings
const SPLASH_SHADER: String = "res://src/world/weather/rain_splash.gdshader"
const SPLASH_DRAW_SHADER: String = "res://src/world/weather/rain_splash_draw.gdshader"
const STREAM: StringName = &"weather_fx"
const GROUP: StringName = &"weather_system"

## false: tests and tools drive the weather with force_weather() and call update() themselves.
@export var follow_clock: bool = true
## false: the node does not process by itself (tests call update() and update_indoors()).
@export var follow_tree: bool = true
## The node follows this camera; the viewport camera when null.
@export var camera_override: Camera3D

var tuning: WeatherTuning

var _weather: int = Enums.Weather.CLEAR
var _forced: bool = false
var _rain_factor: float = 0.0            # 0-1, fades with the weather
var _fog_factor: float = 0.0
var _storm_factor: float = 0.0
var _wetness: float = 0.0
var _wash: float = 0.0                   # water that washes, 0-1: only washing rain raises it, it dries like the ground
var _drizzle_factor: float = 0.0         # 0-1, fades with the weather
var _indoors: bool = false
var _zones: int = 0                      # IndoorZone volumes the camera's body is in
var _time: float = 0.0
var _gust: float = 0.0
var _lightning_left: float = 0.0
var _lamp_mult: float = 1.0
var _lamp_scan_left: float = 0.0
var _lamps_dirty: bool = true
var _rain: GPUParticles3D
var _rain_material: ParticleProcessMaterial
var _splash: GPUParticles3D
var _splash_process: ShaderMaterial
var _streak_material: ShaderMaterial
var _ring_material: ShaderMaterial
var _collider: GPUParticlesCollisionHeightField3D
var _fog_volumes: Array[FogVolume] = []
var _fog_material: FogMaterial
var _fog_offsets: Array[Vector2] = []
var _last_collider_cell: Vector2i = Vector2i(1 << 20, 1 << 20)


func _ready() -> void:
	add_to_group(GROUP)
	tuning = load(TUNING_PATH) as WeatherTuning
	_build_rain()
	_build_fog()
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	_lightning_left = rng.randf_range(tuning.lightning_min_s, tuning.lightning_max_s)
	set_process(follow_tree)
	set_physics_process(follow_tree)
	_follow_camera()
	_refresh_visuals()


func _process(delta: float) -> void:
	update(delta)


func _physics_process(_delta: float) -> void:
	update_indoors()


# --- state ---

## Pins the weather (tests, captures); release_weather() hands it back to the Clock.
func force_weather(weather: int) -> void:
	_forced = true
	_weather = weather
	_lamps_dirty = true


func release_weather() -> void:
	_forced = false


func weather() -> int:
	return _weather


## Raining or storming (the target state, not the fade). Blood washing and audio ask this.
func is_raining() -> bool:
	return _weather == Enums.Weather.RAIN or _weather == Enums.Weather.STORM


func is_storming() -> bool:
	return _weather == Enums.Weather.STORM


func is_drizzling() -> bool:
	return _weather == Enums.Weather.DRIZZLE


## 0-1 the washing water on exposed things: rises with rain and storm (never with drizzle) and dries over wetness_dry_s.
func washing_water() -> float:
	return _wash


## 0 in the night, 1 by day: how much of the day's rain is drawn at `hour` (the night keeps the approved one).
func day_share(hour: float) -> float:
	var w: Vector4 = tuning.day_window
	return smoothstep(w.x, w.y, hour) * (1.0 - smoothstep(w.z, w.w, hour))


## 0-1 how much of the drizzle layer is shown now.
func drizzle_intensity() -> float:
	return _drizzle_factor


## 0-1 how much of the rain layer is shown now (fades in over intensity_fade_s).
func rain_intensity() -> float:
	return _rain_factor


func wetness() -> float:
	return _wetness


## The camera is under a roof (a ray up hits the WORLD layer): no rain is shown, the audio muffles it.
func is_indoors() -> bool:
	return _indoors


## Multiplier lamps have now (1.0 dry, ClockTuning.rain_light_range_multiplier in full rain).
func lamp_range_multiplier() -> float:
	return _lamp_mult


## Jumps every fade to its target (captures): full rain, full wetness when it rains.
func snap() -> void:
	_sync_weather()
	_rain_factor = 1.0 if is_raining() else 0.0
	_storm_factor = 1.0 if is_storming() else 0.0
	_fog_factor = 1.0 if _weather == Enums.Weather.FOG else 0.0
	_drizzle_factor = 1.0 if is_drizzling() else 0.0
	if is_raining():
		_wetness = 1.0
		_wash = 1.0
	elif is_drizzling():
		_wetness = maxf(_wetness, tuning.drizzle_wetness)
	_push_wetness()
	_lamp_mult = lerpf(1.0, Clock.tuning.rain_light_range_multiplier, _rain_factor)   # snap() jumps the lamp range too
	_lamps_dirty = true
	_apply_lamps()
	_follow_camera()
	_refresh_visuals()
	if _rain != null and _rain.emitting:
		_rain.restart()


## Advances everything by `delta` real seconds.
func update(delta: float) -> void:
	if tuning == null:
		return
	_time += delta
	_sync_weather()
	var step: float = delta / maxf(tuning.intensity_fade_s, 0.001)
	_rain_factor = move_toward(_rain_factor, 1.0 if is_raining() else 0.0, step)
	_storm_factor = move_toward(_storm_factor, 1.0 if is_storming() else 0.0, step)
	_fog_factor = move_toward(_fog_factor, 1.0 if _weather == Enums.Weather.FOG else 0.0, step)
	_drizzle_factor = move_toward(_drizzle_factor, 1.0 if is_drizzling() else 0.0, step)
	_update_wetness(delta)
	if is_raining():
		rain_tick.emit(delta)
	_update_lightning(delta)
	_update_gust()
	_update_lamps(delta)
	_follow_camera()
	_refresh_visuals()


## Rain wets the world in wetness_rise_s; drizzle wets it as fast but only up to drizzle_wetness; it dries over
## wetness_dry_s. The washing water follows the same two speeds, fed by rain and storm alone.
func _update_wetness(delta: float) -> void:
	var before: float = _wetness
	var rise: float = delta / maxf(tuning.wetness_rise_s, 0.001)
	var dry: float = delta / maxf(tuning.wetness_dry_s, 0.001)
	_wash = minf(_wash + rise, 1.0) if is_raining() else maxf(_wash - dry, 0.0)
	var level: float = 1.0 if is_raining() else (tuning.drizzle_wetness if is_drizzling() else 0.0)
	if _wetness < level:
		_wetness = minf(_wetness + rise, level)
	else:
		_wetness = maxf(_wetness - dry, level)
	if _wetness != before:
		_push_wetness()


func _push_wetness() -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller != null:
		controller.set_wetness(_wetness)


func _sync_weather() -> void:
	if follow_clock and not _forced:
		var w: int = Game.state.time.weather
		if w != _weather:
			_weather = w
			_lamps_dirty = true


func _update_lightning(delta: float) -> void:
	if not is_storming():
		return
	_lightning_left -= delta
	if _lightning_left > 0.0:
		return
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	_lightning_left = rng.randf_range(tuning.lightning_min_s, tuning.lightning_max_s)
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller != null:
		controller.flash(tuning.flash_strength * rng.randf_range(0.7, 1.0), tuning.flash_duration_s)


func _update_gust() -> void:
	var phase: float = fposmod(_time / maxf(tuning.gust_period_s, 0.1), 1.0)
	var pulse: float = pow(maxf(sin(phase * TAU), 0.0), 2.0)
	_gust = tuning.gust_strength * pulse * _storm_factor


# --- indoors ---

## Ray up from the camera. Called from _physics_process, or by tests after a physics frame.
func update_indoors() -> void:
	var cam: Camera3D = _camera()
	if cam == null or not is_inside_tree():
		return
	var from: Vector3 = cam.global_position
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, from + Vector3.UP * tuning.roof_ray_length, Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(query)
	var now_indoors: bool = not hit.is_empty() or _zones > 0
	if now_indoors == _indoors:
		return
	_indoors = now_indoors
	var ambience: Node = get_tree().get_first_node_in_group(AMBIENCE_GROUP)
	if ambience != null and ambience.has_method("set_indoors"):
		ambience.call("set_indoors", _indoors)
	indoors_changed.emit(_indoors)
	_refresh_visuals()


## An IndoorZone reports the player entering (+1) or leaving (-1): indoors without a roof overhead
## (a doorway, a porch) still counts while a zone holds the player.
func add_indoor_zone(delta: int) -> void:
	_zones = maxi(_zones + delta, 0)
	update_indoors()


# --- lamps ---

func _update_lamps(delta: float) -> void:
	var target: float = lerpf(1.0, Clock.tuning.rain_light_range_multiplier, _rain_factor)
	_lamp_scan_left -= delta
	if _lamp_scan_left <= 0.0:
		_lamp_scan_left = tuning.lamp_rescan_s
		_lamps_dirty = true
	if absf(target - _lamp_mult) > 0.0005 or _lamps_dirty:
		_lamp_mult = target
		_apply_lamps()


## Lamps in group `lamp` keep their authored range in meta and get range x multiplier.
func _apply_lamps() -> void:
	_lamps_dirty = false
	for node: Node in get_tree().get_nodes_in_group(GroupNames.LAMP):
		var lamp: Light3D = node as Light3D
		if lamp == null:
			continue
		var omni: OmniLight3D = lamp as OmniLight3D
		var spot: SpotLight3D = lamp as SpotLight3D
		if omni == null and spot == null:
			continue
		if not lamp.has_meta(META_BASE_RANGE):
			lamp.set_meta(META_BASE_RANGE, omni.omni_range if omni != null else spot.spot_range)
		var base: float = lamp.get_meta(META_BASE_RANGE)
		if omni != null:
			omni.omni_range = base * _lamp_mult
		else:
			spot.spot_range = base * _lamp_mult


# --- visuals ---

func _camera() -> Camera3D:
	if camera_override != null:
		return camera_override
	if is_inside_tree():
		return get_viewport().get_camera_3d()
	return null


func _follow_camera() -> void:
	var cam: Camera3D = _camera()
	if cam == null or _rain == null:
		return
	var p: Vector3 = cam.global_position
	global_position = p
	_rain.global_position = p + Vector3.UP * tuning.rain_height
	_rain.global_rotation = Vector3.ZERO
	_splash.global_position = p
	# The height field that stops the drops: 2 m cells so it is not re-rendered every frame.
	var cell: Vector2i = Vector2i(floori(p.x / 2.0), floori(p.z / 2.0))
	if cell != _last_collider_cell:
		_last_collider_cell = cell
		_collider.global_position = Vector3(float(cell.x) * 2.0, p.y + 20.0, float(cell.y) * 2.0)
	_collider.global_rotation = Vector3.ZERO
	_splash_process.set_shader_parameter(&"center", Vector2(p.x, p.z))
	_follow_fog(p)


func _refresh_visuals() -> void:
	if _rain == null:
		return
	var shown: float = maxf(_rain_factor, _drizzle_factor)
	var show_rain: bool = shown > 0.01 and not _indoors
	_rain.visible = show_rain
	_rain.emitting = show_rain
	_splash.visible = show_rain
	_splash.emitting = show_rain
	_collider.visible = show_rain
	if show_rain:
		# 0 = drizzle alone, 1 = rain or storm alone: the drops change over with the cross-fade
		var heavy: float = _rain_factor / maxf(_rain_factor + _drizzle_factor, 0.001)
		var ratio: float = lerpf(tuning.drizzle_ratio, lerpf(tuning.rain_ratio, tuning.storm_ratio, _storm_factor), heavy) * shown
		var controller: WorldEnvironmentController = WorldEnvironmentController.current()
		var day_k: float = day_share(controller.hour() if controller != null else Clock.now_hours())
		var night_ratio: float = lerpf(tuning.drizzle_ratio * tuning.rain_night_ratio,
				lerpf(tuning.rain_night_ratio, tuning.storm_night_ratio, _storm_factor), heavy) * shown
		var night_rings: float = lerpf(tuning.drizzle_ratio * tuning.rain_night_splash_ratio,
				lerpf(tuning.rain_night_splash_ratio, tuning.storm_night_splash_ratio, _storm_factor), heavy) * shown
		var splash_ratio: float = lerpf(night_rings, ratio * tuning.rain_day_splash_ratio, day_k)
		ratio = lerpf(night_ratio, ratio, day_k)
		if controller != null and not controller.quality_high:
			var kept: float = lerpf(1.0, tuning.rain_low_quality_share, day_k)     # the night rain as approved on both
			ratio *= kept
			splash_ratio *= kept
		_ring_material.set_shader_parameter(&"day_share", day_k)
		_rain.amount_ratio = clampf(ratio, 0.01, 1.0)
		_splash.amount_ratio = clampf(splash_ratio, 0.01, 1.0)
		var near_fade: Vector2 = tuning.rain_night_near_fade.lerp(tuning.rain_near_fade, day_k)
		_streak_material.set_shader_parameter(&"near_fade", near_fade)
		_streak_material.set_shader_parameter(&"min_px", tuning.rain_min_px * day_k)
		_streak_material.set_shader_parameter(&"far_alpha", lerpf(1.0, tuning.rain_far_alpha, day_k))
		var speed: float = lerpf(tuning.drizzle_speed, lerpf(tuning.rain_speed, tuning.storm_speed, _storm_factor), heavy)
		var streak: QuadMesh = _rain.draw_pass_1 as QuadMesh
		var streak_size: Vector2 = Vector2(
				lerpf(tuning.drizzle_streak_width, lerpf(tuning.rain_night_streak_width, tuning.rain_streak_width, day_k), heavy),
				lerpf(tuning.drizzle_streak_length, lerpf(tuning.rain_night_streak_length, tuning.rain_streak_length, day_k), heavy))
		if not streak.size.is_equal_approx(streak_size):
			streak.size = streak_size
		_rain_material.initial_velocity_min = speed * 0.92
		_rain_material.initial_velocity_max = speed * 1.08
		_tint_drops()
		var wind: Vector3 = _wind()
		var slant: float = tuning.rain_slant_per_wind * (1.0 + _gust)
		var lean: Vector2 = tuning.rain_lean * day_k
		var dir: Vector3 = Vector3(lean.x + wind.x * slant, -1.0, lean.y + wind.z * slant)
		_rain_material.direction = dir.normalized()
	var fog_shown: float = _fog_factor
	for fog: FogVolume in _fog_volumes:
		fog.visible = fog_shown > 0.01
		(fog.material as FogMaterial).density = tuning.fog_volume_density * fog_shown


## Drops are lit (PM1-R5-R): translucent grey that takes the light of the scene, so they are faint by day and catch
## lamp and lantern light at night. The ring tint stays the colour of the air.
func _tint_drops() -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller == null or controller.last == null:
		return
	var air: Color = controller.last.sky_horizon_color * 1.15
	var air_luma: float = air.r * 0.299 + air.g * 0.587 + air.b * 0.114
	var day_k: float = smoothstep(0.06, 0.32, air_luma)
	var grey: Color = Color(air_luma, air_luma, air_luma).lerp(air, 0.35)
	var base: Color = Color(0.62, 0.66, 0.70).lerp(grey.clamp(Color(0.0, 0.0, 0.0), Color(1.0, 1.0, 1.0)), 0.4)
	var pale: float = lerpf(tuning.rain_alpha_night_sky, tuning.rain_alpha_day, day_share(controller.hour()))
	_streak_material.set_shader_parameter(&"tint", Color(base.r, base.g, base.b, lerpf(tuning.rain_alpha, pale, day_k)))
	_ring_material.set_shader_parameter(&"tint", Color(air.r, air.g, air.b, tuning.splash_alpha))


func _wind() -> Vector3:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	return controller.wind() if controller != null else Vector3.ZERO


func _follow_fog(p: Vector3) -> void:
	if _fog_factor <= 0.01:
		return
	var wind: Vector3 = _wind()
	var drift: Vector2 = Vector2(wind.x, wind.z).normalized() * tuning.fog_volume_drift * _time
	var span: float = tuning.fog_volume_size.x * 1.6
	for i: int in range(_fog_volumes.size()):
		var o: Vector2 = _fog_offsets[i] + drift
		# Wrap around the camera so a volume that drifts out of range re-enters on the other side.
		var wrapped: Vector2 = Vector2(fposmod(o.x + span * 0.5, span) - span * 0.5,
				fposmod(o.y + span * 0.5, span) - span * 0.5)
		_fog_volumes[i].global_position = Vector3(p.x + wrapped.x, p.y + tuning.fog_volume_size.y * 0.3, p.z + wrapped.y)


# --- construction ---

func _build_rain() -> void:
	var half: float = tuning.rain_half_extent
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = tuning.rain_amount
	_rain.lifetime = tuning.rain_lifetime_s
	_rain.preprocess = tuning.rain_lifetime_s
	_rain.local_coords = false
	_rain.emitting = false
	_rain.visibility_aabb = AABB(Vector3(-half, -tuning.rain_height - 30.0, -half), Vector3(half * 2.0, tuning.rain_height + 40.0, half * 2.0))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_material = ParticleProcessMaterial.new()
	_rain_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_material.emission_box_extents = Vector3(half, 0.5, half)
	_rain_material.direction = Vector3.DOWN
	_rain_material.spread = 0.0
	_rain_material.gravity = Vector3.ZERO
	_rain_material.initial_velocity_min = tuning.rain_speed
	_rain_material.initial_velocity_max = tuning.rain_speed
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY    # streaks lie along their fall, and face the eye
	_rain_material.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_rain.process_material = _rain_material
	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(tuning.rain_streak_width, tuning.rain_streak_length)
	var streak_mat: ShaderMaterial = ShaderMaterial.new()
	streak_mat.shader = load(STREAK_SHADER) as Shader
	streak_mat.set_shader_parameter(&"tint", Color(0.72, 0.79, 0.86, tuning.rain_alpha))
	streak_mat.set_shader_parameter(&"min_px", tuning.rain_min_px)
	streak_mat.set_shader_parameter(&"far_alpha", tuning.rain_far_alpha)
	_streak_material = streak_mat
	streak.material = streak_mat
	_rain.draw_pass_1 = streak
	add_child(_rain)
	_rain.top_level = true

	_splash = GPUParticles3D.new()
	_splash.name = "Splash"
	_splash.amount = maxi(roundi(float(tuning.rain_amount) * tuning.splash_per_drop), 1)
	_splash.lifetime = tuning.splash_lifetime_s
	_splash.local_coords = false
	_splash.emitting = true
	_splash.one_shot = false
	_splash.explosiveness = 0.0
	_splash.visibility_aabb = AABB(Vector3(-half, -40.0, -half), Vector3(half * 2.0, 60.0, half * 2.0))
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_process = ShaderMaterial.new()
	_splash_process.shader = load(SPLASH_SHADER) as Shader
	_splash_process.set_shader_parameter(&"half_extent", half - 2.0)
	var field: HeightField = HeightField.shared()
	if field != null:
		var image: Image = Image.create_from_data(TerrainConsts.SAMPLES, TerrainConsts.SAMPLES, false,
				Image.FORMAT_RF, field.heights.to_byte_array())
		_splash_process.set_shader_parameter(&"height_tex", ImageTexture.create_from_image(image))
	_splash.process_material = _splash_process
	var ring: QuadMesh = QuadMesh.new()
	ring.size = Vector2(tuning.splash_size, tuning.splash_size)
	ring.orientation = PlaneMesh.FACE_Y
	var ring_mat: ShaderMaterial = ShaderMaterial.new()
	ring_mat.shader = load(SPLASH_DRAW_SHADER) as Shader
	ring_mat.set_shader_parameter(&"tint", Color(0.8, 0.86, 0.92, tuning.splash_alpha))
	var ground: ShaderMaterial = load(TERRAIN_MATERIAL) as ShaderMaterial
	ring_mat.set_shader_parameter(&"splat_map", ground.get_shader_parameter(&"splat_map"))
	for map: StringName in [&"ground_ctl", &"road_mud", &"tex_cobble_ao", &"cobble_stones", &"inn_bake"]:
		ring_mat.set_shader_parameter(map, ground.get_shader_parameter(map))
	_ring_material = ring_mat
	ring.material = ring_mat
	_splash.draw_pass_1 = ring
	add_child(_splash)
	_splash.top_level = true

	_collider = GPUParticlesCollisionHeightField3D.new()
	_collider.name = "RainCeiling"
	_collider.size = Vector3(half * 2.0, 80.0, half * 2.0)
	_collider.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	_collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_collider.follow_camera_enabled = false
	_collider.heightfield_mask = RainCover.FIELD_MASK
	add_child(_collider)
	_collider.top_level = true


func _build_fog() -> void:
	_fog_material = FogMaterial.new()
	_fog_material.density = 0.0
	_fog_material.albedo = tuning.fog_volume_albedo
	_fog_material.edge_fade = 1.6
	var count: int = tuning.fog_volume_count
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	var span: float = tuning.fog_volume_size.x * 1.6
	for i: int in range(count):
		var fog: FogVolume = FogVolume.new()
		fog.name = "FogBank%d" % i
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fog.size = tuning.fog_volume_size
		var mat: FogMaterial = _fog_material.duplicate() as FogMaterial
		fog.material = mat
		fog.visible = false
		add_child(fog)
		fog.top_level = true
		_fog_volumes.append(fog)
		_fog_offsets.append(Vector2(rng.randf_range(-span * 0.5, span * 0.5), rng.randf_range(-span * 0.5, span * 0.5)))
