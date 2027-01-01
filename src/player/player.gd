class_name Player
extends CharacterBody3D
## The first-person player body (architecture.md 6.3). Input comes in as PlayerCommand, from
## PlayerInput.poll() in the game and from feed() in tests; nothing here reads `Input`.

signal footstep(position: Vector3, radius: float, surface: Enums.Surface)
signal state_changed(from_id: int, to_id: int)
signal mantle_started(height: float)
signal jumped()
signal landed(speed: float)
signal hit_landed(info: HitInfo, result: HitResult, point: Vector3)   # one of the player's blows connected
signal parried(info: HitInfo, result: HitResult)       # a blow was parried: the attacker must stagger for result.stagger_s
signal blocked(info: HitInfo, result: HitResult)
signal evaded(info: HitInfo)                           # a blow met the dodge frames
signal struck(info: HitInfo, result: HitResult)        # a blow reached the player (after blocking)
signal executed(target: Node, kind: StringName)        # an execution during Ire landed (deed booking listens: deed_execution_ire)

@export var tuning: PlayerTuning
@export var head: Node3D
@export var camera: Camera3D
@export var body_shape: CollisionShape3D
@export var input: PlayerInput

var stamina: PlayerStamina
var lantern: PlayerLantern
var combat: PlayerCombat
var ranged: PlayerRanged
var framing: TalkFraming
var own_body: OwnBody                  # legs to look down on and a shadow
var bandage_wanted: bool = false      # the bandage key was pressed and not yet answered; kept while the key is down (StateFree)
var attack_wanted: bool = false       # the same for attack: a press not yet served starts when the player is free, while the button is still down
var off_hand: OffHand
var wounds: PlayerWounds
var blood_on: PlayerBlood
var ire: PlayerIre
var avarice: PlayerAvarice
var temptation: PlayerTemptation
var execution: PlayerExecution
var trail: BloodTrail
var view_drop: float = 0.0     # metres the eye is lowered (knock-down, death); written by StateDown
var view_roll: float = 0.0     # radians of extra head roll
var state_id: int = PlayerFsm.Id.FREE
var crouched: bool = false
var sprinting: bool = false
var invulnerable_left: float = 0.0
var time_since_grounded: float = 0.0
var last_command: PlayerCommand = PlayerCommand.new()
var scripted: bool = false
var dreaming: bool = false     # the dream village (DreamVisit): walk and look and touch only; the body's timers stand
var held_still: bool = false   # ... and not even that while the picture is dark
var guard_spent: bool = false  # block put the journal away: it must be let go before it guards
var boxed: bool = false        # behind the curtain of the confessional: nobody outside sees the player (Perception)
var visited: Dictionary[Vector2i, bool] = {}

const BOOK_REFUSES: Array[int] = [PlayerFsm.Id.ATTACK, PlayerFsm.Id.AIM, PlayerFsm.Id.SHOVE, PlayerFsm.Id.EXECUTE, PlayerFsm.Id.BANDAGE]

var _states: Dictionary[int, PlayerStateBase] = {}
var _fed: PlayerCommand = PlayerCommand.new()
var _shape: CapsuleShape3D
var _eye_h: float = 1.62
var _pitch: float = 0.0
var _floor_cos: float = 0.7
var _was_on_floor: bool = true
var _fall_speed: float = 0.0
var head_motion: HeadMotion
var _last_ratio: float = -1.0
var _last_winded: bool = false
var _frame_lift: float = 0.0
var _step_grace: int = 0     # frames after a lift in which the body settling onto the ledge still counts as the step
var _step_lag: float = 0.0   # camera height owed after the body snapped up (-) or down (+) a step; eases to 0


