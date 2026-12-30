class_name WorldEnvironmentController
extends Node
## The only writer of the WorldEnvironment, the sun, the moon and the global shader parameters
## (architecture.md 8.3). Blends the day's LightKeys by Clock.now_hours(), adds a weather layer
## (cross-faded on Bus.weather_changed) and a Shadow grade (Soul.shadow()), and drives
## g_time_of_day, g_shadow_level and g_wind. g_wetness belongs to the weather system (M1-15):
## it calls set_wetness().

const KEY_PATHS: Array[String] = [
	"res://content/light/lit_dawn.tres",
	"res://content/light/lit_day.tres",
	"res://content/light/lit_afternoon.tres",
	"res://content/light/lit_dusk.tres",
	"res://content/light/lit_dusk_end.tres",
	"res://content/light/lit_night.tres",
]
const WEATHER_PATHS: Array[String] = [
	"res://content/light/lit_w_clear.tres",
	"res://content/light/lit_w_fog.tres",
	"res://content/light/lit_w_rain.tres",
	"res://content/light/lit_w_storm.tres",
	"res://content/light/lit_w_drizzle.tres",     # the overcast day's light (MOOD-6)
]
const GRADE_PATHS: Array[String] = [
	"res://content/light/lit_s1.tres",
	"res://content/light/lit_s2.tres",
	"res://content/light/lit_s3.tres",
]
const TUNING_PATH: String = "res://content/light/light_tuning.tres"

static var _current: WorldEnvironmentController = null
## The sun's size for its soft shadow. At .5 the few samples half miss between a hat's brim and the forehead under it and
## draw a net of dots on the skin (VIS-29); the moon keeps its own.
const SUN_ANGLE_DEG: float = 0.3
const FOG_ANISOTROPY: float = 0.2      # the engine's own
## Visual layer of small things on the ground (GroundLitter): lit like all else, but only lamps draw their shadows. The sun and the moon
## would draw them once for each of their four maps, for shadows no wider than a hand.
const SMALL_THINGS_LAYER: int = 1 << 10

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
## Volumetric fog on/off (captures with --fog=0).
@export var fog_on: bool = true
## SSIL is a high-quality setting (architecture.md 8.3). Set from the Graphics level; a change shows at once.
@export var quality_high: bool = true:
	set(value):
		quality_high = value
		if environment != null:
			environment.ssil_enabled = value
## Screen-space reflections: the ray's steps, 0 off. Set from the Graphics level like quality_high.
var ssr_steps: int = 0:
	set(value):
		ssr_steps = value
		_write_ssr()
## The g_puddle_mirror written last (global shader parameters cannot be read at run time): 1 while SSR is shown.
var puddle_mirror: float = 0.0
## false: the node does not follow the Clock itself (tests and tools call apply_hour()).
@export var follow_clock: bool = true
## The ground cover (GrassField) is added when a world is present. Captures can switch it off (--grass=0).
@export var grass_on: bool = true

var tuning: LightTuning
var mood: MoodTuning
var autumn: AutumnTuning
var frost: float = 0.0                    # LORE-5: the g_frost written last
var sky_moon: Vector4 = Vector4(0.0, 1.0, 0.0, 0.0)   # LOOK-6: where the moon stands in the sky and, last, how much of it is seen (0-1)
var inside_weight: float = 0.0           # MOOD-16: 0 outside, 1 indoors (InsideColours)
var leaf: LeafGreenTuning
var grass: GrassField = null
var environment: Environment
var sky_material: ProceduralSkyMaterial
var _sky_dome: SkyDome
var last: LightKey                       # the effective key written last frame (tests, tools)
var last_sun_elevation_deg: float = 0.0
var last_moon_elevation_deg: float = 0.0

var _keys: Array[LightKey] = []
var _weather_layers: Array[LightKey] = []
var _grades: Array[LightKey] = []
var _weather_from: int = Enums.Weather.CLEAR
var _weather_to: int = Enums.Weather.CLEAR
var _weather_t: float = 1.0
var _fog_from_w: float = 0.0             # the fog weather weight when the running cross-fade began
var _grade_from: float = 1.0
var _grade_to: float = 1.0
var _grade_t: float = 1.0
var _weather_forced: bool = false
var _grade_forced: bool = false
var _wetness: float = 0.0
var _hour: float = 12.0
var _base_visibility: float = 45.0       # the hour's own, before weather and grade
var _shown_grade: LightKey
var _wind: Vector3 = Vector3.ZERO
var _flash_strength: float = 0.0
var _flash_duration: float = 1.0
var _flash_t: float = 1.0                # >= 1: no flash running
var _overrides: Array[Environment] = []  # push_override stack; the last one is shown


