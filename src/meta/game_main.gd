class_name GameMain
extends Node3D
## The game (scenes/main.tscn): a new game, the streamed slice world, the player on the south road at
## 18:30 facing north, the HUD, the pause menu and the opening director. The Clock is held with the
## reason `loading` until the ground around the player exists, so no time passes while it streams in.
## `Systems` is the slot for services that arrive later (weather, ...).
## When a run ends (Game.end_run, outside the yard) RunCurtain shows the fall and the quiet screen; "The next evening"
## loads this scene again, and the next run begins as at a program start (game-design.md 11).

signal ready_to_play
signal yard_entered
signal valley_entered
signal new_valley_prepared              # "New valley" in a game that is not the running scene (tests)
signal next_evening_prepared            # the same for "The next evening"

const DEFAULT_SEED: int = 1
const SEED_ARG: String = "--seed="
const LOADING: StringName = &"loading"
const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const ENVIRONMENT_SCENE: String = "res://scenes/world/environment.tscn"
const SLEEP_SPOT_SCENE: String = "res://scenes/ui/sleep_spot.tscn"
## The arrival point on the south road (game-design.md 3, poi_arrival) and the inn.
const ARRIVAL_XZ: Vector2 = Vector2(0.0, 470.0)
const INN_XZ: Vector2 = Vector2(18.0, 92.0)
const LAND_FRAMES: int = 10
const REFERENCE_SIZE: Vector2i = Vector2i(1920, 1080)
## The combat yard (M2-P): entered and left from the pause menu. Debug builds get the arena with the Shift+F1..F6 spawn keys.
const YARD_SCENE: String = "res://scenes/arenas/combat_arena.tscn"
const YARD_SCENE_DEBUG: String = "res://scenes/arenas/combat_arena_enemies.tscn"
const YARD_ARG: String = "--yard"
const SWITCH_FADE_S: float = 0.5
const SETTLE_FRAMES: int = 3

@export var opening: OpeningDirector
@export var fade: FadeOverlay
@export var pause_menu: PauseMenu
@export var systems: Node

## Set before entering the tree: saves to this folder (tests and tools). Empty: the command line and the start decide.
var save_dir: String = ""
var saves: SaveSession                   # null: this game neither reads nor writes a file
var save_notice: SaveNotice
var world: Node3D
var streamer: WorldStreamer
var player: Player
var sleep_spot: SleepSpot
var visit: DreamVisit                    # the way into the dream village and back
var talks: TalkService                   # conversations; outside the streamed world, so it runs while that stands still
var _wake_marker: Marker3D
var is_ready_to_play: bool = false
var in_yard: bool = false
var yard: CombatArena
var yard_controller: YardController
var character_menu: CharacterMenu
var curtain: RunCurtain                  # not null: the run has ended
var loading: LoadingScreen               # covers the picture while the valley is built; null again once it has faded
## Set before entering the tree: show the loading screen also where it is left out (tests and tool runs).
var force_loading_screen: bool = false
var first_start_path: String = FirstStart.PATH      # a test gives its own
## The next run of a game whose file does not hold the end of the last one (it saves nothing, or the write failed):
## carried in memory across the reload of the scene.
static var _heir: GameState = null
var _field: HeightField
var _leaving: bool = false
var _switching: bool = false
var _prewarmed: bool = false
var _stash_position: Vector3 = Vector3.ZERO
var _stash_yaw: float = 0.0
var _stash_hour: float = 0.0
var _stash_valid: bool = false
var _run_snapshot: Dictionary = {}       # the valley's run state while the yard is open (the yard is a training ground)


