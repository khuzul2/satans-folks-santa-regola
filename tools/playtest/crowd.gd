extends Node
## Sixty-six souls (studio/village/plan-66.md, part A): what a crowd out of doors costs a physics tick in the real village. The roster's
## people who are out of doors at the hour are copied in memory until `--count` are out (each copy a little behind its model's day, more room
## at the places; those indoors are left out), the body limit raised to match, and the ticks timed:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/playtest/crowd.tscn -- --count=66
## `--counts=0,24,66` times them one after the other in this process. `--hour=9.5 --ticks=1800 --x=5 --z=9 --yaw=0 --full=N` (the limit of full
## bodies; without it the game's). `--children=1` switches the children on. `--light=0` keeps everybody full (what it was before the light level). `--out=<abs json>`.
## `--flee=30`: as the timing begins, so many of the nearest to the well run from it, as after a massacre there (`full` then: the most full
## bodies seen in the timing).

const SETTLE_TICKS: int = 420
const COPY_SHIFT_S: float = 2.5          # each round of copies sets out this much after the one before
const ROOM_MORE: int = 3


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	var tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning     # held, or the director would load it anew
	tuning.children_present = _arg("children", "0") != "0"
	var out: Array[Dictionary] = []
	for text: String in _arg("counts", _arg("count", "66")).split(","):
		var result: Dictionary = await run(self, text.to_int(), _arg("hour", "9.5").to_float(), _arg("ticks", "1800").to_int(),
				Vector2(_arg("x", "5").to_float(), _arg("z", "9").to_float()), deg_to_rad(_arg("yaw", "0").to_float()), _arg("full", "0").to_int(),
				_arg("light", "1") != "0", _arg("flee", "0").to_int())
		out.append(result)
		print("[CROWD] fled=%d full most=%d" % [result["fled"], result["full_most"]])
		print("[CROWD] count=%d bodies=%d light=%d ms/tick mean=%.2f p95=%.2f p99=%.2f worst=%.2f director ms mean=%.2f worst=%.2f" % [result["count"],
				result["bodies"], result["light"], result["mean_ms"], result["p95_ms"], result["p99_ms"], result["worst_ms"], result["director_ms"],
				result["director_worst_ms"]])
	var file: String = _arg("out", "")
	if not file.is_empty():
		FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(out, " "))
	get_tree().quit()


## The people out of doors at the hour, copied until there are `count` of them; whoever is indoors then is left out.
static func populate(director: VillageDirector, count: int, hour: float) -> void:
	var models: Array[VillageDirector.Person] = []
	var now_s: float = ClockRules.seconds_of_hour(hour, Clock.tuning)
	for p: VillageDirector.Person in director._people:
		var slot: PlaceSlot = ScheduleRules.slot_at(p.day, now_s, Clock.tuning.cycle_real_s)
		var place: PlaceDef = director._places.get(slot.to_place)
		if models.size() < count and (slot.from_place != slot.to_place or place != null and not place.indoors):
			models.append(p)
		else:
			p.dead = true
	if models.is_empty():
		return
	for id: StringName in director._places:
		if not director._places[id].indoors and director._places[id].room_for > 1:
			var roomy: PlaceDef = director._places[id].duplicate() as PlaceDef
			roomy.room_for *= ROOM_MORE
			director._places[id] = roomy
	for i: int in range(count - models.size()):
		var model: VillageDirector.Person = models[i % models.size()]
		var p: VillageDirector.Person = VillageDirector.Person.new()
		p.id = StringName("crowd_%02d" % i)
		p.def = model.def
		p.arch = model.arch
		p.watch = model.watch
		p.speed = model.speed * (0.96 + 0.01 * float(i % 9))
		p.home = model.home
		p.flag = ScheduleRules.stay_home_flag(p.id)
		p.look = model.look
		p.wear = model.wear
		p.stride = model.stride
		p.stagger_s = fmod(float(i) * 0.37, 4.0)
		@warning_ignore("integer_division")
		var round_n: int = 1 + i / models.size()
		for leg: ScheduleRules.Leg in model.day:
			var copy: ScheduleRules.Leg = ScheduleRules.Leg.new()
			copy.from_place = leg.from_place
			copy.to_place = leg.to_place
			copy.activity = leg.activity
			copy.travel_s = leg.travel_s
			copy.depart_s = fposmod(leg.depart_s + COPY_SHIFT_S * float(round_n), Clock.tuning.cycle_real_s)
			p.day.append(copy)
		director._people.append(p)
		director._by_id[p.id] = p