## The controller of the running world (null in a scene without one).
static func current() -> WorldEnvironmentController:
	return _current


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
		RenderingServer.global_shader_parameter_set(&"g_puddle_mirror", 0.0)
		RenderingServer.global_shader_parameter_set(&"g_frost", 0.0)
		if leaf != null:
			LeafGreen.apply(0.0, leaf)   # the materials are shared resources: give them back as authored
			OutdoorPaint.apply(0.0, mood)


func _ready() -> void:
	tuning = load(TUNING_PATH) as LightTuning
	mood = load(MoodTuning.PATH) as MoodTuning
	leaf = load(LeafGreenTuning.PATH) as LeafGreenTuning
	autumn = load(AutumnTuning.PATH) as AutumnTuning
	for path: String in KEY_PATHS:
		_keys.append(load(path) as LightKey)
	LightBlend.sort_keys(_keys)
	for path: String in WEATHER_PATHS:
		_weather_layers.append(load(path) as LightKey)
	for path: String in GRADE_PATHS:
		_grades.append(load(path) as LightKey)
	quality_high = GraphicsQuality.tuning().ssil[Settings.graphics_level]
	ssr_steps = GraphicsQuality.tuning().ssr_steps[Settings.graphics_level]
	_build_environment()
	if follow_clock:
		Bus.weather_changed.connect(_on_weather_changed)
		Bus.shadow_changed.connect(_on_shadow_changed)
		_weather_from = Game.state.time.weather
		_weather_to = _weather_from
		_fog_from_w = 1.0 if _weather_to == Enums.Weather.FOG else 0.0
		_grade_from = float(Soul.shadow())
		_grade_to = _grade_from
	apply_hour(Clock.now_hours() if follow_clock else _hour, 0.0)
	_add_grass.call_deferred()
	var dressing: InnDressing = InnDressing.new()
	dressing.name = "InnDressing"
	dressing.tuning = tuning
	add_child(dressing)
	var flames: RoomFlames = RoomFlames.new()
	flames.name = "RoomFlames"
	flames.controller = self
	add_child(flames)
	var living: LivingFlames = LivingFlames.new()
	living.name = "LivingFlames"
	add_child(living)
	# Breath in the cold air is part of the running game, as the film texture below is.
	if follow_clock:
		var breath: ColdBreath = ColdBreath.new()
		breath.controller = self
		add_child(breath)
	var inside: InsideColours = InsideColours.new()
	inside.name = "InsideColours"
	inside.controller = self
	add_child(inside)
	var haze: FarHaze = FarHaze.new()
	haze.name = "FarHaze"
	haze.controller = self
	add_child(haze)
	# The film texture is part of the running game's picture, not of the tools' subject sheets (MOOD-4).
	if follow_clock:
		var film: FilmPass = FilmPass.new()
		film.controller = self
		film.tuning = mood
		add_child(film)
		var focus: FocusBlur = FocusBlur.new()
		focus.controller = self
		add_child(focus)
		var motion: MotionBlur = MotionBlur.new()
		motion.controller = self
		add_child(motion)


## The ground-cover field (PM1-L5) lives with the controller: every world that has light has grass. Only where there
## is a world (a place loader or a streamer), and not when a tool turns it off with grass_on = false.
func _add_grass() -> void:
	if not grass_on or grass != null or not is_inside_tree():
		return
	if get_tree().get_first_node_in_group(PlaceLoader.GROUP) == null and WorldStreamer.current() == null:
		return
	grass = GrassField.new()
	grass.name = "GrassField"
	add_child(grass)
	grass.set_hour(_hour)


func _process(delta: float) -> void:
	if follow_clock:
		apply_hour(Clock.now_hours(), delta)


## Shows `env` instead of the world environment (the Dream, interiors of other realities). Sun and moon are
## hidden while any override is up. Overrides stack; the world keeps its clock, weather and grade underneath.
func push_override(env: Environment) -> void:
	if env == null:
		return
	_overrides.append(env)
	_apply_override_state()


## Removes the last override. When the stack is empty the world environment, sun, moon and fog are rewritten
## from the current hour, weather and grade, exactly as if there had been no override.
func pop_override() -> void:
	if _overrides.is_empty():
		return
	_overrides.pop_back()
	_apply_override_state()
	if _overrides.is_empty():
		apply_hour(_hour, 0.0)


func override_depth() -> int:
	return _overrides.size()


func _apply_override_state() -> void:
	if _overrides.is_empty():
		world_environment.environment = environment
		_write_puddle_mirror()
		return
	world_environment.environment = _overrides[_overrides.size() - 1]
	_write_puddle_mirror()
	sun.visible = false
	sun.shadow_enabled = false
	moon.visible = false
	moon.shadow_enabled = false


