class_name AudioRules
extends RefCounted
## Pure audio decisions (no nodes, no sound): which ambience layers play at what level, how many drone
## stems for a Shadow, which variant a one-shot picks. Tested without a scene (art-direction.md 11).

const RAIN: StringName = &"cue_bed_rain"
const RAIN_ROOF: StringName = &"cue_bed_rain_roof"
const RAIN_GROUND: StringName = &"cue_bed_rain_ground"
const RUMBLE: StringName = &"cue_drone_rumble"
const DRONE_PREFIX: String = "cue_drone_"
const STORM_BED: StringName = &"cue_bed_storm"
const CROW: StringName = &"cue_crow"
const DOG: StringName = &"cue_dog_bark"


static func drone_id(layer: int) -> StringName:
	return StringName("%s%d" % [DRONE_PREFIX, layer])


static func phase_mix(t: AudioTuning, phase: Enums.Phase) -> Dictionary[StringName, float]:
	match phase:
		Enums.Phase.DAWN:
			return t.mix_dawn
		Enums.Phase.DAY:
			return t.mix_day
		Enums.Phase.DUSK:
			return t.mix_dusk
	return t.mix_night


## Every bed layer id the tuning can ever use (not the drone).
static func bed_ids(t: AudioTuning) -> Array[StringName]:
	var out: Array[StringName] = []
	var tables: Array[Dictionary] = [t.mix_dawn, t.mix_day, t.mix_dusk, t.mix_night,
		t.weather_layers_fog, t.weather_layers_rain, t.weather_layers_storm,
		t.weather_layers_drizzle]
	for table: Dictionary in tables:
		for k: Variant in table:
			var id: StringName = k
			if id == RAIN:
				for r: StringName in [RAIN_ROOF, RAIN_GROUND]:
					if not out.has(r):
						out.append(r)
			elif not out.has(id):
				out.append(id)
	return out


## Target level in dB per bed layer for a phase, weather and listener position (indoors = under a roof).
## Layers that should be silent are present with `silent_db`, so a caller can fade everything it knows.
static func bed_targets(t: AudioTuning, phase: Enums.Phase, weather: Enums.Weather, indoors: bool) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	for id: StringName in bed_ids(t):
		out[id] = t.silent_db
	var cut: float = t.weather_base_cut_db[int(weather)]
	var mix: Dictionary[StringName, float] = phase_mix(t, phase)
	for id: StringName in mix:
		out[id] = mix[id] + cut + (t.indoor_cut_db if indoors else 0.0)
	var wx: Dictionary[StringName, float] = {}
	match weather:
		Enums.Weather.FOG:
			wx = t.weather_layers_fog
		Enums.Weather.RAIN:
			wx = t.weather_layers_rain
		Enums.Weather.STORM:
			wx = t.weather_layers_storm
		Enums.Weather.DRIZZLE:
			wx = t.weather_layers_drizzle
	for k: StringName in wx:
		var id: StringName = k
		var db: float = wx[k]
		if k == RAIN:
			id = RAIN_ROOF if indoors else RAIN_GROUND
			db += t.indoor_rain_roof_db if indoors else 0.0
		elif indoors:
			db += t.indoor_cut_db
		var prev: float = t.silent_db
		if out.has(id):
			prev = out[id]
		out[id] = maxf(prev, db)
	return out


## Drone stems 1..S play for Shadow S (never fewer than 1: the game starts at Shadow 1). Each of the S
## incoherent stems is lowered by 10*log10(S) so the stacked sum stays at the stems' own level
## (-30 LUFS + drone_sum_db). Layers above S are silent. The sub-60 Hz rumble joins from rumble_min_shadow.
static func drone_targets(t: AudioTuning, shadow: int) -> Dictionary[StringName, float]:
	var s: int = clampi(shadow, 1, t.max_shadow)
	var each: float = t.drone_sum_db - 10.0 * log(float(s)) / log(10.0)
	var out: Dictionary[StringName, float] = {}
	for i: int in range(1, t.max_shadow + 1):
		out[drone_id(i)] = each if i <= s else t.silent_db
	out[RUMBLE] = t.rumble_db if s >= t.rumble_min_shadow else t.silent_db
	return out


## Which accent one-shot belongs to the moment ("" = none): crows by day and dusk, a distant dog at night.
static func accent_cue(phase: Enums.Phase, weather: Enums.Weather, indoors: bool) -> StringName:
	if indoors or weather == Enums.Weather.RAIN or weather == Enums.Weather.STORM:
		return &""
	if phase == Enums.Phase.NIGHT:
		return DOG
	return CROW


## A random index in [0, count) that is never `last` (so two files never play twice in a row).
static func pick_no_repeat(count: int, last: int, rng: RandomNumberGenerator) -> int:
	if count <= 1:
		return 0
	var idx: int = rng.randi_range(0, count - 2)
	if last >= 0 and idx >= last:
		idx += 1
	return idx


# ---- combat (M2-14) --------------------------------------------------------------------------------

const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_BELLS: StringName = &"Bells"
const BUS_DRONE: StringName = &"Drone"


## Level cut (dB, <= 0) of a sound with `walls` solid things between it and the listener.
static func occlusion_db(t: AudioTuning, walls: int) -> float:
	return t.occlusion_db[clampi(walls, 0, t.occlusion_db.size() - 1)]


## Low-pass cutoff (Hz) of a sound with `walls` solid things in the way: it gets duller with every wall.
static func occlusion_cutoff_hz(t: AudioTuning, walls: int) -> float:
	return t.occlusion_cutoff_hz[clampi(walls, 0, t.occlusion_cutoff_hz.size() - 1)]


## The bus offsets (dB) in a fight: beds, the bell and the drone sink, everything else stays.
static func duck_targets(t: AudioTuning, in_combat: bool) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {BUS_AMBIENCE: 0.0, BUS_BELLS: 0.0, BUS_DRONE: 0.0}
	if in_combat:
		out[BUS_AMBIENCE] = t.duck_ambience_db
		out[BUS_BELLS] = t.duck_bells_db
		out[BUS_DRONE] = t.duck_drone_db
	return out


## One step of a duck toward its target: it falls at the attack speed and rises at the release speed (dB per s).
static func duck_step(t: AudioTuning, current_db: float, target_db: float, delta: float) -> float:
	if target_db < current_db:
		return maxf(current_db - t.duck_attack_db_per_s * delta, target_db)
	return minf(current_db + t.duck_release_db_per_s * delta, target_db)


## The cue that goes with a wound tier when a hit lands (empty = silent: unhurt, dead).
static func pain_cue(tier: Enums.WoundTier) -> StringName:
	match tier:
		Enums.WoundTier.GLANCING:
			return &"cue_pain_breath_glancing"
		Enums.WoundTier.MINOR:
			return &"cue_pain_breath_minor"
		Enums.WoundTier.MAJOR:
			return &"cue_pain_breath_major"
		Enums.WoundTier.GRIEVOUS:
			return &"cue_pain_breath_grievous"
	return &""


## "swing" ids by weapon class: `cue_swing_<class>_<light|heavy>`.
static func swing_cue(weapon_class: StringName, heavy: bool) -> StringName:
	return StringName("cue_swing_%s_%s" % [weapon_class, "heavy" if heavy else "light"])


## Cue ids are written with or without the `cue_` prefix.
static func cue_id(id: StringName) -> StringName:
	return id if String(id).begins_with("cue_") else StringName("cue_" + String(id))
