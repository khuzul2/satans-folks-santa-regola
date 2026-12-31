class_name PlayerCombat
extends RefCounted
## The player's melee (game-design.md 8.1, 8.2; architecture.md 6.1, 6.2). Owns the loadout, the move in progress and
## the first-person rig. Player and StateAttack call it; nothing here reads `Input`.
##
## One attack, in time:  press -> WINDUP (at least MoveDef.windup_s) -> [HOLD at the cocked pose while attack stays held,
## up to heavy_hold_s after the press, then the HEAVY move's windup -> CHARGE at its top while attack stays held: the
## strength grows until heavy_full_s after the press, the release strikes] -> ACTIVE (the blade is swept every tick) -> RECOVER.
## While attack is held the weapon is DRAWN going into the heavy's draw-back from the first tick. Until heavy_hold_s the move is
## still the light one (its rules and its hit path); a release before that eases the drawn weapon into the light's swing.
## A press in the second half of RECOVER chains into the next light move; dodge and block cancel any recover.
## Blows go: sweep -> HitInfo -> CombatRules.resolve -> receiver.apply_hit, then hit-stop, camera kick, recoil, sound cue.

signal hit_landed(info: HitInfo, result: HitResult, point: Vector3)
signal move_started(move_id: StringName)
signal weapon_changed(weapon: WeaponDef)
signal solid_struck(collider: Object, point: Vector3, surface: StringName)     # the blade met a wall, a door, a prop: the swing stopped (P2-B)

enum Phase { NONE, WINDUP, HOLD, ACTIVE, RECOVER, CHARGE }
enum Dir { FORWARD, RIGHT, LEFT, BACK }

## Cue ids come from CombatCues (the real ids of content/audio/COMBAT_CUES.md) and go to Audio.play_cue.

var player: Player
var feel: CombatFeel
var rules: CombatTuning
var rig: FpRig
var kick: CameraKick
var head_reach: HeadReach             # P3-74: a swing aimed at a head is turned up to it
var late_head: LateHead               # P3-83: a head blow that waits for the weapon to get there
var weapons: Array[WeaponDef] = []
var weapon: WeaponDef
var profile: MeleeProfile = MeleeProfile.new()    # P2-B: what sets the weapon apart (zones, poise, knock-back, cancel windows)
var ranged: PlayerRanged               # M2-06: drives the grip pose of bow, crossbow and knives
var slot: int = -1
var key_ids: Array[StringName] = []   # the valley: what number key n draws is key_ids[n - 1]. Empty (the yard, tests): by position
var _shift_keys: Dictionary[StringName, Array] = {}
var phase: Phase = Phase.NONE
var move: MoveDef
var pose: MovePose
var dir: Dir = Dir.FORWARD
var chain_index: int = -1               # which light move ran last; -1 = none
var t_move: float = 0.0                 # seconds into the current move
var hit_stop_left: float = 0.0
var hits_this_move: int = 0
var arms_stagger_left: float = 0.0     # the arms thrown off by a wall: no attack for this long
var solid_hits: int = 0                # walls struck (tests)
var last_solid_surface: StringName = &""
var cue_log: Array[StringName] = []     # the last cues sent, for tests
var last_hit_at_s: float = -1.0         # seconds from the press to the blow, for tests
var guarding: bool = false             # BLOCK state: the guard is up
var book_in_hands: bool = false        # M3-17: the journal is out; the weapon stays drawn by the rules and out of sight
var riposte_left: float = 0.0          # seconds in which the next blow is a riposte (after a parry)
var shove_phase: Phase = Phase.NONE    # the shove runs on its own small timeline
var shove_t: float = 0.0
var shoves_landed: int = 0
var scripted_pose_on: bool = false     # the execution drives the weapon
var scripted_pose: Transform3D = Transform3D.IDENTITY
const REACH_SAMPLES: int = 40
var _riposte_blow: bool = false
var _shove_probed: bool = false
var _blend_len: float = 0.22
var _bump_len: float = 0.0             # > 0: the blend after a wall strike takes this long
var _move_idx: int = 0                 # index in the weapon's move list of the move in progress
const CHAIN_QUEUE_MAX: int = 2
var _press_age: float = 0.0
var _chain_queued: int = 0           # attack presses made during a swing wait for the chain window (combo buffer, at most two)
var _hold_age: float = 0.0
var _recover_t: float = 0.0
var _drag_left: float = 0.0          # P3-D: the blade is being pulled free of a body: the move runs slowly for this long (MeleeProfile.drag_s)
var _since_end: float = 99.0
var _hit_targets: Dictionary[int, bool] = {}
var _fodder_hits: int = 0            # fodder (8.8) struck by this swing: 2 to a light chain, 3 with the arming sword
var _single_hits: int = 0            # everything else keeps single-target blows
var _ambush: AmbushTuning
var _blend_from: Transform3D = Transform3D.IDENTITY
const BLEND_SKIP_M: float = 0.03       # P3-V: a pose this close to the start of a swing's track needs no blend into it
const BLEND_SKIP_DEG: float = 6.0
var _elbow_last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]   # P3-V: the drawn elbow pole (both hands) and shoulder offset ...
var _left_drawn: bool = false                 # P3-V: the last swing was on a drawn track when it was left
var _arm_last: FpRig.ArmState = null         # P3-V: the drawn arm after the last tick, and where an arm blend starts from
var _arm_from: FpRig.ArmState = null
var _elbow_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]   # ... and where a blend starts from, as the weapon's frame does
var _hit_blend_from: Transform3D = Transform3D.IDENTITY     # P3-V: the same for the hit path ...
var _hit_last: Transform3D = Transform3D.IDENTITY           # ... and where the hit path was last tick
var _hit_reader: MovePose = null                            # the hit path of the move in progress
var _blend_t: float = 1.0
var _hit_blend_t: float = 1.0          # the hit path's own blend: what is only drawn never moves it
var _undecided: bool = false           # a light move whose press is still held: a click or a heavy, not known yet
var _go_at: float = 0.0                # a light let go becomes active no sooner than this long after the press
var _ease_len: float = 0.0             # > 0: the drawn weapon eases from the draw-back into the light swing over this long
var _drew_back: bool = false           # the heavy's draw-back has been drawn under this light move
var _back: MoveDef = null              # the heavy that the held press draws back for
var _back_pose: MovePose = null
var _draw_from: Transform3D = Transform3D.IDENTITY   # where the drawn weapon was at the press (MeleeProfile.charge_pose)
var _tug: float = 0.0                  # 0..1: the small further pull as the charge becomes full (drawn only)
var _prev_frame: Transform3D = Transform3D.IDENTITY
var _first_active_tick: bool = false
var _low: HitZone = null              # the low target (a beast) this blow is aimed at
var _from_rest: bool = false           # this strike was let go from a held pose (HOLD, CHARGE): the blade was not moving yet
var _wants_heavy: bool = false
var charge: float = 1.0                # P3-98: the strength of the heavy in progress, 0 = the light blow's values, 1 = the full heavy
var _charging: bool = false            # the heavy is drawn back and attack is still held
var _charge_clock: float = 0.0         # runs the tremble
var _guard_kept: bool = false          # block was already down at the press (a blow from the guard): only a new press drops the charge
var _prev_local: Transform3D = Transform3D.IDENTITY    # _prev_frame as the rig sees it, so that a long charge leaves no old world pose behind
var _kick_written: bool = false
var _seen: Array[PackedVector3Array] = []      # trial "exact cuts": the drawn blade [base, tip] as seen, camera space, newest last
var _swept: Array[PackedVector3Array] = []     # ... the same, only the ticks of the blow under way
var _moves_by_id: Dictionary[StringName, MoveDef] = {}
var _idle_cache: Dictionary[StringName, Transform3D] = {}


func _init(owner_player: Player) -> void:
	player = owner_player
	feel = load(FpRig.FEEL_PATH) as CombatFeel
	rules = load("res://content/rules/combat.tres") as CombatTuning
	kick = CameraKick.new(feel.kick_stiffness, feel.kick_damping, feel.kick_max_deg)
	_ambush = AmbushTuning.load_default()
	SwingTrack.preload_tracks()                       # P3-V: the drawn swings are read with the player, not at the first blow
	RangedArms.preload_data()                         # P3-Z: and the ranged arms
	head_reach = HeadReach.new(self)
	late_head = LateHead.new(self)


# --- loadout ---------------------------------------------------------------------------------------------------

func has_weapon() -> bool:
	return weapon != null


## Sets the weapons the number keys switch between and draws the one at `start`.
func set_loadout(list: Array[WeaponDef], start: int = 0) -> void:
	weapons = list
	key_ids = []
	if weapons.is_empty():
		_unhand()
		return
	equip_slot(clampi(start, 0, weapons.size() - 1))
	if rig != null:
		rig.prewarm(weapons)          # P3-V: the mesh walks of the whole loadout, now


## The valley's loadout: the owned weapons, each on its fixed key. Draws nothing; what is drawn stays drawn.
func set_owned(list: Array[WeaponDef]) -> void:
	key_ids = Arsenal.ORDER
	weapons = list
	slot = -1
	for i: int in range(weapons.size()):
		if weapon != null and weapons[i].id == weapon.id:
			slot = i
	if weapon != null and slot < 0:
		_unhand()
	if not weapons.is_empty():
		_ensure_rig()
		rig.prewarm(weapons)


func _unhand() -> void:
	player.attack_wanted = false
	cancel()                      # a blow that runs ends as any other does: the move, the off hand's dip and the rest are taken off
	weapon = null
	slot = -1
	phase = Phase.NONE
	chain_index = -1
	if rig != null:
		rig.unequip()
	weapon_changed.emit(null)
	if player.off_hand != null:
		player.off_hand.on_weapon_changed(null)


## Bare hands again, the weapons kept. False in the middle of a swing or while the crossbow winds.
func put_away() -> bool:
	if weapon == null or phase != Phase.NONE or scripted_pose_on or (ranged != null and ranged.locks_switch()):
		return false
	_unhand()
	return true


