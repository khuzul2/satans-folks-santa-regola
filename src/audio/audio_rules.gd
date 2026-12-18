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
		t.weather_layers_fog, t.weather_layers_rain, t.weather_layers_storm]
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
