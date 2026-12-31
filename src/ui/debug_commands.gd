class_name DebugCommands
extends RefCounted
## Debug command registry (architecture.md 12.4), shared by the F1 console and `--cmd`.
## Commands change state only through the public methods of the owners (Clock, Game, Soul, Rng).
## `run_line` takes one or several commands separated by `;` and returns the output lines.

## POI centres (x, z) from game-design.md section 3; used by `tp` when no PlaceDef exists.
const POI_TABLE: Dictionary[StringName, Vector2] = {
	&"poi_square": Vector2(0.0, 0.0), &"poi_church": Vector2(0.0, -38.0),
	&"poi_priest_house": Vector2(-34.0, -42.0), &"poi_housekeeper": Vector2(-54.0, -18.0),
	&"poi_rectory": Vector2(36.0, -44.0), &"poi_inn": Vector2(18.0, 92.0), &"poi_gate": Vector2(0.0, 118.0),
	&"poi_baker": Vector2(-28.0, 20.0), &"poi_smith": Vector2(46.0, 22.0), &"poi_herbalist": Vector2(-72.0, 50.0),
	&"poi_house_1": Vector2(-60.0, -60.0), &"poi_house_2": Vector2(64.0, -12.0), &"poi_house_3": Vector2(70.0, 52.0),
	&"poi_house_4": Vector2(-12.0, 56.0), &"poi_house_5": Vector2(-48.0, 84.0), &"poi_house_6": Vector2(52.0, 78.0),
	&"poi_house_7": Vector2(-88.0, 6.0), &"poi_house_8": Vector2(90.0, 18.0),
	&"poi_crossroads": Vector2(0.0, 196.0), &"poi_manor": Vector2(296.0, 288.0),
	&"poi_barracks": Vector2(236.0, 330.0), &"poi_miclet_crypt": Vector2(372.0, 352.0),
	&"poi_hunter": Vector2(292.0, -268.0), &"poi_plague_cave": Vector2(28.0, -432.0),
	&"poi_madman": Vector2(-332.0, -306.0), &"poi_arrival": Vector2(0.0, 470.0),
}
const SIN_NAMES: Array[String] = ["ire", "lust", "avarice", "pride"]
const WEATHER_NAMES: Array[String] = ["clear", "fog", "rain", "storm", "drizzle"]
const MOON_NAMES: Array[String] = ["auto", "off", "on"]
const HELP: Array[String] = [
	"shadow N            set the Shadow level (1-5)",
	"time H              set the hour, e.g. time 23.5",
	"give ID [N]         add N (default 1) of an item",
	"sin <ire|lust|avarice|pride> N   set a Sin (0-6)",
	"spawn ID N          spawn N actors (needs a spawner in the scene)",
	"tp <poi_id | x z>   teleport the player",
	"weather <clear|fog|rain|storm|drizzle>",
	"moon <on|off|auto>  moonlit nights: pin them on or off, or by the calendar",
	"burial <now|off|auto> [hour] [count] [plot]  the churchyard burial: at once (read at that hour, with that many dead, at that grave 1-16; -1 = as it is), never, or by the deaths",
	"kill [npc_id]       kill the player, or the named NPC",
	"seed N              reseed the random streams",
	"ambush TYPE         the night ambush of that type comes now (struck, red_eyes, brigands, revived, straw, penitents, mob, sisters)",
	"night               tonight's ambushes: count, slots, the next one and what holds it back",
	"wolves              put the nearest wolf pack behind the player",
	"state               print the current state",
	"dream               enter the Dream World for testing",
	"dream_skip          leave it again",
	"dream_town [SHADOW] enter the dream village for testing, as at that Shadow (1 to 6)",
	"dream_town_skip     leave it again",
	"dream_visit         go into the dream village now, at any hour",
	"dream_candle SHARE  set what is left of its candle, 0 to 1",
	"music               what plays, the layers, missing files",
	"music play <id> | music stop",
	"quit                quit the game",
	"help",
]

var errors: int = 0                    # commands that failed since creation
var quit_requested: bool = false
var tree: SceneTree                    # needed by tp, spawn, kill, quit; may be null in unit contexts


func _init(scene_tree: SceneTree = null) -> void:
	tree = scene_tree


