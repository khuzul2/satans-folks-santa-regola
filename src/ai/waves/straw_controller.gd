class_name StrawController
extends WaveController
## The Straw Men (game-design.md 8.8): the tell is the field and the crows; the perk of the bodies is in StrawBrain (they move only unseen,
## a held flame ends one). What is left for the wave: a severed piece of a straw man keeps crawling toward the player.

var crawlers: int = 0                  # severed pieces that went on crawling, for tests


func _on_spawn(a: CombatActor) -> void:
	var cutter: Dismemberment = a.get_node_or_null("Dismemberment") as Dismemberment
	if cutter != null:
		cutter.severed.connect(_on_severed)


func _on_severed(segment: int) -> void:
	for limb: SeveredLimb in DismemberGuard.live_limbs():
		if limb.segment == segment and limb.crawl_target == null:
			limb.start_crawl(director.player, tuning.straw_crawl_speed, tuning.straw_crawl_s)
			crawlers += 1


func stats() -> Dictionary:
	var burned: int = 0
	var frozen_s: float = 0.0
	var pounced: int = 0
	for a: CombatActor in director.actors:
		if not is_instance_valid(a):
			continue
		if a.is_burned():
			burned += 1
		var b: StrawBrain = a.brain as StrawBrain
		if b != null:
			frozen_s += b.frozen_total_s
			pounced += b.pounces
	return {"burned": burned, "crawlers": crawlers, "frozen_s": frozen_s, "pounces": pounced}
