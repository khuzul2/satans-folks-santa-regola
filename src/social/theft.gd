class_name Theft
extends RefCounted
## Taking what is somebody's (studio/talk/plan.md "Theft", game-design.md 6). Seen: deed_theft at once. Unseen: the owner misses
## it at the next discovery bell, and it is laid at the player's door only if somebody saw them near the place about that time.
## What is not yet missed is in RunState.thefts, so it saves.


static func book(at: Vector3, subject: StringName, owner: StringName) -> void:
	var witness: WitnessService = WitnessService.current()
	var seers: int = witness.count(at, Enums.WitnessKind.SIGHT) if witness != null else 0
	if seers > 0:
		Soul.commit_deed(Soul.soul_tuning.theft_deed, at, seers, subject)
		return
	if owner == &"":
		return
	var now: float = Soul.world_seconds()
	var watch: TheftWatch = TheftWatch.current()
	var who: Array = []
	if watch != null:
		for id: StringName in watch.seen_near(at, now):
			who.append(String(id))
	Game.state.run.thefts.append({"subject": String(subject), "owner": String(owner), "x": at.x, "y": at.y, "z": at.z,
			"at": now, "seers": who})


## Somebody (`ids`) sees the player at `position` now: it counts against every taking that was near there, shortly before.
static func note_seen(position: Vector3, ids: Array[StringName], now: float, tuning: TheftTuning) -> void:
	for t: Dictionary in Game.state.run.thefts:
		var at: float = t["at"]
		if now < at or now - at > tuning.around_s or position.distance_to(_place(t)) > tuning.near_m:
			continue
		var seers: Array = t["seers"]
		for id: StringName in ids:
			if not seers.has(String(id)):
				seers.append(String(id))


static func on_bell(bell: Enums.Bell) -> void:
	if not Soul.soul_tuning.discovery_bells.has(int(bell)) or Game.state.run.thefts.is_empty():
		return
	var due: Array[Dictionary] = Game.state.run.thefts
	Game.state.run.thefts = []
	for t: Dictionary in due:
		var owner: StringName = StringName(str(t["owner"]))
		if _dead(owner):
			continue
		Game.set_flag(robbed_flag(owner))
		var seers: Array = t["seers"]
		if not seers.is_empty():
			Soul.commit_deed(Soul.soul_tuning.theft_deed, _place(t), seers.size(), StringName(str(t["subject"])))


static func robbed_flag(owner: StringName) -> StringName:
	return StringName("robbed_" + String(owner).trim_prefix("npc_"))


static func _place(t: Dictionary) -> Vector3:
	var x: float = t["x"]
	var y: float = t["y"]
	var z: float = t["z"]
	return Vector3(x, y, z)


static func _dead(id: StringName) -> bool:
	return Game.state.valley.dead_npcs.has(id) or (Game.state.npcs.has(id) and not Game.state.npcs[id].alive)