## SSR on the world's environment, and with it the puddles' real mirror.
func _write_ssr() -> void:
	if environment == null:
		return
	environment.ssr_enabled = ssr_steps > 0
	if ssr_steps > 0:
		environment.ssr_max_steps = ssr_steps
		environment.ssr_fade_in = tuning.ssr_fade_in
		environment.ssr_fade_out = tuning.ssr_fade_out
		environment.ssr_depth_tolerance = tuning.ssr_depth_tolerance
	_write_puddle_mirror()


## master_world mirrors in its puddles only while the environment shown has SSR (an override, the Dream, has none).
func _write_puddle_mirror() -> void:
	puddle_mirror = 1.0 if ssr_steps > 0 and _overrides.is_empty() else 0.0
	RenderingServer.global_shader_parameter_set(&"g_puddle_mirror", puddle_mirror)


## Wetness of surfaces 0-1, called by the weather system (M1-15).
func set_wetness(v: float) -> void:
	_wetness = clampf(v, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"g_wetness", _wetness)


## The g_wind vector written last (read-only; global shader parameters cannot be read at run time).
func wind() -> Vector3:
	return _wind


func wetness() -> float:
	return _wetness


## A brief lightning flash (storm weather, M1-15): the sun gets `strength` extra energy and a
## cold tint that dies away over `duration` seconds (real time); the ambient light jumps with it.
func flash(strength: float, duration: float) -> void:
	_flash_strength = maxf(strength, 0.0)
	_flash_duration = maxf(duration, 0.01)
	_flash_t = 0.0


## 0-1 envelope of the running flash (0 when none).
func flash_level() -> float:
	if _flash_t >= 1.0:
		return 0.0
	var fade: float = pow(1.0 - _flash_t, 2.0)
	return fade * (0.65 + 0.35 * cos(_flash_t * 22.0))


## Captures and tests: pin the weather and the grade (no Bus, no fade). weather -1 / grade 0 release.
func force_state(weather: int, grade: int) -> void:
	_weather_forced = weather >= 0
	if _weather_forced:
		_weather_from = weather
		_weather_to = weather
		_weather_t = 1.0
		_fog_from_w = 1.0 if weather == Enums.Weather.FOG else 0.0
	_grade_forced = grade > 0
	if _grade_forced:
		_grade_from = float(grade)
		_grade_to = float(grade)
		_grade_t = 1.0


## Skip all cross-fades: the layers jump to their targets (captures).
func snap() -> void:
	_weather_from = _weather_to
	_weather_t = 1.0
	_fog_from_w = 1.0 if _weather_to == Enums.Weather.FOG else 0.0
	_grade_from = _grade_to
	_grade_t = 1.0


## Writes everything for `hour`. `delta` advances the weather and grade cross-fades (real seconds).
func apply_hour(hour: float, delta: float = 0.0) -> void:
	_hour = hour
	if not _weather_forced and follow_clock and _weather_to != Game.state.time.weather and _weather_t >= 1.0:
		_start_weather_fade(Game.state.time.weather)
	if follow_clock and not _grade_forced:
		var target: float = float(Soul.shadow())
		if absf(target - _grade_to) > 0.001:
			_start_grade_fade(target)
	_weather_t = minf(_weather_t + delta / maxf(tuning.weather_fade_s, 0.001), 1.0)
	_grade_t = minf(_grade_t + delta / maxf(tuning.shadow_fade_s, 0.001), 1.0)

	var base: LightKey = LightBlend.sample(_keys, hour)
	_base_visibility = base.visibility
	var layer: LightKey = _current_weather_layer()
	var grade: LightKey = _current_grade()
	_shown_grade = grade
	var eff: LightKey = _combine(base, layer, grade)
	eff.ambient_energy *= drizzle_ambient_mul(hour) * rain_ambient_mul(hour) * rain_sky_mul(hour)
	eff.exposure *= lerpf(day_exposure(hour), 1.0, inside_weight)
	last = eff
	_write_globals(hour, layer)
	if not _overrides.is_empty():
		return
	_write_lights(hour, eff)
	_write_environment(eff)
	_sky_dome.sync(sky_material, SkyDome.cloud_weight(hour, night_glow_weight(hour, tuning), tuning), SkyDome.cloud_drift(hour, tuning),
			moonlit_weight(), tuning, load(FarHaze.TUNING_PATH) as FarLandTuning)
	_write_sky_moon()
	_write_sky_water()
	_apply_flash(delta)


## The camera went in or out: only the grade changes.
func set_inside_weight(weight: float) -> void:
	inside_weight = weight
	if mood.strength > 0.0 and _overrides.is_empty():
		environment.adjustment_color_correction = MoodGrade.texture_for(_hour, mood, weight)