func _ready() -> void:
	if "--exact-perf" in OS.get_cmdline_user_args():     # trial "exact cuts": the frame-time run has its own scene
		ExactCuts.enabled = true
		get_tree().change_scene_to_file.call_deferred("res://tools/capture/exact_perf.tscn")
		return
	_configure_window()
	Game.new_game(_seed_from_args())
	Settings.load_settings()
	add_child(GraphicsQuality.new())                     # before the prewarms: they compile with these settings
	PauseMenu.apply_volume()
	_open_save()
	_take_heir()
	Bus.run_ended.connect(_on_run_ended)
	PauseMenu.apply_window_mode(get_window())
	Clock.hold(LOADING, true)
	_field = HeightField.shared()
	_wire_menu()
	visit = DreamVisit.new()
	visit.main = self
	add_child(visit)
	talks = TalkService.new()
	talks.name = "Talks"
	add_child(talks)
	var voices: TalkVoice = TalkVoice.new()
	voices.name = "TalkVoice"
	add_child(voices)
	voices.watch(talks)
	var satan: SatanVoice = SatanVoice.new()
	satan.name = "SatanVoice"
	add_child(satan)
	var small_talk: SmallTalk = SmallTalk.new()
	small_talk.name = "SmallTalk"
	add_child(small_talk)
	var confessions: Confessions = Confessions.new()     # before Rumours: at dawn what is taken off is gone before a name is picked
	confessions.name = "Confessions"
	add_child(confessions)
	var rumours: Rumours = Rumours.new()
	rumours.name = "Rumours"
	add_child(rumours)
	var mass: Mass = Mass.new()
	mass.name = "Mass"
	add_child(mass)
	var regola: Regola = Regola.new()                    # after Talks: it hears when an exchange ends
	regola.name = "Regola"
	add_child(regola)
	var last_words: LastWords = LastWords.new()
	last_words.name = "LastWords"
	add_child(last_words)
	var journal: Journal = Journal.new()                 # last: at dawn the name and the confessional's lies are settled first
	journal.name = "Journal"
	add_child(journal)
	var reader: JournalReader = JournalReader.new()       # after Journal: it hears what is written
	reader.name = "JournalReader"
	reader.main = self
	add_child(reader)
	_add_price_of_sin()
	var back: bool = false
	if saves != null:
		saves.apply_opening()
		back = saves.resumed and Game.state.player.position != Vector3.ZERO
		if back:
			_stash_valid = true
			_stash_position = Game.state.player.position
			_stash_yaw = Game.state.player.yaw
	if _wants_loading_screen():
		_show_loading_screen(saves != null and saves.resumed)
		if loading.first_start:
			FirstStart.show_picture()
	_build_valley(back)
	SnowLine.make(self)                                  # LORE-4: the snow on the walls comes down with the Shadow
	if back:
		player.set_look(_stash_yaw, saves.look_pitch())
	_begin.call_deferred()


## What follows a Cede in the world (GD 4): the lines of the bell, the Obsessed, the provocations.
func _add_price_of_sin() -> void:
	var fallout: Fallout = Fallout.new()
	fallout.name = "Fallout"
	add_child(fallout)
	var obsession: FalloutObsession = FalloutObsession.new()
	obsession.name = "Obsession"
	obsession.fallout = fallout
	add_child(obsession)
	var provocations: FalloutProvocations = FalloutProvocations.new()
	provocations.name = "Provocations"
	add_child(provocations)
	provocations.watch_talks(talks)


func _open_save() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var directory: String = SaveSession.directory_for(save_dir, args, OS.get_cmdline_args(), get_tree().current_scene == self,
			DisplayServer.get_name() == "headless")
	if directory.is_empty():
		return
	saves = SaveSession.new(self, directory)
	saves.open(_seed_from_args(), SaveSession.NEW_VALLEY_ARG in args)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Saves.save_leaving()


func _exit_tree() -> void:
	DreamTownBuild.finish_reading()
	if saves != null:
		saves.close()


func _on_new_valley() -> void:
	if saves == null or in_yard or _switching:
		return
	saves.leave_for_new_valley()
	_reload(new_valley_prepared)


## Only the player's own start: tools and tests want the picture itself.
func _wants_loading_screen() -> bool:
	if force_loading_screen:
		return true
	return get_tree().current_scene == self and DisplayServer.get_name() != "headless" \
			and not Settings.started_by_tools(OS.get_cmdline_args(), OS.get_cmdline_user_args())


