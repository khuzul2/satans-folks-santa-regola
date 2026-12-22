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
@export var lamp_max_shadows: int = 6
@export var lamp_shadow_dual: bool = true            # omni lamp shadows use two paraboloid passes, not a six-face cube (draw calls at night)
@export var lamp_fade_s: float = 0.5
@export var lamp_rescan_s: float = 0.25
@export var lamp_hysteresis: float = 0.85            # a lamp that holds a shadow slot counts as this much nearer


# Set dressing the RENDER role fixes at run time on generated meshes (InnDressing).
@export var hearth_flicker_amount: float = 0.16       # share of the hearth light that flickers
@export var hearth_flicker_hz: float = 7.0
@export var hearth_flame_intensity: float = 1.7
@export var hearth_embers: int = 14
@export var hearth_glow_alpha: float = 0.32            # soft additive glow over the flames
@export var hearth_smoke: int = 8
@export var hearth_smoke_life_s: float = 3.0
@export var hearth_smoke_alpha: float = 0.16
@export var hearth_ember_life_s: float = 1.7
@export var mirror_albedo: Color = Color(0.13, 0.135, 0.13, 1.0)   # tarnished: it must not shine white
@export var mirror_roughness: float = 0.55