func hour() -> float:
	return _hour


# --- internals ---

func _on_weather_changed(weather: Enums.Weather) -> void:
	if not _weather_forced:
		_start_weather_fade(weather)


func _on_shadow_changed(_old_level: int, new_level: int) -> void:
	if not _grade_forced:
		_start_grade_fade(float(new_level))


func _start_weather_fade(to: int) -> void:
	if to == _weather_to:
		return
	# From what is shown now: a fade interrupted half way continues from the nearer layer.
	_fog_from_w = fog_weather_weight()
	_weather_from = _weather_to if _weather_t >= 0.5 else _weather_from
	_weather_to = to
	_weather_t = 0.0


func _start_grade_fade(to: float) -> void:
	_grade_from = _grade_to if _grade_t >= 0.5 else _grade_from
	_grade_to = to
	_grade_t = 0.0


func _current_weather_layer() -> LightKey:
	var a: LightKey = _weather_layers[clampi(_weather_from, 0, _weather_layers.size() - 1)]
	var b: LightKey = _weather_layers[clampi(_weather_to, 0, _weather_layers.size() - 1)]
	if _weather_t >= 1.0 or a == b:
		return b
	return LightBlend.lerp_keys(a, b, _smooth(_weather_t))


func _current_grade() -> LightKey:
	var a: LightKey = _grade_key(_grade_from)
	var b: LightKey = _grade_key(_grade_to)
	if _grade_t >= 1.0 or a == b:
		return b
	return LightBlend.lerp_keys(a, b, _smooth(_grade_t))


## Grades 1-3 exist; 4-6 are authored in M3-03 and use grade 3 until then.
func _grade_key(level: float) -> LightKey:
	return _grades[clampi(roundi(level) - 1, 0, _grades.size() - 1)]


## MOOD-6: a drizzle's day is a touch lighter than its overcast layer; its nights are the overcast night's.
func drizzle_ambient_mul(hour: float) -> float:
	return _day_ambient_mul(hour, Enums.Weather.DRIZZLE, tuning.drizzle_day_ambient_mul)


## LOOK-2: a rainy day is a touch lighter than its layer; its nights are untouched.
func rain_ambient_mul(hour: float) -> float:
	return _day_ambient_mul(hour, Enums.Weather.RAIN, tuning.rain_day_ambient_mul)


## Outdoors a rainy day's light comes from the whole sky: what the sun lost (lit_w_rain) is in the ambient light, not in shadows.
func rain_sky_mul(hour: float) -> float:
	return lerpf(_day_ambient_mul(hour, Enums.Weather.RAIN, tuning.rain_day_sky_mul), 1.0, inside_weight)


## How much brighter the eye sees the day outdoors than its keys alone, by weather; dawn, dusk, night and rooms keep theirs.
func day_exposure(hour: float) -> float:
	var h: Vector4 = tuning.day_exposure_hours
	return lerpf(1.0, weather_mix(tuning.day_exposure), smoothstep(h.x, h.y, hour) * (1.0 - smoothstep(h.z, h.w, hour)))


func _day_ambient_mul(hour: float, weather: int, mul: float) -> float:
	var from_w: float = 1.0 if _weather_from == weather else 0.0
	var to_w: float = 1.0 if _weather_to == weather else 0.0
	var day_w: float = 1.0 - night_glow_weight(hour, tuning)
	return lerpf(1.0, mul, lerpf(from_w, to_w, _smooth(_weather_t)) * day_w)


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _combine(base: LightKey, layer: LightKey, grade: LightKey) -> LightKey:
	var e: LightKey = base.duplicate() as LightKey
	var vis_mul: float = maxf(layer.visibility_mul * grade.visibility_mul, 0.05)
	e.visibility = base.visibility * vis_mul
	e.fog_density = base.fog_density / vis_mul
	e.volumetric_density = base.volumetric_density * layer.volumetric_mul * grade.volumetric_mul / vis_mul
	e.sun_energy = base.sun_energy * layer.sun_energy_mul * grade.sun_energy_mul
	e.moon_energy = base.moon_energy * layer.moon_energy_mul * grade.moon_energy_mul
	e.ambient_energy = base.ambient_energy * layer.ambient_mul * grade.ambient_mul
	e.sky_energy = base.sky_energy * layer.sky_energy_mul * grade.sky_energy_mul
	var fog_dim: float = lerpf(1.0, layer.sky_energy_mul * grade.sky_energy_mul, tuning.fog_follows_sky)
	e.fog_energy = base.fog_energy * fog_dim
	e.fog_color = base.fog_color.lerp(layer.fog_tint, layer.fog_tint_mix).lerp(grade.fog_tint, grade.fog_tint_mix)
	e.ambient_color = base.ambient_color.lerp(layer.ambient_tint, layer.ambient_tint_mix) \
			.lerp(grade.ambient_tint, grade.ambient_tint_mix)
	e.wind_strength = layer.wind_strength * grade.wind_strength
	return e


