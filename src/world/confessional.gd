class_name Confessional
extends Node3D
## The box in the nave (studio/talk/plan.md step 6): enter, draw the curtain, wait. Who comes is ConfessionalRules', what is said
## is their talk's (dlg_box_*), what comes of it Confessions'. The scene gives the parts, the walls and the three
## markers by name; the curtain's screen against eyes and the prompt are made here.
## The box's origin is the middle of its back on the floor, its front +z, the player's half on the left seen from the front.

const PROMPT: StringName = &"PROMPT_CONFESS"
const PRIEST: StringName = &"npc_priest"
const TALKS: Dictionary[StringName, StringName] = {&"priest": &"dlg_box_priest", &"unholy": &"dlg_box_unholy",
		&"guest": &"dlg_box_guest"}
const STEP_CUE: StringName = &"cue_step_stone"
const SHUTTER_CUE: StringName = &"cue_trapdoor_latch"
const CURTAIN_CUE: StringName = &"cue_door_creaky"
const BREATH_CUE: StringName = &"cue_pain_breath_glancing"

static var _holding: Confessional = null

var tuning: ConfessionalTuning = load(ConfessionalTuning.PATH) as ConfessionalTuning
var voice: VoiceTuning = load(VoiceTuning.PATH) as VoiceTuning
var spot: Interactable
var occupied: bool = false
var due: StringName = &""             # who is waited for
var wait_s: float = 0.0
var sign_shown: VoiceSign = null

var _player: Player = null
var _curtain: StaticBody3D
var _leave_s: float = -1.0            # >= 0: the curtain is being drawn back
var _slow: bool = false               # the Unholy has been here
var _steps: int = 0
var _shutter_heard: bool = false
var _breath_heard: bool = false


## The box the player sits in, or null.
static func holding() -> Confessional:
	return _holding if is_instance_valid(_holding) and _holding.occupied else null


func _ready() -> void:
	_build_screen()
	_build_spot()
	_curtain_shut(false)
	_shutter_open(false)


func _exit_tree() -> void:
	if _holding == self:
		_holding = null


## Not in a fight, in Ire, bleeding or in a talk.
func may_enter(p: Player) -> bool:
	var talks: TalkService = TalkService.current()
	return not occupied and p != null and not p.wounds.dead and not p.wounds.in_combat() and not Soul.is_in_ire() \
			and not _bleeding(p) and (talks == null or talks.talk == null) and not _hostile_near() \
			and PlayerFsm.allowed(p.state_id, PlayerFsm.Id.CONFESS)


func enter(p: Player) -> bool:
	if not may_enter(p) or (p.combat.weapon != null and not p.combat.put_away()):
		return false
	p.ire.withdraw()
	_holding = self
	occupied = true
	if not p.request_state(PlayerFsm.Id.CONFESS):
		occupied = false
		return false
	_player = p
	p.boxed = true
	p.off_hand.put_aside(true)                    # the light in the box is its own candle
	Game.state.run.box_inside = true
	if not p.struck.is_connected(_on_struck):
		p.struck.connect(_on_struck)
	_place(p, _marker(&"Seat"), Vector3.RIGHT)
	_curtain_shut(true)
	Audio.play_at(CURTAIN_CUE, global_position)
	due = &""
	_slow = false
	_leave_s = -1.0
	_reset_wait()
	return true


## The use key: out, a little later after the Unholy.
func ask_to_leave() -> void:
	if not occupied or _leave_s >= 0.0:
		return
	_leave_s = tuning.curtain_slow_s if _slow else 0.0
	if _leave_s <= 0.0:
		leave()


## The curtain is drawn back and the player stands before the box.
func leave() -> void:
	if not occupied:
		return
	var p: Player = _player
	var talks: TalkService = TalkService.current()
	if talks != null and talks.in_box():
		talks.close(&"harm")
	_release()
	if is_instance_valid(p):
		_place(p, _marker(&"Exit"), Vector3.BACK)
		if p.state_id == PlayerFsm.Id.CONFESS:
			p.request_state(PlayerFsm.Id.FREE)