func _show_loading_screen(resumed: bool) -> void:
	if loading != null:
		return
	loading = LoadingScreen.new()
	loading.name = "LoadingScreen"
	loading.line_key = &"UI_LOADING_RESUME" if resumed else &"UI_LOADING_NEW"
	loading.day = Game.state.time.day + 1 if resumed else 0      # the first day is 0
	loading.first_start = FirstStart.is_first(first_start_path)
	loading.tree_exited.connect(func() -> void: loading = null)
	add_child(loading)
	pause_menu.blocked = true            # a paused tree would stall the landing


func _load_progress(share: float) -> void:
	if loading != null:
		loading.set_progress(share)


## Loads the game scene again. What lives outside the scene is put to rest first.
func _reload(prepared_signal: Signal) -> void:
	# The load holds one picture for seconds: let it be the loading screen's. (Not the current scene: no wait, tests
	# and tools get the signal at once.)
	if get_tree().current_scene == self and _wants_loading_screen():
		_show_loading_screen(false)
		loading.line.text = ""
		get_tree().paused = false
		for i: int in range(2):
			await get_tree().process_frame
	talks.close(&"forced")
	ProjectilePool.reset()
	DismemberGuard.clear()
	BloodFx.smear_pending = 0
	CombatActor.reset_serial()
	Audio.set_combat(false)
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)        # the heartbeat stops and the next wound is a first one again
	var coord: Node = get_tree().get_first_node_in_group(AttackCoordinator.GROUP)
	if coord != null:
		coord.queue_free()
	get_tree().paused = false
	if saves != null:
		saves.close()                    # this scene's last write: nothing of it reaches the file after this
		saves = null
	Game.new_game(_seed_from_args())     # as at a program start: the HUD of the new scene is ready before its GameMain is
	if get_tree().current_scene == self:
		get_tree().reload_current_scene()
	else:
		prepared_signal.emit()


# --- the end of a run --------------------------------------------------------------------------------------------------

## A fall in the yard is the yard's own (YardController), and a run ends only once.
func _on_run_ended(_cause: Enums.RunEnd) -> void:
	if yard != null or curtain != null:
		return
	if saves != null:
		Game.state.run.flags[NextRun.RUN_OVER] = 1       # SaveService writes it at once; this covers a write it held back
	if player != null:
		player.wounds.dead = true                        # a Surrender too: this body takes no more, and ends no second time
		player.feed(PlayerCommand.new())
	opening.halted = true
	pause_menu.close()
	character_menu.close()
	pause_menu.run_over = true
	pause_menu.yard_button.disabled = true
	curtain = RunCurtain.new()
	curtain.name = "RunCurtain"
	curtain.main = self
	add_child(curtain)


## The button "The next evening". With a save the next run is read from the file, exactly as at a program start; a game
## killed before the new run is written reads the same ended run again, so the run is counted once.
## M3-14 (scars, the Fate Roll) belongs in NextRun.make, which both ways go through.
func next_evening() -> void:
	if curtain == null or _leaving:
		return
	_leaving = true
	var on_disk: bool = saves != null and Saves.save_leaving()
	if not on_disk:
		Game.state.run.flags[NextRun.RUN_OVER] = 1       # Game.end_run has counted this death
		_heir = NextRun.make(Game.state, Clock.tuning.start_hour)
	_reload(next_evening_prepared)


func _take_heir() -> void:
	if _heir == null:
		return
	SaveSession.enter(_heir)
	_heir = null
	if saves != null:
		saves.resumed = false


func _start_saving() -> void:
	Saves.service.write_failed.connect(_on_write_failed, CONNECT_DEFERRED)
	saves.start()
	pause_menu.offer_new_valley(not saves.newer)
	if saves.unreadable.is_empty() and not saves.newer:
		return
	pause_menu.blocked = true
	save_notice = SaveNotice.new()
	save_notice.name = "SaveNotice"
	if saves.newer:
		save_notice.kind = SaveNotice.Kind.NEWER
	add_child(save_notice)
	save_notice.accepted.connect(func() -> void:
		if not saves.newer:
			saves.accept_unreadable()
		pause_menu.blocked = false
		player.input.capture_mouse(true))


func _on_write_failed() -> void:
	var note: SaveNotice = SaveNotice.new()
	note.name = "SaveFailed"
	note.kind = SaveNotice.Kind.WRITE_FAILED
	add_child(note)