## Runs `a; b; c`. Every output line is returned; failing commands add lines starting with "error:".
func run_line(line: String) -> Array[String]:
	var out: Array[String] = []
	for part: String in line.split(";", false):
		var cmd: String = part.strip_edges()
		if cmd.is_empty():
			continue
		out.append_array(run(cmd))
	return out


## Runs one command.
func run(cmd: String) -> Array[String]:
	var words: PackedStringArray = cmd.strip_edges().split(" ", false)
	if words.is_empty():
		return []
	var name: String = words[0].to_lower()
	var args: PackedStringArray = words.slice(1)
	match name:
		"help":
			return HELP.duplicate()
		"shadow":
			return _shadow(args)
		"time":
			return _time(args)
		"give":
			return _give(args)
		"sin":
			return _sin(args)
		"spawn":
			return _spawn(args)
		"tp":
			return _tp(args)
		"weather":
			return _weather(args)
		"burial":
			return _burial(args)
		"ambush":
			return _ambush(args)
		"night":
			return _night()
		"wolves":
			return _wolves()
		"moon":
			return _moon(args)
		"kill":
			return _kill(args)
		"seed":
			return _seed(args)
		"state":
			return state_lines()
		"music":
			return _music(args)
		"dream":
			return _dream(true)
		"dream_skip":
			return _dream(false)
		"dream_town":
			return _dream_town(true, args)
		"dream_town_skip":
			return _dream_town(false)
		"dream_visit":
			return _dream_visit()
		"dream_candle":
			return _dream_candle(args)
		"quit":
			quit_requested = true
			if tree != null:
				tree.quit()
			return ["quit"]
	return _fail("unknown command '%s' (try help)" % name)


## One-line summary of the state the commands touch; the proof of `--cmd` runs.
func state_lines() -> Array[String]:
	var items: PackedStringArray = []
	for k: StringName in Game.state.player.items:
		items.append("%s:%d" % [k, Game.state.player.items[k]])
	var p: Vector3 = Game.state.player.position
	return ["state hour=%.2f day=%d weather=%s shadow=%d sins=%s items=[%s] pos=(%.1f,%.1f,%.1f) seed=%d" % [
		Clock.now_hours(), Clock.day(), WEATHER_NAMES[int(Game.state.time.weather)], Soul.shadow(),
		str(Game.state.run.sins), ", ".join(items), p.x, p.y, p.z, Game.state.valley.world_seed]]


func _fail(msg: String) -> Array[String]:
	errors += 1
	return ["error: " + msg]


func _int_arg(args: PackedStringArray, idx: int, out: Array[int]) -> bool:
	if idx >= args.size() or not args[idx].is_valid_int():
		return false
	out.append(args[idx].to_int())
	return true


func _shadow(args: PackedStringArray) -> Array[String]:
	var v: Array[int] = []
	if not _int_arg(args, 0, v) or v[0] < 1 or v[0] > 5:
		return _fail("usage: shadow N (1-5)")
	Soul.debug_set_shadow(v[0])
	return ["shadow = %d" % Soul.shadow()]


func _time(args: PackedStringArray) -> Array[String]:
	if args.is_empty() or not args[0].is_valid_float():
		return _fail("usage: time H (0-24, e.g. 23.5)")
	var h: float = args[0].to_float()
	if h < 0.0 or h > 24.0:
		return _fail("time must be 0-24")
	Clock.set_hour(h)
	return ["time = %.2f" % Clock.now_hours()]


func _give(args: PackedStringArray) -> Array[String]:
	if args.is_empty():
		return _fail("usage: give ID [N]")
	var n: Array[int] = []
	if args.size() > 1 and not _int_arg(args, 1, n):
		return _fail("N must be a whole number")
	var count: int = 1 if n.is_empty() else n[0]
	if count <= 0:
		return _fail("N must be above 0")
	var id: StringName = StringName(args[0])
	Game.add_item(id, count)
	var note: String = "" if Content.has_def(id) else " (no such item in content; added anyway)"
	return ["gave %d x %s, now %d%s" % [count, id, Game.state.player.items[id], note]]


