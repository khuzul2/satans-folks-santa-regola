extends Node
## Plays the potions and the first ritual as one evening in the real game (studio/craft/plan.md, game-design.md 16 beats 3 to 7), headless
## and at the frame rate of --fixed-fps, so a night takes minutes. The player is driven by InputEvents alone (keys and the right stick, or
## with --pad the gamepad alone): the game reads them as from a person; the ways come from the village's own navigation mesh. Not played: the
## walk to the inn and the Dream (skipped as the tests do), and what a line `PLACE` or `CHEAT` names.
##
## godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/playtest/evening_bot.tscn -- --case=evening --save-dir=<empty dir>
## Cases: evening (all of it, saved and loaded after each step), order, gust, turn, letgo, bench (left in each step, a blow, death),
## opening (page and candle before the Dream), rite (from the root to the dawn),
## thief (a house by night, awake and asleep),
## crossroads (--valley=N --count=20: the rite by night, who comes?).
## --pad: gamepad only. --calm: no wolf packs and no ambushes. --house=<plc_home_..>: which house is named.
## Lines begin with [EB]: BEAT (seconds of play), SAY, NOISE, DEED, WOUND, WAVE, WOLVES, SAVE (what a load changed), FAULT, done.

const MAIN: String = "res://scenes/main.tscn"
const CROSS: Vector2 = Vector2(0.0, 196.0)
const PAD_UI: Dictionary[String, JoyButton] = {"down": JOY_BUTTON_DPAD_DOWN, "right": JOY_BUTTON_DPAD_RIGHT, "ok": JOY_BUTTON_A, "back": JOY_BUTTON_B}
const KEY_UI: Dictionary[String, Key] = {"down": KEY_DOWN, "right": KEY_RIGHT, "ok": KEY_ENTER, "back": KEY_ESCAPE}
const LAG: float = 60.0
const DZ: float = 0.2                                   # of the look actions (project.godot)

var _case: String = "evening"
var _dir: String = ""
var _house: StringName = &"plc_home_smith"
var _pad: bool = false
var _seed: int = 1
var _start_hour: float = 20.0
var _main: GameMain
var _p: Player
var _down: Dictionary[StringName, bool] = {}
var _tick: int = 0
var _beat_at: int = 0
var _beat_hour: float = 0.0
var _faults: int = 0
var _focus: StringName = &""
var _hits: int = 0
var _count: int = 1
var _lit: bool = true
var _calm: bool = false
var _watch: Watch
var _last_noise: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		var v: String = a.get_slice("=", 1)
		if a.begins_with("--case="):
			_case = v
		elif a.begins_with("--save-dir="):
			_dir = v
		elif a.begins_with("--house="):
			_house = StringName(v)
		elif a.begins_with("--valley="):
			_seed = v.to_int()
		elif a.begins_with("--start="):
			_start_hour = v.to_float()
		elif a.begins_with("--count="):
			_count = v.to_int()
		elif a == "--calm":
			_calm = true
		elif a == "--lit=0":
			_lit = false
		elif a == "--pad":
			_pad = true
	_wire()
	_run.call_deferred()


func _physics_process(_d: float) -> void:
	_tick += 1
	if _watch != null and _p != null and is_instance_valid(_p) and _tick % 15 == 0:
		_look_about()


func say(text: String) -> void:
	print("[EB] %7.1f d%d %s %s" % [float(_tick) / LAG, Clock.day(), VillageProbe.clock_text(), text])


func fault(text: String) -> void:
	_faults += 1
	say("FAULT " + text)


func check(ok: bool, text: String) -> bool:
	if ok:
		say("ok " + text)
	else:
		fault(text)
	return ok


func beat(what: String) -> void:
	say("BEAT %s: %.1f s (%.2f h to %.2f h) pennies=%d shadow=%d points=%d" % [what, float(_tick - _beat_at) / LAG, _beat_hour, Clock.now_hours(),
			Game.state.player.pennies, Soul.shadow(), Game.state.run.shadow_points])
	_beat_at = _tick
	_beat_hour = Clock.now_hours()


func _wire() -> void:
	Bus.focus_changed.connect(func(k: StringName) -> void: _focus = k)
	Bus.line_said.connect(func(who: StringName, k: StringName) -> void: say("SAY %s %s: %s" % [who, k, tr(k)]))
	Bus.deed_committed.connect(func(d: Deed) -> void: say("DEED %s subject=%s witnesses=%d" % [d.id, d.subject_id, d.witnesses]))
	Bus.shadow_changed.connect(func(a: int, b: int) -> void: say("SHADOW %d -> %d" % [a, b]))
	Bus.mark_gained.connect(func(m: StringName, s: int) -> void: say("MARK %s %d" % [m, s]))
	Bus.ritual_finished.connect(func(r: StringName, ok: bool) -> void: say("RITE %s ok=%s" % [r, ok]))
	Bus.item_changed.connect(func(i: StringName, n: int) -> void: say("ITEM %s %d" % [i, n]))
	Bus.player_wounded.connect(func(n: int, t: Enums.WoundTier) -> void:
		_hits += 1
		say("WOUND points=%d tier=%d" % [n, t]))
	Bus.run_ended.connect(func(c: Enums.RunEnd) -> void:
		say("RUN_ENDED %d" % c)
		if _case == "evening":
			fault("the player died; the evening is over")
			get_tree().quit(1))
	Bus.temptation_started.connect(func(s: Enums.Sin, _w: float) -> void: say("TEMPTED %d" % s))
	Bus.noise_made.connect(func(at: Vector3, r: float, who: StringName) -> void:
		if r >= 12.0 and r != 14.0:                       # 14: the player's own running feet
			say("NOISE %.0f m by %s" % [r, who])
			_last_noise = {"at": at, "r": r, "tick": _tick})


# --- the game -----------------------------------------------------------------------------------------------------------

func open(fresh: bool = true) -> void:
	var t: int = Time.get_ticks_msec()
	if fresh:
		SaveStore.new(_dir).set_current(SaveStore.SLOTS[0], _seed)       # the seed of the valley that has no file yet
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	while not _main.is_ready_to_play:
		await get_tree().physics_frame
	_p = _main.player
	var packs: WolfPacks = WolfPacks.current(get_tree())
	packs.howled.connect(func(i: int, at: Vector3) -> void: say("WOLVES howl %d at %.0f m" % [i, at.distance_to(_p.global_position)]))
	packs.body_placed.connect(func(w: CombatActor) -> void: say("WOLVES a body at %.0f m" % w.global_position.distance_to(_p.global_position)))
	packs.sent_away.connect(func(i: int, why: StringName) -> void: say("WOLVES %d leave: %s" % [i, why]))
	var night: NightDirector = NightDirector.current(get_tree())
	night.wave_started.connect(func(w: WaveDirector) -> void: say("WAVE %s begins" % w.type_id))
	night.wave_ended.connect(func(id: StringName, why: StringName) -> void: say("WAVE %s over: %s" % [id, why]))
	if _calm:                                            # no wolves of the packs, no ambushes: the grey wolf comes all the same
		packs.process_mode = Node.PROCESS_MODE_DISABLED
		night.process_mode = Node.PROCESS_MODE_DISABLED
		say("CHEAT no wolf packs, no ambushes")
	say("%s up after %d ms (seed %d)" % ["game" if fresh else "loaded game", Time.get_ticks_msec() - t, _seed])
	_beat_at = _tick


