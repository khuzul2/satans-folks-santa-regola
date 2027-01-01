class_name BrewSession
extends Node3D
## One visit to a bench, from the list to the eye's way back: StateBrew makes it (BrewBench.begin), feeds it a command a tick
## and ends it. It shows the list, takes the hands (weapon and light put aside), leans the camera over the bench, has BrewMotion move
## hands and things by Brew's state, makes the sounds and the words, and gives everything back however it ends. It lives on for the way back.

enum Phase { LIST, WORK, OVER }

const LOOPS: Array[StringName] = [&"cue_brew_coals", &"cue_brew_blow", &"cue_brew_simmer", &"cue_brew_pour"]
const LINE_LAYER: int = 10                       # as the HUD: over the film passes, so that nothing smears the words

var bench: BrewBench
var player: Player
var view: BrewViewTuning
var phase: Phase = Phase.LIST
var brew: Brew
var recipe: RecipeDef
var list: BrewList
var line: BrewLine
var hands: CraftHands
var motion: BrewMotion
var aside: HandsAside = HandsAside.new()

var _lean: float = 0.0                 # 0 the player's own eye .. 1 over the bench
var _camera_home: Transform3D = Transform3D.IDENTITY
var _camera_moved: bool = false
var _use_free: bool = false            # the use key was up once since the bench was opened
var _back_free: bool = false
var _left: bool = false                # the list or the pad asked to leave
var _pad: bool = false                 # the last thing pressed was on a pad: the lines name its buttons
var _stir_angle: float = 0.0
var _stir_way: float = 0.0
var _stir_fresh: bool = false
var _scraped: float = 0.0
var _stir_now: float = 0.0             # turned since the last frame
var _leaving: float = 0.0              # seconds until the hands are gone from the bench and hold their own again
var _fill_light: OmniLight3D
var _players: Dictionary[StringName, AudioStreamPlayer3D] = {}


func setup(p_bench: BrewBench, p_player: Player, p_view: BrewViewTuning) -> void:
	bench = p_bench
	player = p_player
	view = p_view
	process_physics_priority = 10       # after the player: the eye is set last
	_camera_home = player.camera.transform
	line = BrewLine.new()
	line.layer = LINE_LAYER
	add_child(line)
	list = BrewList.new()
	add_child(list)
	list.chosen.connect(begin)
	list.closed.connect(func() -> void: _left = true)
	list.open(BrewPantry.known())


func is_over() -> bool:
	return phase == Phase.OVER


## A recipe was chosen: the hands are free for it and the eye goes down.
func begin(def: RecipeDef) -> void:
	if phase != Phase.LIST:
		return
	phase = Phase.WORK
	_pad = list.pad
	recipe = def
	brew = Brew.new(load(CraftTuning.PATH) as CraftTuning, def.steps, Settings.temptation_single_press, Settings.hold_toggle)
	var lamp: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(view.lamp_yaw_deg)), view.lamp_at)
	var torch: bool = player.off_hand.kind == OffHand.Kind.TORCH
	if torch:
		lamp.origin = view.torch_at
	aside.set_down_light(player, bench, bench.global_transform * lamp, not torch)
	aside.take(player)
	_use_free = false
	_back_free = false
	bench.things.wake()
	_make_hands()
	_make_sounds()
	_say_step()


## One tick of the state. False: the visit is over.
func step(delta: float, cmd: PlayerCommand) -> bool:
	if not cmd.is_held(InputActions.INTERACT):
		_use_free = true
	if _left:
		return false
	if phase == Phase.LIST:
		return not (_use_free and cmd.is_pressed(InputActions.INTERACT))
	if phase == Phase.OVER:
		return false
	if -cmd.move.y < view.step_back * 0.5:
		_back_free = true
	elif _back_free and -cmd.move.y >= view.step_back:
		return false
	var stir: float = _stir(cmd.look)
	var events: Array[StringName] = brew.tick(delta, stir, cmd.is_pressed(InputActions.INTERACT), cmd.is_held(InputActions.INTERACT))
	for event: StringName in events:
		match event:
			Brew.E_STEP:
				_say_step()
			Brew.E_GROUND:
				if not BrewPantry.take(recipe):
					return false
			Brew.E_STROKE:
				if brew.step_id() == Brew.GRIND:
					_play(&"cue_brew_knock", view.mortar_at)
			Brew.E_BEAT:
				_play(_grind_cue(), view.mortar_at)
			Brew.E_BOIL:
				_play(&"cue_brew_boil_over", view.coals_at)
			Brew.E_SPILL:
				_play(&"cue_brew_boil_over", view.pour_at)
			Brew.E_END:
				_finish()
				return false
	_stir_now += stir if brew.step_id() == Brew.GRIND and brew.stage == Brew.Stage.WORK else 0.0
	_sounds(stir)
	return true