func _sin(args: PackedStringArray) -> Array[String]:
	var idx: int = SIN_NAMES.find(args[0].to_lower()) if not args.is_empty() else -1
	var v: Array[int] = []
	if idx < 0 or not _int_arg(args, 1, v) or v[0] < 0 or v[0] > 6:
		return _fail("usage: sin <ire|lust|avarice|pride> N (0-6)")
	Soul.debug_set_sin(idx as Enums.Sin, v[0])
	return ["sin %s = %d" % [SIN_NAMES[idx], Soul.sin_value(idx as Enums.Sin)]]


func _spawn(args: PackedStringArray) -> Array[String]:
	var v: Array[int] = []
	if args.is_empty() or (args.size() > 1 and not _int_arg(args, 1, v)):
		return _fail("usage: spawn ID N")
	var count: int = 1 if v.is_empty() else v[0]
	if tree != null:
		for n: Node in tree.get_nodes_in_group(&"debug_spawner"):
			if n.has_method(&"debug_spawn"):
				n.call(&"debug_spawn", StringName(args[0]), count)
				return ["spawned %d x %s" % [count, args[0]]]
	return ["spawn: not available yet (no spawner in the scene)"]


func _tp(args: PackedStringArray) -> Array[String]:
	var target: Vector3 = Vector3.ZERO
	if args.size() == 1:
		var id: StringName = StringName(args[0])
		var place: PlaceDef = Content.place(id) if Content.has_def(id) else null
		if place != null:
			target = place.position
		elif POI_TABLE.has(id):
			target = Vector3(POI_TABLE[id].x, 0.0, POI_TABLE[id].y)
		else:
			return _fail("unknown place '%s'" % id)
	elif args.size() == 2 and args[0].is_valid_float() and args[1].is_valid_float():
		target = Vector3(args[0].to_float(), 0.0, args[1].to_float())
	else:
		return _fail("usage: tp <poi_id> | tp x z")
	Game.state.player.position = target
	if tree != null:
		var node: Node3D = tree.get_first_node_in_group(GroupNames.PLAYER) as Node3D
		if node != null:
			node.global_position = target + Vector3(0.0, 1.0, 0.0)   # 1 m up; the ground catches the player
	return ["tp to (%.1f, %.1f, %.1f)" % [target.x, target.y, target.z]]


func _music(args: PackedStringArray) -> Array[String]:
	if args.is_empty():
		return Audio.music.report()
	if args[0] == "stop":
		Audio.music.stop_all()
		return ["music: stopped"]
	if args[0] == "play" and args.size() == 2:
		var id: StringName = StringName(args[1])
		if not Audio.music.library.ids().has(id):
			return _fail("no track '%s'" % id)
		if not Audio.music.debug_play(id):
			return _fail("'%s' cannot play (no file, or silenced)" % id)
		return ["music: playing %s" % id]
	return _fail("usage: music [play <id> | stop]")


func _dream_town(enter: bool, args: PackedStringArray = PackedStringArray()) -> Array[String]:
	if tree == null:
		return _fail("no tree")
	var shadow: int = -1
	if not args.is_empty():
		if not args[0].is_valid_int() or args[0].to_int() < 1 or args[0].to_int() > 6:
			return _fail("usage: dream_town [shadow 1 to 6]")
		shadow = args[0].to_int()
	var line: String = DreamTown.debug_enter(tree, shadow) if enter else DreamTown.debug_skip(tree)
	if line.begins_with("error: "):
		return _fail(line.substr(7))
	return [line]


func _dream(enter: bool) -> Array[String]:
	if tree == null:
		return _fail("no tree")
	var line: String = DreamWorld.debug_enter(tree) if enter else DreamWorld.debug_skip(tree)
	if line.begins_with("error: "):
		return _fail(line.substr(7))
	return [line]


func _dream_visit() -> Array[String]:
	var visit: DreamVisit = DreamVisit.current(tree) if tree != null else null
	if visit == null:
		return _fail("no dream village in this scene")
	var why: StringName = visit.start(true)
	if why != &"":
		return _fail("refused (%s)" % why)
	return ["dream_visit: going in"]


