class_name DetectionRules
extends RefCounted
## Stealth and detection (game-design.md 7). Pure: suspicion arithmetic only.

enum Stance { STAND, CROUCH, SPRINT }
enum NoiseKind { CROUCH, WALK, SPRINT, COMBAT, CRANK, SCREAM }

## Guilt inputs as flags (bit set = the fact is true for this observer and moment).
const G_HOSTILE_OR_BEAST: int = 1      # the observer is hostile or a beast
const G_HUNTED: int = 2
const G_TRESPASSING: int = 4
const G_DRAWN_WEAPON_NIGHT: int = 8
const G_BLOODY: int = 16
const G_TRAIT_EXPOSED: int = 32
const G_CURFEW_OUTDOORS: int = 64
const G_CONSECRATED: int = 128         # the player stands on consecrated ground
const G_CHURCH_PRESENT: int = 256      # church people or the Inquisition are the observers
const G_PRIDE_RECENT: int = 512        # Pride ceded within pride_window_s
const G_HOOD_INDOORS: int = 1024

const _G_HIGH_ANY: int = G_HOSTILE_OR_BEAST | G_HUNTED | G_TRESPASSING | G_DRAWN_WEAPON_NIGHT \
		| G_BLOODY | G_TRAIT_EXPOSED | G_CURFEW_OUTDOORS
const _G_HOLY_OR_CHURCH: int = G_CONSECRATED | G_CHURCH_PRESENT


## 1.0, 0.5, 0.25 or 0 (the highest row that applies).
static func guilt(flags: int, total_sin: int, rules: DetectionTuning) -> float:
	var holy: bool = (flags & _G_HOLY_OR_CHURCH) != 0
	if (flags & _G_HIGH_ANY) != 0:
		return rules.guilt_high
	if total_sin >= rules.sin_high_from and holy:
		return rules.guilt_high
	if (flags & G_PRIDE_RECENT) != 0 and (flags & G_CHURCH_PRESENT) != 0:
		return rules.guilt_medium
	if total_sin >= rules.sin_low_from and holy:
		return rules.guilt_low
	if (flags & G_HOOD_INDOORS) != 0:
		return rules.guilt_hood
	return 0.0


static func stance_factor(stance: Stance, rules: DetectionTuning) -> float:
	match stance:
		Stance.CROUCH:
			return rules.stance_crouch
		Stance.SPRINT:
			return rules.stance_sprint
	return rules.stance_stand


## Light level of the player: a lit lantern or torch sets it to at least lit_light_min.
static func player_light(sampled: float, carries_light: bool, rules: DetectionTuning) -> float:
	var l: float = clampf(sampled, 0.0, 1.0)
	return maxf(l, rules.lit_light_min) if carries_light else l


## Light as the observer counts it: floor 0.15, 0.5 within 2 m, beasts smell you within 18 m.
static func effective_light(light: float, distance: float, observer_is_beast: bool, rules: DetectionTuning) -> float:
	if observer_is_beast and distance <= rules.beast_smell_m:
		return 1.0
	var floor_value: float = rules.light_floor
	if distance <= rules.light_floor_near_m:
		floor_value = rules.light_floor_near
	return maxf(light, floor_value)


static func sight_range(is_night: bool, light: float, carries_light: bool, rules: DetectionTuning) -> float:
	if not is_night:
		return rules.sight_range_day
	if carries_light:
		return rules.sight_range_lantern
	return rules.sight_range_night_base + rules.sight_range_night_light * clampf(light, 0.0, 1.0)


## Suspicion gained per second, clamped 0..suspicion_max_gain_per_s.
static func gain_per_s(distance: float, sight: float, eff_light: float, stance_mult: float,
		guilt_value: float, zeal_value: float, rules: DetectionTuning) -> float:
	if sight <= 0.0 or distance >= sight:
		return 0.0
	var raw: float = rules.gain_base_per_s * (1.0 - distance / sight) * eff_light * stance_mult \
			* guilt_value * zeal_value
	return clampf(raw, 0.0, rules.suspicion_max_gain_per_s)