func close() -> void:
	release_all()
	get_tree().paused = false
	remove_child(_main)
	_main.free()
	_main = null
	for i: int in range(3):
		await get_tree().physics_frame


## Quits and starts again; says what is not as it was. Returns the names of what differs.
func save_and_load(what: String) -> void:
	release_all()
	await frames(5)
	if not Saves.save_now():
		fault("save after %s refused" % what)
	var before: Dictionary = Game.state.to_dict()
	var at: Vector3 = _p.global_position
	var yaw: float = _p.rotation.y
	await close()
	Game.new_game(99)
	await open(false)
	var after: Dictionary = Game.state.to_dict()
	var out: PackedStringArray = []
	_differ(JSON.parse_string(JSON.stringify(before)), JSON.parse_string(JSON.stringify(after)), "", out)       # as numbers of one kind
	say("SAVE %s: moved %.2f m, turned %.2f, differs: %s" % [what, at.distance_to(_p.global_position), absf(angle_difference(yaw, _p.rotation.y)), " | ".join(out)])
	await frames(30)


func _differ(a: Variant, b: Variant, path: String, out: PackedStringArray) -> void:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		for k: Variant in da:
			if not db.has(k):
				out.append("%s/%s gone" % [path, k])
			else:
				_differ(da[k], db[k], "%s/%s" % [path, k], out)
		for k: Variant in db:
			if not da.has(k):
				out.append("%s/%s new" % [path, k])
	elif JSON.stringify(a) != JSON.stringify(b) and not path.begins_with("/time") and not path.contains("rng") and not path.contains("position"):
		out.append("%s: %s -> %s" % [path, JSON.stringify(a).left(60), JSON.stringify(b).left(60)])


func skip_opening() -> void:
	_main.sleep_spot.interactable.trigger(_p)
	await frames(40)
	(_main.opening.dream_node as DreamWorld).skip()
	await until(func() -> bool: return _main.opening.stage == OpeningDirector.Stage.DONE, 20.0)
	await frames(60)


# --- the hands on the devices ---------------------------------------------------------------------------------------------

func key(code: Key, down: bool) -> void:
	var e: InputEventKey = InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func button(i: JoyButton, down: bool) -> void:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.button_index = i
	e.pressed = down
	Input.parse_input_event(e)


func axis(i: JoyAxis, v: float) -> void:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.axis = i
	e.axis_value = v
	Input.parse_input_event(e)


## Presses or lets go what a person would for this action.
func act(a: StringName, down: bool) -> void:
	if _down.get(a, false) == down:
		return
	_down[a] = down
	if a == InputActions.BLOCK or a == InputActions.ATTACK:
		if _pad:
			axis(JOY_AXIS_TRIGGER_LEFT if a == InputActions.BLOCK else JOY_AXIS_TRIGGER_RIGHT, 1.0 if down else 0.0)
		else:
			var m: InputEventMouseButton = InputEventMouseButton.new()
			m.button_index = MOUSE_BUTTON_RIGHT if a == InputActions.BLOCK else MOUSE_BUTTON_LEFT
			m.pressed = down
			Input.parse_input_event(m)
		return
	for e: InputEvent in InputMap.action_get_events(a):
		var k: InputEventKey = e as InputEventKey
		var b: InputEventJoypadButton = e as InputEventJoypadButton
		if k != null and not _pad:
			key(k.physical_keycode, down)
			return
		if b != null and _pad:
			button(b.button_index, down)
			return
	fault("no way to press %s on the %s" % [a, "pad" if _pad else "keyboard"])


func tap(a: StringName) -> void:
	act(a, true)
	await frames(3)
	act(a, false)
	await frames(3)


## In a list on the screen: "down", "ok", "back".
func ui(what: String) -> void:
	for down: bool in [true, false]:
		if _pad:
			var b: JoyButton = PAD_UI[what]
			button(b, down)
		else:
			var k: Key = KEY_UI[what]
			key(k, down)
		for i: int in range(3):
			await get_tree().process_frame


func stick(v: Vector2) -> void:
	axis(JOY_AXIS_RIGHT_X, v.x)
	axis(JOY_AXIS_RIGHT_Y, v.y)


func walk(v: float) -> void:
	if _pad:
		axis(JOY_AXIS_LEFT_Y, -v)
	else:
		act(InputActions.MOVE_FORWARD, v > 0.1)


func release_all() -> void:
	for a: StringName in _down.keys():
		act(a, false)
	stick(Vector2.ZERO)
	axis(JOY_AXIS_LEFT_Y, 0.0)


func frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func wait(s: float) -> void:
	await frames(int(s * LAG))


func until(ok: Callable, s: float) -> bool:
	for i: int in range(int(s * LAG)):
		if ok.call():
			return true
		await get_tree().physics_frame
	return ok.call()


# --- eyes and feet ----------------------------------------------------------------------------------------------------------

## One tick of turning towards a point; how far off the look still is, radians.
func turn_to(at: Vector3) -> float:
	var to: Vector3 = at - _p.camera.global_position
	var ey: float = angle_difference(_p.rotation.y, atan2(-to.x, -to.z))
	var ep: float = atan2(to.y, Vector2(to.x, to.z).length()) - _p.head.rotation.x
	var most: float = 3.0 * Settings.mouse_sensitivity
	var want: Vector2 = Vector2(-ey, -ep) * 9.0 / most             # rad/s wanted, as a share of the stick's most
	want = want.limit_length(1.0)
	stick(want.normalized() * (DZ + (1.0 - DZ) * want.length()) if want.length() > 0.004 else Vector2.ZERO)
	return Vector2(ey, ep).length()


func look_at_point(at: Vector3, s: float = 3.0) -> void:
	for i: int in range(int(s * LAG)):
		if turn_to(at) < 0.008:
			break
		await get_tree().physics_frame
	stick(Vector2.ZERO)
	await frames(2)


func way(to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_p.get_world_3d().navigation_map, _p.global_position, to, true)


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, _main.ground_y(x, z), z)