func _note_device(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


## The pad's B: a step back, as the walking input is.
func _input(event: InputEvent) -> void:
	_note_device(event)
	var press: InputEventJoypadButton = event as InputEventJoypadButton
	if phase == Phase.WORK and press != null and press.pressed and press.button_index == JOY_BUTTON_B:
		_left = true


func _finish() -> void:
	var count: int = BrewPantry.finish(recipe, brew.missed)
	var made: String = BrewPantry.thing_name(recipe.output_id)
	var text: String
	if count <= 0:
		text = tr(&"BREW_NOTHING")
	elif brew.missed > 0 and recipe.yield_count <= 1:
		text = tr(&"BREW_MADE_WEAK") % made
	else:
		text = tr(&"BREW_MADE") % [made, count]
	_play(&"cue_brew_glass", view.pour_at)
	motion.pocket()
	line.say(text, view.made_s)


## The state is left, whatever left it: the hands let go of the bench and hold their own again; the eye goes home. `at_once`: for a dead man.
func end(at_once: bool = false) -> void:
	if phase == Phase.OVER:
		return
	var finished: bool = brew != null and brew.is_done()
	phase = Phase.OVER
	list.drop()
	if not finished:
		line.hush()
	for p: AudioStreamPlayer3D in _players.values():
		p.stop()
	_leaving = view.leave_s if hands != null and not at_once else 0.0
	if _leaving <= 0.0:
		_give_back(not at_once)
	if at_once:
		_home()


func _give_back(animate: bool) -> void:
	_leaving = 0.0
	if hands != null:
		hands.visible = false
		_fill_light.visible = false
	if motion != null:
		motion.drop()
	aside.give_back(animate)


## Everything at once (another visit begins, the node goes).
func close_now() -> void:
	end()
	_give_back(true)
	_home()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(player):
		end(true)
		_give_back(false)
		_home()
	if is_instance_valid(bench) and bench.things != null and brew != null:
		bench.things.sleep()


func _home() -> void:
	_lean = 0.0
	if _camera_moved and is_instance_valid(player):
		player.camera.transform = _camera_home
	_camera_moved = false


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		queue_free()
		return
	var down: bool = phase == Phase.WORK
	_lean = move_toward(_lean, 1.0 if down else 0.0, delta / maxf(view.lean_s if down else view.return_s, 0.01))
	if _lean > 0.0:
		var rest: Transform3D = (player.camera.get_parent() as Node3D).global_transform * _camera_home
		player.camera.global_transform = rest.interpolate_with(eye_over_bench(), smoothstep(0.0, 1.0, _lean))
		_camera_moved = true
	elif _camera_moved:
		_home()
	if _leaving > 0.0:
		_leaving -= delta
		if _leaving <= 0.0 or HandsAside.at_once(player, player.state_id):
			_give_back(not HandsAside.at_once(player, player.state_id))
	if phase == Phase.OVER and _lean <= 0.0 and _leaving <= 0.0 and not line.is_showing():
		queue_free()


## Hands and things move with the picture, not with the ticks: neither slips on the other.
func _process(delta: float) -> void:
	if motion == null or not is_instance_valid(bench) or not is_instance_valid(player):
		return
	if phase == Phase.WORK:
		motion.tick(delta, brew, _stir_now)
		_stir_now = 0.0
	elif _leaving > 0.0 or _lean > 0.0:
		motion.leave(delta, view.leave_s)
	if hands.visible:
		_stand_hands()
		hands.pose_arms(delta)


## Where the eye is when it has leant over the work.
func eye_over_bench() -> Transform3D:
	var frame: Transform3D = bench.global_transform
	var bent: Vector3 = motion.eye_shift if motion != null else Vector3.ZERO
	var turned: Vector3 = motion.look_shift if motion != null else Vector3.ZERO
	var at: Vector3 = frame * (view.eye_at + bent)
	return Transform3D(Basis.looking_at(frame * (view.eye_look_at + turned) - at, Vector3.UP), at)


## Radians the mouse or the stick went round in this tick: the turn of the direction it moves in, one way at a time.
func _stir(look: Vector2) -> float:
	if look.length() < view.stir_min_look:
		return 0.0
	var angle: float = look.angle()
	var turn: float = wrapf(angle - _stir_angle, -PI, PI)
	var had: bool = _stir_fresh
	_stir_angle = angle
	_stir_fresh = true
	if not had or absf(turn) > view.stir_max_turn or turn == 0.0:
		return 0.0
	var same: bool = turn * _stir_way > 0.0
	_stir_way = turn
	return absf(turn) if same else 0.0


func _say_step() -> void:
	var key: String = KeyNames.of(InputActions.INTERACT, _pad)
	var words: StringName = step_words(brew.step_id(), brew.single, brew.toggle)
	if words != &"":
		line.say(tr(words) % (key if not key.is_empty() else "E"), view.hint_s)


static func step_words(step_id: StringName, single: bool, toggle: bool) -> StringName:
	if step_id == &"":
		return &""
	var base: String = "BREW_" + String(step_id).to_upper()
	if single:
		return StringName(base + "_SINGLE")
	if toggle and step_id != Brew.GRIND:
		return StringName(base + "_TOGGLE")
	return StringName(base)


func _grind_cue() -> StringName:
	return &"cue_brew_grind_fine" if brew.fine >= view.grind_fine_from else &"cue_brew_grind"


func _sounds(stir: float) -> void:
	var id: StringName = brew.step_id()
	var working: bool = brew.stage == Brew.Stage.WORK
	if id == Brew.GRIND and working:
		_scraped += stir
		if _scraped >= view.grind_sound_turn:
			_scraped = 0.0
			_play(_grind_cue(), view.mortar_at)
	var hot: float = 0.0
	if id == Brew.HEAT or id == Brew.POUR:
		hot = clampf((brew.heat - view.simmer_from) / maxf(brew.tuning.heat_boil - view.simmer_from, 0.01), 0.0, 1.0) * (1.0 if id == Brew.HEAT else view.pour_simmer_level)
	_loop(&"cue_brew_coals", view.coals_at, view.coals_hush + (1.0 - view.coals_hush) * brew.glow)
	_loop(&"cue_brew_blow", view.coals_at, 1.0 if brew.blowing and id == Brew.HEAT and working else 0.0)
	_loop(&"cue_brew_simmer", view.coals_at, hot)
	_loop(&"cue_brew_pour", view.pour_at, 1.0 if brew.pouring else 0.0)


# --- hands -------------------------------------------------------------------------------------------------------------------

func _make_hands() -> void:
	hands = CraftHands.new()
	add_child(hands)
	hands.setup(view.arm_scale)
	motion = BrewMotion.new()
	motion.cue = _play
	motion.setup(bench, bench.things, hands, recipe)
	motion.enter()
	_stand_hands()
	_fill_light = OmniLight3D.new()
	_fill_light.name = "BenchFill"
	_fill_light.light_color = view.fill_color
	_fill_light.light_energy = view.fill_energy
	_fill_light.omni_range = view.fill_range
	_fill_light.position = view.fill_at
	add_child(_fill_light)


## The shoulders go from under the player's own eye to over the board, and give with the weight on the pestle.
func _stand_hands() -> void:
	var upright: Transform3D = CraftHands.shoulders_of(player.camera.global_transform, hands.arms.feel.shoulder_mid)
	var give: Vector3 = view.push_give * motion.pushing + motion.eye_shift * view.eye_give + view.reach_lean * motion.reaching
	var over: Transform3D = bench.global_transform * Transform3D(Basis.IDENTITY, view.shoulders_at + give)
	hands.stand(upright.interpolate_with(over, smoothstep(0.0, 1.0, _lean)))


# --- sound -------------------------------------------------------------------------------------------------------------------

func _play(cue_id: StringName, at: Vector3) -> void:
	Audio.play_at(cue_id, bench.global_transform * at)


func _make_sounds() -> void:
	for id: StringName in LOOPS:
		if not Content.has_def(id):
			continue
		var cue: AudioCue = Content.get_def(id) as AudioCue
		var p: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p.name = String(id)
		p.stream = cue.streams[0]
		p.bus = cue.bus
		p.max_distance = cue.max_distance
		p.unit_size = view.loop_unit_m
		add_child(p)
		_players[id] = p


## A looping sound at `level` 0..1 (0: silent).
func _loop(id: StringName, at: Vector3, level: float) -> void:
	if not _players.has(id):
		return
	var p: AudioStreamPlayer3D = _players[id]
	if level <= 0.02:
		if p.playing:
			p.stop()
		return
	p.position = at
	p.volume_db = (Content.get_def(id) as AudioCue).volume_db + linear_to_db(level)
	if not p.playing:
		p.play()


func is_sounding(id: StringName) -> bool:
	return _players.has(id) and _players[id].playing