func _ready() -> void:
	if tuning == null:
		tuning = load("res://content/moves/player_tuning.tres") as PlayerTuning
	add_to_group(GroupNames.PLAYER)
	collision_layer = Layers.BODY
	collision_mask = Layers.WORLD | Layers.DOOR | Layers.BODY | Layers.PIT      # a live enemy is solid to the player: it is walked round, not through or pushed
	floor_max_angle = deg_to_rad(tuning.floor_max_angle_deg)
	floor_snap_length = tuning.floor_snap
	floor_stop_on_slope = true
	_floor_cos = cos(floor_max_angle)
	_shape = body_shape.shape.duplicate() as CapsuleShape3D   # the scene's shape is shared by every instance
	body_shape.shape = _shape
	_shape.radius = tuning.radius
	_apply_height(tuning.height_standing)
	_eye_h = tuning.eye_height_standing
	input.setup(tuning)
	head_motion = HeadMotion.new(tuning)
	stamina = PlayerStamina.new(tuning, Game.state.player.stamina)
	camera.fov = Settings.fov
	lantern = PlayerLantern.new()
	lantern.name = "HandLantern"
	camera.add_child(lantern)
	lantern.setup(self, Game.state.player.lantern_lit)
	trail = BloodTrail.new()
	trail.name = "BloodTrail"
	add_child(trail)
	wounds = PlayerWounds.new(self)
	wounds.bind_trail(trail)
	ire = PlayerIre.new(self, wounds, trail)
	avarice = PlayerAvarice.new(self)
	temptation = PlayerTemptation.new(self)
	off_hand = OffHand.new(self)
	combat = PlayerCombat.new(self)
	ranged = PlayerRanged.new(self)
	combat.ranged = ranged
	blood_on = PlayerBlood.new(self)
	framing = TalkFraming.new(self)
	add_child(framing)
	execution = PlayerExecution.new(self, wounds)
	_states[PlayerFsm.Id.FREE] = StateFree.new(self)
	_states[PlayerFsm.Id.ATTACK] = StateAttack.new(self)
	_states[PlayerFsm.Id.BLOCK] = StateBlock.new(self)
	_states[PlayerFsm.Id.STAGGER] = StateStagger.new(self)
	_states[PlayerFsm.Id.DODGE] = StateDodge.new(self)
	_states[PlayerFsm.Id.AIM] = StateAim.new(self)
	_states[PlayerFsm.Id.BANDAGE] = StateBandage.new(self)
	_states[PlayerFsm.Id.INTERACT] = StateInteract.new(self)
	_states[PlayerFsm.Id.DIALOGUE] = StateDialogue.new(self)
	_states[PlayerFsm.Id.RITUAL] = StateRitual.new(self)
	_states[PlayerFsm.Id.DOWN] = StateDown.new(self)
	_states[PlayerFsm.Id.SHOVE] = StateShove.new(self)
	_states[PlayerFsm.Id.EXECUTE] = StateExecute.new(self)
	_states[PlayerFsm.Id.CONFESS] = StateConfess.new(self)
	_states[PlayerFsm.Id.READ] = StateRead.new(self)
	_states[PlayerFsm.Id.BREW] = StateBrew.new(self)
	_states[state_id].enter(state_id)
	own_body = OwnBody.new()
	own_body.name = "OwnBody"
	add_child(own_body)
	own_body.setup(self)


func _exit_tree() -> void:
	if wounds != null:
		wounds.release()
	if ire != null:
		ire.release()


## What is left of a command in a dream: the legs, the eyes and the hand that touches. No weapon, no light of one's own,
## no bandage, no Cede.
func _dream_command(cmd: PlayerCommand) -> PlayerCommand:
	var out: PlayerCommand = PlayerCommand.new()
	if held_still:
		return out
	out.move = cmd.move
	out.look = cmd.look
	for action: StringName in [InputActions.INTERACT, InputActions.JUMP_MANTLE, InputActions.SPRINT, InputActions.CROUCH]:
		if cmd.pressed.has(action):
			out.pressed[action] = true
		if cmd.held.has(action):
			out.held[action] = true
		if cmd.released.has(action):
			out.released[action] = true
	if state_id == PlayerFsm.Id.DIALOGUE:     # what a talk needs besides: confirm, the numbers and the wheel
		if cmd.pressed.has(InputActions.ATTACK):
			out.pressed[InputActions.ATTACK] = true
		out.slot = cmd.slot
		out.cycle = cmd.cycle
		out.nav = cmd.nav
		out.from_pad = cmd.from_pad
	return out


## Tests: from now on this node takes commands from here instead of the devices. Held actions and
## movement persist from frame to frame; presses and look are used once.
func feed(cmd: PlayerCommand) -> void:
	scripted = true
	_fed = cmd


