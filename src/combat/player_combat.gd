class_name PlayerCombat
extends RefCounted
## The player's melee (game-design.md 8.1, 8.2; architecture.md 6.1, 6.2). Owns the loadout, the move in progress and
## the first-person rig. Player and StateAttack call it; nothing here reads `Input`.
##
## One attack, in time:  press -> WINDUP (at least MoveDef.windup_s) -> [HOLD at the cocked pose while attack stays held,
## up to heavy_hold_s after the press, then the HEAVY move] -> ACTIVE (the blade is swept every physics tick) -> RECOVER.
## A press in the second half of RECOVER chains into the next light move; dodge and block cancel any recover.
## Blows go: sweep -> HitInfo -> CombatRules.resolve -> receiver.apply_hit, then hit-stop, camera kick, recoil, sound cue.

signal hit_landed(info: HitInfo, result: HitResult, point: Vector3)
signal move_started(move_id: StringName)
signal weapon_changed(weapon: WeaponDef)

enum Phase { NONE, WINDUP, HOLD, ACTIVE, RECOVER }
enum Dir { FORWARD, RIGHT, LEFT, BACK }

## Cue ids sent to Audio (the AUDIO role builds the sounds): swing_{light,heavy}_{blade,blunt,pierce},
## hit_{flesh,wood,stone,metal}_{blade,blunt,pierce}, weapon_draw. Audio.play_at is called only for ids that exist.
const CUE_DRAW: StringName = &"weapon_draw"

var player: Player
var feel: CombatFeel
var rules: CombatTuning
var rig: FpRig
var kick: CameraKick
var weapons: Array[WeaponDef] = []
var weapon: WeaponDef
var slot: int = -1
var phase: Phase = Phase.NONE
var move: MoveDef
var pose: MovePose
var dir: Dir = Dir.FORWARD
var chain_index: int = -1               # which light move ran last; -1 = none
var t_move: float = 0.0                 # seconds into the current move
var hit_stop_left: float = 0.0
var hits_this_move: int = 0
var cue_log: Array[StringName] = []     # the last cues sent, for tests
var last_hit_at_s: float = -1.0         # seconds from the press to the blow, for tests
var _press_age: float = 0.0
var _hold_age: float = 0.0
var _recover_t: float = 0.0
var _since_end: float = 99.0
var _hit_targets: Dictionary[int, bool] = {}
var _blend_from: Transform3D = Transform3D.IDENTITY
var _blend_t: float = 1.0
var _prev_frame: Transform3D = Transform3D.IDENTITY
var _first_active_tick: bool = false
var _wants_heavy: bool = false
var _kick_written: bool = false
var _moves_by_id: Dictionary[StringName, MoveDef] = {}
var _idle_cache: Dictionary[StringName, Transform3D] = {}


func _init(owner_player: Player) -> void:
	player = owner_player
	feel = load(FpRig.FEEL_PATH) as CombatFeel
	rules = load("res://content/rules/combat.tres") as CombatTuning
	kick = CameraKick.new(feel.kick_stiffness, feel.kick_damping, feel.kick_max_deg)


# --- loadout ---------------------------------------------------------------------------------------------------

func has_weapon() -> bool:
	return weapon != null


## Sets the weapons the number keys switch between and draws the one at `start`.
func set_loadout(list: Array[WeaponDef], start: int = 0) -> void:
	weapons = list
	if weapons.is_empty():
		weapon = null
		slot = -1
		if rig != null:
			rig.unequip()
		return
	equip_slot(clampi(start, 0, weapons.size() - 1))


func equip_slot(index: int) -> void:
	if index < 0 or index >= weapons.size() or (index == slot and weapon != null):
		return
	if phase != Phase.NONE:
		return                        # no switching in the middle of a swing
	slot = index
	weapon = weapons[index]
	_ensure_rig()
	chain_index = -1
	for id: StringName in weapon.move_ids:
		_moves_by_id[id] = Content.get_def(id) as MoveDef
	rig.equip(weapon, idle_pose(weapon))
	phase = Phase.NONE
	_push_cue(CUE_DRAW)
	weapon_changed.emit(weapon)


