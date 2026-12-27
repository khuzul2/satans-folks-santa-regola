class_name SaveSession
extends RefCounted
## GameMain's side of saving: whether this start saves at all and where, which valley and state the game begins with, and
## what only the scene knows (the view, the opening's stage, what is in the hands, lights on the ground).

const SAVE_DIR_ARG: String = "--save-dir="
const NEW_VALLEY_ARG: String = "--new-valley"
## With one of these the command line asks for something else than the player's own game.
const FOREIGN_ARGS: Array[String] = ["--seed=", "--yard", "--cmd=", "--exact-yard", "--exact-perf", "--quit-after-s="]
## RunState flags (the state classes are contracts and hold no field for these).
const STAGE: StringName = &"save_opening_stage"
const PITCH: StringName = &"save_view_pitch_udeg"
const TORCH_BURN: StringName = &"save_torch_burn_ms"
const TORCH_OUT: StringName = &"save_torch_out"
const OFF_HAND_SLOT: StringName = &"offhand"
const WEAPON_SLOT: StringName = &"weapon"
const MICRO: float = 1000000.0
const DREAM_BELOW_M: float = 100.0              # the Dream lies far under the bed (DreamWorld.DEPTH_M)

static var _new_valley_done: bool = false      # --new-valley counts once a process, not again after the scene is reloaded

var main: GameMain
var store: SaveStore
var slot: StringName = &""
var resumed: bool = false                      # Game.state came from a file: the player stands where they were
var unreadable: Array[String] = []             # nothing of the valley can be read: saving waits for the player's word
var newer: bool = false                        # a newer game wrote the valley: its files stay as they are, nothing is saved
var _bed_position: Vector3 = Vector3.ZERO
var _bed_yaw: float = 0.0
var _visiting: bool = false                    # the dream village is up: the file holds the player beside the bed
var _visit_position: Vector3 = Vector3.ZERO
var _visit_yaw: float = 0.0


## The folder to save in, or "" for no saving. `is_game`: the scene is the running program's main scene.
static func directory_for(override: String, user_args: PackedStringArray, engine_args: PackedStringArray,
		is_game: bool, headless: bool) -> String:
	if not override.is_empty():
		return override
	for a: String in user_args:
		if a.begins_with(SAVE_DIR_ARG):
			return a.substr(SAVE_DIR_ARG.length())
	if not is_game or headless or Settings.started_by_tools(engine_args, user_args):
		return ""
	for a: String in user_args:
		for foreign: String in FOREIGN_ARGS:
			if a == foreign or (foreign.ends_with("=") and a.begins_with(foreign)):
				return ""
	return SaveStore.DEFAULT_DIR


func _init(p_main: GameMain, directory: String) -> void:
	main = p_main
	store = SaveStore.new(directory)


## Replaces the new game in Game.state by the valley played last. `valley_seed`: of a valley that has no file yet.
func open(valley_seed: int, new_valley: bool) -> void:
	var current: Dictionary = store.current()
	var new_seed: int = valley_seed
	if current.is_empty():
		slot = SaveStore.SLOTS[0]
	else:
		slot = current["slot"]
		var kept_seed: int = current["seed"]
		if kept_seed != 0:
			new_seed = kept_seed
	if new_valley and not _new_valley_done and store.has_files(slot):
		new_seed += 1
		slot = store.free_slot(slot)
	_new_valley_done = _new_valley_done or new_valley
	var read: SaveStore.Result = store.read(slot)
	match read.status:
		SaveStore.Status.OK:
			_adopt(GameState.from_dict(read.data))
		SaveStore.Status.UNREADABLE:
			unreadable = read.unreadable
			Log.error(&"saves", &"valley_unreadable", {"slot": slot})
		SaveStore.Status.NEWER:
			newer = true
			Log.error(&"saves", &"valley_from_newer_game", {"slot": slot})
		_:
			if new_seed != Game.state.valley.world_seed:
				Game.new_game(new_seed)
	if unreadable.is_empty() and not newer:
		store.set_current(slot, Game.state.valley.world_seed)
	Log.info(&"saves", &"opened", {"slot": slot, "status": read.status, "run": Game.state.valley.run_number, "day": Game.state.time.day,
			"source": read.source.get_file()})


