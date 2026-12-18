class_name PlayerRules
extends RefCounted
## Pure movement and stamina rules of the player. No nodes, no globals; values in, values out.

static func _pick(values: Array[float], tier: int, fallback: float) -> float:
	if tier < 0 or tier >= values.size():
		return fallback
	return values[tier]


## Wound points to Enums.WoundTier (game-design.md 8.3), as an index.
static func tier_of(wound_points: int) -> int:
	if wound_points <= 0:
		return Enums.WoundTier.UNHURT
	if wound_points <= 2:
		return Enums.WoundTier.GLANCING
	if wound_points <= 4:
		return Enums.WoundTier.MINOR
	if wound_points <= 6:
		return Enums.WoundTier.MAJOR
	if wound_points <= 8:
		return Enums.WoundTier.GRIEVOUS
	return Enums.WoundTier.DEAD


static func speed_factor(t: PlayerTuning, wound_points: int) -> float:
	return _pick(t.wound_speed_factor, tier_of(wound_points), 1.0)


static func regen_factor(t: PlayerTuning, wound_points: int) -> float:
	return _pick(t.wound_regen_factor, tier_of(wound_points), 1.0)


static func max_stamina_factor(t: PlayerTuning, wound_points: int) -> float:
	return _pick(t.wound_max_stamina_factor, tier_of(wound_points), 1.0)


static func can_sprint(t: PlayerTuning, wound_points: int) -> bool:
	var tier: int = tier_of(wound_points)
	if tier < 0 or tier >= t.wound_can_sprint.size():
		return true
	return t.wound_can_sprint[tier]


## Ground speed target for a stance. `sprint_mod` is Soul.modifier(&"sprint_speed").
static func target_speed(t: PlayerTuning, crouched: bool, sprinting: bool, wound_points: int, sprint_mod: float) -> float:
	var base: float = t.walk_speed
	if crouched:
		base = t.crouch_speed
	elif sprinting:
		base = t.sprint_speed * sprint_mod
	return base * speed_factor(t, wound_points)


## Noise radius of one footstep (game-design.md 7). `noise_mod` is Soul.modifier(&"footstep_noise").
static func footstep_radius(t: PlayerTuning, crouched: bool, sprinting: bool, noise_mod: float) -> float:
	var r: float = t.noise_radius_walk
	if crouched:
		r = t.noise_radius_crouch
	elif sprinting:
		r = t.noise_radius_sprint
	return r * noise_mod


static func stride_length(t: PlayerTuning, crouched: bool, sprinting: bool) -> float:
	if crouched:
		return t.stride_crouch
	if sprinting:
		return t.stride_sprint
	return t.stride_walk
