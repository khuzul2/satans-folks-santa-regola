extends Node
## What more eyes change (studio/village/plan-66.md, part C): plays murder, blood, a found body, a break-in and massacres in the real
## village with its 66 people and prints what the village does, one line per case and seed.
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/playtest/village_eyes.tscn -- --cases=a_day,c --seeds=1,2,3
## Cases: a_day a_dusk a_night (a murder), b (blood through the square), c (a body in the morning), d (a break-in), e5 e10 e20
## (massacres, with the burials of the mornings after), save (the worst save 66 people can make, weighed and timed). `--out=<abs json>`, `--scale=N` (default 2).

const SQUARE: Vector2 = Vector2(5.0, 9.0)
const AWAY: Vector2 = Vector2(0.0, -150.0)      # the player after the deed: out of sight of everybody
const R = VillageRules.Reaction

var slice: VillageSlice
var watch: VillageWatch
var director: VillageDirector
var cries: Array[int] = []                       # the second of the case in which somebody cried out or gave an order
var _voices: int = 0
var _peak_voices: int = 0                        # most voices raised within one second
var _seen_history: Dictionary[StringName, int] = {}
var _reacted: Dictionary[StringName, int] = {}   # who reacted -> the gravest thing they did
var _peak: int = 0
var _peak_cries: int = 0
var _gathered: Dictionary[StringName, bool] = {}
var _calm_at: float = 0.0
var _witnesses: Array[int] = []


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	Bus.deed_committed.connect(func(d: Deed) -> void:
		if d.id == &"deed_murder" or d.id == &"deed_murder_key":
			_witnesses.append(d.witnesses))
	Engine.time_scale = _arg("scale", "2").to_float()
	var out: Array[Dictionary] = []
	for seed_text: String in _arg("seeds", "1,2,3").split(","):
		for case_id: String in _arg("cases", "a_day,a_dusk,a_night,b,c,d,e5,e10,e20").split(","):
			var row: Dictionary = _worst_save(seed_text.to_int()) if case_id == "save" else await _case(case_id, seed_text.to_int())
			row["case"] = case_id
			row["seed"] = seed_text.to_int()
			out.append(row)
			print("[EYES] ", JSON.stringify(row))
	var file: String = _arg("out", "")
	if not file.is_empty():
		FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(out, " "))
	Engine.time_scale = 1.0
	get_tree().quit()


func _case(case_id: String, seed_value: int) -> Dictionary:
	ProjectilePool.reset()
	Game.new_game(seed_value)
	cries.clear()
	_seen_history.clear()
	_reacted.clear()
	_gathered.clear()
	_witnesses.clear()
	_peak = 0
	_peak_cries = 0
	_voices = 0
	_peak_voices = 0
	_calm_at = 0.0
	var hour: float = {"a_dusk": 18.5, "a_night": 2.0, "c": 6.0, "d": 2.0}.get(case_id, 9.5)
	Clock.hold(&"loading", true)
	slice = VillageSlice.build(self, hour, SQUARE)
	director = slice.director
	watch = slice.world.get_node("VillageWatch") as VillageWatch
	await slice.settle()
	await _frames(240)
	Clock.hold(&"loading", false)
	var row: Dictionary = {}
	if case_id.begins_with("a_"):
		row = await _murder(SQUARE)
	elif case_id == "b":
		row = await _bloody()
	elif case_id == "c":
		row = await _body_in_the_morning()
	elif case_id == "d":
		row = await _break_in()
	elif case_id.begins_with("e"):
		row = await _massacre(case_id.substr(1).to_int())
	row["standing"] = Game.state.run.standing_hundredths
	row["shadow_points"] = Game.state.run.shadow_points
	row["fear"] = watch.fear()
	remove_child(slice)
	slice.free()
	await _frames(5)
	return row


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _living() -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for id: StringName in director.people():
		var a: CombatActor = director.body_of(id)
		if a != null and a.is_alive():
			out.append(a)
	return out


func _nearest(at: Vector2) -> CombatActor:
	var best: CombatActor = null
	var best_d: float = INF
	for a: CombatActor in _living():
		var d: float = Vector2(a.global_position.x, a.global_position.z).distance_to(at)
		if d < best_d:
			best = a
			best_d = d
	return best


## The player beside `a`, facing them.
func _go_to(a: CombatActor) -> void:
	var at: Vector3 = a.global_position + a.forward() * 1.4
	slice.player.global_position = at + Vector3.UP * 0.1
	slice.player.velocity = Vector3.ZERO
	var to: Vector3 = a.global_position - at
	slice.player.rotation.y = atan2(-to.x, -to.z)


func _strike(a: CombatActor, attacker: StringName = &"player") -> void:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = attacker
	h.kind = Enums.MoveKind.HEAVY
	h.damage = 1000.0
	h.part = Enums.BodyPart.TORSO
	h.tags = Enums.TAG_SLASH
	h.direction = -slice.player.global_transform.basis.z
	h.point = a.global_position + Vector3.UP * 1.2
	EnemyHit.land(h, a, slice.player, a.rules)


