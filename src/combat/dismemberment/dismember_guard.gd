class_name DismemberGuard
extends RefCounted
## The gate of dismemberment (architecture.md 6.4). Static, no autoload.
##
## - can_sever(): false unless the hit carries Ire and the actor is an ADULT or a hostile NOT_HUMAN. Children are never cut.
## - apply_mask(): the ONLY place in the game that writes `severed_mask` on a body (a test scans the sources for it).
## - the cap: at most `DismemberTuning.max_limbs` (24) live severed limbs in the world; the oldest retire first.
## - reduced_gore: the accessibility option "reduced gore" (game-design.md 12). `Settings.reduced_gore` is saved and sets it
##   (at load and from the pause menu). When on, no spray, no pools and no gore sounds; limbs still part.

const TUNING_PATH: String = "res://content/rules/dismember.tres"

static var reduced_gore: bool = false:
	set(value):
		if value == reduced_gore:
			return
		reduced_gore = value
		ExactWounds.gore_changed()                  # exact cuts: faces and wounds already there change too
## How bloody the fights are (game-design.md 12): `Settings.gore_level` is saved and sets it. Looks only: damage, what a blow
## may sever, the dice and every other rule are the same at each level. Reduced gore, when on, goes before it.
enum Gore { NORMAL, HIGH, EXTREME }
static var gore_level: Gore = Gore.NORMAL:
	set(value):
		if value == gore_level:
			return
		gore_level = value
		ExactWounds.gore_changed()
static var _live: Array[SeveredLimb] = []
static var _tuning: DismemberTuning = null


static func tuning() -> DismemberTuning:
	if _tuning == null:
		_tuning = load(TUNING_PATH) as DismemberTuning
	return _tuning


static func can_sever(actor: ActorDef, hit: HitInfo) -> bool:
	if actor == null:
		return false
	return can_sever_kind(actor.age_group, actor.faction, hit)


static func can_sever_kind(age: Enums.AgeGroup, faction: Enums.Faction, hit: HitInfo) -> bool:
	if hit == null or not hit.is_ire:
		return false
	return DismemberRules.actor_allows(age, faction)


## Trial "exact cuts" only: the player's own edged killing blow may sever outside Ire. Same actors as ever (children
## never). Nothing else is loosened.
static func can_sever_trial(age: Enums.AgeGroup, faction: Enums.Faction, hit: HitInfo, killed: bool) -> bool:
	if not ExactCuts.enabled or hit == null or not killed or hit.attacker_id != &"player":
		return false
	if not DismemberRules.is_edged(hit.tags) or not DismemberRules.is_melee(hit.kind):
		return false
	return DismemberRules.actor_allows(age, faction)


## Hides the segments in `mask` on a body mesh instance. The only writer of `severed_mask`.
static func apply_mask(body: MeshInstance3D, mask: int) -> void:
	body.set_instance_shader_parameter(&"severed_mask", mask)


## A new limb counts against the cap; past the cap the oldest ones retire (they sink out within `retire_s`).
static func register(limb: SeveredLimb) -> void:
	_purge()
	_live.append(limb)
	while _live.size() > maxi(tuning().max_limbs, 1):
		var oldest: SeveredLimb = _live.pop_front()
		oldest.retire()


static func forget(limb: SeveredLimb) -> void:
	_live.erase(limb)


static func live_count() -> int:
	_purge()
	return _live.size()


static func live_limbs() -> Array[SeveredLimb]:
	_purge()
	return _live.duplicate()


## Frees every live limb now (tests, scene changes).
static func clear() -> void:
	# Iterate untyped: a limb freed elsewhere (its scene unloaded) cannot be assigned to a typed variable.
	for v: Variant in _live.duplicate():
		if is_instance_valid(v):
			var o: Object = v
			(o as SeveredLimb).free_now()
	_live.clear()


static func _purge() -> void:
	var keep: Array[SeveredLimb] = []
	for v: Variant in _live:
		if not is_instance_valid(v):
			continue
		var o: Object = v
		var limb: SeveredLimb = o as SeveredLimb
		if not limb.is_queued_for_deletion() and not limb.retiring:
			keep.append(limb)
	_live = keep