## Walks there on the mesh, through doors. `near`: how close is enough. `goal` may move (a Callable giving a Vector3).
func go(goal: Variant, near: float = 0.6, run: bool = false, limit_s: float = 240.0) -> bool:
	var path: PackedVector3Array = []
	var i: int = 0
	var anchor: Vector3 = _p.global_position
	var stuck: int = 0
	var stalls: int = 0
	act(InputActions.SPRINT, run and _p.stamina.ratio() > 0.3)
	for t: int in range(int(limit_s * LAG)):
		var to: Vector3 = _where(goal)
		if flat(_p.global_position, to) <= near and absf(_p.global_position.y - to.y) < 2.0:
			walk(0.0)
			act(InputActions.SPRINT, false)
			await frames(6)
			return true
		if _p.wounds.dead:
			break
		if t % 120 == 0:
			path = way(to)
			i = 1
		while i < path.size() - 1 and flat(_p.global_position, path[i]) < 0.4:
			i += 1
		var next: Vector3 = path[i] if i < path.size() else to
		if flat(_p.global_position, next) < 0.4:
			next = to
		next.y = _p.camera.global_position.y - 0.1
		var off: float = turn_to(next)
		walk(1.0 if off < 0.7 else 0.0)
		if run:
			act(InputActions.SPRINT, _p.stamina.ratio() > 0.2)
		if flat(_p.global_position, anchor) > 0.4:
			anchor = _p.global_position
			stuck = 0
		else:
			stuck += 1
		if stuck > 70:
			stuck = 0
			stalls += 1
			walk(0.0)
			act(InputActions.SPRINT, false)
			if not await _through_a_door():
				axis(JOY_AXIS_LEFT_X, 1.0 if stalls % 2 == 0 else -1.0)
				await tap(InputActions.JUMP_MANTLE)
				await frames(25)
				axis(JOY_AXIS_LEFT_X, 0.0)
			path = way(to)
			i = 1
			if stalls > 14:
				break
		await get_tree().physics_frame
	walk(0.0)
	act(InputActions.SPRINT, false)
	say("STUCK on the way to %s, standing at %s" % [_where(goal), _p.global_position])
	return false


func _where(goal: Variant) -> Vector3:
	if goal is Callable:
		var asks: Callable = goal
		return asks.call()
	return goal


## A closed door before the player is opened, a locked one picked.
func _through_a_door() -> bool:
	for n: Node in get_tree().root.find_children("*", "Door", true, false):
		var d: Door = n as Door
		if d == null or d.is_open() or d.interactable.global_position.distance_to(_p.global_position) > 2.6:
			continue
		var mid: Vector3 = (d.interactable.find_children("*", "CollisionShape3D", true, false)[0] as Node3D).global_position
		await look_at_point(mid)
		if interactor().focused() != d.interactable:
			continue
		var hold: float = d.interactable.hold_time
		var t: int = _tick
		await use(d.interactable, hold)
		say("DOOR %s hold=%.1f s took %.1f s, open=%s" % [d.door_id, hold, float(_tick - t) / LAG, d.is_open()])
		await frames(50)
		return d.is_open()
	return false


func interactor() -> PlayerInteractor:
	return _p.get_node(^"PlayerInteractor") as PlayerInteractor


func middle_of(thing: Node3D) -> Vector3:
	for c: Node in thing.find_children("*", "CollisionShape3D", true, false):
		return (c as Node3D).global_position
	return thing.global_position


## The press, or the hold for as long as it asks.
func use(thing: Interactable, hold_s: float = -1.0) -> void:
	var s: float = thing.hold_time if hold_s < 0.0 else hold_s
	act(InputActions.INTERACT, true)
	await frames(3 if s <= 0.0 else int(s * LAG) + 4)
	act(InputActions.INTERACT, false)
	await frames(3)


## Walks up to a thing, looks at it until its prompt stands. False: no way to have it before the eyes.
func reach(thing: Interactable, near: float = 1.0) -> bool:
	for turn: int in range(6):
		var at: Vector3 = middle_of(thing)
		if turn == 0:
			await go(at, near, false, 200.0)
		else:
			await go(at + Vector3(near, 0.0, 0.0).rotated(Vector3.UP, TAU * float(turn) / 6.0), 0.35, false, 8.0)
		await look_at_point(middle_of(thing))
		if interactor().focused() == thing:
			return true
	fault("cannot get %s in focus from %s; focus is %s (enabled=%s)" % [thing.get_path(), _p.global_position, interactor().focused(), thing.enabled])
	return false


func site() -> RiteSite:
	return _main.world.find_child("RiteSite", true, false) as RiteSite


func bench(which: StringName = &"BrewBenchInn") -> BrewBench:
	return _main.world.find_child(String(which), true, false) as BrewBench


# --- talking and buying ------------------------------------------------------------------------------------------------------

## Goes to the person, opens the talk, finds the counter and buys. Gives back what was bought.
func buy(npc: StringName, goods: Array[StringName]) -> Array[StringName]:
	var got: Array[StringName] = []
	var village: VillageDirector = VillageDirector.current()
	if not await until(func() -> bool: return village.body_of(npc) != null, 1.0):
		say("%s has no body yet at %s; walking to the place" % [npc, village.position_of(npc)])
	await go(func() -> Vector3: return village.position_of(npc), 1.6)
	for i: int in range(1200):
		var body: CombatActor = village.body_of(npc)
		if body != null:
			turn_to(body.global_position + Vector3.UP * 1.2)
			if flat(body.global_position, _p.global_position) > 2.0:
				await go(func() -> Vector3: return village.position_of(npc), 1.5, false, 10.0)
			if _focus == &"PROMPT_TALK" and i % 20 == 0:
				stick(Vector2.ZERO)
				await tap(InputActions.INTERACT)
				await frames(20)
			if TalkService.current().talk != null:
				break
		await get_tree().physics_frame
	stick(Vector2.ZERO)
	if TalkService.current().talk == null:
		fault("no talk with %s (focus %s, at %.1f m)" % [npc, _focus, flat(_p.global_position, village.position_of(npc))])
		return got
	for want: StringName in goods:
		for step: int in range(14):
			var talk: Talk = TalkService.current().talk
			if talk == null or talk.line == null:
				break
			if talk.line.counter:
				var row: int = -1
				for k: int in range(talk._offers.size()):
					var o: ShopOffer = talk._offers[k]
					if o.item_id == want or o.recipe_id == want:
						row = k
				if row < 0:
					say("%s does not sell %s" % [npc, want])
					break
				var before: int = Game.state.player.pennies
				say("COUNTER %s" % ", ".join(range(talk.line.choice_keys.size()).map(func(q: int) -> String: return talk.line.row_text(q))))
				await answer(row)
				if Game.state.player.pennies < before:
					got.append(want)
					say("BOUGHT %s for %d, %d left" % [want, before - Game.state.player.pennies, Game.state.player.pennies])
				else:
					say("NOT SOLD %s (%d pennies): %s" % [want, before, tr(TalkService.current().talk.line.text_key) if TalkService.current().talk != null else "talk over"])
				break
			await answer(_towards_counter(talk))
	for step: int in range(8):
		var talk: Talk = TalkService.current().talk
		if talk == null:
			break
		await answer(maxi(talk.line.choice_keys.size() - 1, 0))
	await frames(20)
	return got