func _adopt(state: GameState) -> void:
	var rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
	var over: bool = NextRun.is_over(state, rules.wound_points_max)
	if over:
		state = NextRun.make(state, Clock.tuning.start_hour)
		Log.info(&"saves", &"next_run", {"run": state.valley.run_number, "day": state.time.day})
	enter(state)
	resumed = not over


## Makes `state` the running game.
static func enter(state: GameState) -> void:
	Game.state = state
	Game.state.time.held_by = &""                       # whoever held the clock is gone
	Rng.restore_states()
	Clock.set_hour(Game.state.time.hour)                # the clock reads the loaded day and hour


## Before the valley is built: the opening's stage, and where the player stands.
func apply_opening() -> void:
	if not resumed:
		return
	var stage: int = _flag(STAGE)
	var opening: OpeningDirector = main.opening
	if stage == OpeningDirector.Stage.WAKING or stage == OpeningDirector.Stage.DONE:
		opening.stage = OpeningDirector.Stage.DONE
	# FALLING_ASLEEP and DREAM begin again at the bed: the player stands where they lay down and uses it once more.


func look_pitch() -> float:
	return deg_to_rad(float(_flag(PITCH)) / MICRO)


## After the ground is there: what is in the hands and on the ground, the sky, the HUD. Then saving starts.
func start() -> void:
	if resumed:
		restore_hands(main.player)
		ProjectilePool.restore_saved(main.world)
		Bus.weather_changed.emit(Game.state.time.weather)
		var hud: Node = main.get_node_or_null(^"Hud")
		if hud != null:
			for n: Node in hud.find_children("*", "Control", true, false):
				if n is WoundIndicator:
					(n as WoundIndicator).show_loaded()
	if unreadable.is_empty() and not newer:
		_start_saving()


## The player has read that the valley cannot be read: its files are set aside and the new one is saved from now on.
func accept_unreadable() -> void:
	store.keep_aside(unreadable)
	unreadable = []
	store.set_current(slot, Game.state.valley.world_seed)
	_start_saving()


func _start_saving() -> void:
	Saves.service.begin(store, slot)
	Saves.service.prepare = prepare
	Saves.service.gather = gather
	Saves.save_now()


## The pause menu's "New valley": this one is written and kept, the next start is an empty slot.
func leave_for_new_valley() -> void:
	Saves.save_leaving()
	var next_seed: int = Game.state.valley.world_seed + 1
	Saves.service.end()
	slot = store.free_slot(slot)
	store.set_current(slot, next_seed)


func close() -> void:
	if Saves.service.store == store:
		Saves.save_leaving()
		Saves.service.end()


# --- the scene -------------------------------------------------------------------------------------------------------

## What the hands hold and which lights lie on the ground, into Game.state (saving, and the valley while the yard is open).
static func capture_hands(p: Player) -> void:
	var equipped: Dictionary[StringName, StringName] = Game.state.player.equipped
	equipped.erase(WEAPON_SLOT)                    # head, hands and feet are not the scene's to say
	if p.combat.weapon != null:
		equipped[WEAPON_SLOT] = p.combat.weapon.id
	equipped[OFF_HAND_SLOT] = StringName(str(int(p.off_hand.kind)))
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	flags.erase(TORCH_BURN)
	flags.erase(TORCH_OUT)
	if p.off_hand.kind == OffHand.Kind.TORCH:
		flags[TORCH_BURN] = roundi(p.off_hand.torch.burn_left_s * 1000.0)
		if not p.off_hand.torch.lit:
			flags[TORCH_OUT] = 1
	var lights: Array[Dictionary] = []
	for d: DroppedLight in p.off_hand.dropped:
		if is_instance_valid(d) and d.is_inside_tree():
			lights.append({"item_id": String(d.kind), "position": JsonUtil.from_vec3(d.global_position), "lit": d.lit,
					"burn_left_s": d.burn_left_s})
	Game.state.world.dropped_lights = lights


