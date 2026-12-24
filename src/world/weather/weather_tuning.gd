class_name WeatherTuning
extends Resource
## Weather presentation numbers (game-design.md 2, 6; art-direction.md 3). Values live in
## content/rules/weather_tuning.tres. The lamp range multiplier in rain is ClockTuning's.

## Wetness (g_wetness): seconds of rain to reach 1.0, seconds of dry weather to fall back to 0.
@export var wetness_rise_s: float = 0.0
@export var wetness_dry_s: float = 0.0
## Rain, fog and storm layers fade in and out over this many seconds.
@export var intensity_fade_s: float = 0.0
## Drizzle (MOOD-6) wets surfaces up to this and no further: dark ground and some water, less than rain's. It never washes.
@export var drizzle_wetness: float = 0.0

## Rain particles: a box around the camera.
@export var rain_amount: int = 0                 # particle budget (the storm uses all of it)
@export var rain_ratio: float = 0.0              # share of the budget in plain rain (0-1)
@export var rain_half_extent: float = 0.0        # m, half side of the box
@export var rain_height: float = 0.0             # m above the camera
@export var rain_lifetime_s: float = 0.0
@export var rain_speed: float = 0.0              # m/s
@export var storm_speed: float = 0.0
@export var rain_slant_per_wind: float = 0.0     # sideways drift per unit of g_wind
@export var rain_lean: Vector2 = Vector2.ZERO    # world x, z drift per metre of fall, wind or none: slanted streaks (MOOD-6)
@export var rain_streak_length: float = 0.0      # m
@export var rain_streak_width: float = 0.0       # m
@export var rain_alpha: float = 0.0              # drop opacity at night (lit: only what the lamps touch shows)
@export var rain_alpha_day: float = 0.0          # drop opacity in daylight: faint
@export var rain_alpha_night_sky: float = 0.0    # ... by night the same end of the range, as approved (the night sky reaches into it)
@export var storm_ratio: float = 0.0             # share of the budget in a storm
@export var rain_min_px: float = 0.0             # a streak is never drawn thinner than this on screen
@export var rain_far_alpha: float = 0.0          # share of its opacity a far streak keeps
@export var rain_low_quality_share: float = 0.0  # share of the streaks and rings kept on the low quality setting
## Night rain is the approved one: fewer, short, upright streaks. The values above are the day's; between day and night
## (day_window: the night ends over x..y and begins over z..w, in hours; dusk at 18:30 still rains as by day) they blend.
@export var day_window: Vector4 = Vector4.ZERO
@export var rain_night_ratio: float = 0.0        # share of the budget drawn in rain (and, times this, in drizzle)
@export var storm_night_ratio: float = 0.0
@export var rain_night_splash_ratio: float = 0.0 # share of the rings
@export var storm_night_splash_ratio: float = 0.0
@export var rain_day_splash_ratio: float = 0.0   # ... by day, times the drops' share
@export var rain_night_streak_length: float = 0.0
@export var rain_night_streak_width: float = 0.0
@export var rain_near_fade: Vector2 = Vector2.ZERO        # a drop is invisible nearer than x and full from y (m), by day
@export var rain_night_near_fade: Vector2 = Vector2.ZERO
## Drizzle: shorter, finer and slower drops than rain.
@export var drizzle_ratio: float = 0.0
@export var drizzle_speed: float = 0.0           # m/s
@export var drizzle_streak_length: float = 0.0   # m
@export var drizzle_streak_width: float = 0.0    # m
@export var splash_size: float = 0.0             # m
@export var splash_lifetime_s: float = 0.0
@export var splash_per_drop: float = 0.0         # rings per falling drop: they only show on water, so many are needed
@export var splash_alpha: float = 0.0

## Storm: gusts bend the rain and thunder flashes.
@export var gust_period_s: float = 0.0
@export var gust_strength: float = 0.0           # extra slant at the peak of a gust
@export var lightning_min_s: float = 0.0
@export var lightning_max_s: float = 0.0
@export var flash_strength: float = 0.0
@export var flash_duration_s: float = 0.0

## Fog weather: drifting local fog volumes around the camera.
@export var fog_volume_count: int = 0
@export var fog_volume_size: Vector3 = Vector3.ZERO
@export var fog_volume_density: float = 0.0
@export var fog_volume_drift: float = 0.0        # m/s along the wind
@export var fog_volume_albedo: Color = Color.WHITE

## Roof test: a ray this long goes up from the camera on the WORLD layer.
@export var roof_ray_length: float = 0.0
@export var lamp_rescan_s: float = 0.0