func _apply_flash(delta: float) -> void:
	if _flash_t >= 1.0:
		return
	_flash_t = minf(_flash_t + delta / _flash_duration, 1.0)
	var level: float = flash_level()
	sun.visible = true
	sun.light_energy += _flash_strength * level
	sun.light_color = sun.light_color.lerp(Color(0.80, 0.88, 1.0), clampf(level, 0.0, 1.0))
	environment.ambient_light_energy += _flash_strength * 0.25 * level


func _write_lights(hour_value: float, eff: LightKey) -> void:
	var s: Vector2 = LightBlend.path_angles(hour_value, tuning.sun_rise_hour, tuning.sun_set_hour,
			tuning.sun_azimuth_rise_deg, tuning.sun_azimuth_set_deg,
			tuning.sun_max_elevation_deg, tuning.sun_min_elevation_deg)
	var m: Vector2 = LightBlend.path_angles(hour_value, tuning.moon_rise_hour, tuning.moon_set_hour,
			tuning.moon_azimuth_rise_deg, tuning.moon_azimuth_set_deg,
			tuning.moon_max_elevation_deg, tuning.moon_min_elevation_deg)
	last_sun_elevation_deg = s.y
	last_moon_elevation_deg = m.y
	_aim(sun, LightBlend.direction(s.x, s.y))
	_aim(moon, LightBlend.direction(m.x, m.y))
	sun.light_color = eff.sun_color
	sun.light_energy = eff.sun_energy
	moon.light_color = eff.moon_color
	moon.light_energy = eff.moon_energy
	# Only one body casts shadows at a time; the share fades one into the other (no pop at dusk).
	var total: float = eff.sun_energy + eff.moon_energy
	var sun_share: float = 0.0 if total <= 0.00001 else eff.sun_energy / total
	_shadow_state(sun, sun_share, eff.sun_energy)
	_shadow_state(moon, 1.0 - sun_share, eff.moon_energy)
	var haze: float = moon_haze_weight(hour_value)
	moon.light_volumetric_fog_energy = 1.0 + tuning.moon_haze * haze
	environment.volumetric_fog_anisotropy = lerpf(FOG_ANISOTROPY, tuning.moon_haze_forward, haze)


## 0-1: how much of the moon's glow in the mist is shown: all of it on a moonlit night, a share on the others. A combat mist
## and an ambush's darkness keep the air they were tuned in.
func moon_haze_weight(hour_value: float) -> float:
	var moon_share: float = lerpf(tuning.moon_haze_dark, 1.0, moonlit_weight())
	var open_air: float = (1.0 - combat_mist_strength()) * (1.0 - _darkness_amount())
	return night_glow_weight(hour_value, tuning) * weather_mix(tuning.moon_haze_weather) * moon_share * open_air


func _shadow_state(light: DirectionalLight3D, share: float, energy: float) -> void:
	var on: bool = energy > tuning.light_off_energy
	light.visible = on
	light.shadow_enabled = on and share > 0.02
	light.shadow_opacity = clampf(share, 0.0, 1.0)


static func _aim(light: DirectionalLight3D, towards: Vector3) -> void:
	var up: Vector3 = Vector3.UP if absf(towards.y) < 0.99 else Vector3.RIGHT
	light.global_transform = Transform3D(Basis.looking_at(-towards, up), light.global_transform.origin)


## 0-1: how much the far fog follows the sky at `hour_value` (dawn window of the tuning).
static func fog_match_weight(hour_value: float, t: LightTuning) -> float:
	var r: float = maxf(t.fog_match_ramp_h, 0.01)
	var up: float = clampf((hour_value - t.fog_match_hour_in) / r, 0.0, 1.0)
	var down: float = clampf((t.fog_match_hour_out - hour_value) / r, 0.0, 1.0)
	return _smooth(minf(up, down))


## 0-1: how much of the pale morning far fog shows. It comes in with the dawn window and stays past its end.
static func fog_pale_weight(hour_value: float, t: LightTuning, from_hour: float = -1.0) -> float:
	var start: float = t.fog_match_hour_in if from_hour < 0.0 else from_hour
	var up: float = clampf((hour_value - start) / maxf(t.fog_pale_ramp_h, 0.01), 0.0, 1.0)
	var down: float = clampf((t.fog_match_hour_out + t.fog_pale_tail_h - hour_value) / maxf(t.fog_pale_tail_h, 0.01), 0.0, 1.0)
	return _smooth(minf(up, down))


