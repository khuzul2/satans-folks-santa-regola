class_name DreamVisit
extends Node
## The way into the dream village and back (game-design.md 12.5). The bed for the dead at the inn, once a night; the clock
## is held and the night stands still; the player holds a candle, and when it is spent they wake beside the bed at the
## same minute, as they lay down. GameMain owns one and hands it the bed of each valley it builds.

signal entered
signal woke(spent: bool)             # back beside the bed; `spent`: the candle burned down

enum Phase { NONE, GOING, THERE, OUT, COMING }

const GROUP: StringName = &"dream_visit"
const HOLD_REASON: StringName = &"visit"
## RunState flag: the day (+1) whose night has had its visit. A day rolls over at 05:00, and so does the count.
const USED: StringName = &"visit_night"

var main: GameMain
var tuning: VisitTuning
var phase: Phase = Phase.NONE
var left_s: float = 0.0
var town: DreamTown
var candle: DreamCandle
var bed: DreamBed
var spot: SleepSpot

var _line: Label
var _line_left: float = 0.0
var _serial: int = 0                  # a visit broken off leaves its waiting steps behind
var _position: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _pitch: float = 0.0
var _stamina: float = 0.0
var _weapon: StringName = &""
var _scripted: bool = false
var _stopped: Dictionary[Node, Node.ProcessMode] = {}


static func current(tree: SceneTree) -> DreamVisit:
	return tree.get_first_node_in_group(GROUP) as DreamVisit


func _init() -> void:
	name = "DreamVisit"
	tuning = load(VisitTuning.PATH) as VisitTuning


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_line = Label.new()
	_line.name = "Refusal"
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_line.offset_bottom = -200.0
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_theme_font_size_override(&"font_size", 30)
	_line.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	_line.add_theme_color_override(&"font_outline_color", WoodcutDraw.INK)
	_line.add_theme_constant_override(&"outline_size", 8)
	_line.visible = false
	layer.add_child(_line)
	Bus.run_ended.connect(func(_cause: Enums.RunEnd) -> void: abort())


func _exit_tree() -> void:
	if phase != Phase.NONE:
		Clock.hold(HOLD_REASON, false)
		phase = Phase.NONE


## The bed of a valley just built.
func use_bed(p_spot: SleepSpot) -> void:
	spot = p_spot
	bed = DreamBed.make(spot) if main._inn_place() != null else null
	if bed != null:
		bed.visible = false
	spot.slept.connect(_on_slept)
	_tick_bed()


func is_active() -> bool:
	return phase != Phase.NONE


## The line on screen now ("" when none).
func line_shown() -> String:
	return _line.text if _line != null and _line.visible else ""


## The bed for the dead is made up: by night, once the opening is over.
func bed_is_made() -> bool:
	var hour: float = Clock.now_hours()
	return main.opening.stage == OpeningDirector.Stage.DONE and (hour >= tuning.from_hour or hour < tuning.until_hour)


func used_tonight() -> bool:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	return flags.has(USED) and flags[USED] == Clock.day() + 1


## Why the bed refuses now: a text key, or &"". `any_time`: the console's way in asks neither the hour nor the night's count.
func refusal(any_time: bool = false) -> StringName:
	var p: Player = main.player
	if main.opening.stage != OpeningDirector.Stage.DONE or main.in_yard or p == null or not p.is_inside_tree() \
			or p.wounds.dead or main.curtain != null:
		return &"BED_DEAD_EARLY"
	if Soul.shadow() >= tuning.shadow_refuses:
		return &"BED_DEAD_SHADOW"
	if _fighting():
		return &"BED_DEAD_FIGHT"
	if _bleeding():
		return &"BED_DEAD_BLEEDING"
	if not any_time and not bed_is_made():
		return &"BED_DEAD_DAY"
	if not any_time and used_tonight():
		return &"BED_DEAD_USED"
	return &""