func _physics_process(delta: float) -> void:
	var cmd: PlayerCommand
	if scripted:
		cmd = _fed
		_fed = cmd.carried()
	else:
		cmd = input.poll(delta)
	if dreaming:
		cmd = _dream_command(cmd)
	temptation.tick(delta, cmd)                          # first: what steers the needle steers nothing else
	input.ingest(cmd, delta)
	last_command = cmd
	if state_id != PlayerFsm.Id.BREW:                   # at the bench mouse and stick move the pestle, not the head
		_apply_look(cmd.look)
	if state_id == PlayerFsm.Id.DOWN or wounds.dead:
		ire.withdraw()                                  # a downed or dead player is not offered the Cede
		avarice.withdraw()
	# its keys are the talk's, the box's, the book's or the bench's: no weapon, light, bandage or Ire
	var talking: bool = state_id == PlayerFsm.Id.DIALOGUE or state_id == PlayerFsm.Id.CONFESS or state_id == PlayerFsm.Id.READ \
			or state_id == PlayerFsm.Id.BREW
	if state_id != PlayerFsm.Id.DOWN and not talking:
		if cmd.is_pressed(InputActions.TOGGLE_LIGHT):
			var held: PlayerLantern = off_hand.held_light()
			if held != null:
				set_lantern_lit(not held.lit)
		if cmd.is_pressed(InputActions.DROP_LIGHT):
			off_hand.drop_light()
		if cmd.is_pressed(OffHand.ACTION_CYCLE):
			off_hand.cycle()
	off_hand.tick(delta)
	if not dreaming:
		wounds.tick(delta)
		blood_on.tick(delta)
	if talking:
		ire.withdraw()
		if cmd.is_held(InputActions.CEDE):
			ire.needs_release = true                    # Q is also page back: a hold begun here must not cede after
		if state_id == PlayerFsm.Id.DIALOGUE:
			avarice.drop()                              # the talk takes the plate over
		else:
			avarice.withdraw()                          # over the book or in the box nobody does
	elif state_id != PlayerFsm.Id.DOWN and not dreaming:
		ire.tick(delta, cmd.is_held(InputActions.CEDE))
		avarice.tick(delta, cmd.is_held(InputActions.CEDE))     # after Ire: a fight always wins
		execution.tick()
		if input.buffer.has(PlayerExecution.ACTION):
			if execution.can_start():
				if request_state(PlayerFsm.Id.EXECUTE):
					input.buffer.consume(PlayerExecution.ACTION)
			elif state_id == PlayerFsm.Id.FREE or state_id == PlayerFsm.Id.BLOCK:
				input.buffer.consume(PlayerExecution.ACTION)      # a plain refused press is not kept; only a busy moment (a shove, a swing) carries it
	invulnerable_left = maxf(invulnerable_left - delta, 0.0)
	var wounds: int = Game.state.player.wound_points
	var held_back: float = 0.0 if combat.is_charging() else 1.0      # P3-98: no breath comes back while a charge is held
	# Ire is only offered from wounds that cap the bar, so the cap waits until it ends: the rampage starts full.
	var cap_factor: float = 1.0 if Soul.is_in_ire() else PlayerRules.max_stamina_factor(tuning, wounds)
	stamina.tick(delta, held_back * Soul.modifier(&"stamina_regen") * PlayerRules.regen_factor(tuning, wounds), cap_factor)
	if cmd.is_pressed(InputActions.BANDAGE) and state_id != PlayerFsm.Id.BANDAGE and not talking:
		bandage_wanted = true
	elif not cmd.is_held(InputActions.BANDAGE):
		bandage_wanted = false
	if not cmd.is_held(InputActions.BLOCK):
		guard_spent = false
	if talking or state_id == PlayerFsm.Id.RITUAL \
			or state_id == PlayerFsm.Id.INTERACT or not cmd.is_held(InputActions.ATTACK):
		attack_wanted = false
	elif cmd.is_pressed(InputActions.ATTACK):
		attack_wanted = true
	_switch_weapons(cmd, talking or state_id == PlayerFsm.Id.INTERACT or state_id == PlayerFsm.Id.RITUAL)
	_let_overlapped_step_out()
	var next_id: int = _states[state_id].physics_update(delta, cmd)
	if next_id != PlayerFsm.NO_CHANGE:
		request_state(next_id)
	if _use_owed != &"" and not is_mantling():
		var owed: StringName = _use_owed
		_use_owed = &""
		begin_use(owed)
	if state_id != PlayerFsm.Id.ATTACK:
		combat.idle_tick(delta, cmd)
	combat.tick_camera(delta)
	framing.tick(delta)
	_sync_state()