## 0-1: the dawn window of fog weather: it starts later than the clear one and ends with it.
static func fog_weather_dawn_weight(hour_value: float, t: LightTuning) -> float:
	var up: float = clampf((hour_value - t.fog_weather_dawn_hour_in) / maxf(t.fog_weather_dawn_ramp_h, 0.01), 0.0, 1.0)
	var down: float = clampf((t.fog_match_hour_out - hour_value) / maxf(t.fog_match_ramp_h, 0.01), 0.0, 1.0)
	return _smooth(minf(up, down))


## 0-1: the hour before fog weather's dawn: the key's fog light already rises while the sky is still covered.
static func fog_predawn_weight(hour_value: float, t: LightTuning) -> float:
	var lead_h: float = maxf(t.fog_weather_dawn_hour_in - t.fog_match_hour_in, 0.01)
	var up: float = clampf((hour_value - t.fog_match_hour_in) / lead_h, 0.0, 1.0)
	var off: float = clampf((hour_value - t.fog_weather_dawn_hour_in) / maxf(t.fog_weather_dawn_ramp_h, 0.01), 0.0, 1.0)
	return _smooth(up) * (1.0 - _smooth(off))


## 0-1: how much of a moonlit night's look is shown (LOOK-6): a moonlit night by MoonRules, clear weather only, in the hours
## of the night glow, taken away by a combat mist and an ambush's darkness.
func moonlit_weight() -> float:
	var night: float = night_glow_weight(_hour, tuning)
	if night <= 0.0 or not MoonRules.shows(Game.state.valley.world_seed, Game.state.time.day, _hour, Clock.tuning.day_start_hour):
		return 0.0
	var clear: float = weather_mix(PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0]))
	return night * clear * (1.0 - combat_mist_strength()) * (1.0 - _darkness_amount())


## 0-1: how far an ambush's darkness (AmbushDarkness) is down.
func _darkness_amount() -> float:
	if not is_inside_tree():
		return 0.0
	var dark: AmbushDarkness = get_tree().get_first_node_in_group(AmbushDarkness.GROUP) as AmbushDarkness
	return dark.amount if dark != null else 0.0


## 0-1: how much of the fog weather is shown now (follows the weather cross-fade).
func fog_weather_weight() -> float:
	var to_w: float = 1.0 if _weather_to == Enums.Weather.FOG else 0.0
	return lerpf(_fog_from_w, to_w, _smooth(_weather_t))


## A number per weather (by Enums.Weather) for the weather shown now, following its cross-fade.
func weather_mix(by_weather: PackedFloat32Array) -> float:
	var n: int = by_weather.size() - 1
	return lerpf(by_weather[clampi(_weather_from, 0, n)], by_weather[clampi(_weather_to, 0, n)], _smooth(_weather_t))


## 0-1: strength of the combat mist (AmbushMist) that is up; 0 without one.
func combat_mist_strength() -> float:
	if not is_inside_tree():
		return 0.0
	var mist: AmbushMist = get_tree().get_first_node_in_group(AmbushMist.GROUP) as AmbushMist
	return mist.strength if mist != null else 0.0


