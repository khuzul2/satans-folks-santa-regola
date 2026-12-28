class_name LightTuning
extends Resource
## Numbers of the light system that are not part of a LightKey (content/light/light_tuning.tres).

@export var sun_rise_hour: float = 6.0
@export var sun_set_hour: float = 19.0
@export var sun_max_elevation_deg: float = 50.0
@export var sun_min_elevation_deg: float = 3.0
@export var sun_azimuth_rise_deg: float = 90.0       # compass: 0 = north (-Z), 90 = east
@export var sun_azimuth_set_deg: float = 270.0
@export var moon_rise_hour: float = 18.5
@export var moon_set_hour: float = 29.5              # 05:30 next day
@export var moon_max_elevation_deg: float = 48.0
@export var moon_min_elevation_deg: float = 4.0
@export var moon_azimuth_rise_deg: float = 100.0
@export var moon_azimuth_set_deg: float = 255.0
@export var sun_shadow_max_distance: float = 90.0
@export var weather_fade_s: float = 20.0             # real seconds of the weather cross-fade
@export var shadow_fade_s: float = 6.0               # real seconds of the Shadow-grade cross-fade
@export var light_off_energy: float = 0.002          # below this a directional light is hidden
@export var base_wind_strength: float = 0.35
@export var wind_drift_per_hour: float = 0.6         # radians of wind direction swing per in-game hour
@export var volumetric_length: float = 96.0
@export var volumetric_ambient_inject: float = 0.5
@export var water_sky_noon: float = 0.47            # MOOD-6: linear luminance of the upper sky at a rainy noon: water mirrors it in full
@export var fog_sky_affect: float = 0.25            # the sky keeps its own gradient; only the far hills sink into the fog
@export var fog_begin_frac: float = 0.04             # depth fog starts at this share of the visibility key ...
@export var fog_end_mult: float = 2.2                # ... and is complete at visibility * this (the key is where it is about half)
@export var fog_curve: float = 1.9                   # > 1: near and mid range stay clear, the far range thickens
@export var fog_max: float = 0.86                    # the fog never reaches a full wall: far hills stay as darker shapes
@export var volumetric_scale: float = 0.5            # volumetric fog is local mood, the depth fog carries the range
@export var fog_follows_sky: float = 1.0             # 0-1: how much the weather's sky dimming also dims the fog light (fog never outshines the lit ground)
@export var fog_match_hour_in: float = 3.0            # the far fog takes the sky's own colour in this window (dawn): ridges never form a lid
@export var fog_match_hour_out: float = 9.5
@export var fog_match_ramp_h: float = 2.0
@export var fog_pale_ramp_h: float = 1.0             # the pale morning far fog comes in over this, from fog_match_hour_in
@export var fog_pale_tail_h: float = 1.0             # and fades out over this after fog_match_hour_out
@export var fog_match_elevation: float = 0.7          # 0 = sky horizon colour, 1 = sky top colour: the sky seen just above the backdrop ridges
@export var fog_match_gain: float = 0.77              # < 1: the ridges sit a little darker than the sky behind them
@export var fog_match_sky_affect: float = 0.85       # inside the window the sky also takes the fog, so the ridges melt into it
@export var fog_aerial_perspective: float = 0.0
# Fog weather only (scaled by the weather cross-fade, off under a combat mist). At dawn the unlit volumetric fog
# blackened the sky more than what stood before it, so far roofs and trees showed pale against it.
@export var fog_weather_dawn_hour_in: float = 4.0     # fog weather's dawn starts here: until then it keeps the night's air and halos
@export var fog_weather_dawn_ramp_h: float = 1.0      # hours to come in fully; it goes out with the dawn window (fog_match_hour_out)
@export var fog_predawn_light_mul: float = 0.25       # from the clear dawn's start the depth fog is dimmed to this, until fog dawn takes over
@export var fog_dawn_match_power: float = 2.0         # the pale sky colour comes in after the thinning (the fog dawn weight to this power)
@export var fog_dawn_sky_lead: float = 2.0            # the sky is bare this many times sooner than the air thins
@export var fog_dawn_volumetric_sky: float = 0.25     # at dawn the volumetric fog covers the sky only this much
@export var fog_dawn_volumetric_mul: float = 0.08     # and it is this much thinner: the depth fog carries the thickness
@export var ssao_radius: float = 1.5
@export var ssao_intensity: float = 2.0
@export var ssil_radius: float = 4.0
@export var ssil_intensity: float = 1.0
# Screen-space reflections (what puddles mirror); on or off and the step count come from the Graphics level.
@export_range(0.0, 2.0) var ssr_fade_in: float = 0.05           # how soon a reflection fades in along its ray
@export_range(0.0, 8.0) var ssr_fade_out: float = 1.0           # how soon it fades out towards the ray's end
@export_range(0.01, 4.0) var ssr_depth_tolerance: float = 0.5   # metres: how thick the depth buffer's surfaces count as
@export var lamp_shadow_far_m: float = 120.0       # a lamp farther from the camera than its own range plus this takes no shadow slot
@export var lamp_shadow_min_energy: float = 0.2      # a faint point (MOOD-3) or a lamp that is off takes no shadow slot
@export var lamp_shadow_dual: bool = true            # omni lamp shadows use two paraboloid passes, not a six-face cube (draw calls at night)
@export var lamp_fade_s: float = 0.5
@export var lamp_rescan_s: float = 0.25
@export var lamp_hysteresis: float = 0.85            # a lamp that holds a shadow slot counts as this much nearer


