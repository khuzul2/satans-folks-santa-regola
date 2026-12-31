class_name BrewSession
extends Node3D
## One visit to a bench, from the list to the eye's way back: StateBrew makes it (BrewBench.begin), feeds it a command a tick
## and ends it. It shows the list, takes the hands (weapon and light put aside), leans the camera over the bench, works the
## things, sounds and words by Brew's state, and gives everything back however it ends. It lives on for the way back.

enum Phase { LIST, WORK, OVER }

const HAND_R: StringName = &"r"
const HAND_L: StringName = &"l"
## Pose of the plan's table, and the one taken while the table has no such pose.
const POSES: Dictionary[StringName, StringName] = {&"pestle": &"fist_30", &"pan_handle": &"fist_23", &"vial_hold": &"fist_30",
		&"pinch": &"string_pinch", &"cup_flame": &"relaxed"}
const LOOPS: Array[StringName] = [&"cue_brew_coals", &"cue_brew_blow", &"cue_brew_simmer", &"cue_brew_pour"]

var bench: BrewBench
var player: Player
var view: BrewViewTuning
var phase: Phase = Phase.LIST
var brew: Brew
var recipe: RecipeDef
var list: BrewList
var line: BrewLine
var arms: FpArms

var _lean: float = 0.0                 # 0 the player's own eye .. 1 over the bench
var _camera_home: Transform3D = Transform3D.IDENTITY
var _camera_moved: bool = false
var _hands_taken: bool = false
var _use_free: bool = false            # the use key was up once since the bench was opened
var _back_free: bool = false
var _left: bool = false                # the list or the pad asked to leave
var _stir_angle: float = 0.0
var _stir_way: float = 0.0
var _stir_fresh: bool = false
var _scraped: float = 0.0
var _hand: Dictionary[StringName, Transform3D] = {}
var _fill_light: OmniLight3D
var _players: Dictionary[StringName, AudioStreamPlayer3D] = {}
var _tipped: float = 0.0
var _vessel: Vector3 = Vector3.ZERO      # where the vessel is, bench frame


func setup(p_bench: BrewBench, p_player: Player, p_view: BrewViewTuning) -> void:
	bench = p_bench
	player = p_player
	view = p_view
	process_physics_priority = 10       # after the player: the eye is set last
	_camera_home = player.camera.transform
	line = BrewLine.new()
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
	recipe = def
	brew = Brew.new(load(CraftTuning.PATH) as CraftTuning, def.steps, Settings.temptation_single_press, Settings.hold_toggle)
	_hands_taken = true
	player.combat.hold_book(true)
	player.off_hand.put_aside(true)
	_use_free = false
	_back_free = false
	bench.things.reset()
	var colour: Color = view.tints.get(def.output_id, Color(0.35, 0.3, 0.18))
	bench.things.tint(colour)
	_vessel = bench.things.vessel_at(def.output_id)
	_make_arms()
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
				_play(&"cue_brew_boil_over", _vessel)
			Brew.E_SET:
				_play(&"cue_brew_cork", bench.things.vessel_at(recipe.output_id))
			Brew.E_END:
				_finish()
				return false
	_work(delta, stir)
	return true


## The pad's B: a step back, as the walking input is.
func _input(event: InputEvent) -> void:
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
	_play(&"cue_brew_glass", bench.things.vessel_at(recipe.output_id))
	line.say(text, view.made_s)


## The state is left, whatever left it: the hands and what they held are back; the eye goes home, at once for a dead man.
func end() -> void:
	if phase == Phase.OVER:
		return
	var finished: bool = brew != null and brew.is_done()
	phase = Phase.OVER
	list.drop()
	if not finished:
		line.hush()
	for p: AudioStreamPlayer3D in _players.values():
		p.stop()
	if is_instance_valid(bench) and bench.things != null:
		bench.things.reset()
	if arms != null:
		arms.visible = false
		_fill_light.visible = false
	if _hands_taken:
		_hands_taken = false
		if not player.boxed:
			player.off_hand.put_aside(false)
		player.combat.hold_book(false, not player.wounds.dead)
	if player.wounds.dead:
		_home()


## Everything at once (another visit begins, the node goes).
func close_now() -> void:
	end()
	_home()
	queue_free()


func _exit_tree() -> void:
	if phase != Phase.OVER and is_instance_valid(player):
		end()
		_home()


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
	if arms != null and arms.visible:
		_aim_hands(delta)
	if phase == Phase.OVER and _lean <= 0.0 and not line.is_showing():
		queue_free()