## Goes in, or says why not. Returns the refusal (&"" when the visit began).
func start(any_time: bool = false) -> StringName:
	if phase != Phase.NONE:
		return &"BED_DEAD_USED"
	var why: StringName = refusal(any_time)
	var p: Player = main.player
	if why != &"":
		say(why)
		return why
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	var before: int = flags[USED] if flags.has(USED) else 0
	flags[USED] = Clock.day() + 1
	# written now, with the weapon still in the hand, so that a quit in the dream resumes beside the bed as the player lay down
	Saves.save_now()
	var drawn: StringName = &""
	if p.combat.weapon != null:
		drawn = p.combat.weapon.id
		if not p.combat.put_away():                  # in the middle of a swing, or winding the crossbow
			flags[USED] = before
			Saves.save_now()                         # or a quit now would find the night used
			say(&"BED_DEAD_FIGHT")
			return &"BED_DEAD_FIGHT"
	_go(drawn)
	return &""


func say(key: StringName) -> void:
	_line.text = tr(key)
	_line.visible = true
	_line_left = tuning.refusal_line_s


## The console: what is left of the candle.
func set_share(share: float) -> void:
	if phase == Phase.THERE:
		left_s = clampf(share, 0.0, 1.0) * tuning.length_s
		_show_candle()


func share() -> float:
	return clampf(left_s / maxf(tuning.length_s, 0.001), 0.0, 1.0)


func _on_slept(_actor: Node) -> void:
	if main.opening.stage != OpeningDirector.Stage.DONE or not bed_is_made():
		return                              # the opening's own sleep, or furniture
	start()


func _fighting() -> bool:
	var p: Player = main.player
	if p.wounds.in_combat() or Soul.is_in_ire():
		return true
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done():
			return true
	var tokens: AttackCoordinator = get_tree().get_first_node_in_group(AttackCoordinator.GROUP) as AttackCoordinator
	return tokens != null and (tokens.count(AttackCoordinator.Kind.MELEE) > 0 or tokens.count(AttackCoordinator.Kind.RANGED) > 0)


func _bleeding() -> bool:
	var w: PlayerWounds = main.player.wounds
	var tier: int = w.tier_index()
	return w.bandaging or (tier < w.tuning.drip_interval_s.size() and w.tuning.drip_interval_s[tier] > 0.0)


# --- the visit ---------------------------------------------------------------------------------------------------------

func _go(drawn: StringName) -> void:
	phase = Phase.GOING
	_serial += 1
	var serial: int = _serial
	var p: Player = main.player
	_weapon = drawn
	_scripted = p.scripted
	_position = p.global_position
	_yaw = p.rotation.y
	_pitch = p.head.rotation.x
	_stamina = p.stamina.value
	p.dreaming = true
	p.held_still = true
	p.velocity = Vector3.ZERO
	p.bandage_wanted = false
	p.attack_wanted = false
	Clock.hold(HOLD_REASON, true)
	if main.saves != null:
		main.saves.visiting(true, _position, _yaw)
	await main.fade.fade_to(1.0, tuning.fade_out_s)
	if serial != _serial:
		return
	_stop_the_night()
	candle = DreamCandle.new()
	candle.name = "DreamCandle"
	p.camera.add_child(candle)
	candle.setup(p, tuning)
	candle.position = tuning.hand_pos
	candle.rotation = tuning.hand_tilt_deg * (PI / 180.0)
	p.off_hand.hold_candle(candle)
	town = (load(DreamTown.SCENE_PATH) as PackedScene).instantiate() as DreamTown
	main.add_child(town)
	town.enter(p)
	town.finished.connect(_on_town_finished.bind(serial))
	p.velocity = Vector3.ZERO
	left_s = tuning.length_s
	phase = Phase.THERE
	p.held_still = false
	_show_candle()
	entered.emit()
	Log.info(&"meta", &"visit_enter", {"day": Clock.day(), "hour": Clock.now_hours()})
	# entering stalls a frame: let it pass in the black, or the fade-in spends itself in it
	for i: int in range(2):
		await get_tree().process_frame
	if serial == _serial and phase != Phase.COMING:
		await main.fade.fade_to(0.0, tuning.fade_in_s)


func _on_town_finished(serial: int) -> void:
	if serial == _serial and phase == Phase.THERE:
		_come_back(false)