## The journal takes both hands (`on`), or gives them back with what was in them (`animate`: raised as a drawn weapon is).
func hold_book(on: bool, animate: bool = true) -> void:
	book_in_hands = on
	_ensure_rig()
	if on:
		if ranged != null:
			ranged.set_down()              # before the model is freed: the string and the bolt hang on it
		rig.unequip()
	elif weapon != null and rig.weapon == null:
		rig.equip(weapon, idle_pose(weapon), animate)
		if ranged != null:
			ranged.take_up()


## The weapon others see in the player's hand: none while the journal has both hands (M3-17).
func drawn_weapon() -> WeaponDef:
	return null if book_in_hands else weapon


## Draws the weapon `id` of the loadout, or puts it away when it is the one in hand.
func toggle(id: StringName) -> void:
	if phase != Phase.NONE or scripted_pose_on or (ranged != null and ranged.locks_switch()):
		return
	if weapon != null and weapon.id == id:
		put_away()
		return
	for i: int in range(weapons.size()):
		if weapons[i].id == id:
			equip_slot(i)
			return


func equip_slot(index: int) -> void:
	if index < 0 or index >= weapons.size() or (index == slot and weapon != null):
		return
	if phase != Phase.NONE:
		return                        # no switching in the middle of a swing
	player.attack_wanted = false
	slot = index
	weapon = weapons[index]
	_elbow_last.fill(Vector3.ZERO)
	_elbow_from.fill(Vector3.ZERO)
	_ensure_rig()
	chain_index = -1
	for id: StringName in weapon.move_ids:
		_moves_by_id[id] = Content.get_def(id) as MoveDef
	profile = MeleeProfile.for_weapon(weapon.id)
	if not book_in_hands:             # else it is taken up when the book is away
		rig.equip(weapon, idle_pose(weapon))
	phase = Phase.NONE
	_blend_len = feel.return_idle_s
	weapon_changed.emit(weapon)
	if player.off_hand != null:
		player.off_hand.on_weapon_changed(weapon)


## Mouse wheel: the next or previous weapon of the loadout.
func cycle(step_by: int) -> void:
	if not key_ids.is_empty() and weapon == null:
		if not weapons.is_empty():
			equip_slot(0 if step_by > 0 else weapons.size() - 1)
	elif weapons.size() > 1:
		equip_slot(posmod(slot + step_by, weapons.size()))


## Switches by a number key: 1-based slot from PlayerCommand.slot (0 = none).
func switch_to(number: int) -> void:
	if number < 1:
		return
	if key_ids.is_empty():
		equip_slot(number - 1)
	elif number <= key_ids.size():
		toggle(key_ids[number - 1])


func _ensure_rig() -> void:
	if rig != null:
		return
	rig = FpRig.new()
	rig.name = "FpRig"
	player.camera.add_child(rig)
	rig.setup(feel, player.tuning)
	rig.lantern = player.lantern
	if player.off_hand != null:
		player.off_hand.bind_rig(rig)


## The carried pose of a weapon: the explicit WeaponDef.idle_pose when it has one (P3-K: the blade tilted forward and out, the hand low, not the upright
## first point of the first light move that read like a candle), else the first point of its first light move. Swings blend out of it.
func idle_pose(w: WeaponDef) -> Transform3D:
	if _idle_cache.has(w.id):
		return _idle_cache[w.id]
	if w.idle_pose.size() == 6:
		var set_pose: Transform3D = PlayerRanged.transform_of(w.idle_pose)
		_idle_cache[w.id] = set_pose
		return set_pose
	if w.move_ids.is_empty():
		var carried: Transform3D = PlayerRanged.carried_pose(w)
		_idle_cache[w.id] = carried
		return carried
	var tf: Transform3D = move_start_pose(w)
	_idle_cache[w.id] = tf
	return tf


## P3-V: where the hit path rests (WeaponDef.hit_idle), the guard the reach was balanced on.
func hit_idle_pose(w: WeaponDef) -> Transform3D:
	return PlayerRanged.transform_of(w.hit_idle) if w.hit_idle.size() == 6 else idle_pose(w)


## The first point of the first light move, reflected to the right hand: where the swings start from (the pivot of the directed moves).
func move_start_pose(w: WeaponDef) -> Transform3D:
	var first: MoveDef = Content.get_def(w.move_ids[0]) as MoveDef
	return mirror_x(MovePose.new(first).sample(0.0))


## The moves are authored for a hand on the left of the view; the weapon is in the right hand (game-design.md 8.4), so
## every pose is reflected in the view's left-right plane (a proper rotation stays one: M * B * M).
static func mirror_x(tf: Transform3D) -> Transform3D:
	var b: Basis = tf.basis
	var mirrored: Basis = Basis(Vector3(b.x.x, -b.x.y, -b.x.z), Vector3(-b.y.x, b.y.y, b.y.z), Vector3(-b.z.x, b.z.y, b.z.z))
	return Transform3D(mirrored, Vector3(-tf.origin.x, tf.origin.y, tf.origin.z))


## P3-Y: CombatFeel.hit_shift_m for this move struck in this direction.
func hit_shift(move_id: StringName, direction: Dir) -> Vector3:
	if not _shift_keys.has(move_id):          # asked every tick of a blow: the names are built once per move
		var names: Array[StringName] = []
		for way: String in Dir.keys():
			names.append(StringName("%s|%s" % [move_id, way.to_lower()]))
		_shift_keys[move_id] = names
	var own: StringName = _shift_keys[move_id][direction]
	if feel.hit_shift_m.has(own):
		return feel.hit_shift_m[own]
	return feel.hit_shift_m.get(move_id, Vector3.ZERO)


## How far from the eye (flat) the blade's tip really gets during a move (default the first light) of the equipped weapon, from the
## grip path (as far out as the arms hold it) and the blade length. WeaponDef.reach is the design number; this is what the sweep can touch (a knife that
## says 0.9 m reaches 0.73 m): AI-facing tools and the duel bot stand at this distance.
## It leaves out CombatFeel.hit_shift_m (the knife strikes further than this says): the duel bot is balanced on it as it is.
func strike_reach(move_index: int = 0) -> float:
	if weapon == null or weapon.move_ids.is_empty() or rig == null or rig.sweep == null:
		return 0.0
	var mp: MovePose = MovePose.of_hit(move_of(weapon, clampi(move_index, 0, weapon.move_ids.size() - 1)))
	var top: float = rig.sweep.centre.y + rig.sweep.box.size.y * 0.5
	var best: float = 0.0
	for i: int in range(REACH_SAMPLES + 1):
		var u: float = lerpf(mp.active_start(), mp.active_end(), float(i) / float(REACH_SAMPLES))
		var tip: Vector3 = rig.fit_hit(mp.sample(u)) * Vector3(0.0, top, 0.0)
		best = maxf(best, Vector2(tip.x, tip.z).length())
	return best


func move_of(w: WeaponDef, index: int) -> MoveDef:
	return Content.get_def(w.move_ids[index]) as MoveDef


# --- attack control --------------------------------------------------------------------------------------------

## True when a press may start an attack now.
func can_start() -> bool:
	return drawn_weapon() != null and not weapon.move_ids.is_empty() and phase == Phase.NONE and player.stamina.can_spend() and arms_stagger_left <= 0.0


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
	_guard_kept = cmd.is_held(InputActions.BLOCK)
	var next: int = 0
	_riposte_blow = riposte_left > 0.0
	if _riposte_blow:
		riposte_left = 0.0                     # a riposte is the first move of the chain, struck at once
	elif chain_index >= 0 and chain_index < 2 and _since_end <= feel.chain_reset_s:
		next = chain_index + 1
	_start_move(next, cmd.move, cmd.is_held(InputActions.ATTACK))


## `held`: attack is still down, so this light move may yet become the heavy.
func _start_move(index: int, move_axis: Vector2, held: bool = false) -> void:
	if move != null:
		late_head.land()
	var from_pose: Transform3D = rig.final_pose if rig != null else Transform3D.IDENTITY
	_draw_from = from_pose
	_blend_len = feel.return_idle_s
	move = move_of(weapon, index)
	pose = MovePose.new(move)
	_hit_reader = MovePose.of_hit(move)
	chain_index = index if index < 3 else chain_index
	_move_idx = index
	dir = direction_of(move_axis)
	t_move = 0.0
	hits_this_move = 0
	hit_stop_left = 0.0
	_drag_left = 0.0
	_hit_targets.clear()
	_fodder_hits = 0
	_single_hits = 0
	_begin_blend(from_pose)
	player.attack_wanted = false
	_undecided = held and move.kind == Enums.MoveKind.LIGHT and weapon.move_ids.size() > 3
	_back = move_of(weapon, 3) if _undecided else null
	_back_pose = MovePose.new(_back) if _undecided else null
	_go_at = 0.0
	_drew_back = false
	charge = 1.0
	_charging = false
	phase = Phase.WINDUP
	head_reach.reset()
	player.spend_stamina(move.stamina)
	_prev_frame = rig.hit_frame() if rig != null else Transform3D.IDENTITY
	move_started.emit(move.id)
	if not _undecided:
		_push_cue(CombatCues.swing(weapon, move.kind == Enums.MoveKind.HEAVY))
	Audio.combat_ping()


## A blend starts, of the drawn weapon (from `from_pose`) and of the hit path (from where it was last tick).
func _begin_blend(from_pose: Transform3D) -> void:
	_blend_from = from_pose
	_hit_blend_from = _hit_last
	_elbow_from = _elbow_last
	_blend_t = 0.0
	_hit_blend_t = 0.0
	_ease_len = 0.0


## The press was let go before heavy_hold_s: the light blow. What has been drawn of the draw-back eases into its swing.
func _commit_light(delta: float) -> void:
	_undecided = false
	_go_at = move.windup_s
	if _press_age > feel.light_ease_s + 0.001:             # a press of a few ticks is active at the windup's end, as ever
		_go_at = maxf(move.windup_s, _press_age + feel.light_ease_s)
	if _drew_back:
		_blend_from = rig.final_pose
		_elbow_from = _elbow_last
		_blend_t = 0.0
		_ease_len = maxf(_go_at - _press_age, 0.0) + delta      # it ends on the tick the blow becomes active
	_push_cue(CombatCues.swing(weapon, false))