func answer(row: int) -> void:
	var talk: Talk = TalkService.current().talk
	if not _pad and not talk.line.choice_keys.is_empty() and row < 9:
		key((KEY_1 + row) as Key, true)
		await frames(3)
		key((KEY_1 + row) as Key, false)
	else:
		while not talk.line.choice_keys.is_empty() and talk.selected != row:
			button(JOY_BUTTON_DPAD_DOWN, true)
			await frames(2)
			button(JOY_BUTTON_DPAD_DOWN, false)
			await frames(2)
		await tap(InputActions.INTERACT)
	await frames(10)


## Which answer leads to the counter by the shortest way.
func _towards_counter(talk: Talk) -> int:
	var best: int = 0
	var least: int = 99
	for i: int in range(talk._choices.size()):
		var d: int = _far_from_counter(talk._def, talk._choices[i].next_id, 0)
		if d < least:
			least = d
			best = i
	return best


func _far_from_counter(def: DialogueDef, id: StringName, depth: int) -> int:
	if id == &"" or depth > 5:
		return 99
	var least: int = 99
	for n: DialogueNode in def.nodes:
		if n.id != id:
			continue
		if n.shop_id != &"":
			return depth
		least = mini(least, _far_from_counter(def, n.next_id, depth + 1))
		for c: DialogueChoice in n.choices:
			least = mini(least, _far_from_counter(def, c.next_id, depth + 1))
	return least


# --- the bench -------------------------------------------------------------------------------------------------------------------

func open_bench(b: BrewBench) -> bool:
	if not await reach(b, 0.9):
		return false
	await use(b)
	await frames(10)
	return check(b.session != null and is_instance_valid(b.session) and b.session.list.is_open(), "the list of formulas is open")


## Picks a formula with the arrow keys or the d-pad. False: it cannot be chosen.
func pick_formula(b: BrewBench, id: StringName) -> bool:
	var list: BrewList = b.session.list
	if not list.rows.has(id) or list.rows[id].disabled:
		say("not to be brewed: %s" % (list.rows[id].text.replace("\n", " / ") if list.rows.has(id) else id + " unknown"))
		return false
	for i: int in range(8):
		if get_viewport().gui_get_focus_owner() == list.rows[id]:
			break
		await ui("down")
	await ui("ok")
	await frames(4)
	return check(b.session.brew != null, "%s begun" % id)


## Works the three steps as a careful hand does, until `stop` says so. `stop`: (Brew) -> bool.
func work(b: BrewBench, stop: Callable = Callable(), stir: bool = true) -> void:
	var s: BrewSession = b.session
	var angle: float = 0.0
	for i: int in range(int(90.0 * LAG)):
		if not is_instance_valid(s) or s.is_over() or _p.state_id != PlayerFsm.Id.BREW:
			break
		var brew: Brew = s.brew
		if stop.is_valid() and stop.call(brew):
			break
		var use_now: bool = false
		stick(Vector2.ZERO)
		if brew.stage == Brew.Stage.WORK:
			match brew.step_id():
				Brew.GRIND:
					if stir:
						angle += TAU * 1.5 / LAG
						stick(Vector2.from_angle(angle))
					else:
						var t: float = fposmod(brew.stroke_clock, brew.tuning.grind_beat_s)
						use_now = brew.stroke_clock > 0.5 and (t < 0.08)
				Brew.HEAT:
					use_now = brew.heat < 0.65
				Brew.POUR:
					use_now = brew.fill < brew.tuning.pour_line - 0.01
		act(InputActions.INTERACT, use_now)
		await get_tree().physics_frame
	act(InputActions.INTERACT, false)
	stick(Vector2.ZERO)


func brew_one(b: BrewBench, id: StringName, stir: bool = true) -> bool:
	if not await open_bench(b):
		return false
	if not await pick_formula(b, id):
		await ui("back")
		await frames(20)
		return false
	var brew: Brew = b.session.brew
	var had: int = Craft.held(Content.recipe(id).output_id)
	await work(b, Callable(), stir)
	say("BREWED %s in %.1f s, missed steps %d, made %d" % [id, brew.total, brew.missed, Craft.held(Content.recipe(id).output_id) - had])
	await frames(90)
	check(_p.state_id == PlayerFsm.Id.FREE, "free after the bench")
	return Craft.held(Content.recipe(id).output_id) > had


## Uses a thing from the character page.
func use_item(id: StringName) -> bool:
	var menu: CharacterMenu = _main.character_menu
	if _pad:
		button(JOY_BUTTON_START, true)
		await wait(1.0)
		button(JOY_BUTTON_START, false)
	else:
		await tap(InputActions.CHARACTER)
	await get_tree().process_frame
	if not check(menu.is_open(), "the character page opens"):
		return false
	await ui("right")
	for i: int in range(14):
		if get_viewport().gui_get_focus_owner() == menu.item_rows[id]:
			break
		await ui("down")
	if get_viewport().gui_get_focus_owner() != menu.item_rows[id]:
		fault("%s cannot be reached on the page by keys" % id)
	await ui("ok")
	await ui("ok")
	if menu.is_open():
		say("REFUSED %s: %s" % [id, menu.refusal_label.text])
		await ui("back")
		return false
	await wait(2.6)
	return true


# --- the rite --------------------------------------------------------------------------------------------------------------------

func harvest() -> bool:
	var m: Mandrake = site().mandrake
	if not await reach(m.interactable):
		return false
	await use(m.interactable)
	if not check(m.dug, "dug out"):
		return false
	await use(m.interactable)
	await frames(60)
	return check(Game.has_item(&"ing_mandrake"), "the root is pulled")


func scratch() -> bool:
	var c: RiteCircle = site().circle
	if not await reach(c.heart, 1.2):
		return false
	await use(c.heart)
	await frames(60)
	return check(c.is_drawn(), "the ring is scratched")


func lay(item: StringName) -> bool:
	var c: RiteCircle = site().circle
	var seat: Interactable = c.seats[c._def.lay_order.find(item)]
	if not await reach(seat, 1.1):
		return false
	await use(seat)
	await until(func() -> bool: return not RiteWork.hands_full(), 4.0)
	await frames(20)
	return check(c.laid.has(item), "%s laid" % item)


