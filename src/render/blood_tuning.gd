class_name BloodTuning
extends Resource
## Numbers of the blood effects (BloodFx, shaders/blood_decal.gdshader, shaders/inc/blood.gdshaderinc).
## content/light/blood_tuning.tres. art-direction.md 10: wet red for 120 s, then dried brown; rain erases it outdoors.

## Gore presets (one value for the human to try; project setting `sfsr/gore/blood_preset`, or BloodFx.set_preset()):
## RESTRAINED = a small spray, few droplets, no jet; STANDARD = art-direction.md 10 (default); HEAVY = more of everything.
enum Preset { RESTRAINED, STANDARD, HEAVY }
const PRESET_SETTING: String = "sfsr/gore/blood_preset"


## A copy of `base` with the preset's numbers applied (STANDARD returns an untouched copy).
static func with_preset(base: BloodTuning, preset: Preset) -> BloodTuning:
	var t: BloodTuning = base.duplicate() as BloodTuning
	var km: PackedVector3Array = t.kind_mult.duplicate()
	if preset == Preset.RESTRAINED:
		t.spurt_count_max = 18
		t.spurt_count_min = 6
		t.mist_count_max = 8
		t.droplet_rays_max = 3
		t.droplet_rays_min = 1
		t.decal_size_max_m = 0.3
		t.spurt_scale_max = 0.016
		t.spurt_speed_max = 3.5
		t.jet_enabled = false
		t.spray_interval_s = 0.4
		km[3] = Vector3(0.6, 0.5, 0.5)
		t.kind_mult = km
	elif preset == Preset.HEAVY:
		t.spurt_scale_min = 0.016
		t.spurt_scale_max = 0.03
		t.droplet_rays_max = 16
		t.decal_size_max_m = 0.9
		t.jet_life_s = 0.8
		t.jet_speed_min = 4.5
		t.jet_speed_max = 7.5
		t.jet_scale_max = 0.024
		t.jet_spread_deg = 4.0
		t.spray_interval_s = 0.14
		t.mist_count_max = 40
		km[3] = Vector3(2.0, 1.6, 2.2)
		t.kind_mult = km
	return t


# ---- decals
@export var max_decals: int = 256                    # pooled ring: the oldest is recycled; at most 200 are in view (art-direction.md 9: 200 in view, pool of 256)
@export var tick_s: float = 0.25                     # drying and washing are stepped at this interval
@export var wet_s: float = 120.0                     # glossy and red for this long
@export var dry_s: float = 60.0                      # then dries to dark matte over this long
@export var wash_full_rain_s: float = 40.0           # seconds of full rain until an exposed decal is gone
@export var rain_gate_low: float = 0.35              # washing water below this washes nothing (damp ground)
@export var rain_gate_high: float = 0.9              # and at or above this washes at the full rate
@export var shelter_ray_m: float = 14.0              # the upward ray that decides "under a roof"
@export var decal_lift_m: float = 0.012              # quad offset along the normal against z-fighting
@export var decal_size_min_m: float = 0.07
@export var decal_size_max_m: float = 0.6
@export var world_mask: int = 33                     # Layers.WORLD | Layers.DOOR