func _physics_process(delta: float) -> void:
	_tick_line(delta)
	_tick_bed()
	match phase:
		Phase.THERE:
			left_s = maxf(left_s - delta, 0.0)
			_show_candle()
			if left_s <= 0.0:
				_burn_out()


func _show_candle() -> void:
	candle.set_share(share())
	town.fade_out_candle(share())


func _burn_out() -> void:
	phase = Phase.OUT
	var serial: int = _serial
	candle.snuff()
	await get_tree().create_timer(tuning.smoke_s, false, true).timeout
	if serial != _serial:
		return
	await main.fade.fade_to(1.0, tuning.out_fade_s)
	if serial != _serial:
		return
	await get_tree().create_timer(tuning.dark_s, false, true).timeout
	if serial == _serial:
		_come_back(true)


func _come_back(spent: bool) -> void:
	if main.talks != null:
		main.talks.close(&"forced")      # a talk of the dream ends with the dream
	phase = Phase.COMING
	var serial: int = _serial
	var p: Player = main.player
	p.held_still = true
	if not spent:
		await main.fade.fade_to(1.0, tuning.fade_out_s)
		if serial != _serial:
			return
	_restore()
	woke.emit(spent)
	await main.fade.fade_to(0.0, tuning.fade_in_s)


## The night again, as it was left.
func _restore() -> void:
	var p: Player = main.player
	_start_the_night()
	var held_by_death: bool = p != null and is_instance_valid(p) and p.scripted
	if town != null and is_instance_valid(town):
		town.leave()
		town.queue_free()
	town = null
	if p != null and is_instance_valid(p):
		p.velocity = Vector3.ZERO
		p.global_position = _position
		p.reset_physics_interpolation()
		p.rotation.y = _yaw
		p.set_look(_yaw, _pitch)
		p.off_hand.release_candle()
		p.dreaming = false
		p.held_still = false
		p.scripted = held_by_death if p.wounds.dead else _scripted      # the dead stay as death left them
		if _weapon != &"":
			p.combat.toggle(_weapon)
		p.stamina.value = _stamina
		Game.state.player.stamina = _stamina
		Game.state.player.position = _position
	if candle != null and is_instance_valid(candle):
		candle.queue_free()
	candle = null
	Clock.hold(HOLD_REASON, false)
	if main.saves != null:
		main.saves.visiting(false, _position, _yaw)
	Saves.service.request()
	phase = Phase.NONE


## A run that ends (the console's `kill`) takes the dream with it, at once.
func abort() -> void:
	if phase == Phase.NONE:
		return
	_serial += 1
	_restore()
	main.fade.fade_to(0.0, 0.0)


## Nothing of the night happens meanwhile: the village, the watch, the wolf, the sky and the lights on the ground stand
## still. The environment keeps running, for the dream shows its own through it.
func _stop_the_night() -> void:
	var doomed: Array[Node] = []
	if main.world != null:
		for c: Node in main.world.get_children():
			if not (c is WorldEnvironmentController) and c.find_children("*", "WorldEnvironmentController", true, false).is_empty():
				doomed.append(c)
	for d: DroppedLight in main.player.off_hand.dropped:
		if is_instance_valid(d):
			doomed.append(d)
	for n: Node in doomed:
		_stopped[n] = n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED


func _start_the_night() -> void:
	for n: Node in _stopped:
		if is_instance_valid(n):
			n.process_mode = _stopped[n]
	_stopped.clear()


func _tick_line(delta: float) -> void:
	if _line.visible:
		_line_left -= delta
		_line.visible = _line_left > 0.0


## By night the bed is made and offers itself; by day it is furniture without a prompt.
func _tick_bed() -> void:
	if spot == null or not is_instance_valid(spot) or main.opening.stage != OpeningDirector.Stage.DONE:
		return
	var made: bool = bed_is_made()
	spot.set_enabled(made and phase == Phase.NONE)
	spot.interactable.prompt_key = &"PROMPT_BED_FOR_DEAD"
	if bed != null:
		bed.visible = made or phase != Phase.NONE