func _escalate_to_heavy(move_axis: Vector2) -> void:
	var paid: float = move.stamina
	var drawn_dir: Dir = dir
	_undecided = false
	_go_at = 0.0
	move = move_of(weapon, 3)
	_move_idx = 3
	pose = MovePose.new(move)
	_hit_reader = MovePose.of_hit(move)
	dir = direction_of(move_axis)
	t_move = minf(_press_age, move.windup_s)          # the time already spent drawing back counts
	if dir != drawn_dir:
		_begin_blend(rig.final_pose)                  # the draw-back turns to another side
	else:
		_hit_blend_from = _hit_last                   # the drawn weapon goes on as it is
		_hit_blend_t = 0.0
	charge = 0.0
	_charging = true
	_charge_clock = 0.0
	player.spend_stamina(maxf(move.stamina - paid, 0.0))
	move_started.emit(move.id)
	if profile.windup_kick_heavy != Vector3.ZERO:
		kick.impulse(profile.windup_kick_heavy, 1.0)


func is_busy() -> bool:
	return phase != Phase.NONE


## A heavy is being drawn back or held at the top: stamina does not come back.
func is_charging() -> bool:
	return _charging


## A heavy charged to the full: only that one knocks down, cleaves and lunges as a heavy.
func _full_heavy() -> bool:
	return move != null and move.kind == Enums.MoveKind.HEAVY and charge >= 1.0


## One tick of the charge: the strength grows while attack is held and stays as it is at the release.
func _tick_charge(attack_held: bool) -> void:
	var before: float = charge
	charge = HitBuilder.charge_at(_press_age, feel.heavy_hold_s, feel.heavy_full_s)
	if charge >= 1.0 and before < 1.0:
		kick.impulse(feel.charge_full_kick, 1.0)          # the one sign that it is full
	if not attack_held:
		_charging = false
		_drive_from_charge_pose()
		_push_cue(CombatCues.swing(weapon, true))          # the release that strikes


## The weapon has a held pose of its own (MeleeProfile.charge_pose): let go, it is driven from there onto its swing, and the blow is
## active when it gets there.
func _drive_from_charge_pose() -> void:
	if not _has_charge_pose():
		return
	_go_at = maxf(move.windup_s, _press_age + profile.charge_drive_s)
	_blend_from = rig.final_pose
	_elbow_from = _elbow_last
	_blend_t = 0.0
	_tug = 0.0                                              # it is in the pose the drive starts from
	_ease_len = _go_at - _press_age + 1.0 / float(Engine.physics_ticks_per_second)      # it ends on the tick the blow becomes active


func _has_charge_pose() -> bool:
	return profile.charge_pose.size() == 6


## An attack cut short from outside (stagger, down, a state change): back to the guard.
func cancel() -> void:
	if phase != Phase.NONE:
		_finish(false)


## One physics tick of an attack in progress. Returns the next FSM state or PlayerFsm.NO_CHANGE.
func step(delta: float, cmd: PlayerCommand, buffer: InputBuffer) -> int:
	_press_age += delta
	arms_stagger_left = maxf(arms_stagger_left - delta, 0.0)
	if cmd.is_pressed(InputActions.ATTACK) and _chain_queued < CHAIN_QUEUE_MAX and move != null and not move.next_moves.is_empty():
		_chain_queued += 1
	var attack_held: bool = cmd.is_held(InputActions.ATTACK)
	_guard_kept = _guard_kept and cmd.is_held(InputActions.BLOCK)
	if _undecided and not attack_held:
		_commit_light(delta)
	if _charging:
		_tick_charge(attack_held)
	if _charging:                                       # still held: a dodge or a block drops the charge
		if buffer.has(InputActions.DODGE) and player.stamina.can_spend():
			buffer.consume(InputActions.DODGE)
			_finish(false)
			return PlayerFsm.Id.DODGE
		if cmd.is_held(InputActions.BLOCK) and not _guard_kept:
			_finish(false)
			return PlayerFsm.Id.BLOCK
	# Cancels: dodge from anywhere in a recover, block from a recover.
	if phase == Phase.RECOVER and _recover_t >= move.recover_s * profile.cancel_open_for(_move_idx):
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
	var dt: float = delta                 # the move's own clock: slowed while the blade is pulled free of a body
	if _drag_left > 0.0:
		_drag_left = maxf(_drag_left - delta, 0.0)
		dt = delta * profile.drag_rate
	if phase == Phase.WINDUP or phase == Phase.HOLD or phase == Phase.CHARGE:
		_ready_a_foe()
	match phase:
		Phase.WINDUP:
			t_move += dt
			if _undecided and _press_age >= feel.heavy_hold_s:
				_escalate_to_heavy(cmd.move)
			elif t_move >= move.windup_s:
				t_move = move.windup_s
				if _undecided or (not _charging and _press_age < _go_at - 0.001):
					phase = Phase.HOLD
					_prev_local = rig.global_transform.affine_inverse() * _prev_frame
				elif _charging:
					phase = Phase.CHARGE
					_prev_local = rig.global_transform.affine_inverse() * _prev_frame
				else:
					_enter_active()
					_from_rest = _drew_back
		Phase.HOLD:
			_hold_age += delta
			t_move = move.windup_s
			if move.kind == Enums.MoveKind.HEAVY:
				_prev_frame = rig.global_transform * _prev_local
			if _undecided:
				if _press_age >= feel.heavy_hold_s:
					_escalate_to_heavy(cmd.move)
					phase = Phase.WINDUP
			elif _press_age >= _go_at - 0.001:
				_enter_active()
				_from_rest = true
		Phase.CHARGE:
			t_move = move.windup_s
			_prev_frame = rig.global_transform * _prev_local
			if not _charging and _press_age < _go_at - 0.001:
				phase = Phase.HOLD
			elif not _charging:
				_enter_active()
				_from_rest = true
		Phase.ACTIVE:
			t_move += dt
			_blend_t = 1.0
			_hit_blend_t = 1.0
			if t_move >= move.windup_s + move.active_s:
				t_move = move.windup_s + move.active_s
				phase = Phase.RECOVER
				_recover_t = 0.0
		Phase.RECOVER:
			t_move += dt
			_recover_t += dt
			if _recover_t >= move.recover_s * profile.chain_open_for(_move_idx) and (buffer.has(InputActions.ATTACK) or _chain_queued > 0) \
					and not move.next_moves.is_empty() and player.stamina.can_spend() and arms_stagger_left <= 0.0:
				buffer.consume(InputActions.ATTACK)
				_chain_queued = maxi(_chain_queued - 1, 0)
				_press_age = 0.0
				_hold_age = 0.0
				_riposte_blow = false                       # the bonus is for the first blow only, not the chain
				_start_move(chain_index + 1, cmd.move, attack_held)
			elif t_move >= pose.duration():
				_finish(true)
				_apply_pose(delta, cmd)
				return PlayerFsm.Id.FREE
		_:
			pass
	head_reach.tick(delta)
	_apply_pose(delta, cmd)
	if phase == Phase.ACTIVE:
		_sweep()
	if phase == Phase.ACTIVE and move != null:         # the sweep may have ended the move
		_strike_low()
	if late_head.waiting():
		late_head.tick()
	return PlayerFsm.NO_CHANGE


## While the weapon is drawn back the bodies it may meet are made ready for exact cuts, one a tick: at the blow it cost 0.6 ms of
## the one tick that has the most to do.
const READY_FOE_M: float = 3.5

func _ready_a_foe() -> void:
	if not ExactCuts.enabled or weapon == null or ExactCuts.tuning().class_for(weapon.id, weapon.tags) == null:
		return
	for n: Node in player.get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.is_alive() and a.global_position.distance_squared_to(player.global_position) < READY_FOE_M * READY_FOE_M \
				and a.ready_exact():
			return


## Forward ground speed (m/s) of the lunge of the move in progress: the body covers MeleeProfile.lunge_m, fast at the start of the active
## part and dying away over LUNGE_RECOVER_FRAC of the recovery. It stops at the first body struck and in the hit-stop.
const LUNGE_RECOVER_FRAC: float = 0.4

func lunge_speed() -> float:
	if (phase != Phase.ACTIVE and phase != Phase.RECOVER) or move == null or hit_stop_left > 0.0 or hits_this_move > 0 or late_head.waiting() \
			or _low != null:
		return 0.0
	var m: float = profile.lunge_for(0 if move.kind == Enums.MoveKind.HEAVY and charge < 1.0 else _move_idx)
	if m <= 0.0:
		return 0.0
	var eye: Vector3 = player.camera.global_position
	var ahead: Vector3 = -player.global_transform.basis.z
	var wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + ahead * profile.lunge_wall_clear_m, Layers.WORLD | Layers.DOOR)
	if not player.get_world_3d().direct_space_state.intersect_ray(wall).is_empty():
		return 0.0
	var span: float = move.active_s + move.recover_s * LUNGE_RECOVER_FRAC
	var e: float = t_move - move.windup_s
	if e < 0.0 or e >= span:
		return 0.0
	return 2.0 * m / span * (1.0 - e / span)


## Walking speed factor while swinging: the global factor times the weapon's.
func move_factor() -> float:
	return feel.attack_move_factor * profile.move_mult


func _enter_active() -> void:
	phase = Phase.ACTIVE
	_first_active_tick = true
	_aim_low()
	_from_rest = false
	if ExactCuts.enabled:
		BladePlane.start_strike()
	t_move = maxf(t_move, move.windup_s)
	kick.impulse(move.camera_kick, feel.kick_swing_frac)


func _finish(natural: bool) -> void:
	if late_head.waiting():
		late_head.land()
		if move == null:                    # the blow was parried: the stagger has ended the move already
			return
	phase = Phase.NONE
	_charging = false
	_undecided = false
	_tug = 0.0
	_ease_len = 0.0
	_chain_queued = 0
	_riposte_blow = false
	_blend_len = feel.return_idle_s
	_since_end = 0.0
	_left_drawn = rig != null and rig.drawn_keys      # a block raised this same tick still comes from a drawn swing
	_reset_swing_rig()
	head_reach.reset()
	if not natural:
		_begin_blend(rig.final_pose)
	move = null
	pose = null