# ---- hit effect (severity 0..1 scales the counts)
@export var spurt_scale_min: float = 0.012          # droplets are tiny: most are a fraction of this (blood_drop.gdshader size skew)
@export var spurt_scale_max: float = 0.022
@export var spurt_size_skew: float = 5.0              # blood_drop.gdshader: higher = more of the drops are a tenth of spurt_scale
@export var spurt_glint: float = 0.35                 # blood_drop.gdshader: how much of the light a drop mirrors (a mirrored sky turns it grey)
@export var body_drop_rays_mult: float = 2.0           # droplets traced to the ground for a blow on a skinned body, times droplet_rays
@export var light_burst_severity_max: float = 0.5     # a light blow that does not kill throws at most as much as this severity
@export var burst_out_frac: float = 0.6               # a burst leaves along the swing, over the skin, and this much out of it
@export var burst_up_frac: float = 0.25               # ... and this much up
@export var spurt_count_min: int = 12
@export var spurt_count_max: int = 64
@export var spurt_speed_min: float = 2.0
@export var spurt_speed_max: float = 5.0
@export var spurt_life_s: float = 0.4                 # a droplet lives this long (short: it falls fast, then the decal takes over)
@export var drip_life_s: float = 0.9
@export var mist_life_s: float = 0.5
@export var particle_gravity: float = 16.0             # m/s2 pulling spurts and drips down (faster than real: reads as heavy liquid)
@export var droplet_streak: float = 1.6                # length / width of a droplet streak along its velocity
@export var spurt_spread_deg: float = 24.0
@export var mist_count_min: int = 6
@export var mist_count_max: int = 38
@export var drip_count_min: int = 1
@export var drip_count_max: int = 6
@export var droplet_rays_min: int = 2                # ballistic droplets traced to the ground and walls per hit
@export var droplet_rays_max: int = 8
@export var trace_steps: int = 12
@export var trace_dt: float = 0.1
## Per kind (SLASH, PIERCE, BLUNT, STUMP): x spurt, y mist, z droplet decals.
@export var kind_mult: PackedVector3Array = PackedVector3Array([Vector3(1.0, 1.0, 1.0), Vector3(0.55, 0.5, 0.6), Vector3(0.3, 1.5, 0.5), Vector3(1.5, 1.2, 1.4)])
@export var pool_size_min_m: float = 0.5               # BloodFx.pool(): a body bleeding out, diameter of the decal (x radius)
@export var jet_enabled: bool = true                  # false: a stump does not spray a jet (restrained preset)
@export var jet_life_s: float = 0.45                  # arterial jet (severed stumps): a stream of droplets over this long
@export var jet_spread_deg: float = 2.5
@export var jet_streak: float = 7.0
@export var jet_speed_min: float = 3.6
@export var jet_speed_max: float = 5.8
@export var jet_scale_min: float = 0.012
@export var jet_scale_max: float = 0.02
@export var reduced_gore_scale: float = 0.4          # reduced gore: severity is multiplied by this (fewer droplets), darker, no jets
@export var pool_radius_max_m: float = 0.9             # BloodFx.pool(): the largest radius asked for is clamped to this
@export var pool_rim_probe: float = 0.8                # the ground is probed at this fraction of the pool radius, four ways round
@export var pool_rim_slack_m: float = 0.15             # a probe that lands more than this above the pool plane hit a body or a crate: ignored
@export var pool_lift_max_m: float = 0.08              # the whole pool rides at most this far above the surface so bumps never poke through
@export var pool_grow_s: float = 4.0                  # a pool under a corpse grows from a spot to full size over this long (3-5 s)
@export var splash_elong_max: float = 2.6              # a droplet landing at a slant makes a splash this much longer than wide
@export var burst_pool: int = 8
@export var spray_interval_s: float = 0.22           # a stump sprays a burst this often, weaker each time

# ---- stains on skin, cloth and weapons
@export var max_stained: int = 128
@export var weapon_fade_s: float = 60.0              # blood on a held weapon wipes off by itself over this long (full coat)
@export var stain_max_amount: float = 1.0

# ---- wounds on skin and cloth (BloodFx.stain_at, master_skin splats)
@export var splat_radius_min_m: float = 0.03           # a light hit
@export var splat_radius_max_m: float = 0.1            # a heavy one (amount 1.0)
@export var splat_mesh_frac: float = 0.1                # a wound is at most this fraction of the mesh's longest side across (its spatter and soak reach 2.6x)
@export var splat_tall_mesh_m: float = 1.0              # a mesh at least this tall is a whole body (head, hood and hair are part of it)
@export var splat_head_zone: float = 0.82               # wounds above this fraction of a body mesh's height are on the head
@export var splat_head_radius_m: float = 0.03           # a head wound is at most this big: a patch on the hood, not a soak
@export var splat_head_heavy_radius_m: float = 0.06     # ... and this big for a heavy blow or a killing one
@export var splat_reach_m: float = 0.05                 # a mesh takes a splat when the point is within this of its bounds
@export var splat_merge_m: float = 0.05                # a new wound this close to an old one feeds it instead of taking a slot
@export var splat_run_s: float = 25.0                  # the run-down keeps lengthening for this long
@export var actor_wash_full_rain_s: float = 90.0       # seconds of full rain until fresh blood is off an exposed actor
@export var actor_wash_dried_k: float = 0.25           # dried blood washes at this fraction of the rate
@export var actor_shelter_check_s: float = 3.0         # an upward ray this often per stained actor
@export var actor_shelter_ray_m: float = 6.0