## The run is over: nothing leads away from it but the next run.
func _run_over() -> bool:
	return curtain != null or Game.state.run.flags.has(NextRun.RUN_OVER) or (player != null and player.wounds.dead)


## Ground height at (x, z); the streamed terrain follows the same height field.
func ground_y(x: float, z: float) -> float:
	return _field.height_at(x, z) if _field != null else 0.0


func _begin() -> void:
	await _settle()
	ready_to_play.emit()
	if YARD_ARG in OS.get_cmdline_user_args():
		var smoke: YardSmoke = YardSmoke.new()
		smoke.name = "YardSmoke"
		add_child(smoke)
		smoke.run(self)
	elif ExactCuts.enabled and ExactYard.ARG in OS.get_cmdline_user_args():
		var exact: ExactYard = ExactYard.new()      # trial "exact cuts": straight to a brigand in the yard
		exact.name = "ExactYard"
		add_child(exact)
		exact.run(self)


## Waits for the ground, lets the body land and gives the player the world.
func _settle() -> void:
	if loading != null:
		var chunk: Callable = func(_key: Vector2i) -> void: _load_progress(streamer.load_share() * 0.5)
		streamer.chunk_loaded.connect(chunk)
	if not streamer.is_settled():
		await streamer.settled
	_load_progress(0.5)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	for i: int in range(LAND_FRAMES):
		await get_tree().physics_frame             # let the body land on the terrain
	_load_progress(0.6)
	if not _prewarmed:
		_prewarmed = true
		DreamTownBuild.request_bake()              # read beside what follows, in a thread of its own
		await DreamWorld.prewarm(self)             # the Dream's meshes and shaders, before the first minute is played
		_load_progress(0.75)
		await MicletDirector.prewarm(self)         # and the grey wolf's, so its first coming costs nothing
		_load_progress(0.82)
		await PaleDetail.prewarm(self)             # and the pale detail of the night's enemies, which else stalls the first one seen
		_load_progress(0.9)
		await LivingFlames.prewarm(self)           # and the flames: candles, wax, forge sparks, the torch
		await ColdBreath.prewarm(self)             # and the breath in the cold air
		await AmbushWarmup.prewarm(self)           # and the wounds of the bodies that are cut exactly
		await HearthSmoke.prewarm(self)            # and the smoke over the roofs
		await JournalReader.prewarm(self)          # and the journal in the hands
		await DreamTown.prewarm(self, func(share: float) -> void: _load_progress(0.9 + 0.09 * share))   # and the dream village
	Clock.hold(LOADING, false)
	player.input.capture_mouse(true)
	if loading != null:
		pause_menu.blocked = false      # before saving starts: its notice about an unreadable file blocks it again
	if saves != null and not is_ready_to_play and not in_yard and not _switching:
		_start_saving()
	is_ready_to_play = true
	if loading != null:
		if loading.first_start:
			FirstStart.is_over(first_start_path)
		loading.finish()


## The world, the player, the bed. `back_at`: the player stands where they left (a return from the yard) instead of on the south road.
func _build_valley(back: bool) -> void:
	_build_world()
	_build_player(back)
	_build_sleep_spot()
	_wire_opening()
	visit.use_bed(sleep_spot)


func _build_world() -> void:
	var packed: PackedScene = load(TerrainConsts.SLICE_WORLD_PATH) as PackedScene
	world = packed.instantiate() as Node3D
	world.name = "World"
	add_child(world)
	streamer = _find_streamer()
	# One WorldEnvironment in the tree: if the slice brings none of the real controller, replace its plain one.
	if WorldEnvironmentController.current() == null:
		for child_name: String in ["WorldEnvironment", "Sun"]:
			var old: Node = world.get_node_or_null(child_name)
			if old != null:
				world.remove_child(old)
				old.free()
		var env: Node = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
		env.name = "Environment"
		world.add_child(env)


func _find_streamer() -> WorldStreamer:
	var found: WorldStreamer = WorldStreamer.current()
	if found != null:
		return found
	return world.get_node("Streamer") as WorldStreamer