## P3-V: what a swing sets on the rig (the drawn track's elbows and shoulder, the off hand's dip, the held-back wall turn) is taken off in this one
## place, by every way out of a swing: its end, a block, a stagger, a knock-down or death (cancel), and an execution, which takes the pose over.
func _reset_swing_rig() -> void:
	if rig == null:
		return
	rig.move_pole = Vector3.ZERO
	rig.move_pole_off = Vector3.ZERO
	rig.move_shoulder = Vector3.ZERO
	rig.drawn_keys = false
	rig.hit_pull_on = true
	rig.wall_pull_on = true
	rig.dip_on = false
	rig.blow_on = false
	rig.hit_shift = Vector3.ZERO
	rig.ranged_sample = null          # an execution takes the weapon: an authored ranged moment does not stay on the arms


## Time keeping outside an attack: chain memory, camera spring, the guard pose and the layers.
func idle_tick(delta: float, cmd: PlayerCommand) -> void:
	_since_end += delta
	arms_stagger_left = maxf(arms_stagger_left - delta, 0.0)
	riposte_left = maxf(riposte_left - delta, 0.0)
	if chain_index >= 0 and _since_end > feel.chain_reset_s:
		chain_index = -1
	if weapon == null or book_in_hands:
		_tick_bare(delta, cmd)
		return
	if phase != Phase.NONE:
		return
	_apply_pose(delta, cmd)


## With no weapon drawn the hand that holds the light (or the shield) is still there: the rig is made for it if no weapon ever was.
func _tick_bare(delta: float, cmd: PlayerCommand) -> void:
	_ensure_rig()
	var local_v: Vector3 = player.global_transform.basis.inverse() * player.velocity
	rig.tick(delta, Transform3D.IDENTITY, cmd.look, local_v, player.is_on_floor())


func tick_camera(delta: float) -> void:
	var sway: Vector3 = player.wounds.sway_rotation() if player.wounds != null else Vector3.ZERO
	if kick.is_still() and not _kick_written and sway == Vector3.ZERO:
		return
	var k: Vector3 = kick.tick(delta)
	player.camera.rotation = k + sway
	_kick_written = not kick.is_still() or sway != Vector3.ZERO
	if not _kick_written:
		player.camera.rotation = Vector3.ZERO


## The execution (PlayerExecution) takes the weapon pose for itself: set each tick, ended with a blend back to the guard.
func begin_scripted_pose() -> void:
	scripted_pose_on = true
	_reset_swing_rig()


func set_scripted_pose(tf: Transform3D) -> void:
	scripted_pose = tf


func end_scripted_pose() -> void:
	if not scripted_pose_on:
		return
	scripted_pose_on = false
	if rig != null:
		_begin_blend(rig.final_pose)
		_blend_len = feel.return_idle_s


func _apply_pose(delta: float, cmd: PlayerCommand) -> void:
	if rig == null or weapon == null or book_in_hands:
		return
	if scripted_pose_on:
		var lv: Vector3 = player.global_transform.basis.inverse() * player.velocity
		rig.tick(delta, scripted_pose, cmd.look, lv, player.is_on_floor())
		return
	var target: Transform3D
	_reset_swing_rig()
	var hit: Transform3D                          # P3-V: the hit path's pose; the drawn one (`target`) may be another
	var own_hit: bool = false
	if ranged != null and ranged.drives_pose():
		target = ranged.pose(delta)
		hit = ranged.hit_pose             # P3-Z: shots leave from the written frame, whatever is drawn
		own_hit = true
	elif phase == Phase.NONE or pose == null:
		target = guard_pose(weapon) if _weapon_guards() else idle_pose(weapon)
		hit = target if _weapon_guards() else hit_idle_pose(weapon)
		own_hit = true
		if _blend_t < 1.0:
			_blend_t = minf(_blend_t + delta / maxf(_blend_len, 0.01), 1.0)
			var way: Transform3D = _blend_from.interpolate_with(target, smoothstep(0.0, 1.0, _blend_t))
			target = rig.keep_off_eye(way, _blend_from, target) if rig.turns_from_walls() else way
		if _hit_blend_t < 1.0:
			_hit_blend_t = minf(_hit_blend_t + delta / maxf(_blend_len, 0.01), 1.0)
			hit = _hit_blend_from.interpolate_with(hit, smoothstep(0.0, 1.0, _hit_blend_t))
	else:
		if _blend_t <= 0.0:
			_arm_from = _arm_last           # P3-V: a blend starts: the arm as it was drawn last tick
		var blend_len: float = _bump_len if _bump_len > 0.0 else feel.blend_s
		_blend_t = minf(_blend_t + delta / maxf(_ease_len if _ease_len > 0.0 else blend_len, 0.01), 1.0)
		_hit_blend_t = minf(_hit_blend_t + delta / maxf(blend_len, 0.01), 1.0)
		if _hit_blend_t >= 1.0:
			_bump_len = 0.0
		var u: float = t_move / pose.duration()
		# what is drawn: the move's own swing, or, while attack is held under a light move, the heavy's draw-back
		var drawn_move: MoveDef = move
		var drawn_pose: MovePose = pose
		var drawn_u: float = u
		if _undecided:
			drawn_move = _back
			drawn_pose = _back_pose
			drawn_u = minf(_press_age, _back.windup_s) / _back_pose.duration()
			_drew_back = _drew_back or _press_age > 0.0
		var track: SwingTrack = SwingTrack.find(drawn_move.id, SwingTrack.DIRECTIONS[_direction_index()])
		var turned_track: bool = false
		if track == null and dir != Dir.FORWARD:
			track = SwingTrack.find(drawn_move.id, "forward")
			turned_track = track != null                  # no keys of its own for this direction: the forward keys, turned like the path
		target = _level_attack(_directed(drawn_pose.sample(drawn_u), drawn_move))
		hit = _level_attack(_directed(_hit_reader.sample(u)))
		own_hit = true
		rig.move_pole = Vector3.ZERO          # a drawn track below says where the elbows point
		rig.move_pole_off = Vector3.ZERO
		if _has_charge_pose() and (_undecided or _charging):      # the weapon's own held pose, straight from where it was
			var way_back: float = 1.0 - clampf(_press_age / maxf(drawn_move.windup_s, 0.01), 0.0, 1.0)
			target = _draw_from.interpolate_with(_level_attack(PlayerRanged.transform_of(profile.charge_pose)), 1.0 - pow(way_back, 1.8))
			if track != null:                     # the elbows and the shoulder go as the draw-back's own, so the arms are where the blow takes them up
				var arm_key: SwingTrack.Sample = track.sample(drawn_u)
				rig.move_pole = head_reach.turned(arm_key.pole)
				rig.move_shoulder = head_reach.turned_shoulder(arm_key.shoulder_offset, rig._shoulder_cam(rig.main_hand()), feel.shoulder_mid)
				if arm_key.pole_off != Vector3.ZERO:
					rig.move_pole_off = head_reach.turned(arm_key.pole_off)
				rig.drawn_keys = true
			track = null
		elif _blend_t < 1.0:
			target = _blend_from.interpolate_with(target, _blend_w())
		if _hit_blend_t < 1.0:
			hit = _hit_blend_from.interpolate_with(hit, smoothstep(0.0, 1.0, _hit_blend_t))
		if track != null:
			var key: SwingTrack.Sample = track.sample(drawn_u)
			var drawn: Transform3D = _level_attack(_directed(key.frame, drawn_move) if turned_track else key.frame)
			# a blow begun from the carried pose is on its track already: a blend would only hold it back and then hurry it
			var from_start: bool = _ease_len <= 0.0 and _blend_from.origin.distance_to(track.frames[0].origin) < BLEND_SKIP_M \
					and _blend_from.basis.get_rotation_quaternion().angle_to(track.frames[0].basis.get_rotation_quaternion()) < deg_to_rad(BLEND_SKIP_DEG)
			var pole: Vector3 = key.pole
			var shoulder: Vector3 = key.shoulder_offset
			if from_start:
				_elbow_from.fill(Vector3.ZERO)
			elif _blend_t < 1.0:
				var w: float = _blend_w()
				if _arm_from != null and rig.arm_state() != null:
					var arm: FpRig.ArmBlend = rig.blend_arm(_arm_from, drawn, pole, shoulder, w)
					drawn = arm.frame
					pole = arm.pole
					shoulder = arm.shoulder
					_elbow_from.fill(Vector3.ZERO)      # the elbow is part of the arm's blend: not blended a second time
				else:
					drawn = _blend_from.interpolate_with(drawn, w)
			target = drawn
			rig.move_pole = head_reach.turned(pole)
			rig.move_shoulder = head_reach.turned_shoulder(shoulder, rig._shoulder_cam(rig.main_hand()), feel.shoulder_mid)
			if key.pole_off != Vector3.ZERO:
				rig.move_pole_off = head_reach.turned(key.pole_off)
			rig.drawn_keys = true
	if not own_hit:
		hit = target
	if _charging:                              # the drawn weapon trembles, more as the charge grows; the hit path is left alone
		_charge_clock += delta
		target.origin += Vector3(sin(_charge_clock * 31.0), cos(_charge_clock * 27.0), 0.0) * feel.charge_tremble_m * charge
	# ... and as it becomes full it is pulled a little further back, the sign that it is ready; the strike takes it from there
	var full: bool = _charging and charge >= 1.0
	_tug = 0.0 if phase == Phase.ACTIVE else move_toward(_tug, 1.0 if full else 0.0, delta / maxf(feel.charge_tug_s, 0.001))    # the strike is the track's own
	if _tug > 0.0:
		target.origin += feel.charge_tug * smoothstep(0.0, 1.0, _tug)
	_hit_last = hit
	_blend_elbow()
	var local_v: Vector3 = player.global_transform.basis.inverse() * player.velocity
	rig.hit_pull_on = phase != Phase.ACTIVE
	# during the blow itself only the contact draws it back (pull_on_hit): a pull would turn the edge off its cut. A melee weapon follows its authored track through the
	# whole swing (it is drawn in front of the world, so nothing is seen to clip) and turns from a wall only between blows.
	rig.wall_pull_on = phase == Phase.NONE if rig.turns_from_walls() else rig.hit_pull_on
	rig.dip_on = phase != Phase.NONE and rig.turns_from_walls() and weapon.hands < 2
	rig.blow_on = phase != Phase.NONE
	# P3-Y: the shift is given level with the ground (up is up, forward is forward), so it is turned back by the view's pitch into camera space
	rig.hit_shift = Basis(Vector3.RIGHT, -(player.camera.rotation.x + player.head.rotation.x)) * hit_shift(move.id, dir) if move != null else Vector3.ZERO
	rig.tick(delta, target, cmd.look, local_v, player.is_on_floor(), hit)
	_arm_last = rig.arm_state()
	if ExactCuts.enabled:
		_note_drawn_blade()


