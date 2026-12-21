class_name HitReactionRules
extends Resource
## How hard and where an NPC reacts to a landed blow (AN-5, art-direction.md 5.6 Exaggeration, architecture.md 6.5). One instance:
## content/moves/hit_reactions.tres. The spring (max lean, frequency, damping) and the flinch weight are in MotionRules; this file holds
## the share of them a blow gets by its weight and the body part it hits.

const PATH: String = "res://content/moves/hit_reactions.tres"

static var _cached: HitReactionRules


static func load_default() -> HitReactionRules:
	if _cached == null:
		_cached = load(PATH) as HitReactionRules
	return _cached


@export_group("Weight of a blow")
@export var damage_ref: float = 30.0            # damage that counts as a full-weight blow
@export var stagger_ref: float = 60.0           # poise damage that counts as a full-weight blow
@export var strength_min: float = 0.4           # the lightest scratch still shows
@export var strength_max: float = 1.5
@export var heavy_mult: float = 1.25            # a heavy swing (MoveKind.HEAVY, BASH) on top

@export_group("Flinch layer")
@export var flinch_in_s: float = 0.05           # the additive layer rises over this (its deltas are small: a short rise does not pop)
@export var flinch_smooth_passes: int = 2       # binomial smoothing of the flinch clip's deltas at 60 Hz: the clip is authored snappy, the pop limits are not

@export_group("Body part")
## (pelvis, spine, head) share of the lean per part hit. The head snaps more, a blow to the legs is taken in the hips.
@export var profile_torso: Vector3 = Vector3(1.0, 1.0, 0.4)
@export var profile_head: Vector3 = Vector3(0.3, 0.6, 2.4)
@export var profile_arm: Vector3 = Vector3(0.7, 0.9, 0.4)
@export var profile_leg: Vector3 = Vector3(1.8, 0.5, 0.1)
@export var leg_buckle_deg: float = 16.0        # knees give: thigh forward, calf back, at full strength, on the leg hit

@export_group("Lean chain")
@export var share_pelvis: float = 0.3           # of the lean angle, per bone (pelvis, then spine bones share the rest)
@export var share_spine: float = 0.7


## The (pelvis, spine, head) multipliers of the part hit.
func profile_of(part: Enums.BodyPart) -> Vector3:
	match part:
		Enums.BodyPart.HEAD:
			return profile_head
		Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R:
			return profile_arm
		Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R:
			return profile_leg
	return profile_torso


## 0..strength_max: how much of the full reaction this blow gets.
func strength_of(damage: float, stagger: float, kind: Enums.MoveKind) -> float:
	var share: float = 0.5 * clampf(damage / maxf(damage_ref, 0.001), 0.0, 1.0) + 0.5 * clampf(stagger / maxf(stagger_ref, 0.001), 0.0, 1.0)
	var s: float = lerpf(strength_min, 1.0, share)
	if kind == Enums.MoveKind.HEAVY or kind == Enums.MoveKind.BASH:
		s *= heavy_mult
	return clampf(s, strength_min, strength_max)