var _use_owed: StringName = &""      # "Use" chosen in the middle of a climb
var _slot_owed: int = 0              # M3-17: a weapon key or the wheel pressed while the book was still leaving the hands
var _cycle_owed: int = 0


func _switch_weapons(cmd: PlayerCommand, talking: bool) -> void:
	if talking:                           # the keys are the talk's or the book's: nothing is kept
		_slot_owed = 0
		_cycle_owed = 0
		return
	var slot: int = cmd.slot if cmd.slot > 0 else _slot_owed
	var cycle: int = cmd.cycle if cmd.cycle != 0 else _cycle_owed
	if combat.book_in_hands:
		_slot_owed = slot
		_cycle_owed = cycle
		return
	_slot_owed = 0
	_cycle_owed = 0
	if ranged.locks_switch():             # the crossbow is winding: no switching (PlayerRanged)
		return
	if slot > 0:
		combat.switch_to(slot)
	if cycle != 0:
		combat.cycle(cycle)


## P3-W: an enemy that is already inside the player (put down there, up out of the ground, got up) is not solid until it has stepped out:
## otherwise the player's own move would throw him out of it at once, faster than any step. The exceptions held are remembered, so one is added
## and removed only on a change (the physics server counts them: thirty adds would need thirty removes). A knocked-down enemy lies on the
## floor, so its upright capsule does not hold the player either; its layer stays, for doors, projectiles, blows and triggers.
var _walk_through: Dictionary[int, CombatActor] = {}      # instance id -> the actor the player has an exception for


func _let_overlapped_step_out() -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a == null or a.archetype == null:
			continue
		var off: Vector2 = Vector2(a.global_position.x - global_position.x, a.global_position.z - global_position.z)
		var inside: bool = off.length() < tuning.radius + a.capsule_radius - a.space.overlap_m
		var want: bool = (a.collision_layer & Layers.BODY) != 0 and (a.body == CombatActor.Body.KNOCKDOWN or inside)
		_set_walk_through(a, want)


func _set_walk_through(a: CombatActor, want: bool) -> void:
	var key: int = a.get_instance_id()
	if want == _walk_through.has(key):
		return
	var gone: Callable = _set_walk_through.bind(a, false)
	if want:
		_walk_through[key] = a
		add_collision_exception_with(a)
		a.tree_exiting.connect(gone)
	else:
		_walk_through.erase(key)
		remove_collision_exception_with(a)
		a.tree_exiting.disconnect(gone)


# --- state machine -------------------------------------------------------------------------------

## Asks for a transition. False when the table forbids it or the target refuses.
func request_state(to_id: int) -> bool:
	if not PlayerFsm.allowed(state_id, to_id):
		return false
	if combat.book_in_hands and BOOK_REFUSES.has(to_id):     # the book is still on its way out of them
		return false
	var target: PlayerStateBase = _states[to_id]
	if not target.can_enter():
		return false
	var from_id: int = state_id
	_states[from_id].exit(to_id)
	state_id = to_id
	visited[Vector2i(from_id, to_id)] = true
	target.enter(from_id)
	state_changed.emit(from_id, to_id)
	return true


## Tests only: puts the machine in a state without the table or hooks.
func debug_force_state(id: int) -> void:
	state_id = id


func is_mantling() -> bool:
	var free: StateFree = _states[PlayerFsm.Id.FREE] as StateFree
	return state_id == PlayerFsm.Id.FREE and free.is_mantling()


func is_invulnerable() -> bool:
	return invulnerable_left > 0.0


## True while the left hand holds a lit lantern: detection uses it for light level >= 0.8 and the
## 45 m night sight range (DetectionRules.player_light / sight_range, carries_light).
func carries_lit_light() -> bool:
	return off_hand != null and off_hand.carries_lit_light()


## Lights or douses the light in the off hand (lantern or torch); the lantern's state is saved.
func set_lantern_lit(value: bool) -> void:
	var held: PlayerLantern = off_hand.held_light()
	if held == null:
		return
	held.set_lit(value)
	if held == lantern:
		Game.state.player.lantern_lit = lantern.lit


func is_sprinting() -> bool:
	return sprinting


# --- stamina -------------------------------------------------------------------------------------

func spend_stamina(amount: float) -> void:
	stamina.spend(amount * stamina_cost_mult())
	_sync_state()


## What a point of stamina costs now: the difficulty level, and Ire.
func stamina_cost_mult() -> float:
	return Difficulty.now().stamina_cost_mult * Soul.modifier(&"stamina_cost")


