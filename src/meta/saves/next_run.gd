class_name NextRun
extends RefCounted
## The run after one that has ended, in the same valley. Thin on purpose (the Fate Roll, the Hollow and the Legacy Shadow
## come with 'dangerous nights'): the valley stays, with its dead, its doors and what was taken; the player and the run are new.

## A RunState flag: this run is over and is never continued.
const RUN_OVER: StringName = &"save_run_over"


static func is_over(state: GameState, wound_points_max: int) -> bool:
	return state.run.flags.has(RUN_OVER) or state.player.wound_points >= wound_points_max


## The new run starts on the evening after the last day of the old one, so that graves and dates stay in order.
static func make(old: GameState, start_hour: float) -> GameState:
	var out: GameState = GameState.new()
	out.valley = ValleyState.from_dict(old.valley.to_dict())
	out.valley.run_number += 1
	for id: StringName in old.valley.dead_npcs:          # the nameless ("en_revived#7": a wolf, a wave's body) are nobody's dead next run
		if String(id).contains("#"):
			out.valley.dead_npcs.erase(id)
	if not old.run.flags.has(RUN_OVER):                  # the process died between the last wound and Game.end_run
		out.valley.deaths += 1
		out.valley.ended_by = int(Enums.RunEnd.DEATH)
	out.time.day = old.time.day + 1
	out.time.hour = start_hour
	out.run.flags[ValleyCalendar.RUN_START] = out.time.day     # every run opens on 3 October (game-design.md 2)
	for id: StringName in old.npcs:
		if not old.npcs[id].alive and not String(id).contains("#"):
			out.npcs[id] = NpcState.from_dict(old.npcs[id].to_dict())
	var world: WorldState = WorldState.from_dict(old.world.to_dict())
	out.world.doors = world.doors
	for key: StringName in old.run.flags:                # locked by day for the old run's Standing: the new one starts clean
		var door: StringName = StringName(String(key).trim_prefix(VillageWatch.LOCKED_FLAG))
		if String(key).begins_with(VillageWatch.LOCKED_FLAG) and out.world.doors.get(door, -1) == Enums.DoorState.LOCKED:
			out.world.doors[door] = Enums.DoorState.CLOSED
	out.player.rent_paid_until += out.time.day           # as many nights paid ahead as in a first run
	out.world.containers = world.containers
	for own: StringName in ChestRules.OWN:               # what a player put by goes with them (game-design.md 11)
		out.world.containers.erase(own)
	out.world.seal_chains_left = world.seal_chains_left
	out.world.next_evidence_id = world.next_evidence_id
	out.miclet.dead = old.miclet.dead
	out.miclet.woken = old.miclet.woken
	out.miclet.first_seen_run = old.miclet.first_seen_run
	out.church.inquisitor_dead = old.church.inquisitor_dead
	return out