## One look at the village, once a second.
func _look(second: float) -> void:
	var busy: int = 0
	var cried: int = 0
	for id: StringName in watch.moods:
		var m: VillageMood = watch.moods[id]
		if not is_instance_valid(m.actor):
			continue
		var from: int = _seen_history.get(id, 0)
		for i: int in range(from, m.history.size()):
			var r: int = m.history[i]
			var was: int = _reacted.get(id, 0)
			_reacted[id] = maxi(was, r)
			if r == R.FLEE or r == R.CALL_WATCH or r == R.AVOID or r == R.ORDER:
				cried += 1
				cries.append(int(second))
		_seen_history[id] = m.history.size()
		if m.gather_left_s > 0.0:
			_gathered[id] = true
		if m.reaction != R.NONE:
			busy += 1
	for id: StringName in watch._hiding:
		busy += 1
	for a: CombatActor in _living():
		var brain: VillagerBrain = a.brain as VillagerBrain
		if brain != null and brain.provoked:
			busy += 1
	_peak = maxi(_peak, busy)
	_peak_cries = maxi(_peak_cries, cried)
	_peak_voices = maxi(_peak_voices, watch.cries_made - _voices)
	_voices = watch.cries_made
	if busy > 0:
		_calm_at = second


func _watch_for(seconds: int, each: Callable = Callable()) -> void:
	for s: int in range(seconds):
		var per: int = maxi(roundi(60.0 / Engine.time_scale), 1)
		for i: int in range(per):
			if each.is_valid():
				each.call(s, i)
			await get_tree().physics_frame
		Game.state.player.wound_points = 0
		_look(float(s + 1))


## Who is still not back at their day, and why.
func _left() -> Dictionary:
	var out: Dictionary[String, int] = {}
	for id: StringName in watch.moods:
		var m: VillageMood = watch.moods[id]
		if is_instance_valid(m.actor) and m.reaction != R.NONE:
			var key: String = R.keys()[m.reaction]
			out[key] = (out[key] if out.has(key) else 0) + 1
	out["hiding"] = watch._hiding.size()
	for a: CombatActor in _living():
		var brain: VillagerBrain = a.brain as VillagerBrain
		if brain != null and brain.provoked:
			out["provoked"] = (out["provoked"] if out.has("provoked") else 0) + 1
	return out


## 66 people who all know of 20 killings, 20 of them dead, their bodies still evidence: the median of 20 writings.
func _worst_save(seed_value: int) -> Dictionary:
	Game.new_game(seed_value)
	for i: int in range(66):
		var npc: NpcState = Game.npc(StringName("amb_%02d" % (i + 1)))
		npc.suspicion = 100.0
		for k: int in range(20):
			var fact: StringName = StringName("%samb_%02d" % [VillageRules.FACT_MURDER, k + 1])
			VillageRules.tell([] as Array[StringName], npc.knows, fact)
		npc.alive = i >= 20
		if i < 20:
			var e: Evidence = Evidence.new()
			e.subject_id = StringName("amb_%02d" % (i + 1))
			e.position = Vector3(float(i), 3.2, -float(i))
			Game.add_evidence(e)
			Game.state.valley.dead_npcs[e.subject_id] = 1
	var times: Array[float] = []
	var bytes: int = 0
	for i: int in range(20):
		var one: Dictionary = _save_cost()
		times.append(one["ms"])
		bytes = one["bytes"]
	times.sort()
	return {"bytes": bytes, "ms_median": times[10], "ms_worst": times[19]}


## What the save weighs now and what it costs the main thread to write it out.
func _save_cost() -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var d: Dictionary = Game.state.to_dict()
	var text: String = JSON.stringify(d, "", true, true)
	return {"bytes": text.length(), "ms": float(Time.get_ticks_usec() - t0) / 1000.0}


func _summary() -> Dictionary:
	var kinds: Dictionary[String, int] = {}
	for id: StringName in _reacted:
		var key: String = R.keys()[_reacted[id]]
		kinds[key] = kinds.get(key, 0) + 1
	return {"reacted": _reacted.size(), "by": kinds, "gathered": _gathered.size(), "cries": cries.size(),
			"cries_in_one_s": _peak_cries, "voices": _voices, "voices_in_one_s": _peak_voices, "peak_busy": _peak, "calm_s": _calm_at}


func _murder(at: Vector2) -> Dictionary:
	var victim: CombatActor = _nearest(at)
	var where: Vector3 = victim.global_position
	var victim_id: StringName = victim.actor_id
	_go_to(victim)
	await _frames(2)
	_strike(victim)
	var seers: int = watch.witness.last_seers.size()
	var told: int = watch.witness.witnesses(where, Enums.WitnessKind.SOUND, victim_id).size()
	_look(0.0)
	await _watch_for(4)
	slice.put_player(AWAY, 0.0)
	await _watch_for(200)
	var row: Dictionary = _summary()
	row["victim"] = String(victim_id)
	row["saw"] = seers
	row["heard"] = told
	row["knows"] = _who_knows("murder:")
	return row