## Where the eye is when it has leant over the work.
func eye_over_bench() -> Transform3D:
	var frame: Transform3D = bench.global_transform
	var at: Vector3 = frame * view.eye_at
	return Transform3D(Basis.looking_at(frame * view.eye_look_at - at, Vector3.UP), at)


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
	var key: String = InteractPrompt.key_for(InputActions.INTERACT)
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


## The things, the sounds and where the hands are wanted, for this tick.
func _work(delta: float, stir: float) -> void:
	var things: BrewThings = bench.things
	var id: StringName = brew.step_id()
	var working: bool = brew.stage == Brew.Stage.WORK
	var grinding: bool = id == Brew.GRIND and brew.stage != Brew.Stage.OUTRO
	var phase_of: float = fposmod(brew.stroke_clock / brew.tuning.grind_beat_s, 1.0)
	things.grind(delta, stir if grinding and working else 0.0, phase_of, brew.fine, grinding and working)
	if grinding and working:
		_scraped += stir
		if _scraped >= view.grind_sound_turn:
			_scraped = 0.0
			_play(_grind_cue(), view.mortar_at)
	things.coals_glow(brew.glow)
	var hot: float = 0.0
	if id == Brew.HEAT or id == Brew.POUR:
		var from: float = view.simmer_from
		hot = clampf((brew.heat - from) / maxf(brew.tuning.heat_boil - from, 0.01), 0.0, 1.2)
		if id == Brew.POUR:
			hot *= 0.4
	things.set_param(things.pan, "Liquid", &"simmer", clampf(hot, 0.0, 1.0))
	things.steam(hot)
	things.set_param(things.pan, "Liquid", &"fill", 0.0 if id == Brew.GRIND else 0.8 * (1.0 - brew.fill * 0.8))
	var vessel: Node3D = things.vessel(recipe.output_id)
	things.set_param(vessel, "Fill" if view.pot_outputs.has(recipe.output_id) else "Liquid", &"fill", brew.fill)
	_tipped = move_toward(_tipped, 1.0 if brew.pouring else 0.0, delta / 0.35)
	_place_vessel(delta, id)
	_place_pan(delta)
	_loop(&"cue_brew_coals", view.coals_at, 0.35 + 0.65 * brew.glow)
	_loop(&"cue_brew_blow", view.coals_at, 1.0 if brew.blowing and id == Brew.HEAT and working else 0.0)
	_loop(&"cue_brew_simmer", view.coals_at, clampf(hot, 0.0, 1.0))
	_loop(&"cue_brew_pour", _vessel, 1.0 if brew.pouring else 0.0)


## For the pouring the vessel is taken off the board to the middle, then set back.
func _place_vessel(delta: float, id: StringName) -> void:
	var up: bool = id == Brew.POUR and brew.stage != Brew.Stage.OUTRO
	_vessel = _vessel.lerp(view.pour_at if up else bench.things.vessel_at(recipe.output_id), 1.0 - exp(-view.off_hand_follow * delta))
	var vessel: Node3D = bench.things.vessel(recipe.output_id)
	if vessel != null:
		vessel.position = _vessel


## The pan waits on the coals and goes over the vessel to pour, tipping to its left about its own handle.
func _place_pan(delta: float) -> void:
	var things: BrewThings = bench.things
	if things.pan == null:
		return
	var at: Vector3 = things.seat()
	var tip: float = 0.0
	if brew.step_id() == Brew.POUR and brew.stage != Brew.Stage.OUTRO:
		var mouth: Vector3 = things.point(things.vessel(recipe.output_id), "Mouth", _vessel, view.mouth_at)
		var eased: float = smoothstep(0.0, 1.0, _tipped)
		tip = deg_to_rad(view.pour_tip_deg) * (0.2 + 0.8 * eased)
		var mark: Node3D = things.pan.find_child("Lip", true, false) as Node3D
		var lip: Vector3 = mark.position if mark != null else view.lip_at
		at = mouth + Vector3(0.0, 0.02, 0.0) - _pan_turn(tip) * lip
	var w: float = 1.0 - exp(-view.off_hand_follow * delta)
	things.pan.position = things.pan.position.lerp(at, w)
	things.pan.quaternion = things.pan.quaternion.slerp(_pan_turn(tip), w)


## The pan turned on the board, its handle to the right hand, and tipped about that handle.
func _pan_turn(tip: float) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(view.pan_yaw_deg)) * Quaternion(Vector3.BACK, tip)


# --- hands -------------------------------------------------------------------------------------------------------------------