## Who comes now, or &"".
func who_comes() -> StringName:
	var run: RunState = Game.state.run
	var had: Array[StringName] = []
	for voice_id: StringName in ConfessionalRules.VOICES:
		var now: int = ConfessionalRules.night_of(Clock.absolute_hours()) if voice_id == ConfessionalRules.UNHOLY else Clock.day()
		if run.box_had.has(voice_id) and run.box_had[voice_id] == now:
			had.append(voice_id)
	var more: bool = ConfessionalRules.GUESTS_HEARD.any(func(flag: StringName) -> bool: return not Game.flag(flag))
	return ConfessionalRules.who(Clock.now_hours(), Mass.priest_here(), priest_fit(), had, more, tuning)


## The priest, alive: not fleeing, fighting or bleeding, and not by where the player was last seen at a crime.
func priest_fit() -> bool:
	var director: VillageDirector = VillageDirector.current()
	if director == null:
		return true
	var body: CombatActor = director.body_of(PRIEST)
	if body != null:
		var brain: VillagerBrain = body.brain as VillagerBrain
		var mood: VillageMood = brain.mood as VillageMood if brain != null else null
		if body.bleed_left_s > 0.0 or (brain != null and (brain.provoked or brain.state == Brain.S.FLEE)) \
				or (mood != null and mood.is_fighting()):
			return false
	var crime: Dictionary = Game.state.run.crime
	if crime.is_empty() or Clock.absolute_hours() - JsonUtil.get_float(crime, "at") > tuning.crime_fresh_h:
		return true
	var at: Vector3 = Vector3(JsonUtil.get_float(crime, "x"), JsonUtil.get_float(crime, "y"), JsonUtil.get_float(crime, "z"))
	return director.position_of(PRIEST).distance_to(at) > tuning.crime_near_m


func wait_of(voice_id: StringName) -> float:
	match voice_id:
		ConfessionalRules.PRIEST:
			return tuning.priest_wait_s
		ConfessionalRules.GUEST:
			return tuning.guest_wait_s
	return tuning.unholy_wait_s


func _physics_process(delta: float) -> void:
	if not occupied:
		_put_out_after_load()
		return
	if not is_instance_valid(_player):
		_release()
		return
	if _player.state_id != PlayerFsm.Id.CONFESS and _player.state_id != PlayerFsm.Id.DIALOGUE:
		_release()                                    # down, or taken elsewhere: the box lets go
		return
	if _hostile_near():
		leave()
		return
	if _leave_s >= 0.0:
		_leave_s -= delta
		if _leave_s <= 0.0:
			leave()
		return
	if _player.state_id == PlayerFsm.Id.CONFESS:
		_wait(delta)


func _wait(delta: float) -> void:
	if sign_shown == null or not is_instance_valid(sign_shown):
		_shutter_open(false)
	var now_due: StringName = who_comes()
	if now_due != due:
		due = now_due
		_reset_wait()
	if due == &"":
		return                                        # nobody comes, and nothing says so
	wait_s += delta
	var left: float = wait_of(due) - wait_s
	_sounds(left)
	if left <= 0.0:
		_begin()


## Steps on stone and the shutter; for the Unholy no steps, one breath.
func _sounds(left: float) -> void:
	if due == ConfessionalRules.UNHOLY:
		if not _breath_heard and left <= tuning.breath_before_s:
			_breath_heard = true
			_breathe()
		return
	if left <= tuning.steps_before_s and left > tuning.shutter_before_s \
			and left <= tuning.steps_before_s - _steps * tuning.step_every_s:
		_steps += 1
		Audio.play_at(STEP_CUE, _marker(&"Speaker").global_position)
	if not _shutter_heard and left <= tuning.shutter_before_s:
		_shutter_heard = true
		_shutter_open(true)
		Audio.play_at(SHUTTER_CUE, _marker(&"Speaker").global_position)


func _breathe() -> void:
	Audio.last_cue = BREATH_CUE
	if Content.has_def(BREATH_CUE) and Audio.pool != null:
		var cue: AudioCue = (Content.get_def(BREATH_CUE) as AudioCue).duplicate() as AudioCue
		cue.volume_db += tuning.breath_db
		Audio.pool.play(cue, _marker(&"Speaker").global_position)


