class_name MusicRules
extends RefCounted
## Pure music decisions (no nodes, no sound): priorities, the Shadow layers, which take, which evening.

## Higher wins. One score plays at a time; the Shadow bed lies under all of them. SILENCE (a child's death,
## bleeding out) is a state above every score, never a score itself; only a ceded sin's piece is heard while bleeding out.
enum Priority { NONE, CUE, PLACE, STINGER, RITUAL, FIGHT, ENDING, SIN, DEBUG }

const SHADOW_STEMS: Array[StringName] = [&"03_shadow_layer1", &"03_shadow_layer2", &"03_shadow_layer3",
		&"03_shadow_layer4", &"03_shadow_layer5", &"03_shadow_layer6", &"03_shadow_layer6_wail"]
const SILENT_DB: float = -80.0
const KIND_MEN: StringName = &"men"
const KIND_THINGS: StringName = &"things"
const KIND_SISTERS: StringName = &"sisters"


## Level in dB of every Shadow stem at Shadow `level` (absent stems are SILENT_DB). Level N plays layers 1..N;
## 5 adds the core drums (layer 6) low; 6 brings them up and adds the wail.
static func shadow_mix(level: int, core_low_db: float) -> Dictionary[StringName, float]:
	var s: int = clampi(level, 1, 6)
	var out: Dictionary[StringName, float] = {}
	for i: int in range(SHADOW_STEMS.size()):
		out[SHADOW_STEMS[i]] = 0.0 if i < mini(s, 5) else SILENT_DB
	if s == 5:
		out[&"03_shadow_layer6"] = core_low_db
	elif s >= 6:
		out[&"03_shadow_layer6"] = 0.0
		out[&"03_shadow_layer6_wail"] = 0.0
	return out


## The act of the story by Shadow: 1-2, 3-4, 5 and more.
static func act(shadow: int) -> int:
	if shadow <= 2:
		return 1
	return 2 if shadow <= 4 else 3


## The takes of a dusk or dawn cue (some acts have one take only).
static func takes(kind: String, shadow: int) -> Array[StringName]:
	var a: int = act(shadow)
	var out: Array[StringName] = []
	if kind == "dawn" and a != 2:
		out.append(StringName("08_dawn_act%d" % a))
		return out
	var base: String = "%s_%s_act%d" % ["07" if kind == "dusk" else "08", kind, a]
	out.append(StringName(base + "_a"))
	out.append(StringName(base + "_b"))
	return out


## The sin's piece; Lust has two takes, `take` picks one.
static func sin_tracks(sin_id: Enums.Sin) -> Array[StringName]:
	match sin_id:
		Enums.Sin.IRE:
			return [&"06_sin_ire"]
		Enums.Sin.LUST:
			return [&"06_sin_lust_a", &"06_sin_lust_b"]
		Enums.Sin.AVARICE:
			return [&"06_sin_avarice"]
	return [&"06_sin_pride"]


## The Cede effects that belong to a sin's piece: when one ends early, the piece collapses.
static func sin_of_effect(effect_id: StringName) -> int:
	match effect_id:
		CedeRules.IRE_SURGE:
			return Enums.Sin.IRE
		CedeRules.LUST_FORCE:
			return Enums.Sin.LUST
		CedeRules.AVARICE_SURGE:
			return Enums.Sin.AVARICE
		CedeRules.PRIDE_COMBAT, CedeRules.PRIDE_INTIMIDATION:
			return Enums.Sin.PRIDE
	return -1


static func sun_track(level: int) -> StringName:
	return StringName("09_sun_goes_black_level%d" % level) if level >= 2 and level <= 6 else &""


static func village_track(shadow: int, fallen_from: int) -> StringName:
	return &"28_village_fallen" if shadow >= fallen_from else &"28_village_day"


static func fight_kind(type_id: StringName) -> StringName:
	match type_id:
		&"brigands", &"mob", &"penitents":
			return KIND_MEN
		&"sisters":
			return KIND_SISTERS
	return KIND_THINGS


## The same answer for the same valley, run, day and question: about one day in `one_in` says yes.
static func some_evening(valley_seed: int, run_number: int, day: int, what: String, one_in: int) -> bool:
	return posmod(hash([valley_seed, run_number, day, what]), maxi(one_in, 1)) == 0


## Drums of a fight: in when it grows, out only when it has shrunk for a while. `quiet_s` is how long it
## has been small; returns [drums on, quiet_s].
static func drums(on: bool, quiet_s: float, delta: float, close: int, elite_alive: bool, second_burst: bool,
		alive: int, t: MusicTuning) -> Array:
	if elite_alive or close >= t.close_count or (second_burst and not on and alive >= t.close_count):
		return [true, 0.0]
	if not on:
		return [false, 0.0]
	if close > t.drums_off_count:
		return [true, 0.0]
	var q: float = quiet_s + delta
	return [q < t.drums_off_s, q]


## Equal-power level (dB) of a sound `presence` (0..1) of the way in.
static func presence_db(presence: float) -> float:
	return maxf(linear_to_db(sin(clampf(presence, 0.0, 1.0) * PI * 0.5)), SILENT_DB)