## Mouse wheel: the next or previous weapon of the loadout.
func cycle(step_by: int) -> void:
	if weapons.size() > 1:
		equip_slot(posmod(slot + step_by, weapons.size()))


## Switches by a number key: 1-based slot from PlayerCommand.slot (0 = none).
func switch_to(number: int) -> void:
	if number >= 1:
		equip_slot(number - 1)


func _ensure_rig() -> void:
	if rig != null:
		return
	rig = FpRig.new()
	rig.name = "FpRig"
	player.camera.add_child(rig)
	rig.setup(feel, player.tuning)
	rig.lantern = player.lantern


## The guard pose of a weapon: the first point of its first light move.
func idle_pose(w: WeaponDef) -> Transform3D:
	if _idle_cache.has(w.id):
		return _idle_cache[w.id]
	var first: MoveDef = Content.get_def(w.move_ids[0]) as MoveDef
	var tf: Transform3D = MovePose.new(first).sample(0.0)
	_idle_cache[w.id] = tf
	return tf


func move_of(w: WeaponDef, index: int) -> MoveDef:
	return Content.get_def(w.move_ids[index]) as MoveDef


# --- attack control --------------------------------------------------------------------------------------------

## True when a press may start an attack now.
func can_start() -> bool:
	return weapon != null and phase == Phase.NONE and player.stamina.can_spend()


func direction_of(move_axis: Vector2) -> Dir:
	var th: float = feel.dir_threshold
	if absf(move_axis.x) >= th and absf(move_axis.x) >= absf(move_axis.y):
		return Dir.RIGHT if move_axis.x > 0.0 else Dir.LEFT
	if move_axis.y <= -th:
		return Dir.BACK
	return Dir.FORWARD


## Starts the chain's next light move (called when the FSM enters ATTACK).
func begin(cmd: PlayerCommand) -> void:
	_press_age = 0.0
	_hold_age = 0.0
	_wants_heavy = false
	var next: int = 0
	if chain_index >= 0 and chain_index < 2 and _since_end <= feel.chain_reset_s:
		next = chain_index + 1
	_start_move(next, cmd.move)


func _start_move(index: int, move_axis: Vector2) -> void:
	var from_pose: Transform3D = rig.final_pose if rig != null else Transform3D.IDENTITY
	move = move_of(weapon, index)
	pose = MovePose.new(move)
	chain_index = index if index < 3 else chain_index
	dir = direction_of(move_axis)
	t_move = 0.0
	hits_this_move = 0
	hit_stop_left = 0.0
	_hit_targets.clear()
	_blend_from = from_pose
	_blend_t = 0.0
	phase = Phase.WINDUP
	player.spend_stamina(move.stamina)
	_prev_frame = rig.weapon_frame() if rig != null else Transform3D.IDENTITY
	move_started.emit(move.id)
	_push_cue(StringName("swing_%s_%s" % ["heavy" if move.kind == Enums.MoveKind.HEAVY else "light", _style_of(weapon.tags)]))


func _escalate_to_heavy(move_axis: Vector2) -> void:
	var from_pose: Transform3D = rig.final_pose
	var paid: float = move.stamina
	move = move_of(weapon, 3)
	pose = MovePose.new(move)
	dir = direction_of(move_axis)
	t_move = 0.0
	_blend_from = from_pose
	_blend_t = 0.0
	player.spend_stamina(maxf(move.stamina - paid, 0.0))
	move_started.emit(move.id)


func is_busy() -> bool:
	return phase != Phase.NONE


## An attack cut short from outside (stagger, down, a state change): back to the guard.
func cancel() -> void:
	if phase != Phase.NONE:
		_finish(false)