func _make_arms() -> void:
	arms = FpArms.new()
	arms.name = "BenchArms"
	add_child(arms)
	arms.setup(load(FpRig.FEEL_PATH) as CombatFeel)
	arms.top_level = false
	_fill_light = OmniLight3D.new()
	_fill_light.name = "BenchFill"
	_fill_light.light_color = view.fill_color
	_fill_light.light_energy = view.fill_energy
	_fill_light.omni_range = 1.6
	_fill_light.position = view.fill_at
	add_child(_fill_light)
	_hand.clear()


## The handle frame (bench space): the origin on the handle, `along` towards the thumb, `back` out of the back of the hand.
static func grip_frame(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


## {"r": [grip, pose], "l": [grip, pose]} for the step as it stands, bench space.
func wanted_hands() -> Dictionary[StringName, Array]:
	var things: BrewThings = bench.things
	var out: Dictionary[StringName, Array] = {}
	var rest_r: Array = [grip_frame(view.idle_hand_at, Vector3(-0.7, 0.0, -0.7), Vector3.UP), &"relaxed"]
	var rest_l: Array = [grip_frame(view.rest_hand_at, Vector3(0.7, 0.0, -0.7), Vector3.UP), &"relaxed"]
	out[HAND_R] = rest_r
	out[HAND_L] = rest_l
	if brew.stage == Brew.Stage.OUTRO or brew.is_done():
		return out
	match brew.step_id():
		Brew.GRIND:
			out[HAND_R] = [grip_frame(things.pestle_top, things.pestle_axis, Vector3(1.0, 0.2, 0.4)), &"pestle"]
			out[HAND_L] = [grip_frame(view.mortar_at + view.rim_hand_at, Vector3(0.0, 0.3, -1.0), Vector3(-1.0, 0.4, 0.0)), &"vial_hold"]
		Brew.HEAT, Brew.POUR:
			var pan_at: Vector3 = things.pan.position if things.pan != null else things.seat()
			var turned: Quaternion = things.pan.quaternion if things.pan != null else _pan_turn(0.0)
			var handle: Vector3 = pan_at + turned * view.handle_at
			var along: Vector3 = (pan_at + Vector3(0.0, view.handle_at.y, 0.0) - handle).normalized()
			out[HAND_R] = [grip_frame(handle, along, Vector3(1.0, 0.6, 0.0)), &"pan_handle"]
			if brew.step_id() == Brew.POUR:
				out[HAND_L] = [grip_frame(_vessel + view.vial_grip_at, Vector3.UP, Vector3(-1.0, 0.0, 0.4)), &"vial_hold"]
	return out


## Each hand goes to where it is wanted, eased, the left a little behind the right.
func _aim_hands(delta: float) -> void:
	var camera: Transform3D = player.camera.global_transform
	arms.top_level = true
	var feel: CombatFeel = arms.feel
	var turn: Basis = Basis(Vector3.UP, PI)
	var size: float = feel.arms_scale * view.arm_scale
	var own: Transform3D = Transform3D(turn.scaled(Vector3.ONE * size), feel.shoulder_mid - turn * (arms.shoulder_mid_skel() * size))
	var over: Transform3D = bench.global_transform * Transform3D(own.basis, view.shoulders_at - turn * (arms.shoulder_mid_skel() * size))
	arms.global_transform = (camera * own).interpolate_with(over, smoothstep(0.0, 1.0, _lean))
	if brew == null or bench == null:
		return
	var wanted: Dictionary[StringName, Array] = wanted_hands()
	for s: StringName in FpArms.SIDES:
		var frame: Transform3D = wanted[s][0]
		var name_of: StringName = wanted[s][1]
		var pose: StringName = name_of if FpPoseTable.has_pose(name_of) else POSES.get(name_of, name_of)
		var target: Transform3D = bench.global_transform * frame
		if not _hand.has(s):
			_hand[s] = camera * Transform3D(Basis.IDENTITY, Vector3(0.18 if s == HAND_R else -0.18, -0.4, -0.25))
			_hand[s] = Transform3D(target.basis, _hand[s].origin)
		var follow: float = view.hand_follow if s == HAND_R else view.off_hand_follow
		_hand[s] = _hand[s].interpolate_with(target, 1.0 - exp(-follow * delta))
		arms.set_pose(s, pose)
		var pole: Vector3 = camera.basis * (feel.pole_right if s == HAND_R else feel.pole_left)
		arms.aim_frame(s, _hand[s], arms.wrist_pole(s, _hand[s], pole))
	arms.advance(delta)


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
		p.unit_size = 1.5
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