# Set dressing the RENDER role fixes at run time on generated meshes (InnDressing).
@export var hearth_flicker_amount: float = 0.4        # the most the hearth light leaves its value by (FlameMotion)
@export var hearth_flame_intensity: float = 1.7
@export var hearth_embers: int = 14
@export var hearth_glow_alpha: float = 0.32            # soft additive glow over the flames
@export var hearth_halo_alpha: float = 0.16            # the same over a hearth with a built inside, wider and without a rim
@export var hearth_heart_share: float = 0.22           # of the hearth lamp's energy: a small light inside the flames, on the fireplace alone
@export var hearth_smoke: int = 8
@export var hearth_smoke_life_s: float = 3.0
@export var hearth_smoke_alpha: float = 0.16
@export var hearth_ember_life_s: float = 1.7
@export var mirror_albedo: Color = Color(0.13, 0.135, 0.13, 1.0)   # tarnished: it must not shine white
@export var mirror_roughness: float = 0.55

# MOOD-2: a low pale glow behind the mist at night. The depth fog begins well out, so near ground and figures stay dark, and
# thickens into a cold grey that far trees and figures stand against. The ambient light is not touched.
@export var night_glow_in_from: float = 19.0         # the glow comes in between these hours ...
@export var night_glow_in_to: float = 20.5
@export var night_glow_out_from: float = 4.0         # ... and is gone before the dawn fog has its own colour
@export var night_glow_out_to: float = 5.2
@export var night_glow_color: Color = Color(0.139, 0.139, 0.143)     # the far fog
@export var night_glow_full_share: float = 0.4    # a weather share from here up takes its full fog colour; below, it fades out
@export var night_glow_sky: Color = Color(0.161, 0.161, 0.167)     # the sky at the horizon: never darker than the far fog before it
@export var night_fog_begin_m: float = 15.0          # clear weather; the weather's visibility factor scales both
@export var night_fog_end_m: float = 72.0
@export var night_fog_curve: float = 1.0
@export var night_fog_max: float = 0.92
@export var night_glow_weather: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.7, 0.4, 1.0])    # by Enums.Weather: clear, fog, rain, storm, drizzle
## The moon shines through the mist from behind: against it the trees stand black. A share of the volumetric fog's own light;
## the ground takes no more of the moon than before.
@export var moon_haze: float = 0.0                  # the moon's extra light in the air on a clear night
@export var moon_haze_forward: float = 0.2          # how much of it goes on toward the eye (anisotropy; 0.2 = the engine's own)
@export var moon_haze_dark: float = 0.4             # its share on the nights that are not moonlit (LOOK-6, about two in three)
@export var moon_haze_weather: PackedFloat32Array = PackedFloat32Array([1.0, 0.1, 0.25, 0.1, 0.5])    # by Enums.Weather, as above
# LOOK-7: clouds by day instead of the plain gradient (shaders/valley_sky.gdshader); none at night.
@export var cloud_day_in_from: float = 6.5           # the clouds grow from their dawn share to the full between these hours ...
@export var cloud_day_in_to: float = 8.5
@export var cloud_day_out_from: float = 16.5         # ... and fall to the dusk share between these
@export var cloud_day_out_to: float = 18.5
@export var cloud_twilight: float = 0.45             # their share at dawn and dusk
@export var cloud_depth: float = 3.0                # how strongly the clouds stand out: 1 as they were photographed, more against the haze before them
@export var cloud_step_h: float = 0.05               # the clouds move in steps of this many game hours ...
@export var cloud_turns_per_hour: float = 0.008      # ... this share of a whole turn round the valley per game hour
@export var cloud_noon_turn: float = 0.154           # at noon the brightest part of the cover stands in the south, before the sun
@export var rain_day_ambient_mul: float = 1.0      # LOOK-2: ambient light of a rainy day against the rain layer; never at night
@export var rain_day_sky_mul: float = 1.0          # the same again outdoors only: the light of a sky full of rain comes from everywhere
@export var drizzle_day_ambient_mul: float = 1.0   # MOOD-6: ambient light of a drizzly day against the overcast layer; never at night
@export var day_exposure: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])      # the outdoor day to the eye, by Enums.Weather, as above
@export var day_exposure_hours: Vector4 = Vector4(7.0, 9.0, 16.0, 18.0)     # it comes and goes between these hours; dusk has its own (lit_dusk)