## P3-V: the elbows and the shoulder travel with the weapon's frame: a swing left for a block, a dodge or the next blow does not jump to the new pole.
func _blend_elbow() -> void:
	var now: Array[Vector3] = [rig.move_pole, rig.move_pole_off, rig.move_shoulder]
	for k: int in range(2):
		if now[k] == Vector3.ZERO:
			now[k] = rig.rest_pole(k == 1)
	if _blend_t < 1.0 and _elbow_from[0] != Vector3.ZERO:
		var w: float = _blend_w()
		for k: int in range(3):
			now[k] = _elbow_from[k].lerp(now[k], w)
		rig.move_pole = now[0]
		rig.move_pole_off = now[1]
		rig.move_shoulder = now[2]
	_elbow_last = now


## How far the blend in progress has come, 0..1, eased at both ends.
func _blend_w() -> float:
	return smoothstep(0.0, 1.0, _blend_t)


func _direction_index() -> int:
	match dir:
		Dir.RIGHT:
			return 1
		Dir.LEFT:
			return 2
		Dir.BACK:
			return 3
	return 0


## A blow is authored for a level view. With the view tipped down (a belly or a low target) the same path would drive into the floor and fall short
## of the target horizontally, so the move is turned back up about the shoulders by a share of the pitch (`feel.attack_pitch_comp`).
func _level_attack(tf: Transform3D) -> Transform3D:
	var pitch: float = player.camera.rotation.x + player.head.rotation.x
	var pivot: Vector3 = feel.shoulder_mid
	if pitch < 0.0 and feel.attack_pitch_comp > 0.0:
		var rot: Basis = Basis(Vector3.RIGHT, -pitch * feel.attack_pitch_comp)
		tf = Transform3D(rot, pivot - rot * pivot) * tf
	return head_reach.apply(tf, pivot, pitch)


## The hit path's pose at `at` seconds into the move in progress, as the sweep will take it.
func _hit_pose_at(at: float) -> Transform3D:
	return _level_attack(_directed(_hit_reader.sample(at / pose.duration())))


## The move turned about the view axis for the direction the player pushed (swing follows the movement keys).
func _directed(tf: Transform3D, of: MoveDef = null) -> Transform3D:
	var angle_deg: float = 0.0
	# Worked out for the authored (left-hand) side and reflected afterwards, so the physical right takes the "left" roll.
	match dir:
		Dir.RIGHT:
			angle_deg = feel.dir_roll_left_deg
		Dir.LEFT:
			angle_deg = feel.dir_roll_right_deg
		Dir.BACK:
			angle_deg = feel.dir_roll_back_deg
		_:
			return tf
	var pivot: Vector3 = mirror_x(move_start_pose(weapon)).origin
	var own: MoveDef = of if of != null else move
	if own != null and own.direction_pivot != Vector3.ZERO:      # P3-V: a path that starts in the carried pose still turns about where it was authored round
		pivot = own.direction_pivot
	var rot: Basis = Basis(Vector3.BACK, deg_to_rad(angle_deg))
	var turned: Transform3D = Transform3D(rot, pivot - rot * pivot)
	return turned * tf


# --- the drawn blade (trial "exact cuts") ----------------------------------------------------------------------

## Notes where the player sees the blade this tick (camera space, so that walking and the camera kick are not motion).
func _note_drawn_blade() -> void:
	if rig == null or rig.sweep == null or weapon == null or ExactCuts.tuning().class_for(weapon.id, weapon.tags) == null:
		_seen.clear()
		_swept.clear()
		return
	var seen: PackedVector3Array = _seen_blade(rig.weapon_frame())
	var inverse: Transform3D = player.camera.global_transform.affine_inverse()
	_seen.append(PackedVector3Array([inverse * seen[0], inverse * seen[1]]))
	if _seen.size() > 3:
		_seen.pop_front()
	if phase != Phase.ACTIVE:
		_swept.clear()
		return
	_swept.append(_seen[_seen.size() - 1])


## Where a weapon held in `frame` is seen: [base, tip] of what cuts, world space.
func _seen_blade(frame: Transform3D, note: bool = true) -> PackedVector3Array:
	var half: float = rig.sweep.box.size.y * 0.5 - feel.sweep_grow
	var seen: PackedVector3Array = BladePlane.blade(player.camera, rig.viewmodel_params, frame,
			rig.sweep.centre.y - half, rig.sweep.centre.y + half, note)
	if ExactCuts.tuning().chop_weapon_ids.has(weapon.id):
		# an axe cuts with its edge, not along its haft
		var edge: PackedVector3Array = BladePlane.edge(rig.model, frame, ExactCuts.tuning().chop_edge_m)
		if not edge.is_empty():
			for i: int in range(2):
				seen[i] = BladePlane.apparent(player.camera.global_transform, player.camera.fov, rig.viewmodel_params, frame * edge[i])
	return seen


## Where the drawn blade would have been two ticks ago had it been moving as its swing now moves it: the swing's own path read
## two ticks ahead, and that step taken backwards from where the weapon is.
func _blade_behind() -> PackedVector3Array:
	var ahead_s: float = minf(t_move + 2.0 / float(Engine.physics_ticks_per_second), move.windup_s + move.active_s)
	var step_back: Transform3D = _swing_frame(t_move / pose.duration()) * _swing_frame(ahead_s / pose.duration()).affine_inverse()
	var local: Transform3D = rig.global_transform.affine_inverse() * rig.weapon_frame()
	return _seen_blade(rig.global_transform * step_back * local, false)


## The drawn weapon's place at `u` of the move in progress, as _apply_pose sets it once the blends are over (rig space).
func _swing_frame(u: float) -> Transform3D:
	var track: SwingTrack = SwingTrack.find(move.id, SwingTrack.DIRECTIONS[_direction_index()])
	var turned: bool = false
	if track == null and dir != Dir.FORWARD:
		track = SwingTrack.find(move.id, "forward")
		turned = track != null
	if track == null:
		return _level_attack(_directed(pose.sample(u)))
	var key: SwingTrack.Sample = track.sample(u)
	return _level_attack(_directed(key.frame) if turned else key.frame)


func _exact_blow(c: WeaponSweep.Contact) -> BladePlane.Blow:
	if _seen.is_empty():
		return null
	var xf: Transform3D = player.camera.global_transform
	var now: PackedVector3Array = _seen[_seen.size() - 1]
	var before: PackedVector3Array = _seen[maxi(_seen.size() - 3, 0)]
	var was: PackedVector3Array = PackedVector3Array([xf * before[0], xf * before[1]])
	# the first ticks of a strike let go from a held pose: the notes behind them are of a blade at rest (and its tremble)
	if _from_rest and _swept.size() < 3:
		was = _blade_behind()
	var blow: BladePlane.Blow = BladePlane.make(was, PackedVector3Array([xf * now[0], xf * now[1]]), xf.origin, xf.basis.y)
	blow.drawn.clear()
	for line: PackedVector3Array in _swept:
		blow.drawn.append(PackedVector3Array([xf * line[0], xf * line[1]]))
	if blow.drawn.is_empty():
		blow.drawn.append(PackedVector3Array([xf * now[0], xf * now[1]]))
	blow.contact = c.point
	if c.aimed:
		blow.aimed = c.point                          # the wound goes there, not where the drawn blade is now
	blow.wound = ExactCuts.tuning().class_for(weapon.id, weapon.tags)
	var chops: bool = ExactCuts.tuning().chop_weapon_ids.has(weapon.id)
	blow.may_sever = chops or weapon.id == ExactCuts.tuning().weapon_id
	blow.may_part = not chops or ExactCuts.tuning().chop_parts_torso
	blow.thrust = move != null and move.motion_tags.has(MotionRules.TAG_THRUST)
	if blow.wound.tines:
		var frame: Transform3D = rig.weapon_frame()
		var tip: Vector3 = frame * Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5 - feel.sweep_grow, 0.0)
		var seen_tip: Vector3 = BladePlane.apparent(xf, player.camera.fov, rig.viewmodel_params, tip)
		for tine: Vector3 in BladePlane.tines(rig.model, frame):
			var side: Vector3 = BladePlane.apparent(xf, player.camera.fov, rig.viewmodel_params, tip + frame.basis * tine) - seen_tip
			blow.tines.append(side.normalized() * tine.length() if side.length() > 0.0001 else Vector3.ZERO)
	# the point of the contact capsule's axis nearest the contact
	var shape: CollisionShape3D = null
	if c.zone != null:
		for child: Node in c.zone.get_children():
			if child is CollisionShape3D:
				shape = child as CollisionShape3D
	if shape != null:
		var half: Vector3 = Vector3.ZERO
		var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
		if capsule != null:
			half = shape.global_transform.basis.y * maxf(capsule.height * 0.5 - capsule.radius, 0.0)
		blow.contact = Geometry3D.get_closest_point_to_segment(c.point, shape.global_position - half, shape.global_position + half)
	return blow


# --- sweeping and hits -----------------------------------------------------------------------------------------