func _build_player(back: bool = false) -> void:
	player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_DISABLED     # until the ground is there
	add_child(player)
	if back and _stash_valid:
		player.global_position = _stash_position + Vector3(0.0, 0.1, 0.0)
		player.rotation.y = _stash_yaw
	else:
		player.global_position = Vector3(ARRIVAL_XZ.x, ground_y(ARRIVAL_XZ.x, ARRIVAL_XZ.y) + 0.05, ARRIVAL_XZ.y)
		player.rotation.y = 0.0                          # -Z is north
	Game.state.player.position = player.global_position
	streamer.set_target(player)
	PauseMenu.apply_fov(get_tree())
	MicletDirector.make(world, player, opening)          # MOOD-14: the grey wolf of the night (game-design.md 8.7)
	RiteSite.make(world, player, opening)                 # CR-3: the Dream's candle, the mandrake, the circle (game-design.md 9)
	VillageDirector.make(world, player)                  # M3-06: the people of the village and their day
	NamedStones.watch(player)                             # LORE-1: Pontirol may move and is remembered where seen
	VillageWatch.make(world)                              # M3-05: who sees, what follows, the bodies nobody has found yet
	AllSoulsCandles.make(world)                           # LORE-5: the candles for the dead on the graves
	SkyHunt.make(world, player, opening)                 # the hunt in the sky (game-design.md 8.7)
	NightDirector.make(world, player, opening)            # M3-27: the night's ambushes (game-design.md 8.8)
	var packs: WolfPacks = WolfPacks.make(world, player, opening)     # NIGHT-W: the wolves of the night
	packs.state = Game.state.night.packs                  # as saved: a load or a new run has its own
	Arsenal.arm(player)                                   # what is owned, nothing drawn
	WeaponSpots.make(world, player)                       # the weapons still to be found
	PlantSpot.plant_all(world)                            # the herbs that can be cut (M3-11)


## The bed of the inn (poi_inn, M1-09) is the opening bed; the temporary spot near the inn is the
## fallback for a world without that place.
func _build_sleep_spot() -> void:
	var inn: Node3D = _inn_place()
	if inn != null:
		var found: Array[Node] = inn.find_children("*", "SleepSpot", true, false)
		if not found.is_empty():
			sleep_spot = found[0] as SleepSpot
			_wake_marker = inn.get_node_or_null("WakePoint") as Marker3D
			return
	sleep_spot = (load(SLEEP_SPOT_SCENE) as PackedScene).instantiate() as SleepSpot
	sleep_spot.name = "SleepSpot"
	add_child(sleep_spot)
	sleep_spot.global_position = Vector3(INN_XZ.x, ground_y(INN_XZ.x, INN_XZ.y) + 1.0, INN_XZ.y)


func _inn_place() -> Node3D:
	var loader: PlaceLoader = PlaceLoader.current(get_tree())
	return loader.place(&"poi_inn") if loader != null else null


## The pause menu and the HUD are wired once; the valley can be rebuilt after a visit to the yard.
func _wire_menu() -> void:
	var hud: CanvasLayer = get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		pause_menu.opened.connect(func() -> void: hud.visible = false)
		pause_menu.closed.connect(func() -> void: hud.visible = true)
	character_menu = CharacterMenu.new()
	character_menu.name = "CharacterMenu"
	character_menu.main = self
	add_child(character_menu)
	if hud != null:
		character_menu.opened.connect(func() -> void: hud.visible = false)
		character_menu.closed.connect(func() -> void: hud.visible = true)
	character_menu.opened.connect(_drop_journal)                # it draws and puts away what is in the hands
	pause_menu.character_requested.connect(character_menu.open)
	pause_menu.opened.connect(func() -> void: pause_menu.yard_button.disabled = _run_over() or visit.is_active())
	pause_menu.yard_requested.connect(enter_yard)
	pause_menu.valley_requested.connect(leave_yard)
	pause_menu.fights_requested.connect(_open_fights)
	opening.stage_changed.connect(_on_stage)
	pause_menu.new_valley_requested.connect(_on_new_valley)


## The journal goes out of the hands at once: what follows takes them.
func _drop_journal() -> void:
	var reader: JournalReader = JournalReader.current()
	if reader != null:
		reader.abort()
		if player != null and player.state_id == PlayerFsm.Id.READ:
			player.request_state(PlayerFsm.Id.FREE)


