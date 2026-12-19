class_name DismemberRules
extends RefCounted
## Pure rules of dismemberment (game-design.md 8.2, architecture.md 6.4). Nothing here touches a node.
##
## When a hit severs (all must hold):
## - the hit carries Ire (`HitInfo.is_ire`): outside Ire strikes maim but never sever;
## - it is a melee blow with an edge (`TAG_SLASH`): clubs and pitchforks maim, they do not cut;
## - limbs: `CombatRules` set `HitResult.wants_sever` (limb total >= 40, or >= 20 with the falchion);
## - head: the blow killed (`HitResult.killed`);
## - the torso is never cut and the pelvis only by an execution (bisect); shields are not bodies;
## - the defender is an adult, or a hostile NOT_HUMAN (`actor_allows`): children are never cut, whatever happens.

const NONE: int = -1
const SEGMENTS: int = 13
const TORSO: int = 0
const HEAD: int = 1
const PELVIS: int = 2
const ARM_UP_L: int = 3
const ARM_LO_L: int = 4
const HAND_L: int = 5
const ARM_UP_R: int = 6
const ARM_LO_R: int = 7
const HAND_R: int = 8
const LEG_UP_L: int = 9
const LEG_LO_L: int = 10
const LEG_UP_R: int = 11
const LEG_LO_R: int = 12

## Parent of each segment (-1 = root). A cut takes the segment and everything below it.
const PARENT: Array[int] = [-1, 0, 0, 0, 3, 4, 0, 6, 7, 2, 9, 2, 11]

const EXECUTE_DECAPITATE: StringName = &"decapitate"
const EXECUTE_LIMBS: StringName = &"dismember_limbs"   # both arms and both legs at the first joint
const EXECUTE_BISECT: StringName = &"bisect"           # cut at the waist: pelvis and both legs


static func bit(segment: int) -> int:
	return 1 << segment


## Bits of `segment` and every segment below it (upper arm takes forearm and hand).
static func chain_mask(segment: int) -> int:
	if segment < 0 or segment >= SEGMENTS:
		return 0
	var bits: int = 1 << segment
	for child: int in range(SEGMENTS):
		if PARENT[child] == segment:
			bits |= chain_mask(child)
	return bits


## The torso is the body: nothing cuts it off. The pelvis comes off only as a bisection (an execution, never a normal hit):
## it takes both legs and kills.
static func can_cut(segment: int) -> bool:
	return segment > TORSO and segment < SEGMENTS


## Cutting these segments kills the actor (the head; the waist).
static func kills(segment: int) -> bool:
	return segment == HEAD or segment == PELVIS


## Segments a hit on `part` can cut, nearest the body first.
static func candidates(part: Enums.BodyPart) -> Array[int]:
	var out: Array[int] = []
	match part:
		Enums.BodyPart.HEAD:
			out.assign([HEAD])
		Enums.BodyPart.ARM_L:
			out.assign([ARM_UP_L, ARM_LO_L, HAND_L])
		Enums.BodyPart.ARM_R:
			out.assign([ARM_UP_R, ARM_LO_R, HAND_R])
		Enums.BodyPart.LEG_L:
			out.assign([LEG_UP_L, LEG_LO_L])
		Enums.BodyPart.LEG_R:
			out.assign([LEG_UP_R, LEG_LO_R])
	return out


## Children are never cut. Adults yes. NOT_HUMAN only when hostile (not village livestock or church animals).
static func actor_allows(age: Enums.AgeGroup, faction: Enums.Faction) -> bool:
	match age:
		Enums.AgeGroup.ADULT:
			return true
		Enums.AgeGroup.NOT_HUMAN:
			return faction != Enums.Faction.VILLAGE and faction != Enums.Faction.CHURCH
	return false


static func is_edged(tags: int) -> bool:
	return (tags & Enums.TAG_SLASH) != 0


static func is_melee(kind: Enums.MoveKind) -> bool:
	return kind != Enums.MoveKind.SHOT and kind != Enums.MoveKind.THROW


## The segment this hit cuts off, or NONE. `distances`: for each of `candidates(part)`, how far the hit point is from that
## segment (the nearest is cut); empty = the one nearest the body. `already`: bits that are gone already.
static func decide(hit: HitInfo, result: HitResult, already: int = 0, distances: Array[float] = []) -> int:
	if not hit.is_ire or result.outcome != Enums.HitOutcome.HIT:
		return NONE
	if not is_edged(hit.tags) or not is_melee(hit.kind):
		return NONE
	var part: Enums.BodyPart = result.part
	if part == Enums.BodyPart.HEAD:
		if not result.killed:
			return NONE
	elif not result.wants_sever:
		return NONE
	var best: int = NONE
	var best_d: float = INF
	var list: Array[int] = candidates(part)
	for i: int in range(list.size()):
		var seg: int = list[i]
		if (already & bit(seg)) != 0:
			continue
		var d: float = distances[i] if i < distances.size() else float(i)
		if d < best_d:
			best_d = d
			best = seg
	return best


## Segments an execution of this kind removes (empty = unknown kind).
static func execution_segments(kind: StringName) -> Array[int]:
	var out: Array[int] = []
	match kind:
		EXECUTE_DECAPITATE:
			out.assign([HEAD])
		EXECUTE_LIMBS:
			out.assign([ARM_UP_L, ARM_UP_R, LEG_UP_L, LEG_UP_R])
		EXECUTE_BISECT:
			out.assign([PELVIS])
	return out


## Launch velocity of a cut limb: along the blow, a lift, scatter. Draws from `rng` (always Rng.stream(&"dismember")).
static func launch_velocity(direction: Vector3, damage: float, rng: RandomNumberGenerator, tuning: DismemberTuning) -> Vector3:
	var dir: Vector3 = direction.normalized() if direction.length() > 0.001 else Vector3.ZERO
	var speed: float = tuning.impulse_base + tuning.impulse_per_damage * damage
	var scatter: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.0, 1.0), rng.randf_range(-1.0, 1.0)) * tuning.impulse_scatter
	return dir * speed + Vector3.UP * tuning.impulse_up + scatter


static func launch_spin(rng: RandomNumberGenerator, tuning: DismemberTuning) -> Vector3:
	return Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * tuning.spin