func name_house() -> bool:
	var c: RiteCircle = site().circle
	if not await reach(c.heart, 1.1):
		return false
	await use(c.heart)
	await frames(15)
	if not check(c.menu.is_open(), "the list of houses opens"):
		return false
	say("HOUSES %s" % ", ".join(c.menu.rows.keys()))
	if c.menu.rows.is_empty():
		await ui("back")
		return false
	var offered: Array[StringName] = c.menu.rows.keys()
	var home: StringName = _house if offered.has(_house) else offered[0]
	for i: int in range(30):
		if get_viewport().gui_get_focus_owner() == c.menu.rows[home]:
			break
		await ui("down")
	await ui("ok")
	await frames(20)
	return check(c.house == home, "the house named: %s" % home)


## `cups`: how many gusts are answered. `turn_at`: chanted seconds after which the chanter turns round. Gives the outcome's cause.
func chant(cups: int = 9, turn_at: float = INF, let_go_at: float = INF, every: Callable = Callable()) -> StringName:
	var c: RiteCircle = site().circle
	if not await reach(c.heart, 1.1):
		return &"no_focus"
	act(InputActions.INTERACT, true)
	if not await until(func() -> bool: return c.chanting, 1.5):
		act(InputActions.INTERACT, false)
		return &"not_begun"
	var run: RiteRun = c.run
	var cupped: int = 0
	var gust_for: int = 0
	var t: int = _tick
	while c.chanting and is_instance_valid(c):
		if every.is_valid():
			every.call(run)
		var gust: bool = run.gust_left_s > 0.0
		gust_for = gust_for + 1 if gust else 0
		if gust_for == 24 and cupped < cups:                 # 0.4 s: a person sees it lean
			cupped += 1
			act(InputActions.BLOCK, true)
		elif gust_for == 0:
			act(InputActions.BLOCK, false)
		act(InputActions.INTERACT, run.chanted_s < let_go_at)
		stick(Vector2(1.0, 0.0) if run.chanted_s >= turn_at else Vector2.ZERO)
		await get_tree().physics_frame
	release_all()
	say("CHANT %.1f s, cupped %d, outcome %s %s, paused %.1f" % [float(_tick - t) / LAG, cupped, RiteRun.Outcome.keys()[run.outcome], run.cause, run.paused_s])
	await frames(30)
	check(_p.state_id == PlayerFsm.Id.FREE, "free after the chant")
	return run.cause if run.outcome == RiteRun.Outcome.BOTCH else &"done"


## Straight to points of the inn's own frame: its rooms are no part of the village's mesh.
func inn_way(points: Array[Vector2]) -> void:
	var inn: Node3D = _main._inn_place()
	for at: Vector2 in points:
		var to: Vector3 = inn.to_global(Vector3(at.x, 0.0, at.y))
		var i: int = 0
		while flat(_p.global_position, to) > 0.3 and i < 900:
			to.y = _p.camera.global_position.y - 0.1
			walk(1.0 if turn_to(to) < 0.5 else 0.0)
			i += 1
			if i % 150 == 149:
				walk(0.0)
				await _through_a_door()
			await get_tree().physics_frame
		if i >= 900:
			say("STUCK in the inn on the way to %s, standing at %s" % [at, inn.to_local(_p.global_position)])
			break
	walk(0.0)
	stick(Vector2.ZERO)
	await frames(6)


func leave_inn() -> void:
	await inn_way([Vector2(1.0, -5.2)] as Array[Vector2])
	await _through_a_door()
	await inn_way([Vector2(1.0, -6.8), Vector2(0.0, -7.0), Vector2(-4.8, -7.0), Vector2(-4.8, -2.3), Vector2(-4.8, -1.3), Vector2(-2.6, -1.3), Vector2(-1.0, -1.6)] as Array[Vector2])
	await _through_a_door()
	await inn_way([Vector2(-1.0, 2.0), Vector2(-1.0, 4.0)] as Array[Vector2])


func enter_inn() -> void:
	await go(_main._inn_place().to_global(Vector3(-1.0, 0.0, 3.5)), 0.6)
	await inn_way([Vector2(-1.0, 1.4)] as Array[Vector2])
	await _through_a_door()
	await inn_way([Vector2(-1.0, -1.6), Vector2(-2.6, -1.3), Vector2(-4.8, -1.3), Vector2(-4.8, -2.3), Vector2(-4.8, -7.0), Vector2(-3.0, -7.0), Vector2(0.0, -7.0), Vector2(1.0, -6.8)] as Array[Vector2])
	await _through_a_door()
	await inn_way([Vector2(1.0, -5.2), Vector2(1.0, -3.0)] as Array[Vector2])


# --- cases ------------------------------------------------------------------------------------------------------------------------

func _run() -> void:
	match _case:
		"evening":
			await _evening()
		"bench":
			await _bench_ways()
		"opening":
			await _before_the_dream()
		"crossroads":
			await _crossroads()
		"thief":
			await _thief()
		"rite":
			await _at_night(false)
			Game.state.run.places_seen[&"poi_smith"] = Clock.day()
			Game.add_item(&"wpn_knife", 1)
			await _read_formulas()
			await tap(InputActions.JOURNAL)
			await wait(3.0)
			beat("read the formulas")
			await _rite_and_after()
		_:
			await _spoiled(_case)
	say("done case=%s faults=%d" % [_case, _faults])
	get_tree().quit(1 if _faults > 0 else 0)


func _pass_time(hour: float) -> void:
	release_all()
	say("CHEAT the clock hurried to %.2f" % hour)
	while fposmod(hour - Clock.now_hours(), 24.0) < 23.0 and not _p.wounds.dead:
		Clock.advance(1.0)                               # as the running clock does it: bells and days are told
		await get_tree().physics_frame


func _read_formulas() -> void:
	var reader: JournalReader = JournalReader.current()
	await tap(InputActions.JOURNAL)
	await wait(5.0)
	if not check(reader.is_out(), "the journal is out"):
		return
	var turns: int = 0
	while reader.spread < reader._spread_of(Journal.FORMULAS) and turns < 12:
		await tap(InputActions.JOURNAL_NEXT)
		await wait(1.5)
		turns += 1
	check(reader.spread == reader._spread_of(Journal.FORMULAS), "the formulas lie open after %d turns" % turns)


