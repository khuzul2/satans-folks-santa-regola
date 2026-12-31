class_name GameState
extends RefCounted
## The single source of truth and the only thing that is saved (architecture.md 9).

const CURRENT_VERSION: int = 1

var version: int = CURRENT_VERSION
var valley: ValleyState = ValleyState.new()
var run: RunState = RunState.new()
var player: PlayerState = PlayerState.new()
var time: TimeState = TimeState.new()
var npcs: Dictionary[StringName, NpcState] = {}
var miclet: MicletState = MicletState.new()
var night: NightState = NightState.new()
var church: ChurchState = ChurchState.new()
var world: WorldState = WorldState.new()
var dialogue: DialogueState = DialogueState.new()
var rng: Dictionary[StringName, int] = {}            # stream name -> RandomNumberGenerator.state


## Serialise with full float precision (the default JSON.stringify rounds to ~14 digits and
## breaks round trips). Saves must use this, never JSON.stringify(to_dict()) directly.
func to_json() -> String:
	return JSON.stringify(to_dict(), "", true, true)


static func from_json(text: String) -> GameState:
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var d: Dictionary = parsed
		return from_dict(d)
	return GameState.new()


func to_dict() -> Dictionary:
	var npc_d: Dictionary = {}
	for k: StringName in npcs:
		npc_d[String(k)] = npcs[k].to_dict()
	var rng_d: Dictionary = {}
	for k: StringName in rng:
		rng_d[String(k)] = JsonUtil.big_to_json(rng[k])   # 64-bit: a JSON number would lose bits
	var out: Dictionary = {
		"version": version,
		"valley": valley.to_dict(),
		"run": run.to_dict(),
		"player": player.to_dict(),
		"time": time.to_dict(),
		"npcs": npc_d,
		"miclet": miclet.to_dict(),
		"church": church.to_dict(),
		"world": world.to_dict(),
		"dialogue": dialogue.to_dict(),
		"rng": rng_d,
	}
	# Written only once a night has been booked, so a save without ambushes reads back as it was (golden saves).
	var night_d: Dictionary = night.to_dict()
	if night_d != NightState.new().to_dict():
		out["night"] = night_d
	return out


static func from_dict(d: Dictionary) -> GameState:
	var out: GameState = GameState.new()
	out.version = JsonUtil.get_int(d, "version", CURRENT_VERSION)
	out.valley = ValleyState.from_dict(JsonUtil.get_dict(d, "valley"))
	out.run = RunState.from_dict(JsonUtil.get_dict(d, "run"))
	out.player = PlayerState.from_dict(JsonUtil.get_dict(d, "player"))
	out.time = TimeState.from_dict(JsonUtil.get_dict(d, "time"))
	var npc_d: Dictionary = JsonUtil.get_dict(d, "npcs")
	for k: Variant in npc_d:
		var nv: Variant = npc_d[k]
		if nv is Dictionary:
			var nd: Dictionary = nv
			out.npcs[StringName(str(k))] = NpcState.from_dict(nd)
	out.miclet = MicletState.from_dict(JsonUtil.get_dict(d, "miclet"))
	out.night = NightState.from_dict(JsonUtil.get_dict(d, "night"))
	out.church = ChurchState.from_dict(JsonUtil.get_dict(d, "church"))
	out.world = WorldState.from_dict(JsonUtil.get_dict(d, "world"))
	out.dialogue = DialogueState.from_dict(JsonUtil.get_dict(d, "dialogue"))
	var rng_d: Dictionary = JsonUtil.get_dict(d, "rng")
	for k: Variant in rng_d:
		out.rng[StringName(str(k))] = JsonUtil.big_from_json(rng_d[k])
	return out