func _sweep() -> void:
	var now: Transform3D = rig.hit_frame()
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	var contacts: Array[WeaponSweep.Contact] = rig.sweep.cast(space, _prev_frame, now, exclude, Layers.HURTBOX, _first_active_tick)
	var struck_bodies: Array[Object] = []
	var solid: WeaponSweep.SolidContact = rig.sweep.cast_solid(space, _prev_frame, now, exclude, Layers.WORLD | Layers.DOOR, _first_active_tick, struck_bodies)
	_first_active_tick = false
	var tip_dir: Vector3 = (now.origin - _prev_frame.origin)
	var tip_dir_n: Vector3 = tip_dir.normalized() if tip_dir.length() > 0.0001 else -player.global_transform.basis.z
	var tip_now: Vector3 = now * Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5, 0.0)
	var tip_prev: Vector3 = _prev_frame * Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5, 0.0)
	if (tip_now - tip_prev).length() > 0.0001:
		tip_dir_n = (tip_now - tip_prev).normalized()
	for c: WeaponSweep.Contact in contacts:
		if move == null:                                  # an earlier contact's blow ended the move (a kill, a disarm)
			break
		if solid != null and c.t > solid.t + 0.0001:      # the wall is in the way: nothing behind it is reached
			continue
		if late_head.waiting():
			var met: Node = c.zone.receiver() if c.zone != null else null
			if met == late_head.recv:
				if c.zone.part == Enums.BodyPart.HEAD:
					late_head.land(c)               # the weapon has got to the head
				continue
			if met != null and met != player:
				late_head.land()                    # another body: the waiting blow comes first
				if move == null:
					break
		var counted: WeaponSweep.Contact = _aimed_contact(c, contacts, solid, tip_dir_n)
		if counted != null:
			_hit(counted, tip_dir_n)
	for body: Object in struck_bodies:                      # a prop or post that takes blows but has no hurtbox: struck through its body
		if move == null:
			break
		var owner_node: Node = body as Node
		while owner_node != null and not owner_node.has_method(&"apply_hit"):
			owner_node = owner_node.get_parent()
		if owner_node == null or not owner_node.find_children("*", "HitZone", true, false).is_empty():
			continue                                        # a body with hurtboxes is struck through them, not through its collider
		var bc: WeaponSweep.Contact = WeaponSweep.Contact.new()
		bc.collider = body
		bc.point = solid.point if solid != null else now.origin
		bc.t = 1.0
		bc.frame = now
		late_head.land()
		if move != null:
			_hit(bc, tip_dir_n)
	if solid != null and move != null:
		late_head.land()
	if solid != null and move != null:
		_hit_solid(solid, tip_dir_n)
	_prev_frame = now


## A blow aimed at one of the flock (a receiver with `is_low_target`) lands on it when it is within the weapon's reach, though the blade,
## swung at a standing man's height, passes over its back: in the view it crosses what is looked at. What is aimed at is taken as the blow
## starts, before the lunge (which then does not carry the player over the beast); the blow lands this far into it, and only when the
## swing has met nobody else. Nobody else's blows are touched.
const LOW_AT: float = 0.5
const LOW_REACH_SPARE_M: float = 0.1

func _aim_low() -> void:
	_low = null
	var eye: Vector3 = player.camera.global_position
	var sight: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye - player.head.global_basis.z * head_reach.tuning.sight_m,
			Layers.HURTBOX | Layers.WORLD | Layers.DOOR, [player.get_rid()])
	sight.collide_with_areas = true
	var met: Object = player.get_world_3d().direct_space_state.intersect_ray(sight).get("collider", null)
	var zone: HitZone = met as HitZone
	if zone == null:
		return
	var recv: Node = zone.receiver()
	if recv == null or not recv.has_method(&"is_low_target"):
		return
	var heads: Array[HitZone] = _heads_looked_at(recv)
	if not heads.is_empty():
		zone = heads[0]
	var at: Vector3 = AimedPart.surface_point(zone, eye)
	if Vector2(at.x - eye.x, at.z - eye.z).length() <= weapon.reach + LOW_REACH_SPARE_M:
		_low = zone


func _strike_low() -> void:
	if _low == null or t_move < move.windup_s + move.active_s * LOW_AT:
		return
	var zone: HitZone = _low
	if not is_instance_valid(zone) or zone.collision_layer == 0 or _single_hits > 0:
		_low = null
		return
	var c: WeaponSweep.Contact = WeaponSweep.Contact.new()
	c.collider = zone
	c.zone = zone
	c.point = AimedPart.surface_point(zone, player.camera.global_position)
	c.t = 1.0
	c.frame = rig.hit_frame()
	c.aimed = true
	_hit(c, -player.head.global_basis.z)          # `_low` stays until the next blow: the lunge is held


## The contact a blow on a body is counted on. The hit zones overlap (the head sits in the top of the torso's capsule) and the blade meets
## them in no order that says what was aimed at. So when the first contact on a body is not its head, the view is on that head, and the blade
## touches the head in this swing (this tick, or further along the move's hit path, which is known), the blow lands on the head: when the path
## gets there (null: LateHead holds it), or at once when the drawn weapon would be seen to run deep into the body on the way. Otherwise `c`.
func _aimed_contact(c: WeaponSweep.Contact, contacts: Array[WeaponSweep.Contact], solid: WeaponSweep.SolidContact,
		along: Vector3) -> WeaponSweep.Contact:
	if not feel.head_aim_on or move == null or c.zone == null or c.zone.part == Enums.BodyPart.HEAD:
		return c
	var recv: Node = c.zone.receiver()
	if recv == null or recv == player or _hit_targets.has(recv.get_instance_id()):
		return c
	var heads: Array[HitZone] = _heads_looked_at(recv)
	if heads.is_empty():
		return c
	var head: WeaponSweep.Contact = null
	for other: WeaponSweep.Contact in contacts:
		if heads.has(other.zone) and (solid == null or other.t <= solid.t + 0.0001):
			head = other
			break
	if head == null:
		head = _head_ahead(heads)
		if head != null and late_head.hold(head, recv, along):
			return null
	if head == null:
		return c
	head.point = AimedPart.surface_point(head.zone, head.frame * rig.sweep.centre)
	head.aimed = true
	return head


## The head zones of `recv` when the view (without the camera's kick and sway: what the player points at) is on its head, else none.
func _heads_looked_at(recv: Node) -> Array[HitZone]:
	var zones: Array[HitZone] = []
	var heads: Array[HitZone] = []
	for n: Node in recv.find_children("*", "Area3D", true, false):
		var zone: HitZone = n as HitZone
		if zone != null and zone.receiver() == recv:
			zones.append(zone)
			if zone.part == Enums.BodyPart.HEAD:
				heads.append(zone)
	if heads.is_empty() or not AimedPart.is_head(zones, player.camera.global_position, -player.head.global_basis.z):
		heads.clear()
	return heads


## The first contact with one of `heads` in what is left of this swing: the hit path swept ahead tick by tick, as the body and the view
## stand now (the lunge stops at the body struck), up to the first wall in the way. Null when the blade does not get there.
func _head_ahead(heads: Array[HitZone]) -> WeaponSweep.Contact:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
	var from: Transform3D = rig.hit_frame()
	var at: float = t_move + tick
	while at < move.windup_s + move.active_s:
		var to: Transform3D = rig.hit_frame_for(_hit_pose_at(at))
		var targets: Array[Object] = []
		var wall: WeaponSweep.SolidContact = rig.sweep.cast_solid(space, from, to, exclude, Layers.WORLD | Layers.DOOR, false, targets)
		for k: WeaponSweep.Contact in rig.sweep.cast(space, from, to, exclude, Layers.HURTBOX):
			if heads.has(k.zone) and (wall == null or k.t <= wall.t + 0.0001):
				late_head.reached_at = at
				return k
		if wall != null:
			return null
		from = to
		at += tick
	return null


## How hard a blow that took `damage` off lands, for the hit-stop, camera kick, recoil, layered thud and stagger time.
func blow_weight(damage: float) -> float:
	return clampf(damage / maxf(feel.weight_ref_damage, 0.001), feel.weight_min, feel.weight_max) * profile.feel_mult


## What a solid thing is made of, for the cue and the sparks: its `surface` meta, else its name, else wood for a door and stone.
static func surface_of(collider: Object) -> StringName:
	var n: Node = collider as Node
	if n == null:
		return &"stone"
	if n.has_meta(&"surface"):
		var meta: StringName = n.get_meta(&"surface")
		return meta
	var cur: Node = n
	while cur != null:
		var low: String = String(cur.name).to_lower()
		for word: String in ["iron", "metal", "gate", "grate", "bell"]:
			if low.contains(word):
				return &"metal"
		for word: String in ["wood", "crate", "barrel", "fence", "plank", "door", "shutter", "table", "cart", "chest", "beam"]:
			if low.contains(word):
				return &"wood"
		cur = cur.get_parent()
	var co: CollisionObject3D = n as CollisionObject3D
	if co != null and (co.collision_layer & (Layers.DOOR | Layers.DEBRIS)) != 0:
		return &"wood"
	return &"stone"


## The blade met something solid (a wall, a door, a crate): the swing stops there with a bounce, a thud and sparks or chips, the arms
## are thrown off for a moment, and whatever can take a push or a blow is given one (a physics body an impulse, a node with a
## `on_struck(point, direction, weight)` hook that, a node with `apply_hit` a real blow through _hit).
## How far the swept box of the blade, at the frame it met the surface, goes behind that surface (along its normal): the corner that is deepest.
func _box_depth_behind(sc: WeaponSweep.SolidContact, frame: Transform3D) -> float:
	var box_tf: Transform3D = frame * Transform3D(Basis.IDENTITY, rig.sweep.centre)
	var half: Vector3 = rig.sweep.box.size * 0.5
	var deepest: float = 0.0
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner: Vector3 = box_tf * Vector3(half.x * sx, half.y * sy, half.z * sz)
				deepest = maxf(deepest, -(corner - sc.point).dot(sc.normal))
	return deepest