func _evening() -> void:
	await open()
	await skip_opening()
	check(Game.has_item(&"ing_candle") and Rites.knows(Rites.SMALL_HOURS), "awake with candle and page")
	say("PURSE %d, items %s" % [Game.state.player.pennies, Game.state.player.items])
	beat("wake")
	await save_and_load("waking")
	var b: BrewBench = bench()
	if await reach(b.leaf, 0.9):
		await use(b.leaf)
	check(b.leaf_taken(), "the leaf is taken")
	beat("leaf")
	await open_bench(b)
	for id: StringName in b.session.list.rows:
		say("LIST %s" % b.session.list.rows[id].text.replace("\n", " / "))
	await ui("back")
	await frames(30)
	check(_p.state_id == PlayerFsm.Id.FREE, "the list closes")
	await take_knife()
	await save_and_load("the leaf")
	await leave_inn()
	beat("out of the inn")
	await buy(&"npc_herbalist", [&"ing_beeswax", &"ing_honey", &"ing_yarrow", &"rec_hemlock"] as Array[StringName])
	beat("the herbalist")
	await buy(&"npc_blacksmith", [&"itm_filings"] as Array[StringName])
	beat("the smith")
	say("PURSE left %d; garlic costs %d" % [Game.state.player.pennies, Shop.price_today(Shop.offer_of(Shop.def(&"shop_herbalist"), &"itm_garlic"), &"npc_herbalist")])
	await save_and_load("the shopping")
	await enter_inn()
	beat("back to the room")
	b = bench()
	await brew_one(b, &"rec_silver_wax")
	beat("paste")
	await brew_one(b, &"rec_poultice", false)
	beat("poultice")
	await save_and_load("the brewing")
	await tap(InputActions.QUICK_1)
	await frames(60)
	say("IN HAND %s" % (_p.combat.weapon.id if _p.combat.weapon != null else &"nothing"))
	if _p.combat.weapon != null:
		await use_item(&"alc_silver_wax")
		check(Craft.coating_left(_p.combat.weapon.id) > 0, "the blade is coated (%d hits)" % Craft.coating_left(_p.combat.weapon.id))
	await tap(InputActions.QUICK_1)                      # and away with it: a drawn blade after dusk has the watch upon you
	await wait(1.0)
	beat("coat")
	await save_and_load("the coating")
	await _pass_time(18.6)
	await leave_inn()
	beat("waited for dusk")
	await go(ground(3.0, 192.0), 1.5)
	beat("to the crossroads")
	await _pass_time(20.02)
	beat("waited for the hour")
	await _rite_and_after()


func _rite_and_after() -> void:
	await _rite_whole()
	if _p.wounds.dead:
		return
	await _sleeping_house()
	if _p.wounds.dead:
		return
	await _pass_time(4.98)
	await wait(4.0)
	beat("till dawn")
	check(not Rites.is_house_asleep(Game.state.run.sleeping_house), "the house wakes at dawn")
	check(not site().circle.is_drawn(), "the ring is gone at dawn")
	say("RUN deeds=%s notes=%s" % [Game.state.run.deed_counts, Game.state.run.day_notes])
	await save_and_load("dawn")


func take_knife() -> void:
	var spots: WeaponSpots = _main.world.get_node("WeaponSpots") as WeaponSpots
	var knife: Interactable = spots.spots.get("spot_knife")
	if knife != null and await reach(knife, 0.9):
		await use(knife)
	if check(Arsenal.is_owned(&"wpn_knife"), "the knife is taken"):
		return
	_who_is_hit(knife)
	Game.add_item(&"wpn_knife", 1)
	say("CHEAT the knife")


## From how many places round a thing would the eye's ray meet it first? Eyes at standing and crouching height, looks at its middle and its ends.
func _who_is_hit(thing: Interactable) -> void:
	var shape: CollisionShape3D = thing.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	var box: Vector3 = (shape.shape as BoxShape3D).size
	var found: Dictionary[String, int] = {}
	for h: float in [0.4, 0.75, 1.0]:
		for ring: float in [0.3, 0.6, 1.0, 1.5]:
			for k: int in range(24):
				var eye: Vector3 = shape.global_position + Vector3(ring, h, 0.0).rotated(Vector3.UP, TAU * float(k) / 24.0)
				for end: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD] as Array[Vector3]:
					var to: Vector3 = shape.global_transform * (end * box * 0.47)
					var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + (to - eye).normalized() * 2.2, Layers.INTERACT | Layers.WORLD | Layers.DOOR, [_p.get_rid()])
					q.collide_with_areas = true
					var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
					var body: Object = hit.get("collider")
					var who: String = String((body as Node).name) if body != null else "nothing"
					found[who] = found.get(who, 0) + 1
	say("RAYS at %s (box %s): %s" % [thing.name, box, found])
	# from where a person stands before the bench: which looks round the thing's middle, a finger's breadth apart, offer it?
	var b: BrewBench = bench()
	var eyes: Vector3 = Vector3(0.0, 0.75, 0.75)
	for side: float in [-0.5, 0.0, 0.5]:
		var from: Vector3 = b.global_transform * (eyes + Vector3(side, 0.0, 0.0))
		var row: Dictionary[String, int] = {}
		for x: int in range(-8, 9):
			for y: int in range(-8, 9):
				var to: Vector3 = shape.global_position + b.global_basis.x * float(x) * 0.02 + b.global_basis.z * float(y) * 0.02
				var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + (to - from).normalized() * 2.2, Layers.INTERACT | Layers.WORLD | Layers.DOOR, [_p.get_rid()])
				q.collide_with_areas = true
				var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
				var body: Object = hit.get("collider")
				var who: String = String((body as Node).name) if body != null else "nothing"
				row[who] = row.get(who, 0) + 1
		say("RAYS standing at the bench, %.1f m to the side: %s" % [side, row])


func _rite_whole() -> void:
	if not await harvest():
		return
	beat("dig and pull")
	await wait(6.0)
	_who_heard()
	await save_and_load("the root")
	await scratch()
	beat("scratch")
	await save_and_load("the ring")
	check(site().circle.is_drawn(), "the ring is there after the load")
	await lay(&"ing_mandrake")
	await lay(&"ing_candle")
	beat("lay")
	await save_and_load("the things laid")
	say("LAID after the load: %s" % [site().circle.laid])
	for item: StringName in [&"ing_mandrake", &"ing_candle"] as Array[StringName]:
		if not site().circle.laid.has(item):
			await lay(item)
	await name_house()
	beat("name the house")
	var how: StringName = await chant()
	beat("chant")
	if not check(how == &"done", "the rite is done (%s)" % how):
		return
	check(Soul.shadow() == 2, "Shadow 2 (is %d)" % Soul.shadow())
	var miclet: MicletDirector = MicletDirector.current(get_tree())
	var seen: bool = await until(func() -> bool: return miclet.wolf != null, 10.0)
	say("GREY WOLF before he looked up: %s" % seen)
	for i: int in range(int(80.0 * LAG)):                 # up from the circle, and slowly round, as one does after such a thing
		if miclet.wolf != null:
			seen = true
			break
		stick(Vector2(0.35, clampf(_p.head.rotation.x * 4.0, -1.0, 1.0) if absf(_p.head.rotation.x) > 0.05 else 0.0))
		await get_tree().physics_frame
	stick(Vector2.ZERO)
	say("GREY WOLF %s" % ("at %.0f m after %.0f s" % [miclet.wolf.global_position.distance_to(_p.global_position), float(_tick - _beat_at) / LAG] if seen else "did not come in 90 s, blocked=%s" % miclet._blocked()))
	await save_and_load("the rite")
	for page: JournalPage in Journal.pages():
		if page.kind == Journal.DAYS or page.kind == Journal.FIRST or page.kind == Journal.FORMULAS:
			say("JOURNAL %s: %s" % [page.kind, " / ".join(page.blocks.map(func(block: Dictionary) -> String: return str(block["text"])))])