## The talk opens with the head behind the lattice for its speaker, and counts as had whatever ends it.
func _begin() -> void:
	var talks: TalkService = TalkService.current()
	if talks == null:
		return
	var voice_id: StringName = due
	var speaker: Node3D = _marker(&"Speaker")
	if talks.open(TALKS[voice_id], speaker) == null:
		return
	Game.state.run.box_had[voice_id] = ConfessionalRules.night_of(Clock.absolute_hours()) \
			if voice_id == ConfessionalRules.UNHOLY else Clock.day()
	due = &""
	_reset_wait()
	_shutter_open(true)
	if voice_id == ConfessionalRules.UNHOLY:
		_slow = true
		_show_sign()


## The two red points right behind two neighbouring gaps of the lattice, and the flames near lean to them.
func _show_sign() -> void:
	sign_shown = VoiceSign.new()
	sign_shown.setup(_marker(&"Eyes"), tuning.sign_s, voice)
	sign_shown.eyes_apart_m = tuning.eyes_apart_m
	add_child(sign_shown)


func _reset_wait() -> void:
	wait_s = 0.0
	_steps = 0
	_shutter_heard = false
	_breath_heard = false
	_shutter_open(false)


func _release() -> void:
	occupied = false
	due = &""
	_leave_s = -1.0
	_curtain_shut(false)
	_shutter_open(false)
	Game.state.run.box_inside = false
	if is_instance_valid(_player):
		_player.boxed = false
		_player.off_hand.put_aside(false)
		if _player.struck.is_connected(_on_struck):
			_player.struck.disconnect(_on_struck)
	_player = null


## A game saved in the box: the player is put before it, the talk that was on is gone.
func _put_out_after_load() -> void:
	if not Game.state.run.box_inside:
		return
	var p: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if p == null or not p.can_process():
		return
	Game.state.run.box_inside = false
	_place(p, _marker(&"Exit"), Vector3.BACK)


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	leave()


func _bleeding(p: Player) -> bool:
	return Game.state.player.bleed_out_left_s > 0.0 or WoundTrack.steady_bleeding_trail(p.wounds.points(), p.wounds.rules)


func _hostile_near() -> bool:
	for n: Node in get_tree().get_nodes_in_group(GroupNames.HOSTILE):
		var foe: CombatActor = n as CombatActor
		if foe != null and foe.is_alive() and not foe.dormant and foe.global_position.distance_to(global_position) <= tuning.thrown_out_m:
			return true
	return false


func _marker(marker: StringName) -> Node3D:
	return find_child(String(marker), true, false) as Node3D


## Feet on the marker, looking along `way` of the box.
func _place(p: Player, at: Node3D, way: Vector3) -> void:
	p.global_position = at.global_position
	p.velocity = Vector3.ZERO
	var look: Vector3 = global_basis * way
	p.set_look(atan2(-look.x, -look.z), 0.0)


func _curtain_shut(shut: bool) -> void:
	_show_part(&"CurtainOpen", not shut)
	_show_part(&"CurtainShut", shut)
	_curtain.process_mode = Node.PROCESS_MODE_INHERIT if shut else Node.PROCESS_MODE_DISABLED
	_curtain.collision_layer = Layers.SIGHT if shut else 0


func _shutter_open(open: bool) -> void:
	_show_part(&"ShutterOpen", open)
	_show_part(&"ShutterShut", not open)


func _show_part(part: StringName, shown: bool) -> void:
	var node: Node3D = find_child(String(part), true, false) as Node3D
	if node != null:
		node.visible = shown


## The walls are the model's; the curtain only stops eyes.
func _build_screen() -> void:
	_curtain = _body("Screen", Layers.SIGHT)
	_box_shape(_curtain, Vector3(-0.55, 1.1, 1.1), Vector3(1.1, 2.2, 0.04))


func _body(body_name: String, layer: int) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body


func _box_shape(parent: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	parent.add_child(shape)


func _build_spot() -> void:
	spot = Interactable.new()
	spot.name = "Spot"
	spot.prompt_key = PROMPT
	spot.condition = func(by: Node) -> bool: return may_enter(by as Player)
	_box_shape(spot, Vector3(-0.55, 1.1, 1.14), Vector3(1.0, 2.0, 0.08))
	add_child(spot)
	spot.interacted.connect(func(by: Node) -> void: enter(by as Player))