func refill_stamina() -> void:
	stamina.refill()
	_sync_state()


func _emit_stamina() -> void:
	var r: float = snappedf(stamina.ratio(), 0.005)
	var w: bool = stamina.is_winded()
	if r != _last_ratio or w != _last_winded:
		_last_ratio = r
		_last_winded = w
		Bus.stamina_changed.emit(stamina.ratio(), w)


func _sync_state() -> void:
	Game.state.player.stamina = stamina.value
	Game.state.player.position = global_position
	Game.state.player.yaw = rotation.y
	_emit_stamina()


# --- look and camera -----------------------------------------------------------------------------

func _apply_look(look: Vector2) -> void:
	if look == Vector2.ZERO:
		return
	rotate_y(look.x)
	var limit: float = deg_to_rad(tuning.pitch_limit_deg)
	# The head is the single source of truth for pitch, so scripted views (set_look or a direct head
	# write) never snap back on the next mouse move.
	_pitch = clampf(head.rotation.x + look.y, -limit, limit)
	head.rotation.x = _pitch


## Sets where the player looks (radians): body yaw and head pitch (clamped), kept in step with the
## look accumulator. Use this for every scripted view (waking, the Dream, cutscenes).
func set_look(yaw: float, pitch: float) -> void:
	var limit: float = deg_to_rad(tuning.pitch_limit_deg)
	rotation.y = yaw
	_pitch = clampf(pitch, -limit, limit)
	head.rotation.x = _pitch


## The camera's field of view before anything narrows it further (aiming): the setting, pushed in during a talk.
func base_fov() -> float:
	return Settings.fov * (framing.fov_factor() if framing != null else 1.0)


## The eye's height over the feet as the crouch has it, without bob, step or view_drop.
func eye_rest_y() -> float:
	return _eye_h


## What the camera's height still owes to a step just taken (m).
func step_lag() -> float:
	return _step_lag


## The head's height over the feet before view_drop.
func eye_base_y() -> float:
	return _eye_h + head_motion.offset.y + _step_lag


func update_head(delta: float, horizontal_speed: float) -> void:
	var target_eye: float = tuning.eye_height_crouched if crouched else tuning.eye_height_standing
	_eye_h = lerpf(_eye_h, target_eye, clampf(tuning.eye_lerp_speed * delta, 0.0, 1.0))
	var floor_now: bool = is_on_floor()
	var carried: bool = floor_now or time_since_grounded < tuning.bob_coyote_s
	head_motion.scale = Settings.head_bob_scale()
	var feet: int = head_motion.advance(delta, horizontal_speed, carried)
	if feet > 0 and floor_now:
		_emit_footstep()
	_step_lag = move_toward(_step_lag, 0.0, tuning.step_cam_speed * delta)
	head.position = Vector3(head_motion.offset.x, _eye_h + head_motion.offset.y + _step_lag + view_drop, 0.0)
	head.rotation.z = head_motion.roll + view_roll


# --- body ----------------------------------------------------------------------------------------

func _apply_height(h: float) -> void:
	_shape.height = h
	body_shape.position.y = h * 0.5


func can_stand() -> bool:
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = tuning.radius - 0.02
	cap.height = tuning.height_standing - 0.06
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.03 + cap.height * 0.5, 0.0))
	q.collision_mask = Layers.WORLD | Layers.DOOR
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Crouch on request; standing up waits until the head is clear.
func set_crouched(want: bool) -> void:
	if want == crouched:
		return
	if want:
		crouched = true
		_apply_height(tuning.height_crouched)
	elif can_stand():
		crouched = false
		_apply_height(tuning.height_standing)


func set_sprinting(value: bool) -> void:
	sprinting = value


func can_jump() -> bool:
	return is_on_floor() or time_since_grounded <= tuning.coyote_time + 0.0001


func jump() -> void:
	velocity.y = tuning.jump_velocity
	time_since_grounded = tuning.coyote_time + 1.0   # no second coyote jump in the air
	jumped.emit()


func apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = -0.5
	else:
		velocity.y -= tuning.gravity * delta