## `applies`: observer is church or Inquisition (anywhere) or stands on consecrated ground.
static func zeal(applies: bool, total_sin: int, exposed_traits: int, pride_recent: bool,
		rules: DetectionTuning) -> float:
	if not applies:
		return 1.0
	var z: float = 1.0
	if total_sin >= rules.zeal_sin_from or exposed_traits > 0:
		z = 1.0 + rules.zeal_per_sin * float(total_sin) + rules.zeal_per_mark * float(exposed_traits)
	if pride_recent:
		z *= rules.pride_zeal_multiplier
	return z


## Cone in degrees: wider by cone_widen_deg_per_sin per point of total sin above 5, max 170.
static func cone_deg(applies: bool, total_sin: int, rules: DetectionTuning) -> float:
	if not applies or total_sin <= rules.cone_widen_from_sin:
		return rules.sight_cone_deg
	var widened: float = rules.sight_cone_deg + rules.cone_widen_deg_per_sin * float(total_sin - rules.cone_widen_from_sin)
	return minf(widened, rules.sight_cone_max_deg)


## Gain applied for dt seconds. Guilt below 1 can lift suspicion to 60 at most.
static func suspicion_after_gain(current: float, gain: float, dt: float, guilt_value: float,
		rules: DetectionTuning) -> float:
	var raised: float = current + gain * dt
	if guilt_value < rules.guilt_high:
		raised = minf(raised, maxf(current, rules.guilt_cap_suspicion))
	return clampf(raised, 0.0, rules.suspicion_alerted)


## -10 per second without stimulus; an alerted Inquisition patrol never falls below 25.
static func suspicion_after_decay(current: float, dt: float, alerted_patrol: bool, rules: DetectionTuning) -> float:
	var lowered: float = maxf(current - rules.decay_per_s * dt, 0.0)
	if alerted_patrol:
		return maxf(lowered, rules.patrol_min_suspicion)
	return lowered


static func alert_state(suspicion: float, rules: DetectionTuning) -> Enums.Alert:
	if suspicion >= rules.suspicion_alerted:
		return Enums.Alert.ALERTED
	if suspicion >= rules.suspicion_investigate:
		return Enums.Alert.INVESTIGATE
	return Enums.Alert.CALM


static func hearing_radius(noise: NoiseKind, rules: DetectionTuning) -> float:
	match noise:
		NoiseKind.CROUCH:
			return rules.hearing_crouch_m
		NoiseKind.WALK:
			return rules.hearing_walk_m
		NoiseKind.SPRINT:
			return rules.hearing_sprint_m
		NoiseKind.COMBAT:
			return rules.hearing_combat_m
		NoiseKind.CRANK:
			return rules.hearing_crank_m
	return rules.hearing_scream_m


static func is_heard(distance: float, radius: float, through_wall: bool, rules: DetectionTuning) -> bool:
	var r: float = radius * rules.wall_hearing_factor if through_wall else radius
	return distance <= r


## A heard noise lifts suspicion to at least the investigate value.
static func suspicion_after_noise(current: float, rules: DetectionTuning) -> float:
	return maxf(current, rules.suspicion_investigate)


## Footsteps alert only if the guilt is above the minimum (0).
static func footsteps_alert(guilt_value: float, rules: DetectionTuning) -> bool:
	return guilt_value > rules.footstep_min_guilt


## Dogs and hens at night react within animal_alarm_m; that is a noise of animal_alarm_noise_m.
static func animal_alarm_noise(is_night: bool, distance: float, rules: DetectionTuning) -> float:
	if is_night and distance <= rules.animal_alarm_m:
		return rules.animal_alarm_noise_m
	return 0.0


## A trait is exposed: observer inside its distance, line of sight, player lit enough (GD 5).
static func trait_exposed(distance: float, exposure_m: float, line_of_sight: bool, light: float,
		hidden_by_clothing: bool, rules: DetectionTuning) -> bool:
	return not hidden_by_clothing and line_of_sight and distance <= exposure_m and light >= rules.trait_light_min