func _write_environment(eff: LightKey) -> void:
	var env: Environment = environment
	sky_material.sky_top_color = eff.sky_top_color
	sky_material.sky_horizon_color = eff.sky_horizon_color
	sky_material.ground_horizon_color = eff.sky_horizon_color
	sky_material.ground_bottom_color = eff.sky_horizon_color * 0.5
	sky_material.sky_energy_multiplier = eff.sky_energy
	env.ambient_light_color = eff.ambient_color
	env.ambient_light_energy = eff.ambient_energy
	env.tonemap_exposure = eff.exposure
	# Black and white except blood and fire (MOOD-1). No other saturation is applied on top: one grade only.
	env.adjustment_enabled = mood.strength > 0.0
	env.adjustment_saturation = 1.0
	env.adjustment_color_correction = MoodGrade.texture_for(_hour, mood, inside_weight) if mood.strength > 0.0 else null
	env.fog_enabled = fog_on
	var fog_c: Color = eff.fog_color
	var fog_e: float = eff.fog_energy
	# Fog weather's share of the values below; a combat mist was tuned on the plain ones, so it takes the share away.
	var fog_w: float = fog_weather_weight() * (1.0 - combat_mist_strength())
	var fog_dawn_w: float = fog_weather_dawn_weight(_hour, tuning)
	var match_w: float = lerpf(fog_match_weight(_hour, tuning), pow(fog_dawn_w, tuning.fog_dawn_match_power), fog_w)
	# fog weather has its own, later dawn: no pale far fog before it
	var pale_w: float = lerpf(fog_pale_weight(_hour, tuning), fog_pale_weight(_hour, tuning, tuning.fog_weather_dawn_hour_in), fog_w)
	if pale_w > 0.0 and fog_e > 0.0001:
		# Far fog (the backdrop ring is fully fogged) follows the sky just above the ridges at dawn, so the ridges
		# read as distant mountains slightly darker than the sky instead of a flat lid.
		var sky_c: Color = eff.sky_horizon_color.lerp(eff.sky_top_color, tuning.fog_match_elevation)
		var target: Color = sky_c * (eff.sky_energy * tuning.fog_match_gain)
		var mixed: Color = (eff.fog_color * fog_e).lerp(target, match_w)
		var split: float = maxf(maxf(mixed.r, maxf(mixed.g, mixed.b)), 0.0001)
		# Split into colour and energy, the engine (which linearises the colour only) shows a paler far fog than the plain
		# one: the approved morning. It comes and goes in linear light, so it starts and ends without a step (MOOD-2).
		var pale: Color = Color(mixed.r / split, mixed.g / split, mixed.b / split).srgb_to_linear() * split
		var far: Color = (eff.fog_color.srgb_to_linear() * fog_e).lerp(pale, pale_w)
		fog_e = maxf(maxf(far.r, maxf(far.g, far.b)), 0.0001)
		fog_c = Color(far.r / fog_e, far.g / fog_e, far.b / fog_e, 1.0).linear_to_srgb()
	env.fog_sky_affect = lerpf(tuning.fog_sky_affect, tuning.fog_match_sky_affect, match_w)
	env.fog_light_color = fog_c
	env.fog_light_energy = fog_e * lerpf(1.0, tuning.fog_predawn_light_mul, fog_w * fog_predawn_weight(_hour, tuning))
	# Depth fog (not the exponential wall): the key's visibility is where the fog is about half; it is complete
	# at visibility * fog_end_mult. eff.fog_density stays 4 / visibility for the tools that probe it.
	env.fog_depth_begin = eff.visibility * tuning.fog_begin_frac
	env.fog_depth_end = eff.visibility * tuning.fog_end_mult
	env.fog_depth_curve = tuning.fog_curve
	env.fog_density = tuning.fog_max
	_write_night_glow(env, eff)
	env.volumetric_fog_enabled = fog_on
	var thin_w: float = fog_w * fog_dawn_w
	env.volumetric_fog_density = eff.volumetric_density * tuning.volumetric_scale * lerpf(1.0, tuning.fog_dawn_volumetric_mul, thin_w)
	env.volumetric_fog_sky_affect = lerpf(1.0, tuning.fog_dawn_volumetric_sky, fog_w * minf(fog_dawn_w * tuning.fog_dawn_sky_lead, 1.0))
	env.volumetric_fog_albedo = eff.fog_color
	env.volumetric_fog_emission_energy = 0.0
	env.volumetric_fog_ambient_inject = tuning.volumetric_ambient_inject


## 0-1: how much of the night's glow (MOOD-2) the hour asks for.
static func night_glow_weight(hour_value: float, t: LightTuning) -> float:
	var h: float = fposmod(hour_value, 24.0)
	if h >= 12.0:
		return smoothstep(t.night_glow_in_from, t.night_glow_in_to, h)
	return 1.0 - smoothstep(t.night_glow_out_from, t.night_glow_out_to, h)


## The weather's share of the glow, following its cross-fade. Fog weather has none: its night is its own air, and VIS-2
## holds that nothing far stands paler than the sky it covers.
func _glow_weather_mul() -> float:
	return weather_mix(tuning.night_glow_weather)


## MOOD-2: the far fog and the foot of the sky turn a pale cold grey at night. A combat mist keeps the night it was tuned on.
## The fog light is blended in linear light, as the engine uses it (the colour is linearised, then times the energy), so
## the glow comes and goes with no step.
func _write_night_glow(env: Environment, eff: LightKey) -> void:
	var time_w: float = night_glow_weight(_hour, tuning) * (1.0 - combat_mist_strength())
	var share: float = _glow_weather_mul()
	var w: float = time_w * share
	if w <= 0.0:
		return
	var plain: Color = env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	# the full night's colour is chosen as display colour (rain and storm: part of the way to the glow), faded out toward no share
	var night: Color = (env.fog_light_color * env.fog_light_energy).lerp(_shadow_tinted(tuning.night_glow_color), share).srgb_to_linear()
	night = plain.lerp(night, minf(share / tuning.night_glow_full_share, 1.0))
	var fog: Color = plain.lerp(night, time_w)
	fog.a = 1.0
	env.fog_light_color = fog.linear_to_srgb()
	env.fog_light_energy = 1.0
	var sky: Color = eff.sky_horizon_color.lerp(_shadow_tinted(tuning.night_glow_sky), w)
	sky.a = 1.0
	sky_material.sky_horizon_color = sky
	sky_material.ground_horizon_color = sky
	var vis: float = eff.visibility / maxf(_base_visibility, 1.0)
	env.fog_depth_begin = lerpf(env.fog_depth_begin, tuning.night_fog_begin_m * vis, w)
	env.fog_depth_end = lerpf(env.fog_depth_end, tuning.night_fog_end_m * vis, w)
	env.fog_depth_curve = lerpf(tuning.fog_curve, tuning.night_fog_curve, w)
	env.fog_density = lerpf(tuning.fog_max, tuning.night_fog_max, w)