## One physics tick of an attack in progress. Returns the next FSM state or PlayerFsm.NO_CHANGE.
func step(delta: float, cmd: PlayerCommand, buffer: InputBuffer) -> int:
	_press_age += delta
	var attack_held: bool = cmd.is_held(InputActions.ATTACK)
	# Cancels: dodge from anywhere in a recover, block from a recover.
	if phase == Phase.RECOVER:
		if buffer.has(InputActions.DODGE) and player.stamina.can_spend():
			buffer.consume(InputActions.DODGE)
			_finish(false)
			return PlayerFsm.Id.DODGE
		if cmd.is_held(InputActions.BLOCK):
			_finish(false)
			return PlayerFsm.Id.BLOCK
	if hit_stop_left > 0.0:
		hit_stop_left -= delta
		_apply_pose(delta, cmd)           # frozen: the same pose, layers still run
		return PlayerFsm.NO_CHANGE
	match phase:
		Phase.WINDUP:
			t_move += delta
			if t_move >= move.windup_s:
				t_move = move.windup_s
				if attack_held and move.kind == Enums.MoveKind.LIGHT and _press_age < feel.heavy_hold_s:
					phase = Phase.HOLD
				else:
					_enter_active()
			elif move.kind == Enums.MoveKind.LIGHT and attack_held and _press_age >= feel.heavy_hold_s:
				_escalate_to_heavy(cmd.move)
		Phase.HOLD:
			_hold_age += delta
			t_move = move.windup_s
			if not attack_held:
				_enter_active()
			elif _press_age >= feel.heavy_hold_s:
				_escalate_to_heavy(cmd.move)
				phase = Phase.WINDUP
		Phase.ACTIVE:
			t_move += delta
			_blend_t = 1.0
			if t_move >= move.windup_s + move.active_s:
				t_move = move.windup_s + move.active_s
				phase = Phase.RECOVER
				_recover_t = 0.0
		Phase.RECOVER:
			t_move += delta
			_recover_t += delta
			if _recover_t >= move.recover_s * feel.chain_open_frac and buffer.has(InputActions.ATTACK) \
					and not move.next_moves.is_empty() and player.stamina.can_spend():
				buffer.consume(InputActions.ATTACK)
				_press_age = 0.0
				_hold_age = 0.0
				_start_move(chain_index + 1, cmd.move)
			elif t_move >= pose.duration():
				_finish(true)
				_apply_pose(delta, cmd)
				return PlayerFsm.Id.FREE
		_:
			pass
	_apply_pose(delta, cmd)
	if phase == Phase.ACTIVE:
		_sweep()
	return PlayerFsm.NO_CHANGE


func _enter_active() -> void:
	phase = Phase.ACTIVE
	_first_active_tick = true
	t_move = maxf(t_move, move.windup_s)
	kick.impulse(move.camera_kick, feel.kick_swing_frac)


func _finish(natural: bool) -> void:
	phase = Phase.NONE
	_since_end = 0.0
	if not natural:
		_blend_from = rig.final_pose
		_blend_t = 0.0
	move = null
	pose = null


## Time keeping outside an attack: chain memory, camera spring, the guard pose and the layers.
func idle_tick(delta: float, cmd: PlayerCommand) -> void:
	_since_end += delta
	if chain_index >= 0 and _since_end > feel.chain_reset_s:
		chain_index = -1
	if weapon == null or phase != Phase.NONE:
		return
	_apply_pose(delta, cmd)


func tick_camera(delta: float) -> void:
	if kick.is_still() and not _kick_written:
		return
	var k: Vector3 = kick.tick(delta)
	player.camera.rotation = k
	_kick_written = not kick.is_still()
	if not _kick_written:
		player.camera.rotation = Vector3.ZERO


func _apply_pose(delta: float, cmd: PlayerCommand) -> void:
	if rig == null or weapon == null:
		return
	var target: Transform3D
	if phase == Phase.NONE or pose == null:
		target = idle_pose(weapon)
		if _blend_t < 1.0:
			_blend_t = minf(_blend_t + delta / maxf(feel.return_idle_s, 0.01), 1.0)
			target = _blend_from.interpolate_with(target, smoothstep(0.0, 1.0, _blend_t))
	else:
		_blend_t = minf(_blend_t + delta / maxf(feel.blend_s, 0.01), 1.0)
		var u: float = t_move / pose.duration()
		target = _directed(pose.sample(u))
		if _blend_t < 1.0:
			target = _blend_from.interpolate_with(target, smoothstep(0.0, 1.0, _blend_t))
	var local_v: Vector3 = player.global_transform.basis.inverse() * player.velocity
	rig.tick(delta, target, cmd.look, local_v, player.is_on_floor())