## Who of the village heard the last loud thing, and who comes.
func _who_heard() -> void:
	var near: PackedStringArray = []
	for id: StringName in VillageDirector.current().people():
		var a: CombatActor = VillageDirector.current().body_of(id)
		if a != null and a.global_position.distance_to(_p.global_position) < 90.0:
			near.append("%s %.0f m state=%d" % [id, a.global_position.distance_to(_p.global_position), a.brain.state])
	say("NEAR %s" % (", ".join(near) if not near.is_empty() else "nobody"))


func _sleeping_house() -> void:
	var home: PlaceDef = VillageDirector.current().place_def(Game.state.run.sleeping_house)
	if home == null:
		return
	var door: Door = VillageDirector.current().door_of(home.door_id)
	say("SLEEPING %s behind %s: locked=%s strength=%d" % [home.id, home.door_id, door.locked if door != null else "-", door.lock_strength() if door != null else -1])
	var deeds: Dictionary = Game.state.run.deed_counts.duplicate()
	await go(home.outside, 0.9, true)
	beat("back to the house")
	await go(home.position, 0.8, false, 60.0)
	beat("in")
	for t: int in range(4):
		await go(home.position + Vector3(1.2, 0.0, 0.0).rotated(Vector3.UP, TAU * float(t) / 4.0), 0.4, false, 6.0)
	var spots: WeaponSpots = _main.world.get_node("WeaponSpots") as WeaponSpots
	for id: String in spots.spots:
		var thing: Interactable = spots.spots[id]
		if is_instance_valid(thing) and flat(thing.global_position, home.position) < 9.0 and thing.has_meta(&"owner"):
			if await reach(thing, 0.9):
				await use(thing)
				await frames(10)
				say("STOLEN %s" % id)
	await wait(3.0)
	for k: String in Game.state.run.deed_counts:
		if Game.state.run.deed_counts[k] != deeds.get(k, 0):
			say("NEW DEED %s" % k)
	_who_heard()
	await save_and_load("in the sleeping house")
	await go(home.outside, 0.9, false, 60.0)
	beat("steal and leave")


## The same house by night, awake first and then under the candle: what a break-in costs with and without the rite.
func _thief() -> void:
	for asleep: bool in [false, true] as Array[bool]:
		await _at_night(false)
		Game.state.run.sleeping_house = _house
		Game.state.run.sleeping_until = float(Clock.day() + 1) * 24.0 if asleep else 0.0
		Bus.ritual_finished.emit(&"rit_small_hours", true)       # the doors look again
		var outside: Vector3 = VillageDirector.current().place_def(_house).outside
		_place(Vector2(outside.x, outside.z))
		await wait(2.0)
		say("THIEF asleep=%s" % asleep)
		await _sleeping_house()
		say("THIEF asleep=%s deeds %s status %d wounds %d" % [asleep, Game.state.run.deed_counts, Soul.status(), Game.state.player.wound_points])
		if not asleep:
			await close()
			for f: String in DirAccess.get_files_at(_dir):
				DirAccess.remove_absolute(_dir.path_join(f))


## Awake, at the crossroads at the given hour with candle and root: the ways a rite goes wrong.
func _at_night(root: bool = true) -> void:
	await open()
	await skip_opening()
	Game.state.run.places_seen[&"poi_house_1"] = Clock.day()
	_place(CROSS + Vector2(0.0, 3.0))
	Clock.set_hour(_start_hour)
	var packs: WolfPacks = WolfPacks.current(get_tree())       # they have gone their round since the player woke
	packs._bind()
	for s: int in range(int(ClockRules.seconds_of_hour(_start_hour, Clock.tuning) * 2.0)):
		for i: int in range(packs.packs.size()):
			packs._wander(i, 0.5)
	if root:
		Game.add_item(&"ing_mandrake", 1)
	say("CHEAT hour, place%s" % (", root" if root else ""))
	await wait(1.5)


func _place(at: Vector2) -> void:
	_p.velocity = Vector3.ZERO
	_p.global_position = ground(at.x, at.y) + Vector3.UP * 0.05
	say("PLACE %s" % at)


func _spoiled(how: String) -> void:
	await _at_night()
	await scratch()
	var c: RiteCircle = site().circle
	if how == "order":
		await lay(&"ing_candle")
		await lay(&"ing_mandrake")
	else:
		await lay(&"ing_mandrake")
		await lay(&"ing_candle")
	await name_house()
	var got: StringName = &""
	match how:
		"gust":
			got = await chant(0)
		"onegust":
			got = await chant(1)
		"turn":
			got = await chant(9, 6.0)
		"letgo":
			got = await chant(9, INF, 5.0)
		_:
			got = await chant()
	say("OUTCOME %s -> %s; laid=%s drawn=%s house=%s marks=%s candle=%d root=%d" % [how, got, c.laid, c.is_drawn(), c.house, Game.state.run.marks,
			Craft.held(&"ing_candle"), Craft.held(&"ing_mandrake")])
	await wait(2.0)
	say("AGAIN at once")
	if how == "order":
		for item: StringName in [&"ing_candle", &"ing_mandrake"] as Array[StringName]:
			var seat: Interactable = c.seats[c._def.lay_order.find(item)]
			if await reach(seat, 1.1):
				await use(seat)
				await until(func() -> bool: return not RiteWork.hands_full(), 4.0)
				await frames(20)
		await lay(&"ing_mandrake")
		await lay(&"ing_candle")
	if c.house == &"":
		await name_house()
	check(await chant() == &"done", "a second try succeeds")