func accelerate_to(wish_velocity: Vector3, delta: float) -> void:
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = tuning.ground_accel
	if not is_on_floor():
		rate = tuning.air_accel
	elif wish_velocity.length() < 0.01:
		rate = tuning.ground_decel
	horizontal = horizontal.move_toward(wish_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


## Moves with the step assist: a ledge up to step_height in the way is climbed instead of blocking.
func move_with_steps(delta: float) -> void:
	_fall_speed = -velocity.y
	var y_before: float = global_position.y
	var was_floor: bool = is_on_floor()
	_frame_lift = 0.0
	_assist_step(delta)
	move_and_slide()
	# A step (the assist's lift or a floor snap down) moves the body at once, the head keeps its height and
	# eases to the new one. What a slope at walking speed would do anyway is not a step.
	_step_grace = maxi(_step_grace - 1, 0)
	if (was_floor or _step_grace > 0) and velocity.y <= 0.5:
		var allowed: float = Vector2(velocity.x, velocity.z).length() * delta * tuning.step_cam_slope + tuning.step_cam_slack
		var dy: float = global_position.y - y_before - _frame_lift
		if dy > allowed or (dy < -allowed and is_on_floor()):
			var excess: float = dy - signf(dy) * allowed
			_step_lag = clampf(_step_lag - excess, -tuning.step_cam_max_lag, tuning.step_cam_max_lag)
	_step_lag = clampf(_step_lag - _frame_lift, -tuning.step_cam_max_lag, tuning.step_cam_max_lag)


func _assist_step(delta: float) -> void:
	if not is_on_floor() or velocity.y > 0.5:
		return
	var h: Vector3 = Vector3(velocity.x, 0.0, velocity.z) * delta
	if h.length() < 0.0001:
		return
	var xf: Transform3D = global_transform
	var blocked: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(xf, h, blocked):
		return
	if blocked.get_normal().y >= _floor_cos:
		return   # a slope we can walk; the engine handles it
	var max_up: float = tuning.step_height + tuning.step_margin
	# Low lintels (a 2.1 m doorway over a 1.8 m body) leave less than a full step of headroom, so the lift
	# is tried from the full step down to the least that still clears a 0.1 m threshold.
	var lift_try: float = max_up
	while lift_try >= tuning.step_min_headroom:
		if _try_step_lift(xf, h, lift_try):
			return
		lift_try -= tuning.step_try_decrement
	return


## One step attempt with the body raised by `lift_try`: true when it was placed on the ledge.
func _try_step_lift(xf: Transform3D, h: Vector3, lift_try: float) -> bool:
	var up: Vector3 = Vector3.UP * lift_try
	if test_move(xf, up):
		return false
	# Look a body radius ahead: the capsule rests on the edge's corner first, the flat top is further in.
	var ahead: Vector3 = h.normalized() * (tuning.radius + 0.05)
	var raised: Transform3D = xf.translated(up)
	if test_move(raised, ahead):
		return false
	var down_hit: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(raised.translated(ahead), -up, down_hit):
		return false   # nothing to stand on up there
	if down_hit.get_normal().y < _floor_cos:
		return false
	var lift: float = up.y - down_hit.get_travel().length()
	if lift < 0.005:
		return false
	global_position.y += lift
	_frame_lift = lift
	_step_grace = 6
	return true


## Bookkeeping after the body moved: coyote clock, landing dip, footsteps, head.
func after_move(delta: float) -> void:
	var grounded: bool = is_on_floor()
	if grounded:
		time_since_grounded = 0.0
		if not _was_on_floor and _fall_speed >= tuning.landing_min_speed:
			head_motion.land(_fall_speed)
			landed.emit(_fall_speed)
	else:
		time_since_grounded += delta
	_was_on_floor = grounded
	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	update_head(delta, speed)


func _emit_footstep() -> void:
	var radius: float = PlayerRules.footstep_radius(tuning, crouched, sprinting, Soul.modifier(&"footstep_noise"))
	var surface: Enums.Surface = current_surface()
	footstep.emit(global_position, radius, surface)
	Bus.noise_made.emit(global_position, radius, &"player")


## Idle bookkeeping for stub states: stand still, keep falling, keep the clocks.
func idle_motion(delta: float) -> void:
	accelerate_to(Vector3.ZERO, delta)
	apply_gravity(delta)
	move_and_slide()
	after_move(delta)


## The surface under the feet: a `surface` meta on the collider ("MUD", "STONE"...); MUD otherwise.
func current_surface() -> Enums.Surface:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.2, global_position + Vector3.DOWN * 0.6, Layers.WORLD, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Enums.Surface.MUD
	var collider: Object = hit["collider"]
	var node: Node = collider as Node
	while node != null:
		if node.has_meta(&"surface"):
			var label: String = str(node.get_meta(&"surface")).to_upper()
			var idx: int = Enums.Surface.keys().find(label)
			if idx >= 0:
				return idx as Enums.Surface
			break
		node = node.get_parent()
	return Enums.Surface.MUD


## Starts the 2 s use of a carried thing (studio/craft/plan.md). False when the hands are not free.
func begin_use(item_id: StringName) -> bool:
	if state_id != PlayerFsm.Id.FREE or wounds.dead:
		return false
	if is_mantling():
		_use_owed = item_id                  # the climb first: the hands are on the ledge
		return true
	var using: StateInteract = _states[PlayerFsm.Id.INTERACT] as StateInteract
	using.item = item_id
	if request_state(PlayerFsm.Id.INTERACT):
		return true
	using.item = &""
	return false


# --- receiving blows (the receiver contract of HitZone: defender_state, apply_hit) ------------------------------------

## A value copy of the player for CombatRules.resolve (architecture.md 5.4).
func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	var block: StateBlock = _states[PlayerFsm.Id.BLOCK] as StateBlock
	d.is_player = true
	d.wound_points = Game.state.player.wound_points
	d.poise = wounds.poise if wounds != null else 100.0
	# CombatRules sets this against the list price of a block, so it is given as what it buys today.
	d.stamina = stamina.value / maxf(stamina_cost_mult(), 0.001)
	d.blocking = state_id == PlayerFsm.Id.BLOCK
	d.block_age_s = block.age_s if d.blocking else 99.0
	d.parry_window_s = combat.parry_window() if combat != null else 0.18
	d.guard = off_hand.guard_value() if off_hand != null else 0.0
	d.invulnerable = is_invulnerable()
	return d


## A blow that starts at `from` comes from behind the eyes (the guard cannot cover it): more than ~100 degrees off the view.
func is_behind(from: Vector3) -> bool:
	var to: Vector3 = from - global_position
	to.y = 0.0
	if to.length() < 0.01:
		return false
	var view: Vector3 = -(camera.global_transform.basis.z if camera != null else global_transform.basis.z)
	view.y = 0.0
	if view.length() < 0.001:
		return false
	return view.normalized().dot(to.normalized()) < tuning.behind_dot


## Takes the answer of CombatRules.resolve: stamina and guard are paid, a parry opens the riposte, severity becomes wound
## points. Attackers staggered by a parry listen to `parried` (or read HitResult.stagger_s of a PARRIED result).
func apply_hit(info: HitInfo, result: HitResult) -> void:
	if off_hand != null:
		off_hand.note_combat()
	wounds.note_combat()
	match result.outcome:
		Enums.HitOutcome.EVADED:
			evaded.emit(info)
			return
		Enums.HitOutcome.PARRIED:
			spend_stamina(result.stamina_cost)
			combat.on_blocked(info.point, true)
			parried.emit(info, result)
			return
		Enums.HitOutcome.BLOCKED:
			if result.stamina_cost > 0.0:
				spend_stamina(result.stamina_cost)
			if result.guard_damage > 0.0:
				off_hand.damage_guard(result.guard_damage)
			var on_shield: bool = off_hand.holds_shield() or result.reaction == Enums.Reaction.GUARD_BREAK and off_hand.kind == OffHand.Kind.SHIELD
			combat.on_blocked(info.point, false, CombatCues.HIT_SHIELD_WOOD if on_shield else CombatCues.BLOCK)
			blocked.emit(info, result)
	if result.severity > 0:
		wounds.hurt_by(info, result)
		combat.kick.impulse(Vector3(1.5, 0.0, 0.0) * float(result.severity), 1.0)
		struck.emit(info, result)
	wounds.react(info, result)


## The receiver of one of the player's blows parried it: the player is staggered for `seconds` (game-design.md 8.2).
func on_parried(_by: Node, seconds: float) -> void:
	wounds.stagger_for(seconds)


## The AI calls this while it targets the player: it keeps the fight "on" (glancing wounds do not fade, the Ire prompt stays).
func note_targeted() -> void:
	wounds.note_combat()


## Ire starts: a bandage in progress is dropped (no progress kept, the charge stays).
func cancel_bandage_for_ire() -> void:
	wounds.cancel_bandage()
	if state_id == PlayerFsm.Id.BANDAGE:
		request_state(PlayerFsm.Id.FREE)