func _wire_opening() -> void:
	opening.player = player
	opening.fade = fade
	opening.host = self
	opening.wake_xz = INN_XZ + Vector2(-2.0, -4.0)
	opening.ground_y = ground_y
	if _wake_marker != null:
		var at: Vector3 = _wake_marker.global_position
		opening.wake_xz = Vector2(at.x, at.z)
		opening.wake_yaw = _wake_marker.global_rotation.y
		var terrain: Callable = ground_y
		var wake: Vector2 = opening.wake_xz
		opening.ground_y = func(x: float, z: float) -> float:
			return at.y if Vector2(x, z).is_equal_approx(wake) else terrain.call(x, z)
	sleep_spot.slept.connect(_on_slept)
	if opening.stage == OpeningDirector.Stage.DONE:
		sleep_spot.set_enabled(false)    # a valley rebuilt after the yard: the opening is over


func _on_slept(_actor: Node) -> void:
	opening.begin_sleep()


func _on_stage(stage: OpeningDirector.Stage) -> void:
	if saves != null:
		saves.on_stage(stage)
	if stage == OpeningDirector.Stage.DONE:
		sleep_spot.set_enabled(false)    # beds are furniture; the opening bed has done its work


func _seed_from_args() -> int:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(SEED_ARG) and a.substr(SEED_ARG.length()).is_valid_int():
			return a.substr(SEED_ARG.length()).to_int()
	return DEFAULT_SEED


func _configure_window() -> void:
	var w: Window = get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	w.content_scale_size = REFERENCE_SIZE


# --- the combat yard ---------------------------------------------------------------------------------------------------

## Pause menu "The combat yard": the valley is put away (its place is kept), the yard takes its place at night.
func enter_yard() -> void:
	if in_yard or _switching or not is_ready_to_play or _run_over() or visit.is_active():
		return
	if opening.stage != OpeningDirector.Stage.ARRIVAL and opening.stage != OpeningDirector.Stage.DONE:
		return
	_switching = true
	pause_menu.blocked = true
	talks.close(&"forced")
	_drop_journal()
	Game.state.dialogue = DialogueState.new()
	await fade.fade_to(1.0, SWITCH_FADE_S)
	if _run_over():                          # killed while the picture faded
		await fade.fade_to(0.0, SWITCH_FADE_S)
		pause_menu.blocked = false
		_switching = false
		return
	_stash_valley()
	Saves.save_now()                         # the valley as it is left; nothing from the yard is written
	Saves.service.suspended = true
	_snapshot_run()
	await _free_valley()
	_build_yard()
	await _frames(SETTLE_FRAMES)
	in_yard = true
	pause_menu.set_in_yard(true)
	await fade.fade_to(0.0, SWITCH_FADE_S)
	pause_menu.blocked = false
	_switching = false
	yard_entered.emit()


## Pause menu "Back to the valley": the yard and everything it made are freed; the valley is rebuilt where the player left it.
func leave_yard() -> void:
	if not in_yard or _switching:
		return
	_switching = true
	pause_menu.blocked = true
	await fade.fade_to(1.0, SWITCH_FADE_S)
	_free_yard()
	_restore_run()                  # nothing from the yard reaches the valley, a fall in the middle of the restart included: wounds, sins, deeds, items, effects
	await _frames(SETTLE_FRAMES)
	Clock.hold(LOADING, true)
	_build_valley(true)
	await _settle()
	SaveSession.restore_hands(player)
	ProjectilePool.restore_saved(world)
	Clock.set_hour(_stash_hour)
	in_yard = false
	pause_menu.set_in_yard(false)
	Saves.service.suspended = false
	await fade.fade_to(0.0, SWITCH_FADE_S)
	pause_menu.blocked = false
	_switching = false
	valley_entered.emit()


## The player fell in the yard: a fresh yard, wounds closed.
func restart_yard() -> void:
	if not in_yard or _switching:
		return
	_switching = true
	pause_menu.blocked = true
	await fade.fade_to(1.0, SWITCH_FADE_S)
	_free_yard()
	await _frames(SETTLE_FRAMES)
	YardFights.rest(null)
	_build_yard()
	await _frames(SETTLE_FRAMES)
	await fade.fade_to(0.0, SWITCH_FADE_S)
	pause_menu.blocked = false
	_switching = false