## Gives a freshly built player what `capture_hands` wrote. The lights are laid first and straight on the ground, so that a
## two-handed weapon neither loses them nor drops a fresh lantern in their place.
static func restore_hands(p: Player) -> void:
	var equipped: Dictionary[StringName, StringName] = Game.state.player.equipped
	var drawn: StringName = equipped[WEAPON_SLOT] if equipped.has(WEAPON_SLOT) else &""
	if not Content.has_def(drawn):
		drawn = &""
	elif not Arsenal.is_owned(drawn):
		Game.add_item(drawn, 1)                     # a file of before the weapons were owned
	Arsenal.arm(p)
	for rec: Dictionary in Game.state.world.dropped_lights:
		var torch: bool = str(rec.get("item_id", "")) == String(PlayerLantern.KIND_TORCH)
		p.off_hand.lay(OffHand.Kind.TORCH if torch else OffHand.Kind.LANTERN, JsonUtil.get_bool(rec, "lit", true),
				JsonUtil.get_float(rec, "burn_left_s", -1.0), JsonUtil.get_vec3(rec, "position"))
	if equipped.has(OFF_HAND_SLOT):
		var kind: OffHand.Kind = String(equipped[OFF_HAND_SLOT]).to_int() as OffHand.Kind
		p.off_hand.grant(kind)
		p.off_hand.select(kind)
		var flags: Dictionary[StringName, int] = Game.state.run.flags
		if kind == OffHand.Kind.TORCH and flags.has(TORCH_BURN):
			p.off_hand.torch.burn_left_s = float(flags[TORCH_BURN]) / 1000.0
			p.off_hand.torch.set_lit(not flags.has(TORCH_OUT))
	if drawn != &"" and (p.combat.weapon == null or p.combat.weapon.id != drawn):
		p.combat.toggle(drawn)                      # a key pressed while loading may have drawn it: toggling would put it away


func on_stage(stage: OpeningDirector.Stage) -> void:
	if stage == OpeningDirector.Stage.FALLING_ASLEEP and main.player != null:
		_bed_position = main.player.global_position
		_bed_yaw = main.player.rotation.y
	Saves.service.request()


## DreamVisit: from now (or no longer) the player is in a dream. What was written as they lay down stands meanwhile.
func visiting(value: bool, at: Vector3, yaw: float) -> void:
	_visiting = value
	_visit_position = at
	_visit_yaw = yaw


func prepare() -> void:
	Game.state.run.flags[STAGE] = int(main.opening.stage)
	var p: Player = main.player
	if p == null or not p.is_inside_tree() or p.combat == null:
		return                                          # on the way out: what the last tick wrote stands
	if _visiting:
		return                                          # hands, lights and view are as they were at the bed
	var state: PlayerState = Game.state.player
	state.position = p.global_position
	state.yaw = p.rotation.y
	Game.state.run.flags[PITCH] = roundi(rad_to_deg(p.head.rotation.x) * MICRO)
	capture_hands(p)


## The Dream lies far from the valley: a file written while it is up holds the bed.
func gather(d: Dictionary) -> void:
	if _visiting:
		var dreamer: Dictionary = d["player"]
		dreamer["position"] = JsonUtil.from_vec3(_visit_position)
		dreamer["yaw"] = _visit_yaw
	if main.opening.stage == OpeningDirector.Stage.DREAM:
		var player: Dictionary = d["player"]
		player["position"] = JsonUtil.from_vec3(_bed_position)
		player["yaw"] = _bed_yaw
		# and a light dropped in the Dream is not written: it is carried again on waking
		var world: Dictionary = d["world"]
		var lights: Array = world["dropped_lights"]
		world["dropped_lights"] = lights.filter(func(l: Dictionary) -> bool:
			return JsonUtil.get_vec3(l, "position").y > _bed_position.y - DREAM_BELOW_M)


func _flag(id: StringName) -> int:
	return Game.state.run.flags[id] if Game.state.run.flags.has(id) else 0