func _who_knows(prefix: String) -> int:
	var n: int = 0
	for id: StringName in Game.state.npcs:
		if Game.state.npcs[id].knows.any(func(f: StringName) -> bool: return String(f).begins_with(prefix)):
			n += 1
	return n


func _bloody() -> Dictionary:
	Game.state.player.blood = 1.0
	var from: Vector2 = SQUARE + Vector2(-20.0, 0.0)
	var to: Vector2 = SQUARE + Vector2(20.0, 0.0)
	var walk: Callable = func(s: int, i: int) -> void:
		var t: float = clampf((float(s) + float(i) * Engine.time_scale / 60.0) / 30.0, 0.0, 1.0)
		slice.put_player(from.lerp(to, t), -PI * 0.5)
	await _watch_for(30, walk)
	slice.put_player(AWAY, 0.0)
	await _watch_for(90)
	return _summary()


func _body_in_the_morning() -> Dictionary:
	var victim: CombatActor = _nearest(SQUARE)
	var id: StringName = victim.actor_id
	slice.put_player(AWAY, 0.0)
	_strike(victim, &"en_brigand")
	await _watch_for(150)
	var row: Dictionary = _summary()
	row["found"] = watch.unfound().is_empty()
	row["knows"] = _who_knows("body:")
	row["victim"] = String(id)
	return row


func _break_in() -> Dictionary:
	var sleepers: Dictionary[StringName, int] = {}
	for id: StringName in director.people():
		var home: PlaceDef = director.home_of(id)
		if home != null and home.indoors and director.is_asleep(id):
			sleepers[home.id] = sleepers.get(home.id, 0) + 1
	var house: StringName = &""
	for id: StringName in sleepers:
		if sleepers[id] == 4:
			house = id
			break
	if house == &"":
		return {"house": "none", "sleepers": sleepers.values()}
	var place: PlaceDef = Content.get_def(house) as PlaceDef
	var stay: Callable = func(_s: int, _i: int) -> void:
		slice.player.global_position = place.position + Vector3.UP * 0.05
	await _watch_for(20, stay)
	slice.put_player(AWAY, 0.0)
	await _watch_for(90)
	var row: Dictionary = _summary()
	row["house"] = String(house)
	row["sleepers"] = sleepers[house]
	var key: String = "deed_trespass:%s" % house
	row["trespass"] = Game.state.run.deed_counts[key] if Game.state.run.deed_counts.has(key) else 0
	return row


## `count` killed through one morning, one by one, wherever they are; then the mornings after.
func _massacre(count: int) -> Dictionary:
	var dead: int = 0
	var watch_dead: int = 0
	var standing_after: Array[int] = []
	var shadow_after: Array[int] = []
	while dead < count:
		var alive: Array[CombatActor] = _living()
		if alive.is_empty():
			break
		var victim: CombatActor = _nearest(SQUARE)
		if director.look_of(victim.actor_id) < 0:
			watch_dead += 1
		_go_to(victim)
		await _frames(2)
		_strike(victim)
		dead += 1
		if dead == 5 or dead == 10 or dead == 20:
			standing_after.append(Game.state.run.standing_hundredths)
			shadow_after.append(Game.state.run.shadow_points)
		await _watch_for(3)
	slice.put_player(AWAY, 0.0)
	await _watch_for(120)
	var row: Dictionary = _summary()
	row["killed"] = dead
	row["watch_dead"] = watch_dead
	row["standing_at"] = standing_after
	row["shadow_at"] = shadow_after
	row["witnesses"] = _witnesses.duplicate()
	row["knows"] = _who_knows("murder:")
	row["left"] = _left()
	# the mornings after: the burial director and the crosses
	var burial: BurialDirector = get_tree().get_first_node_in_group(BurialDirector.GROUP) as BurialDirector
	var mornings: Array[Dictionary] = []
	slice.put_player(SQUARE, 0.0)                 # the player in the village, the people out round them
	for k: int in range(2):
		Clock.wake_to_dawn()
		Clock.set_hour(7.0)
		await _frames(30)
		if burial != null:
			burial.refresh(false)
		await _frames(30)
		mornings.append({"day": Clock.day(), "burial": burial != null and burial.active, "mourners": burial.mourners.size() if burial != null else -1,
				"crosses": burial.crosses_shown if burial != null else -1, "out": _living().size()})
		Clock.set_hour(11.0)
		await _frames(30)
		if burial != null:
			burial.refresh(false)
	row["mornings"] = mornings
	row["save"] = _save_cost()
	return row