func _open_fights() -> void:
	if in_yard and yard_controller != null:
		yard_controller.open_panel()


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _stash_valley() -> void:
	_stash_valid = true
	_stash_position = player.global_position
	_stash_yaw = player.rotation.y
	_stash_hour = Game.state.time.hour
	SaveSession.capture_hands(player)


## The yard shares Game.state with the valley, so the run is put away when the yard opens and put back when it closes.
func _snapshot_run() -> void:
	var st: GameState = Game.state
	var npc_d: Dictionary = {}
	for k: StringName in st.npcs:
		npc_d[k] = st.npcs[k].to_dict()
	_run_snapshot = {"valley": st.valley.to_dict(), "run": st.run.to_dict(), "player": st.player.to_dict(), "npcs": npc_d,
			"world": st.world.to_dict(), "miclet": st.miclet.to_dict()}


func _restore_run() -> void:
	if _run_snapshot.is_empty():
		return
	var st: GameState = Game.state
	var valley_d: Dictionary = _run_snapshot["valley"]
	var run_d: Dictionary = _run_snapshot["run"]
	var player_d: Dictionary = _run_snapshot["player"]
	var npc_d: Dictionary = _run_snapshot["npcs"]
	st.valley = ValleyState.from_dict(valley_d)
	st.run = RunState.from_dict(run_d)
	st.player = PlayerState.from_dict(player_d)
	var world_d: Dictionary = _run_snapshot["world"]
	var miclet_d: Dictionary = _run_snapshot["miclet"]
	st.world = WorldState.from_dict(world_d)        # arrows stuck in the yard, its doors
	st.miclet = MicletState.from_dict(miclet_d)
	st.npcs.clear()
	for k: StringName in npc_d:
		var one: Dictionary = npc_d[k]
		st.npcs[k] = NpcState.from_dict(one)
	_run_snapshot = {}


func _free_valley() -> void:
	is_ready_to_play = false
	var doomed: Array[Node] = [world, player]
	for d: DroppedLight in player.off_hand.dropped:       # they lie beside the player, not under the world
		if is_instance_valid(d):
			doomed.append(d)
	if sleep_spot != null and is_instance_valid(sleep_spot) and not world.is_ancestor_of(sleep_spot):
		doomed.append(sleep_spot)
	for n: Node in doomed:
		if is_instance_valid(n) and n.get_parent() == self:
			remove_child(n)
			n.queue_free()
	Bus.focus_changed.emit(&"")              # what the player had before them is gone: its prompt goes with it
	world = null
	streamer = null
	player = null
	sleep_spot = null
	_wake_marker = null
	await _frames(SETTLE_FRAMES)


func _build_yard() -> void:
	var old_fx: BloodFx = BloodFx.instance()
	if old_fx != null:
		old_fx.get_parent().remove_child(old_fx)
		old_fx.queue_free()
	var path: String = YARD_SCENE_DEBUG if OS.is_debug_build() else YARD_SCENE
	yard = (load(path) as PackedScene).instantiate() as CombatArena
	yard.name = "Yard"
	add_child(yard)                 # the arena sets the night, holds the clock and puts the player on the spawn
	BloodFx.ensure(yard)
	yard.player.set_lantern_lit(true)
	PauseMenu.apply_fov(get_tree())
	yard_controller = YardController.new()
	yard_controller.name = "YardController"
	yard_controller.setup(yard, pause_menu)
	yard.add_child(yard_controller)
	yard_controller.restart_requested.connect(restart_yard)


func _free_yard() -> void:
	if yard == null:
		return
	YardFights.clear(yard)
	if yard.get_parent() == self:
		remove_child(yard)
	yard.queue_free()
	Bus.focus_changed.emit(&"")
	yard = null
	yard_controller = null
	ProjectilePool.reset()
	var coord: Node = get_tree().get_first_node_in_group(AttackCoordinator.GROUP)
	if coord != null:
		coord.queue_free()