## The Shadow grade's fog tint on the glow, at the glow's own brightness.
func _shadow_tinted(c: Color) -> Color:
	if _shown_grade == null or _shown_grade.fog_tint_mix <= 0.0:
		return c
	var t: Color = _shown_grade.fog_tint * (c.get_luminance() / maxf(_shown_grade.fog_tint.get_luminance(), 0.001))
	return c.lerp(t, _shown_grade.fog_tint_mix)


## LOOK-6: the moon in the sky stands where its light comes from.
func _write_sky_moon() -> void:
	var at: Vector3 = moon.global_basis.z
	sky_moon = Vector4(at.x, at.y, at.z, SkyDome.moon_shown(moonlit_weight(), lerpf(_grade_from, _grade_to, _smooth(_grade_t))))
	RenderingServer.global_shader_parameter_set(&"g_sky_moon", sky_moon)


## MOOD-6: how bright the sky really seen is beside an overcast noon's, for the water that mirrors it. The exposure
## brightens sky and water alike, so it is not counted.
func _write_sky_water() -> void:
	var lum: float = sky_material.sky_top_color.srgb_to_linear().get_luminance() * sky_material.sky_energy_multiplier
	RenderingServer.global_shader_parameter_set(&"g_sky_water", clampf(lum / tuning.water_sky_noon, 0.0, 1.0))


func _write_globals(hour_value: float, layer: LightKey) -> void:
	RenderingServer.global_shader_parameter_set(&"g_time_of_day", hour_value)
	if grass != null:
		grass.set_hour(hour_value)
	RenderingServer.global_shader_parameter_set(&"g_shadow_level", lerpf(_grade_from, _grade_to, _smooth(_grade_t)))
	var angle: float = hour_value * tuning.wind_drift_per_hour + 0.7 * sin(hour_value * 2.3)
	var strength: float = tuning.base_wind_strength * layer.wind_strength
	_wind = Vector3(cos(angle), 0.0, sin(angle)) * strength
	RenderingServer.global_shader_parameter_set(&"g_wind", _wind)
	LeafGreen.apply(LeafGreen.weight(hour_value, _wetness, leaf), leaf)
	OutdoorPaint.apply(1.0 - inside_weight if _overrides.is_empty() else 0.0, mood)      # the Dream keeps its own look
	# LORE-5: white frost before a dry dawn; none while it rains or drizzles (by Enums.Weather) or the ground is wet
	frost = AutumnFrost.amount(hour_value, _wetness, weather_mix(PackedFloat32Array([0.0, 0.0, 1.0, 1.0, 1.0])), autumn)
	RenderingServer.global_shader_parameter_set(&"g_frost", frost)


func _build_environment() -> void:
	if world_environment == null:
		world_environment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if sun == null:
		sun = get_node_or_null("Sun") as DirectionalLight3D
	if moon == null:
		moon = get_node_or_null("Moon") as DirectionalLight3D
	environment = Environment.new()
	var sky: Sky = Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sun_angle_max = 0.0
	sky_material.sun_curve = 0.0
	_sky_dome = SkyDome.new()
	sky.sky_material = _sky_dome.material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_sky_affect = tuning.fog_sky_affect
	environment.fog_aerial_perspective = tuning.fog_aerial_perspective
	environment.volumetric_fog_length = tuning.volumetric_length
	environment.volumetric_fog_gi_inject = 0.0
	environment.ssao_enabled = true
	environment.ssao_radius = tuning.ssao_radius
	environment.ssao_intensity = tuning.ssao_intensity
	environment.ssil_enabled = quality_high
	environment.ssil_radius = tuning.ssil_radius
	environment.ssil_intensity = tuning.ssil_intensity
	environment.sdfgi_enabled = false
	_write_ssr()
	world_environment.environment = environment
	for light: DirectionalLight3D in [sun, moon]:
		light.light_angular_distance = SUN_ANGLE_DEG if light == sun else 0.5
		light.directional_shadow_max_distance = tuning.sun_shadow_max_distance
		light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		light.shadow_caster_mask &= ~SMALL_THINGS_LAYER