func _dream_candle(args: PackedStringArray) -> Array[String]:
	var visit: DreamVisit = DreamVisit.current(tree) if tree != null else null
	if args.is_empty() or not args[0].is_valid_float():
		return _fail("usage: dream_candle <share 0..1>")
	if visit == null or visit.phase != DreamVisit.Phase.THERE:
		return _fail("not in the dream village")
	visit.set_share(args[0].to_float())
	return ["candle = %.2f" % visit.share()]


func _weather(args: PackedStringArray) -> Array[String]:
	var idx: int = WEATHER_NAMES.find(args[0].to_lower()) if not args.is_empty() else -1
	if idx < 0:
		return _fail("usage: weather <clear|fog|rain|storm|drizzle>")
	Clock.debug_set_weather(idx as Enums.Weather)
	return ["weather = %s" % WEATHER_NAMES[idx]]


func _moon(args: PackedStringArray) -> Array[String]:
	var idx: int = MOON_NAMES.find(args[0].to_lower()) if not args.is_empty() else -1
	if idx < 0:
		return _fail("usage: moon <on|off|auto>")
	MoonRules.forced = idx - 1
	return ["moon = %s" % MOON_NAMES[idx]]


func _burial(args: PackedStringArray) -> Array[String]:
	var idx: int = ["auto", "off", "now"].find(args[0].to_lower()) if not args.is_empty() else -1
	if idx < 0:
		return _fail("usage: burial <now|off|auto> [hour] [count] [plot]")
	BurialRules.forced = idx - 1
	var hour: float = args[1].to_float() if args.size() > 1 else -1.0
	var count: int = args[2].to_int() if args.size() > 2 else 0
	var grave: int = args[3].to_int() if args.size() > 3 else 0
	BurialRules.forced_hour = hour
	BurialRules.forced_count = maxi(count, 0)
	BurialRules.forced_plot = grave - 1 if grave > 0 else -1
	var director: BurialDirector = tree.get_first_node_in_group(BurialDirector.GROUP) as BurialDirector if tree != null else null
	if director != null:
		director.refresh(false)
	return ["burial = %s" % " ".join(args).to_lower()]


func _ambush(args: PackedStringArray) -> Array[String]:
	var director: NightDirector = NightDirector.current(tree) if tree != null else null
	if director == null:
		return _fail("no night here (the valley only)")
	var type_id: StringName = StringName(args[0]) if not args.is_empty() else &""
	if not WaveDirector.TYPES.has(type_id):
		return _fail("usage: ambush <%s>" % "|".join(PackedStringArray(WaveDirector.TYPES)))
	if not director.start_now(type_id):
		return _fail("an ambush is running")
	return ["ambush %s" % type_id]


func _night() -> Array[String]:
	var director: NightDirector = NightDirector.current(tree) if tree != null else null
	if director == null:
		return _fail("no night here (the valley only)")
	var night: NightState = Game.state.night
	var hours: PackedStringArray = []
	for s: float in night.slots:
		var h: float = ClockRules.hour_of_seconds(s, Clock.tuning)
		hours.append("%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)])
	var next: String = hours[night.next] if night.next < hours.size() else "-"
	var held: String = String(director.blocker())
	return ["night key=%d count=%d slots=[%s] spent=%d next=%s blocker=%s running=%s" % [night.key, night.count, ", ".join(hours), night.next,
			next, held if held != "" else "-", String(director.wave.type_id) if director.wave != null else "-"]]


func _wolves() -> Array[String]:
	var packs: WolfPacks = WolfPacks.current(tree) if tree != null else null
	if packs == null or not packs.bring_near():
		return _fail("no wolf packs here (the valley only)")
	return ["a pack is behind you"]


func _kill(args: PackedStringArray) -> Array[String]:
	if args.is_empty():
		Game.set_wounds(9, 0.0)
		Game.end_run(Enums.RunEnd.DEATH)
		return ["player killed"]
	Game.kill_npc(StringName(args[0]), &"player", 0)
	return ["killed %s" % args[0]]


func _seed(args: PackedStringArray) -> Array[String]:
	var v: Array[int] = []
	if not _int_arg(args, 0, v):
		return _fail("usage: seed N")
	Game.state.valley.world_seed = v[0]
	Rng.configure(v[0], Game.state.valley.run_number)
	return ["seed = %d" % v[0]]