func _hit_solid(sc: WeaponSweep.SolidContact, direction: Vector3) -> void:
	var surface: StringName = surface_of(sc.collider)
	var struck_with: MoveDef = move
	var weight: float = blow_weight(HitBuilder.base_damage(weapon, struck_with) * struck_with.damage_scale)
	solid_hits += 1
	last_solid_surface = surface
	_push_cue(CombatCues.hit(surface, weapon.tags), sc.point)
	var parent: Node = player.get_parent()
	if parent != null:
		SolidImpact.spawn(parent, sc.point, sc.normal, surface, weight)
	var body: RigidBody3D = sc.collider as RigidBody3D
	if body != null:
		body.apply_impulse(direction * feel.prop_impulse * weight, sc.point - body.global_position)
	var node: Node = sc.collider as Node
	if node != null and node.has_method(&"on_struck"):
		node.call(&"on_struck", sc.point, direction, weight)
	# the swing stops: back into the recovery, half way along it, eased from where the blade struck
	var hard: bool = surface != &"wood"
	arms_stagger_left = maxf(arms_stagger_left, feel.wall_stagger_hard_s if hard else feel.wall_stagger_soft_s)
	hit_stop_left = maxf(hit_stop_left, minf(struck_with.hit_stop_s * weight, feel.hit_stop_max_s))
	kick.impulse(struck_with.camera_kick * -0.8, feel.wall_kick_frac * weight)
	rig.recoil(feel.wall_recoil * weight)
	var contact_pose: Transform3D = rig.final_pose
	contact_pose.origin -= direction * feel.wall_back_m
	# P3-V: a carried melee weapon is not brought out of the wall: it is drawn in front of the world, and backing it out put it in the eye
	var backs_out: bool = not rig.turns_from_walls()
	if not backs_out:
		contact_pose.origin.z = minf(contact_pose.origin.z, rig.final_pose.origin.z)       # ...nor does its bounce carry it toward the eye
	# P3-V: out is toward the eye: the hit path's box can be past a near face, and its normal would then push the drawn weapon further in
	if sc.normal.dot(player.camera.global_position - sc.point) < 0.0:
		sc.normal = -sc.normal
	var depth: float = minf(_box_depth_behind(sc, rig.weapon_frame()), feel.wall_depth_max_m) if backs_out else 0.0
	contact_pose.origin += rig.global_transform.basis.inverse() * sc.normal * depth                                                      # what of the blade is in the wall is brought out of it
	rig.push_out(sc.normal * depth)                                                               # ...and this very tick: the weapon is not drawn inside it
	rig.pull_on_hit(feel.wall_pull_on_hit)                                  # the recovery starts already drawn in: no tick of it inside the wall
	_begin_blend(contact_pose)
	_bump_len = feel.wall_bounce_s
	phase = Phase.RECOVER
	_recover_t = struck_with.recover_s * feel.wall_back_frac
	t_move = struck_with.windup_s + struck_with.active_s + struck_with.recover_s * feel.wall_back_frac
	Audio.combat_ping()
	Bus.noise_made.emit(sc.point, feel.hit_noise_radius * 0.6, &"player")
	solid_struck.emit(sc.collider, sc.point, surface)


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
		surface = surface_of(c.collider)
	if recv == null or recv == player:
		return
	var key: int = recv.get_instance_id()
	if _hit_targets.has(key):
		return
	var warded: bool = recv.has_method(&"is_warded") and recv.call(&"is_warded") == true     # P3-J: a warded body takes no part in the swing's count
	if warded:
		pass
	elif recv.has_method(&"is_fodder") and recv.call(&"is_fodder") == true:
		if _fodder_hits >= _fodder_cap():
			return
		_fodder_hits += 1
	elif not (recv is TrainingPost):                     # a training post takes its blow but never uses up the swing's one body (a dummy stands behind a post)
		if _single_hits >= 1:
			return                                       # humans and elites: one body to a swing
		_single_hits += 1
	_hit_targets[key] = true
	# Ire doubles damage once: CombatRules applies ire_damage_multiplier to a blow marked is_ire, so the Soul modifier is
	# taken without its Ire share here (other marks, e.g. Black Veins +10%, stay).
	var in_ire: bool = Soul.is_in_ire()
	var melee_mult: float = Soul.modifier(&"melee_damage")
	if in_ire:
		melee_mult /= maxf(Soul.soul_tuning.ire_melee_mult, 0.001)
	var info: HitInfo = HitBuilder.build(weapon, move, melee_mult)
	if move.kind == Enums.MoveKind.HEAVY:
		info = HitBuilder.charged(info, HitBuilder.build(weapon, move_of(weapon, 0), melee_mult), charge)
	info.part = part
	HitBuilder.apply_profile(info, profile)
	HitBuilder.mark_avarice(info)
	HitBuilder.mark_coating(info, weapon.id)
	var corpse: bool = recv.has_method(&"is_dead") and recv.call(&"is_dead") == true
	info.is_ire = in_ire
	if _riposte_blow:
		info.kind = Enums.MoveKind.RIPOSTE
	info.part = part
	info.point = c.point
	info.direction = direction
	if recv.has_method(&"is_behind"):
		var behind: bool = recv.call(&"is_behind", player.global_position)
		info.from_behind = behind
	var state: DefenderState = recv.call(&"defender_state")
	var result: HitResult = CombatRules.resolve(info, state, rules)
	var struck_with: MoveDef = move                  # a parry staggers the player at once, which ends the move
	var heavy: bool = _full_heavy()
	var weight: float = blow_weight(result.damage_dealt)
	if result.outcome == Enums.HitOutcome.HIT and result.stagger_s > 0.0:
		result.stagger_s *= clampf(weight * profile.stagger_time_mult, 0.8, feel.stagger_time_max_mult)   # before the blow lands: the target takes it
	if ExactCuts.enabled and result.outcome == Enums.HitOutcome.HIT and recv is CombatActor \
			and ExactCuts.tuning().class_for(weapon.id, weapon.tags) != null:
		(recv as CombatActor).exact_blow = _exact_blow(c)
	recv.call(&"apply_hit", info, result)
	if recv is CombatActor:
		(recv as CombatActor).exact_blow = null          # trial "exact cuts": good for this one blow only
	if warded:
		Audio.combat_ping()                          # P3-J: it did nothing: no hit-stop, no knock-back, no flinch, no hit count
		return
	if result.outcome == Enums.HitOutcome.HIT and not corpse and info.tags & (Enums.TAG_SILVER | Enums.TAG_HEMLOCK) != 0:
		Craft.spend_coating(weapon.id)                # a blow that lands takes one of the coating; a silver weapon has none to take
	hits_this_move += 1
	last_hit_at_s = _press_age
	match result.outcome:
		Enums.HitOutcome.PARRIED:
			# The receiver rang the parry (one owner of the cue); the blow bounces off and the arm is thrown back.
			_log_cue(CombatCues.PARRY)
			kick.impulse(struck_with.camera_kick * -1.0, feel.kick_hit_frac)
			rig.recoil(feel.parried_recoil)
		Enums.HitOutcome.BLOCKED:
			_log_cue(CombatCues.BLOCK)
			hit_stop_left = maxf(hit_stop_left, struck_with.hit_stop_s * feel.blocked_hit_stop_frac)
			kick.impulse(struck_with.camera_kick, feel.kick_hit_frac * feel.blocked_kick_frac)
			rig.recoil(feel.blocked_recoil)
		Enums.HitOutcome.EVADED:
			pass
		_:
			# The weight of the blow (what it really took off) sets the freeze, the camera kick, the recoil, the layered thud and how long
			# a staggered target stays down: a knife prick is a tick, a club on the head is felt in the wrists.
			var stop: float = minf(struck_with.hit_stop_s * weight * profile.hit_stop_mult, feel.hit_stop_max_s)
			if heavy:
				stop *= feel.hit_stop_heavy_mult
			hit_stop_left = maxf(hit_stop_left, minf(stop, feel.hit_stop_max_s))
			kick.impulse(struck_with.camera_kick, feel.kick_hit_frac * weight * profile.shake_mult)
			rig.recoil((1.6 if heavy else 1.0) * weight)
			_drag_left = profile.drag_s
			var cue_surface: StringName = surface
			if surface == &"flesh" and (part == Enums.BodyPart.HEAD and (heavy or (weapon.tags & Enums.TAG_BLUNT) != 0)):
				cue_surface = &"bone"
			var fleshy: bool = surface == &"flesh" or surface == &"bone"
			var bone_rang: bool = fleshy and cue_surface == &"bone"          # hit_bone goes out below, by one road or the other
			if fleshy and profile.hit_cue != &"":
				_push_cue(profile.hit_cue, c.point)              # the weapon's own voice on a body
				if cue_surface == &"bone":
					_push_cue(&"hit_bone", c.point)
			else:
				_push_cue(CombatCues.hit(cue_surface, weapon.tags), c.point)
			if weight >= feel.heavy_layer_weight and fleshy:
				bone_rang = bone_rang or (weapon.tags & Enums.TAG_BLUNT) != 0
				_push_cue(&"hit_bone" if (weapon.tags & Enums.TAG_BLUNT) != 0 else &"hit_flesh_blunt", c.point)
			# the skull that ends a Revived is heard: a head hidden at the joint rings by itself (Dismemberment), one cut exactly
			# comes off some ticks later, so the blow rings it and the cut keeps quiet about bone: one crack, with the blow
			var cutting: ExactBody = recv.get_node_or_null(ExactBody.NAME) as ExactBody if ExactCuts.enabled else null
			var head_taken: bool = cutting != null and cutting.taking_head()
			if not bone_rang and recv is CombatActor and (recv as CombatActor).ended_by_head_blow \
					and (head_taken or not (recv as CombatActor).is_beheaded()):
				_push_cue(&"hit_bone", c.point)
				bone_rang = true
			if bone_rang and head_taken:
				cutting.bone_heard()
			if not result.killed:
				_react(recv, direction, heavy, result)
	Audio.combat_ping()
	_bleed(c, direction, result, recv, surface)
	Bus.noise_made.emit(c.point, feel.hit_noise_radius, &"player")
	player.hit_landed.emit(info, result, c.point)
	hit_landed.emit(info, result, c.point)


## What the body does when a blow does not kill it: the weapon's own flinch, the knock-back (or the pull of a hook), the fall.
func _react(recv: Node, direction: Vector3, heavy: bool, result: HitResult) -> void:
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	var flinch: float = profile.flinch_heavy_s if heavy else profile.flinch_light_s
	if flinch > 0.0 and result.stagger_s < flinch and recv.has_method(&"apply_stagger"):
		recv.call(&"apply_stagger", flinch, result.part == Enums.BodyPart.HEAD)
	var push: float = profile.knockback_heavy_m if heavy else profile.knockback_light_m
	if push != 0.0 and recv.has_method(&"apply_knockback") and flat.length() > 0.001:
		recv.call(&"apply_knockback", flat.normalized(), push)
	if heavy and profile.knockdown_heavy and recv.has_method(&"knock_down") and flat.length() > 0.001:
		recv.call(&"knock_down", flat.normalized())
	if profile.bleeds and recv.has_method(&"apply_bleed") and result.damage_dealt > 0.0:
		recv.call(&"apply_bleed", rules.bleed_damage_per_s, rules.bleed_duration_s)