static func run(parent: Node, count: int, hour: float, ticks: int, at: Vector2, yaw: float, full_limit: int,
		light_level: bool = true, flee: int = 0) -> Dictionary:
	var tree: SceneTree = parent.get_tree()
	Game.new_game(1)
	Clock.hold(&"loading", true)
	var slice: VillageSlice = VillageSlice.build(parent, hour, at, yaw)
	var director: VillageDirector = slice.director
	director.body_limit = count
	if full_limit > 0:
		director.full_limit = full_limit
	director.levels.enabled = light_level
	populate(director, count, hour)
	await slice.settle()
	for i: int in range(SETTLE_TICKS):
		await tree.physics_frame
	Clock.hold(&"loading", false)
	var fled: int = _massacre(director, flee)
	var full_most: int = 0
	var tick_us: Array[int] = []
	var director_us: Array[int] = []
	var was: int = Time.get_ticks_usec()
	for i: int in range(ticks):
		await tree.physics_frame
		var now: int = Time.get_ticks_usec()
		tick_us.append(now - was)
		director_us.append(director.last_usec)
		was = now
		if flee > 0 and i > 30 and i % 10 == 0:
			var full: int = 0
			for id: StringName in director.people():
				full += 1 if director.body_of(id) != null and not director.is_light(id) else 0
			full_most = maxi(full_most, full)
			was = Time.get_ticks_usec()
	var bodies: int = 0
	var light: int = 0
	for id: StringName in director.people():
		var body: CombatActor = director.body_of(id)
		if body != null:
			bodies += 1
			light += 1 if director.is_light(id) else 0
	var out: Dictionary = {"fled": fled, "full_most": full_most, "count": count, "bodies": bodies, "light": light, "mean_ms": VillageProbe._mean(tick_us) / 1000.0,
			"p95_ms": VillageProbe._pct(tick_us, 0.95) / 1000.0, "p99_ms": VillageProbe._pct(tick_us, 0.99) / 1000.0,
			"worst_ms": VillageProbe._pct(tick_us, 1.0) / 1000.0, "director_ms": VillageProbe._mean(director_us) / 1000.0,
			"director_worst_ms": VillageProbe._pct(director_us, 1.0) / 1000.0}
	parent.remove_child(slice)
	slice.free()
	for i: int in range(5):
		await tree.physics_frame
	return out


## The `count` people nearest to the well flee from it, as their moods would have them after a killing there.
static func _massacre(director: VillageDirector, count: int) -> int:
	var watch: VillageWatch = WitnessService.current().watch if WitnessService.current() != null else null
	if watch == null or count <= 0:
		return 0
	watch.attach_all()
	var well: Vector3 = director._places[&"plc_well"].position
	var near: Array[Vector2] = []
	var ids: Array[StringName] = director.people()
	for i: int in range(ids.size()):
		var mood: VillageMood = watch.mood_of(ids[i])
		if mood != null and not mood.is_watch and director.body_of(ids[i]) != null:
			near.append(Vector2(director.body_of(ids[i]).global_position.distance_to(well), i))
	near.sort()
	for k: int in range(mini(count, near.size())):
		watch.mood_of(ids[int(near[k].y)]).begin(VillageRules.Reaction.FLEE)
	return mini(count, near.size())
