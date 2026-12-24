class_name RagdollBlow
extends RefCounted
## The killing blow as the ragdoll needs it: which fall, where, and which way (all in the world).

var kind: StringName = RagdollTuning.NONE
var part: Enums.BodyPart = Enums.BodyPart.TORSO
var point: Vector3 = Vector3.ZERO           # ZERO: unknown
var flat: Vector3 = Vector3.BACK            # horizontal, unit: from the attacker to the victim, plus the side the swing came from
var across: Vector3 = Vector3.ZERO          # horizontal, the swing's part across that line (length 0..1)

const SIDE_WEIGHT: float = 0.55             # how much of the swing's side goes into the heading


## The heading of a blow. `info.direction` of a thrust can point mostly upwards, so it is not taken alone: the line from the attacker
## (`from`) to the victim (`to`) leads, and the swing's part across it turns it. Missiles fly straight: their own direction leads.
static func make(info: HitInfo, kind_: StringName, part_: Enums.BodyPart, from: Vector3, to: Vector3, victim_forward: Vector3) -> RagdollBlow:
	var b: RagdollBlow = RagdollBlow.new()
	b.kind = kind_
	b.part = part_
	var line: Vector3 = Vector3(to.x - from.x, 0.0, to.z - from.z)
	var dir: Vector3 = Vector3.ZERO if info == null else info.direction.normalized()
	var level: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if kind_ == RagdollTuning.MISSILE and level.length() > 0.2:
		line = level
	if line.length() < 0.05:
		line = level if level.length() > 0.05 else -Vector3(victim_forward.x, 0.0, victim_forward.z)
	line = line.normalized()
	if info != null:
		b.point = info.point
		b.across = level - line * level.dot(line)
	b.flat = (line + b.across * SIDE_WEIGHT).normalized()
	return b