## Fodder this swing may still strike in all: the weapon's number from ambush_tuning.tres, one more for a heavy.
func _fodder_cap() -> int:
	if _ambush == null or weapon == null or move == null:
		return 1
	var heavy: bool = _full_heavy()
	var own: int = profile.cleave_heavy if heavy else profile.cleave_light
	return own if own >= 0 else _ambush.cleave_for(weapon.id, heavy)


## Blood on a flesh blow: spray from the wound, a stain on the held weapon (rain and the basin wash it off).
func _bleed(c: WeaponSweep.Contact, direction: Vector3, result: HitResult, recv: Node, surface: StringName) -> void:
	if (surface != &"flesh" and surface != &"bone") or result.outcome != Enums.HitOutcome.HIT:
		return
	var child: bool = recv.has_method(&"is_child") and recv.call(&"is_child") == true
	var severity: float = clampf(result.damage_dealt / feel.blood_damage_full * profile.blood_mult, feel.blood_severity_min, 1.0)
	var kind: BloodFx.Kind = PlayerBlood.kind_of(weapon.tags)
	# an actor that took this blow has thrown its own, from its drawn skin (CombatActor._blood); a corpse takes none, a post is no actor
	if not (recv is CombatActor and (recv as CombatActor).last_result == result):
		BloodFx.spawn_hit(c.point, direction, severity, kind, child)
	player.blood_on.struck(recv, kind, result.killed)
	if rig != null and rig.model != null and not child:
		BloodFx.stain(rig.model, severity * feel.blood_stain_mult)


# --- guard, parry, shove ----------------------------------------------------------------------------------------

## Parry window of the weapon in hand: the rule's 180 ms plus the weapon's own bonus (arming sword +40 ms).
func parry_window() -> float:
	var bonus: float = weapon.parry_bonus_s if weapon != null else 0.0
	if player.off_hand != null and player.off_hand.shield_def() != null:
		bonus = maxf(bonus, player.off_hand.shield_def().parry_bonus_s)
	return rules.parry_window_s + bonus


func _weapon_guards() -> bool:
	return guarding and (player.off_hand == null or not player.off_hand.holds_shield())


## The blocking pose: the weapon held up across the body; two-handers cross the haft.
func guard_pose(w: WeaponDef) -> Transform3D:
	var two: bool = w.hands >= 2
	var roll: float = feel.guard_roll_two_hand_deg if two else feel.guard_roll_deg
	var basis: Basis = Basis(Vector3.BACK, deg_to_rad(roll)) * Basis(Vector3.RIGHT, deg_to_rad(feel.guard_pitch_deg))
	var at: Vector3 = feel.guard_pos_two_hand if two else feel.guard_pos
	return Transform3D(basis, at)


func set_guard(on: bool) -> void:
	if on == guarding:
		return
	guarding = on
	if rig != null and rig.has_weapon() and phase == Phase.NONE:
		_begin_blend(rig.final_pose)
		_blend_len = (maxf(feel.guard_raise_s, feel.guard_from_swing_s) if rig != null and (rig.drawn_keys or (_left_drawn and _since_end <= 0.0)) else feel.guard_raise_s) if on else feel.return_idle_s


## A blow was turned aside by the guard or the parry: flash, ring, camera shake, weapon recoil.
func on_blocked(point: Vector3, parried: bool, cue: StringName = CombatCues.BLOCK) -> void:
	kick.impulse(feel.parry_kick if parried else feel.block_kick, 1.0)
	if rig != null:
		rig.recoil(1.3 if parried else 0.8)
	if parried:
		_log_cue(CombatCues.PARRY)             # the ring is played by CombatAudio on Bus.parry_landed
	else:
		_push_cue(cue, point)
	Audio.combat_ping()
	if parried:
		ParrySpark.spawn(player.camera, point, feel)
		riposte_left = rules.parry_stagger_s
		Bus.parry_landed.emit(point)
	Bus.noise_made.emit(point, feel.hit_noise_radius, &"player")


func is_shoving() -> bool:
	return shove_phase != Phase.NONE


## 0 to 1 of the thrust of the off-hand, for the rig.
func shove_amount() -> float:
	if shove_phase == Phase.NONE:
		return 0.0
	var wind: float = feel.shove_windup_s
	var act: float = feel.shove_active_s
	if shove_t < wind:
		return -0.35 * (shove_t / maxf(wind, 0.001))        # the arm draws back
	if shove_t < wind + act:
		return lerpf(-0.35, 1.0, (shove_t - wind) / maxf(act, 0.001))
	return maxf(1.0 - (shove_t - wind - act) / maxf(feel.shove_recover_s, 0.001), 0.0)


func begin_shove() -> void:
	shove_phase = Phase.WINDUP
	shove_t = 0.0
	_shove_probed = false
	player.spend_stamina(player.tuning.shove_cost)
	_push_cue(CombatCues.SHOVE)


## One tick of a shove. True while it runs.
func step_shove(delta: float) -> bool:
	if shove_phase == Phase.NONE:
		return false
	shove_t += delta
	if not _shove_probed and shove_t >= feel.shove_windup_s:
		_shove_probed = true
		shove_phase = Phase.ACTIVE
		_shove_hit()
	if shove_t >= feel.shove_windup_s + feel.shove_active_s:
		shove_phase = Phase.RECOVER
	if shove_t >= feel.shove_windup_s + feel.shove_active_s + feel.shove_recover_s:
		shove_phase = Phase.NONE
		return false
	return true


func cancel_shove() -> void:
	shove_phase = Phase.NONE
	shove_t = 0.0


func _shove_hit() -> void:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var fwd: Vector3 = -player.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = feel.shove_radius_m
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, player.camera.global_position + fwd * feel.shove_reach_m + Vector3.DOWN * 0.25)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var seen: Dictionary[int, bool] = {}
	for collider: Object in HitOrder.nearest_first(space.intersect_shape(q, HitOrder.QUERY_MAX), q.transform.origin, q.transform.origin):
		var zone: HitZone = collider as HitZone
		if zone == null:
			continue
		var recv: Node = zone.receiver()
		if recv == null or recv == player or seen.has(recv.get_instance_id()):
			continue
		seen[recv.get_instance_id()] = true
		_shove_one(recv, zone, fwd)
	_shove_line(fwd, seen)


## A shove sweeps a line in front of the player and puts fodder (8.8) on the ground all along it.
func _shove_line(fwd: Vector3, seen: Dictionary[int, bool]) -> void:
	if _ambush == null:
		return
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(_ambush.shove_line_half_width_m * 2.0, 1.9, _ambush.shove_line_m)
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	var mid: Vector3 = player.camera.global_position + fwd * (_ambush.shove_line_m * 0.5) + Vector3.DOWN * 0.7
	q.transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), mid)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var ahead: Vector3 = fwd * _ambush.shove_line_m * 0.5
	for collider: Object in HitOrder.nearest_first(space.intersect_shape(q, HitOrder.QUERY_MAX), mid - ahead, mid + ahead):
		var zone: HitZone = collider as HitZone
		if zone == null:
			continue
		var recv: Node = zone.receiver()
		if recv == null or recv == player or seen.has(recv.get_instance_id()):
			continue
		if not (recv.has_method(&"is_fodder") and recv.call(&"is_fodder") == true):
			continue
		seen[recv.get_instance_id()] = true
		_shove_one(recv, zone, fwd)


func _shove_one(recv: Node, zone: HitZone, fwd: Vector3) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.SHOVE
	info.damage = 0.0
	info.stagger = CombatRules.stagger_for(Enums.MoveKind.SHOVE, 0, rules)
	if recv.has_method(&"is_fodder") and recv.call(&"is_fodder") == true:
		info.severity = 0                                # a shove lays fodder down; it does not cut it (severity x 18 would)
	info.part = zone.part
	info.point = zone.global_position
	info.direction = fwd
	var state: DefenderState = recv.call(&"defender_state")
	var result: HitResult = CombatRules.resolve(info, state, rules)
	var node3: Node3D = recv as Node3D
	if result.outcome == Enums.HitOutcome.HIT and node3 != null:
		var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
		var from: Vector3 = node3.global_position + Vector3.UP * 0.9
		var wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + fwd * feel.shove_wall_m, Layers.WORLD | Layers.DOOR)
		var ahead: Vector3 = node3.global_position + fwd * feel.shove_edge_m
		var drop: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.3, ahead + Vector3.DOWN * feel.shove_edge_drop_m, Layers.WORLD)
		if not space.intersect_ray(wall).is_empty():
			result.stagger_s = maxf(result.stagger_s, rules.head_stun_s)          # into a wall: stunned
			result.reaction = Enums.Reaction.STAGGER
		elif space.intersect_ray(drop).is_empty():
			result.reaction = Enums.Reaction.KNOCKDOWN                           # at an edge or a stair: down
	recv.call(&"apply_hit", info, result)
	if recv.has_method(&"apply_knockback"):
		recv.call(&"apply_knockback", fwd, feel.shove_push_m)
	shoves_landed += 1
	kick.impulse(Vector3(0.5, 0.0, -0.8), 1.0)
	_push_cue(CombatCues.SHOVE, zone.global_position)
	Audio.combat_ping()
	Bus.noise_made.emit(zone.global_position, feel.hit_noise_radius, &"player")
	player.hit_landed.emit(info, result, zone.global_position)
	hit_landed.emit(info, result, zone.global_position)


## Records a cue somebody else plays (the receiver of a blow, the Bus listener of a parry): tests and the HUD read the log.
func _log_cue(cue: StringName) -> void:
	cue_log.append(cue)
	if cue_log.size() > 32:
		cue_log.remove_at(0)


func _push_cue(cue: StringName, at: Vector3 = Vector3.ZERO) -> void:
	_log_cue(cue)
	Audio.play_cue(cue, at if at != Vector3.ZERO else player.global_position)