func _bench_ways() -> void:
	await open()
	await skip_opening()
	for id: StringName in [&"ing_beeswax", &"itm_filings", &"ing_honey", &"ing_yarrow"] as Array[StringName]:
		Game.add_item(id, 9)
	var b: BrewBench = bench()
	if await reach(b.leaf, 0.9):
		await use(b.leaf)
	say("CHEAT nine of each")
	await brew_one(b, &"rec_silver_wax", true)
	await brew_one(b, &"rec_poultice", false)
	for step: StringName in [Brew.GRIND, Brew.HEAT, Brew.POUR] as Array[StringName]:
		for way_out: String in ["back", "blow"]:
			var had: Array = [Craft.held(&"ing_honey"), Craft.held(&"ing_yarrow"), Craft.held(&"alc_poultice")]
			if not await open_bench(b) or not await pick_formula(b, &"rec_poultice"):
				continue
			await work(b, func(r: Brew) -> bool: return r.step_id() == step and r.stage == Brew.Stage.WORK and r.clock > 1.0)
			if way_out == "back":
				if _pad:
					button(JOY_BUTTON_B, true)
					await frames(3)
					button(JOY_BUTTON_B, false)
				else:
					await tap(InputActions.MOVE_BACK)
			else:
				_p.wounds.hurt(1)
			await frames(6)
			check(_p.state_id != PlayerFsm.Id.BREW, "%s in %s leaves the bench" % [way_out, step])
			await wait(1.5)
			say("LEFT %s by %s: honey %d->%d yarrow %d->%d poultice %d->%d weapon=%s offhand put by=%s eye=%.3f" % [step, way_out, had[0], Craft.held(&"ing_honey"),
					had[1], Craft.held(&"ing_yarrow"), had[2], Craft.held(&"alc_poultice"), _p.combat.weapon, _p.off_hand.put_by, _p.camera.position.length()])
			_p.wounds.apply_true_healing(0)
	if await open_bench(b) and await pick_formula(b, &"rec_poultice"):
		await work(b, func(r: Brew) -> bool: return r.step_id() == Brew.HEAT and r.clock > 1.0)
		say("DEATH at the bench")
		while not _p.wounds.dead:
			_p.wounds.hurt(3)
		check(await until(func() -> bool: return _main.curtain != null and _main.curtain.screen != null, 20.0), "the quiet screen comes")
		await close()
		Game.new_game(99)
		await open(false)
		say("NEXT RUN %d: items %s recipes %s candle=%d gifts=%s" % [Game.state.valley.run_number, Game.state.player.items, Game.state.run.recipes,
				Craft.held(&"ing_candle"), Game.flag(RiteSite.GIFTS_FLAG)])


## The first evening, before the bed: is any of it to be had?
func _before_the_dream() -> void:
	await open()
	check(not Game.has_item(&"ing_candle"), "no candle before the Dream")
	await wait(2.0)
	_place(CROSS + Vector2(0.0, 3.0))
	Clock.set_hour(20.5)
	await wait(1.0)
	var m: Mandrake = site().mandrake
	say("OPENING the root at 20:30: enabled=%s" % m.interactable.enabled)
	if m.interactable.enabled:
		await harvest()
		check(not site().circle.heart.enabled, "no circle without the page")
	var b: BrewBench = bench()
	var at: Vector3 = b.global_position
	_p.global_position = _main.sleep_spot.global_position + Vector3(0.9, 0.2, 0.0)
	say("PLACE the rented room (bench at %s)" % at)
	await wait(1.0)
	if await reach(b.leaf, 0.9):
		await use(b.leaf)
	say("OPENING leaf taken=%s" % b.leaf_taken())
	if await open_bench(b):
		await ui("back")
	await frames(30)
	await save_and_load("the bench before the Dream")
	await skip_opening()
	say("AWAKE items=%s recipes=%s hour=%.2f" % [Game.state.player.items, Game.state.run.recipes, Clock.now_hours()])
	check(Game.has_item(&"ing_candle"), "the candle on waking")


## The rite's whole length at the crossroads by night, `--count` nights from `--valley` on, begun at hours spread from 20:00 to 03:00: what comes, and
## is the rite done? Nobody fights back. One line `XR` a night. With --lit=0 the lantern is out.
func _crossroads() -> void:
	var first: int = _seed
	var done: int = 0
	var met: int = 0
	for n: int in range(_count):
		_seed = first + n
		_start_hour = fposmod(20.05 + 7.0 * float(n) / float(maxi(_count, 2) - 1), 24.0)
		await _at_night(false)
		if not _lit:
			await tap(InputActions.TOGGLE_LIGHT)
		_watch = Watch.new()
		_watch.began = _tick
		var hits: int = _hits
		var hour: float = Clock.now_hours()
		var how: StringName = &"stopped"
		if await harvest():
			_watch.steps.append("root %.0f" % _since())
			if await scratch() and await lay(&"ing_mandrake") and await lay(&"ing_candle") and await name_house():
				_watch.steps.append("chant from %.0f" % _since())
				how = await chant()
		var took: float = _since()
		var w: Watch = _watch
		_watch = null
		done += 1 if how == &"done" else 0
		met += 1 if w.hunted_s >= 0.0 else 0
		say("XR seed=%d hour=%.1f took=%.0f s (%s) rite=%s hits=%d wounds=%d wave=%s wolves=%d nearest=%.0f m hunted from %.0f s, night rolled %d" % [_seed, hour, took,
				", ".join(w.steps), how, _hits - hits, Game.state.player.wound_points, w.wave, w.wolves, w.nearest, w.hunted_s, Game.state.night.count])
		if n < _count - 1:
			await close()
			for f: String in DirAccess.get_files_at(_dir):
				DirAccess.remove_absolute(_dir.path_join(f))
	say("XR SUM of %d nights: rite done %d, somebody after the player %d" % [_count, done, met])


func _since() -> float:
	return float(_tick - _watch.began) / LAG


## What comes at the player while the rite goes on.
class Watch:
	var began: int = 0
	var steps: PackedStringArray = []
	var wave: String = "none"
	var wolves: int = 0
	var nearest: float = 999.0
	var hunted_s: float = -1.0


func _look_about() -> void:
	var packs: WolfPacks = WolfPacks.current(get_tree())
	var night: NightDirector = NightDirector.current(get_tree())
	if packs == null or night == null:
		return
	if night.wave != null:
		_watch.wave = "%s (%s)" % [night.wave.type_id, WaveDirector.Phase.keys()[night.wave.phase]]
	for n: Node in get_tree().get_nodes_in_group(GroupNames.HOSTILE):
		var a: CombatActor = n as CombatActor
		if a == null or not a.is_alive() or a.staged:
			continue
		var d: float = a.global_position.distance_to(_p.global_position)
		if d < 100.0 and a.brain != null and a.brain.state != Brain.S.IDLE and _watch.hunted_s < 0.0:
			_watch.hunted_s = _since()
			say("HUNTED by %s at %.0f m" % [a.actor_id, d])
		_watch.nearest = minf(_watch.nearest, d)
	var w: int = 0
	for p: WolfPacks.Pack in packs.packs:
		w += p.bodies.size()
	_watch.wolves = maxi(_watch.wolves, w)