## The move turned about the view axis for the direction the player pushed (swing follows the movement keys).
func _directed(tf: Transform3D) -> Transform3D:
	var angle_deg: float = 0.0
	match dir:
		Dir.RIGHT:
			angle_deg = feel.dir_roll_right_deg
		Dir.LEFT:
			angle_deg = feel.dir_roll_left_deg
		Dir.BACK:
			angle_deg = feel.dir_roll_back_deg
		_:
			return tf
	var pivot: Vector3 = idle_pose(weapon).origin
	var rot: Basis = Basis(Vector3.BACK, deg_to_rad(angle_deg))
	var turned: Transform3D = Transform3D(rot, pivot - rot * pivot)
	return turned * tf


# --- sweeping and hits -----------------------------------------------------------------------------------------

func _sweep() -> void:
	var now: Transform3D = rig.weapon_frame()
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var contacts: Array[WeaponSweep.Contact] = rig.sweep.cast(space, _prev_frame, now, [player.get_rid()], Layers.HURTBOX, _first_active_tick)
	_first_active_tick = false
	var tip_dir: Vector3 = (now.origin - _prev_frame.origin)
	var tip_dir_n: Vector3 = tip_dir.normalized() if tip_dir.length() > 0.0001 else -player.global_transform.basis.z
	var tip_now: Vector3 = now * Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5, 0.0)
	var tip_prev: Vector3 = _prev_frame * Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5, 0.0)
	if (tip_now - tip_prev).length() > 0.0001:
		tip_dir_n = (tip_now - tip_prev).normalized()
	for c: WeaponSweep.Contact in contacts:
		_hit(c, tip_dir_n)
	_prev_frame = now


func _hit(c: WeaponSweep.Contact, direction: Vector3) -> void:
	var recv: Node = null
	var part: Enums.BodyPart = Enums.BodyPart.TORSO
	var surface: StringName = &"flesh"
	if c.zone != null:
		recv = c.zone.receiver()
		part = c.zone.part
		surface = c.zone.surface
	else:
		var n: Node = c.collider as Node
		while n != null and not n.has_method(&"apply_hit"):
			n = n.get_parent()
		recv = n
	if recv == null or recv == player:
		return
	var key: int = recv.get_instance_id()
	if _hit_targets.has(key):
		return
	_hit_targets[key] = true
	var info: HitInfo = HitBuilder.build(weapon, move, Soul.modifier(&"melee_damage"))
	info.part = part
	info.point = c.point
	info.direction = direction
	if recv.has_method(&"is_behind"):
		var behind: bool = recv.call(&"is_behind", player.global_position)
		info.from_behind = behind
	var state: DefenderState = recv.call(&"defender_state")
	var result: HitResult = CombatRules.resolve(info, state, rules)
	recv.call(&"apply_hit", info, result)
	hits_this_move += 1
	last_hit_at_s = _press_age
	var heavy: bool = move.kind == Enums.MoveKind.HEAVY
	var stop: float = move.hit_stop_s
	if part == Enums.BodyPart.HEAD:
		stop *= feel.hit_stop_head_mult
	if heavy:
		stop *= feel.hit_stop_heavy_mult
	hit_stop_left = maxf(hit_stop_left, stop)
	kick.impulse(move.camera_kick, feel.kick_hit_frac)
	rig.recoil(1.6 if heavy else 1.0)
	_push_cue(StringName("hit_%s_%s" % [surface, _style_of(weapon.tags)]), c.point)
	Bus.noise_made.emit(c.point, feel.hit_noise_radius, &"player")
	player.hit_landed.emit(info, result, c.point)
	hit_landed.emit(info, result, c.point)


static func _style_of(tags: int) -> String:
	if (tags & Enums.TAG_BLUNT) != 0:
		return "blunt"
	if (tags & Enums.TAG_SLASH) != 0:
		return "blade"
	return "pierce"


func _push_cue(cue: StringName, at: Vector3 = Vector3.ZERO) -> void:
	cue_log.append(cue)
	if cue_log.size() > 32:
		cue_log.remove_at(0)
	if Content.has_def(cue):
		Audio.play_at(cue, at if at != Vector3.ZERO else player.global_position)
