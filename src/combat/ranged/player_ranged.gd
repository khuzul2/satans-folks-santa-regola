class_name PlayerRanged
extends RefCounted
## The player's bow, crossbow and throwing knives (game-design.md 8.2, 8.5; architecture.md 6.1, 6.2). Player owns one;
## PlayerCombat asks it for the grip pose while a ranged weapon is drawn; StateAim (the AIM state) runs it.
##
## Bow        hold ATTACK to draw (free for 1 s, then 6 stamina per second; at 0 the string relaxes), let go to loose. The
##            shot's speed and damage grow with the draw, the sway with the time held at full draw. Needs both hands.
## Crossbow   one ATTACK press starts the crank (crank_s, noisy); meanwhile the player can only move: no attack, block, aim or
##            weapon switch. A hit, a sprint or a dodge loses the progress. When done the bolt is laid; ATTACK then looses it.
## Knives     ATTACK throws one, quickly, silently. One hand.
## Close range  with an enemy within stab_reach_m, ATTACK stabs with what is in the hand (arrow, bolt, throwing knife) for much
##            less than the shot, through the melee hit path (HitInfo, hit zones, blood).
## BLOCK held = steady aim (narrower view, a third of the sway). All numbers: content/rules/ranged.tres and the WeaponDef.

signal shot(spec_id: StringName, speed: float, damage: float)
signal crank_done
signal crank_interrupted(progress: float, reason: StringName)
signal loaded_changed(is_loaded: bool)
signal stabbed(damage: float, hit: bool)

enum Kind { NONE, BOW, CROSSBOW, KNIFE }
enum Phase { READY, NOCK, DRAW, RECOVER, CRANK, WINDUP, STAB }

const SPEC_ARROW: StringName = &"proj_arrow"
const SPEC_BOLT: StringName = &"proj_bolt"
const SPEC_KNIFE: StringName = &"proj_throwing_knife"
const CUE_BOW_DRAW: StringName = &"bow_draw"
const CUE_BOW_RELEASE: StringName = &"bow_release"
const CUE_CROSSBOW_RELEASE: StringName = &"crossbow_release"
const CUE_KNIFE_THROW: StringName = &"throwing_knife_throw"
const WALL_CLEAR_M: float = 0.02           # how far this side of a wall a shot starts that would have started beyond it
const STRING_COLOR: Color = Color(0.27, 0.27, 0.27)      # a neutral grey: seen by day, not glowing at night
const STRING_RADIUS_M: float = 0.002
const NOCK_RISE_M: float = 0.03
const ARROW_REST: Vector3 = Vector3(0.0255, 0.027, -0.002)       # the arrow lies on the first knuckle, against the side of the bow's grip
## An arrow leaves from the line through the middle of the bow, wherever the drawn one lies: how a bow shoots does not hang on its picture.
const SHOT_REST: Vector3 = Vector3(0.0, 0.025, 0.0)

var player: Player
var t: RangedTuning
var weapon: WeaponDef
var kind: Kind = Kind.NONE
var phase: Phase = Phase.READY
var phase_t: float = 0.0
var draw: float = 0.0                    # bow: 0..1
var hold_s: float = 0.0                  # bow: seconds at full draw
var nocked: bool = false                 # an arrow lies on the string
var loaded: bool = false                 # crossbow: cord latched and bolt laid
var aiming: bool = false                 # the AIM state is running
var _visual_dt: float = 0.0
var aim_t: float = 0.0                   # 0 carried .. 1 raised
var steady_t: float = 0.0
var shots_fired: int = 0
var interrupts: int = 0
var last_projectile: Projectile
var last_speed: float = 0.0
var last_damage: float = 0.0
var last_sway_deg: float = 0.0
var stabs: int = 0                       # stabs made (hit or not)
var last_stab_damage: float = 0.0
var last_stab_hit: bool = false
var stab_vis: Node3D                     # the arrow or bolt held for a stab (bow, crossbow)
var cue_log: Array[StringName] = []
var arrow_vis: Node3D
var bolt_vis: Node3D
var string_a: MeshInstance3D
var string_b: MeshInstance3D

var _clock: float = 0.0
var _idle_s: float = 0.0
var _pose_cur: Transform3D = Transform3D.IDENTITY
## P3-Z: the pose a shot leaves from, apart from the drawn one (pose()): the frame the code writes, unchanged by the authored arms.
var hit_pose: Transform3D = Transform3D.IDENTITY
var _cranking: bool = false               # the crank ran last tick
var _crank_out_s: float = 99.0            # seconds since the crank finished (the arms' way back)
var _drawn_aim: float = 0.0               # how far the crossbow is DRAWN raised: from the carried pose again after a crank, whatever aim_t is
var _winding_up: bool = false             # the knife was drawn back last tick
var _crank_w: float = 0.0
var _throw_pose_t: float = 99.0
var _off_rest: Vector3 = Vector3.ZERO
var _muzzle: Vector3 = Vector3.ZERO         # where a shot leaves, in the weapon's own frame
var _string_top: Vector3 = Vector3.ZERO
var _string_bottom: Vector3 = Vector3.ZERO
var _spec_arrow: ProjectileSpec
var _spec_bolt: ProjectileSpec
var _spec_knife: ProjectileSpec
var _fov_set: bool = false
var _crank_cues: int = 0
var _stab_struck: bool = false
var _stab_probe_tick: int = -1
var _stab_probe: bool = false


func _init(owner_player: Player) -> void:
	player = owner_player
	t = Projectile.tuning()
	player.combat.weapon_changed.connect(_on_weapon_changed)
	player.struck.connect(_on_struck)


# --- what is in the hand ------------------------------------------------------------------------------------------

static func kind_of(w: WeaponDef) -> Kind:
	if w == null:
		return Kind.NONE
	if w.throw_count > 0:
		return Kind.KNIFE
	if w.draw_damage_max > 0.0:
		return Kind.BOW
	if w.ammo_item != &"":
		return Kind.CROSSBOW
	return Kind.NONE


static func spec_id_of(k: Kind) -> StringName:
	match k:
		Kind.BOW:
			return SPEC_ARROW
		Kind.CROSSBOW:
			return SPEC_BOLT
		Kind.KNIFE:
			return SPEC_KNIFE
	return &""


func drives_pose() -> bool:
	return kind != Kind.NONE


func ammo_count() -> int:
	if weapon == null or weapon.ammo_item == &"":
		return 0
	var items: Dictionary[StringName, int] = Game.state.player.items
	return items[weapon.ammo_item] if items.has(weapon.ammo_item) else 0


## True when pressing attack or holding block now would raise the weapon.
func can_aim() -> bool:
	match kind:
		Kind.BOW, Kind.KNIFE:
			return ammo_count() > 0 or nocked
		Kind.CROSSBOW:
			return true                          # it can be wound without a bolt to lay (up to the fourth stage)
	return false


## StateFree's hook: a ranged weapon takes the attack press and the held block. Nothing is consumed here.
## An attack press with an enemy in reach is taken too (the stab), whatever the quiver holds.
func wants_aim(cmd: PlayerCommand, buffer: InputBuffer) -> bool:
	if kind == Kind.NONE:
		return false
	if buffer.has(InputActions.ATTACK) and enemy_in_reach():
		return true
	return (buffer.has(InputActions.ATTACK) or cmd.is_held(InputActions.BLOCK)) and can_aim()


## StateAim.can_enter: raising the weapon, or stabbing with what is in the hand.
func can_enter_aim() -> bool:
	return can_aim() or enemy_in_reach()


## True while the crank runs: the player can only move.
func is_cranking() -> bool:
	return phase == Phase.CRANK


## Weapon switching is refused while the crossbow winds (PlayerCombat or Player asks before equipping).
func locks_switch() -> bool:
	return kind == Kind.CROSSBOW and phase == Phase.CRANK


## 0..1 of the crank in progress (0 when none).
func crank_progress() -> float:
	if kind != Kind.CROSSBOW or phase != Phase.CRANK:
		return 0.0
	return clampf(phase_t / maxf(t.crank_s, 0.01), 0.0, 1.0)


## The aim dot shows while a ranged weapon is held up with the aim key (RMB) down, and not while the crossbow winds or stabs.
func aim_dot_visible() -> bool:
	if kind == Kind.NONE or not aiming:
		return false
	if phase == Phase.CRANK or phase == Phase.STAB:
		return false
	return player.last_command.is_held(InputActions.BLOCK)


## Rounds the HUD shows for the weapon in hand: the stock, plus the bolt laid on a wound crossbow.
func ammo_shown() -> int:
	# Only the crossbow carries a laid bolt; a bow or knife must not inherit it after a weapon switch.
	return ammo_count() + (1 if loaded and kind == Kind.CROSSBOW else 0)


func move_factor() -> float:
	return t.aim_move_factor


func is_busy() -> bool:
	return phase != Phase.READY


func is_steady() -> bool:
	return aiming and phase != Phase.CRANK and phase != Phase.STAB and player.last_command.is_held(InputActions.BLOCK)


# --- state entry and exit --------------------------------------------------------------------------------------------

func begin(_cmd: PlayerCommand) -> void:
	aiming = true
	_idle_s = 0.0
	if kind == Kind.BOW and phase == Phase.READY and not nocked and ammo_count() > 0:
		_set_phase(Phase.NOCK)
		nocked = true


## Leaving AIM: a stage, a draw or a throw in progress is dropped; the string relaxes and the arrow goes back.
func end() -> void:
	if aiming and (phase == Phase.CRANK or phase == Phase.DRAW or phase == Phase.WINDUP or phase == Phase.STAB):
		interrupt(&"exit")
	aiming = false
	if kind == Kind.BOW:
		nocked = false
		draw = 0.0
		hold_s = 0.0
	if phase != Phase.RECOVER:
		_set_phase(Phase.READY)


## A hit, a sprint, a dodge, a stagger or a weapon switch: what is in progress is lost.
func interrupt(reason: StringName) -> void:
	match phase:
		Phase.CRANK:
			interrupts += 1
			crank_interrupted.emit(crank_progress(), reason)
			_set_phase(Phase.READY)
		Phase.STAB:
			_set_phase(Phase.READY)
		Phase.DRAW:
			interrupts += 1
			draw = 0.0
			hold_s = 0.0
			_set_phase(Phase.READY)
		Phase.WINDUP:
			interrupts += 1
			_set_phase(Phase.READY)
		Phase.NOCK:
			_set_phase(Phase.READY)


func _on_struck(_info: HitInfo, _result: HitResult) -> void:
	if kind != Kind.NONE:
		interrupt(&"hit")


func _on_weapon_changed(w: WeaponDef) -> void:
	interrupt(&"switch")
	_clear_visuals()
	weapon = w
	kind = kind_of(w)
	phase = Phase.READY
	phase_t = 0.0
	draw = 0.0
	hold_s = 0.0
	nocked = false
	_crank_w = 0.0
	_throw_pose_t = 99.0
	_cranking = false
	_crank_out_s = 99.0
	_drawn_aim = 0.0
	_winding_up = false
	if kind == Kind.NONE:
		_restore_fov()
		return
	_spec_arrow = Content.get_def(SPEC_ARROW) as ProjectileSpec
	_spec_bolt = Content.get_def(SPEC_BOLT) as ProjectileSpec
	_spec_knife = Content.get_def(SPEC_KNIFE) as ProjectileSpec
	_pose_cur = carried_transform()
	_build_visuals()


func _set_phase(p: Phase) -> void:
	phase = p
	phase_t = 0.0


## Speed and damage of a bow shot at draw share `f` (0..1 above the minimum draw): a power curve, so that a short draw lobs
## and hits lightly and a full one flies flat and hits hard.
static func bow_speed_at(f: float, tun: RangedTuning) -> float:
	return ProjectileRules.draw_value(tun.bow_speed_min, tun.bow_speed_max, ProjectileRules.draw_curve(f, tun.bow_speed_curve))


static func bow_damage_at(f: float, tun: RangedTuning, w: WeaponDef) -> float:
	return ProjectileRules.draw_value(w.draw_damage_min, w.draw_damage_max, ProjectileRules.draw_curve(f, tun.bow_damage_curve))


# --- the tick of the AIM state ---------------------------------------------------------------------------------------

## Returns PlayerFsm.NO_CHANGE, or the state to leave for.
func step(delta: float, cmd: PlayerCommand, buffer: InputBuffer) -> int:
	if kind == Kind.NONE:
		return PlayerFsm.Id.FREE
	_clock += delta
	phase_t += delta
	var attack_held: bool = cmd.is_held(InputActions.ATTACK)
	var block_held: bool = cmd.is_held(InputActions.BLOCK)
	if cmd.is_held(InputActions.SPRINT) and cmd.move.y > 0.1 and not player.stamina.is_winded():
		interrupt(&"sprint")
		return PlayerFsm.Id.FREE
	if buffer.has(InputActions.DODGE) and player.stamina.can_spend():
		interrupt(&"dodge")
		return PlayerFsm.Id.DODGE
	if phase == Phase.CRANK:
		buffer.consume(InputActions.ATTACK)              # nothing but moving while the crank turns: presses are not kept for later
		buffer.consume(InputActions.SHOVE)
	if phase == Phase.STAB:
		_step_stab()
	elif buffer.has(InputActions.ATTACK) and (phase == Phase.READY or phase == Phase.NOCK) and enemy_in_reach():
		buffer.consume(InputActions.ATTACK)
		_start_stab()
	else:
		match kind:
			Kind.BOW:
				_step_bow(delta, attack_held, buffer)
			Kind.CROSSBOW:
				_step_crossbow(buffer)
			Kind.KNIFE:
				_step_knife(buffer)
	var idle: bool = phase == Phase.READY and not attack_held and not block_held and not buffer.has(InputActions.ATTACK)
	_idle_s = _idle_s + delta if idle else 0.0
	if _idle_s >= t.aim_linger_s:
		return PlayerFsm.Id.FREE
	return PlayerFsm.NO_CHANGE


func _step_bow(delta: float, attack_held: bool, buffer: InputBuffer) -> void:
	match phase:
		Phase.NOCK:
			if phase_t >= t.bow_nock_s:
				_set_phase(Phase.READY)
		Phase.READY:
			if attack_held and not buffer.has(InputActions.ATTACK) and enemy_in_reach():
				return                                 # a held press does not draw the bow at arm's length (a fresh press stabs)
			if not nocked:
				if ammo_count() > 0 and (attack_held or buffer.has(InputActions.ATTACK)):
					nocked = true
					_set_phase(Phase.NOCK)
				return
			if (attack_held or buffer.has(InputActions.ATTACK)) and player.stamina.can_spend():
				buffer.consume(InputActions.ATTACK)
				_set_phase(Phase.DRAW)
				draw = 0.0
				hold_s = 0.0
				_cue(CUE_BOW_DRAW)
		Phase.DRAW:
			draw = clampf(phase_t / t.bow_draw_s, 0.0, 1.0)
			if draw >= 1.0:
				hold_s += delta
			if phase_t > t.bow_hold_free_s:
				player.spend_stamina(t.bow_drain_per_s * delta)
			if not player.stamina.can_spend():
				interrupts += 1                    # the arms give out: the string relaxes, the arrow stays
				draw = 0.0
				hold_s = 0.0
				_set_phase(Phase.READY)
			elif not attack_held:
				if draw >= t.bow_min_draw:
					_loose_bow()
				else:
					draw = 0.0
					hold_s = 0.0
					_set_phase(Phase.READY)
		Phase.RECOVER:
			if phase_t >= t.bow_release_s:
				_set_phase(Phase.READY)


func _loose_bow() -> void:
	var f: float = clampf((draw - t.bow_min_draw) / maxf(1.0 - t.bow_min_draw, 0.001), 0.0, 1.0)
	var speed: float = bow_speed_at(f, t)
	var damage: float = bow_damage_at(f, t, weapon)
	var info: HitInfo = _info(weapon, Enums.MoveKind.SHOT, damage, t.bow_stagger)
	_take_coating(info)
	var zero: float = lerpf(t.bow_zero_min_m, t.zero_range_m, ProjectileRules.draw_curve(f, t.bow_speed_curve))
	_shoot(SPEC_ARROW, _arrow_muzzle(), speed, info, 1.0, t.bow_noise_m, zero)
	Game.take_item(weapon.ammo_item, 1)
	nocked = false
	draw = 0.0
	hold_s = 0.0
	_cue(CUE_BOW_RELEASE, _arrow_muzzle())
	player.combat.kick.impulse(t.kick_bow, 1.0)
	player.combat.rig.recoil(0.7)
	_set_phase(Phase.RECOVER)


func _step_crossbow(buffer: InputBuffer) -> void:
	match phase:
		Phase.CRANK:
			var done: int = mini(int(floorf(crank_progress() * 3.0)), 2)
			if done > _crank_cues:
				_crank_cues = done
				_cue(StringName("crossbow_crank_%d" % (done + 1)))
			if phase_t >= t.crank_s:
				_finish_crank()
		Phase.RECOVER:
			if phase_t >= t.crossbow_release_s:
				_set_phase(Phase.READY)
		Phase.READY:
			if buffer.has(InputActions.ATTACK):
				if loaded:
					buffer.consume(InputActions.ATTACK)
					_loose_crossbow()
				elif can_start_crank():
					buffer.consume(InputActions.ATTACK)
					_start_crank()


## The crank may start: the bolt is laid when it is done, so one must be in the quiver.
func can_start_crank() -> bool:
	return kind == Kind.CROSSBOW and not loaded and ammo_count() > 0


func _start_crank() -> void:
	_set_phase(Phase.CRANK)
	_crank_cues = 0
	_cue(&"crossbow_crank_1")
	Bus.noise_made.emit(player.global_position, t.crank_noise_m, &"player")


func _finish_crank() -> void:
	_set_phase(Phase.READY)
	if Game.take_item(weapon.ammo_item, 1):
		loaded = true
		_cue(&"crossbow_crank_4")
		crank_done.emit()
		loaded_changed.emit(true)
		_refresh_bolt()


func _loose_crossbow() -> void:
	var spread: float = 1.0 if is_steady() else t.crossbow_hip_spread
	var rules: CombatTuning = Projectile.combat_rules()
	var stagger: float = CombatRules.stagger_for(Enums.MoveKind.SHOT, 0, rules) * t.crossbow_stagger_mult
	var info: HitInfo = _info(weapon, Enums.MoveKind.SHOT, weapon.damage_light, stagger)
	_take_coating(info)
	var muzzle: Vector3 = _shot_from(bolt_vis)
	_shoot(SPEC_BOLT, muzzle, t.crossbow_speed, info, spread, t.crossbow_noise_m)
	loaded = false
	loaded_changed.emit(false)
	_refresh_bolt()
	_cue(CUE_CROSSBOW_RELEASE, muzzle)
	player.combat.kick.impulse(t.kick_crossbow, 1.0)
	player.combat.rig.recoil(1.6)
	_set_phase(Phase.RECOVER)


func _step_knife(buffer: InputBuffer) -> void:
	match phase:
		Phase.READY:
			if buffer.has(InputActions.ATTACK) and ammo_count() > 0:
				buffer.consume(InputActions.ATTACK)
				_set_phase(Phase.WINDUP)
		Phase.WINDUP:
			if phase_t >= t.throw_windup_s:
				_throw_knife()
		Phase.RECOVER:
			if phase_t >= t.throw_recover_s:
				_set_phase(Phase.READY)


func _throw_knife() -> void:
	var info: HitInfo = _info(weapon, Enums.MoveKind.THROW, weapon.damage_light, t.knife_stagger)
	_take_coating(info)
	var muzzle: Vector3 = player.combat.rig.hit_frame() * Vector3(0.0, 0.12, 0.0)
	_shoot(SPEC_KNIFE, muzzle, t.knife_speed, info, 1.0, 0.0)
	Game.take_item(weapon.ammo_item, weapon.throw_count)
	_cue(CUE_KNIFE_THROW, muzzle)
	player.combat.kick.impulse(t.kick_throw, 1.0)
	_throw_pose_t = 0.0
	_set_phase(Phase.RECOVER)
	_apply_knife_visible(false)


# --- the stab: what is in the hand, used when an enemy is too close to shoot -------------------------------------------

## The enemy hurt zone the point would meet now (nearest the line of sight within stab_reach_m, not behind a wall), or null.
func stab_target() -> HitZone:
	if kind == Kind.NONE or player == null or player.camera == null or not player.is_inside_tree():
		return null
	var cam: Camera3D = player.camera
	var eye: Vector3 = cam.global_position
	var fwd: Vector3 = -cam.global_basis.z
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = t.stab_radius_m
	shape.height = maxf(t.stab_reach_m, t.stab_radius_m * 2.0 + 0.01)
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Quaternion(Vector3.UP, fwd)), eye + fwd * (shape.height * 0.5))
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var best: HitZone = null
	var best_miss: float = INF
	for hit_dict: Dictionary in space.intersect_shape(q, 24):
		var collider: Object = hit_dict["collider"]
		var zone: HitZone = collider as HitZone
		if zone == null:
			continue
		var recv: Node = zone.receiver()
		if recv == null or recv == player or not recv.has_method(&"apply_hit") or not recv.has_method(&"defender_state"):
			continue
		if recv.has_method(&"is_dead") and recv.call(&"is_dead") == true:
			continue
		var to: Vector3 = zone.global_position - eye
		var miss: float = (to - fwd * to.dot(fwd)).length()
		if miss >= best_miss:
			continue
		var wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, zone.global_position, Layers.WORLD | Layers.DOOR)
		var body: CollisionObject3D = recv as CollisionObject3D
		if body != null:
			wall.exclude = [body.get_rid()]                  # a post stands on the world layer itself
		if not space.intersect_ray(wall).is_empty():
			continue
		best = zone
		best_miss = miss
	return best


func enemy_in_reach() -> bool:
	return stab_target() != null


func stab_damage() -> float:
	match kind:
		Kind.BOW:
			return t.stab_damage_bow
		Kind.CROSSBOW:
			return t.stab_damage_crossbow
		Kind.KNIFE:
			return t.stab_damage_knife
	return 0.0


func _start_stab() -> void:
	_set_phase(Phase.STAB)
	_stab_struck = false
	if player.combat.rig != null:
		player.combat.rig.recoil(0.2)
	_cue(CUE_KNIFE_THROW)


func _step_stab() -> void:
	if not _stab_struck and phase_t >= t.stab_s * t.stab_hit_frac:
		_stab_struck = true
		_stab_hit()
	if phase_t >= t.stab_s:
		_set_phase(Phase.READY)


## The point lands: the same HitInfo, zone, resolution, blood and reactions as a melee blow (PlayerCombat._hit).
func _stab_hit() -> void:
	var dmg: float = stab_damage()
	stabs += 1
	last_stab_damage = dmg
	last_stab_hit = false
	var zone: HitZone = stab_target()
	if zone == null:
		stabbed.emit(dmg, false)
		return
	var recv: Node = zone.receiver()
	var fwd: Vector3 = -player.camera.global_basis.z
	var feel: CombatFeel = player.combat.feel
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.attacker_faction = Enums.Faction.VILLAGE
	info.move_id = StringName("stab_%s" % weapon.id)
	info.kind = Enums.MoveKind.LIGHT
	info.damage = dmg
	info.armour_pierce = 0.0
	info.stagger = t.stab_stagger
	info.severity = t.stab_severity
	info.tags = Enums.TAG_PIERCE
	HitBuilder.mark_avarice(info)
	info.part = zone.part
	info.point = zone.global_position
	info.direction = fwd
	info.is_ire = Soul.is_in_ire()
	if recv.has_method(&"is_behind"):
		var behind: bool = recv.call(&"is_behind", player.global_position)
		info.from_behind = behind
	var state: DefenderState = recv.call(&"defender_state")
	var result: HitResult = CombatRules.resolve(info, state, Projectile.combat_rules())
	var blow: BladePlane.Blow = null
	if ExactCuts.enabled and result.outcome == Enums.HitOutcome.HIT and recv is CombatActor:
		var wound_class: ExactWoundClass = ExactCuts.tuning().class_for(weapon.id, info.tags)
		if wound_class != null:
			var eye: Vector3 = player.camera.global_position
			blow = BladePlane.point(eye, info.point - eye, info.point, wound_class)
			(recv as CombatActor).exact_blow = blow
	recv.call(&"apply_hit", info, result)
	if recv is CombatActor:
		(recv as CombatActor).exact_blow = null
	last_stab_hit = result.outcome == Enums.HitOutcome.HIT
	match result.outcome:
		Enums.HitOutcome.PARRIED:
			_cue(CombatCues.PARRY, info.point)
			player.combat.rig.recoil(1.2)
		Enums.HitOutcome.BLOCKED:
			_cue(CombatCues.BLOCK, info.point)
			player.combat.rig.recoil(0.8)
		Enums.HitOutcome.EVADED:
			pass
		_:
			_cue(CombatCues.hit(zone.surface, info.tags), info.point)
			player.combat.kick.impulse(t.kick_stab, 1.0)
			player.combat.rig.recoil(0.7)
			if zone.surface == &"flesh" or zone.surface == &"bone":
				var child: bool = recv.has_method(&"is_child") and recv.call(&"is_child") == true
				var severity: float = clampf(result.damage_dealt / feel.blood_damage_full, feel.blood_severity_min, 1.0)
				if blow == null or blow.struck_at == Vector3.ZERO:
					BloodFx.spawn_hit(info.point, fwd, severity, BloodFx.Kind.PIERCE, child)
				player.blood_on.struck(recv, BloodFx.Kind.PIERCE, result.killed)     # a stab by hand with the bolt: close, so it marks
				var held: Node = stab_vis if (stab_vis != null and stab_vis.visible) else player.combat.rig.model
				if held != null and not child:
					BloodFx.stain(held, severity * feel.blood_stain_mult)
	Audio.combat_ping()
	Bus.noise_made.emit(info.point, feel.hit_noise_radius, &"player")
	player.hit_landed.emit(info, result, info.point)
	player.combat.hit_landed.emit(info, result, info.point)
	stabbed.emit(dmg, last_stab_hit)


func _info(w: WeaponDef, k: Enums.MoveKind, damage: float, stagger: float) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = &"player"
	h.attacker_faction = Enums.Faction.VILLAGE
	h.move_id = w.id
	h.kind = k
	h.damage = damage
	h.armour_pierce = w.armour_pierce
	h.stagger = stagger
	h.severity = t.shot_severity
	h.tags = w.tags
	HitBuilder.mark_avarice(h)
	return h


## What leaves takes the coating on the weapon with it: one of its shots is gone, hit or miss.
func _take_coating(info: HitInfo) -> void:
	HitBuilder.mark_coating(info, weapon.id)
	Craft.spend_coating(weapon.id)


## The shot: aim point from the eye (sway included), arc solved for the muzzle, projectile fired.
func _shoot(spec_id: StringName, muzzle: Vector3, speed: float, info: HitInfo, spread: float, noise_m: float, zero_cap: float = -1.0) -> void:
	muzzle = _this_side_of_walls(muzzle)
	var spec: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
	var dir: Vector3 = aim_direction(muzzle, speed, spec, spread, zero_cap)
	var p: Projectile = Projectile.fire(player, spec_id, muzzle, dir * speed, info, player)
	if p == null:
		return
	p.on_hit = _on_projectile_hit
	last_projectile = p
	last_speed = speed
	last_damage = info.damage
	shots_fired += 1
	if noise_m > 0.0:
		Bus.noise_made.emit(muzzle, noise_m, &"player")
	shot.emit(spec_id, speed, info.damage)


## A shot never starts beyond something solid: with a wall between the eye and `muzzle`, it starts just this side of it.
func _this_side_of_walls(muzzle: Vector3) -> Vector3:
	var eye: Vector3 = player.camera.global_position
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, muzzle, Layers.WORLD | Layers.DOOR, [player.get_rid()])
	var r: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return muzzle
	var at: Vector3 = r["position"]
	return at + (eye - at).normalized() * WALL_CLEAR_M


## The direction a shot from `muzzle` takes: toward what the crosshair is on (up to zero_range_m, at least
## zero_range_min_m), lifted for the drop, turned by the sway.
func aim_direction(muzzle: Vector3, speed: float, spec: ProjectileSpec, spread: float, zero_cap: float = -1.0) -> Vector3:
	var cam: Camera3D = player.camera
	var eye: Vector3 = cam.global_position
	var sw: Vector2 = current_sway() * spread
	var look: Basis = cam.global_basis * Basis.from_euler(Vector3(sw.x, sw.y, 0.0))
	var fwd: Vector3 = -look.z
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + fwd * t.aim_ray_m,
		Layers.WORLD | Layers.DOOR | Layers.HURTBOX, [player.get_rid()])
	q.collide_with_areas = true
	var r: Dictionary = space.intersect_ray(q)
	var far: float = t.zero_range_m if zero_cap < 0.0 else minf(zero_cap, t.zero_range_m)
	var reach: float = far
	if not r.is_empty():
		var at: Vector3 = r["position"]
		reach = clampf(eye.distance_to(at), minf(t.zero_range_min_m, far), far)
	var target: Vector3 = eye + fwd * reach
	return ProjectileRules.aim_direction(muzzle, target, speed, t.gravity, spec.gravity_scale, spec.drag)


## Sway of the held aim (radians: x pitch, y yaw).
func current_sway() -> Vector2:
	var deg: float = sway_deg()
	last_sway_deg = deg
	return ProjectileRules.sway(_clock, t.sway_hz, deg_to_rad(deg))


func sway_deg() -> float:
	var deg: float = t.sway_base_deg + t.sway_hold_deg_per_s * hold_s
	deg = minf(deg, t.sway_max_deg)
	if is_steady():
		deg *= t.sway_steady_mult
	if player.crouched:
		deg *= t.sway_crouch_mult
	if Vector2(player.velocity.x, player.velocity.z).length() > 0.6:
		deg *= t.sway_move_mult
	if player.stamina.is_winded():
		deg *= t.sway_winded_mult
	return deg


func _on_projectile_hit(info: HitInfo, result: HitResult, point: Vector3) -> void:
	player.combat.kick.impulse(t.hit_kick, 1.0)
	Audio.combat_ping()
	player.hit_landed.emit(info, result, point)
	player.combat.hit_landed.emit(info, result, point)


func _cue(cue: StringName, at: Vector3 = Vector3.ZERO) -> void:
	cue_log.append(cue)
	if cue_log.size() > 32:
		cue_log.remove_at(0)
	Audio.play_cue(cue, at if at != Vector3.ZERO else player.global_position)


# --- the pose --------------------------------------------------------------------------------------------------------

static func transform_of(arr: PackedFloat32Array) -> Transform3D:
	var q: Quaternion = Quaternion.from_euler(Vector3(deg_to_rad(arr[3]), deg_to_rad(arr[4]), deg_to_rad(arr[5])))
	return Transform3D(Basis(q), Vector3(arr[0], arr[1], arr[2]))


## The grip frame of a ranged weapon carried at the side; PlayerCombat.idle_pose uses it for weapons without moves.
static func carried_pose(w: WeaponDef) -> Transform3D:
	var authored: FpPoseTable.CarriedData = FpPoseTable.carried(w.id)     # P3-V: the authored carried arm says where the weapon is carried
	if authored != null:
		return transform_of(authored.idle_pose)
	var tun: RangedTuning = Projectile.tuning()
	match kind_of(w):
		Kind.BOW:
			return transform_of(tun.bow_carried)
		Kind.CROSSBOW:
			return transform_of(tun.crossbow_carried)
		Kind.KNIFE:
			return transform_of(tun.knife_carried)
	return Transform3D.IDENTITY


func carried_transform() -> Transform3D:
	return carried_pose(weapon)


func pose(delta: float) -> Transform3D:
	_visual_dt = delta
	if not aiming:
		_tick_idle(delta)
	aim_t = move_toward(aim_t, 1.0 if aiming else 0.0, delta * t.aim_blend_per_s * 0.7)
	var steady: float = 1.0 if (aiming and is_steady()) else 0.0
	steady_t = move_toward(steady_t, steady, delta * t.aim_blend_per_s)
	var target: Transform3D
	var smooth_aim: float = smoothstep(0.0, 1.0, aim_t)
	if phase == Phase.STAB:
		target = _stab_target()
	else:
		target = Transform3D.IDENTITY
	match kind:
		Kind.BOW:
			if phase != Phase.STAB:
				var states: Array[FpPoseTable.BowState] = FpPoseTable.bow_states()       # P3-V: raised where the authored bow arm holds it
				var raised: Transform3D = transform_of(t.bow_aim) if states.is_empty() else transform_of(states[0].bow.idle_pose)
				target = carried_transform().interpolate_with(raised, smooth_aim)
				if player.combat != null and player.combat.rig != null:
					player.combat.rig.bow_raised = smooth_aim
		Kind.CROSSBOW:
			var cb: Transform3D = _crossbow_target(delta, smooth_aim)
			if phase != Phase.STAB:
				target = cb
		Kind.KNIFE:
			var kn: Transform3D = _knife_target(delta)
			if phase != Phase.STAB:
				target = kn
	var rate: float = 1.0 - exp(-delta * (22.0 if (kind == Kind.KNIFE or phase == Phase.STAB) else 16.0))
	_pose_cur = _pose_cur.interpolate_with(target, rate)
	var out: Transform3D = _pose_cur
	if aiming and kind != Kind.KNIFE and phase != Phase.STAB:
		var sw: Vector2 = current_sway() * 0.5
		out.basis = Basis.from_euler(Vector3(sw.x, sw.y, 0.0)) * out.basis
	hit_pose = out
	var drawn: Transform3D = _drawn_pose(delta, smooth_aim, out)
	_update_visuals()
	_update_fov()
	return drawn


## P3-Z: what is drawn this tick. In a state with authored arms (RangedArms) the rig is given that moment of it and the weapon is where the hand that carries it
## holds it; otherwise the weapon is carried (the bow: or raised). A stab is drawn as written. A state broken off half way blends the arms back (FpRig).
func _drawn_pose(delta: float, smooth_aim: float, written: Transform3D) -> Transform3D:
	var rig: FpRig = player.combat.rig
	rig.ranged_sample = null
	var id: StringName = &""
	var u: float = 0.0
	var broken: bool = false
	match kind:
		Kind.CROSSBOW:
			if phase == Phase.CRANK:
				var go_s: float = RangedArms.state(&"crossbow_crank_in").seconds
				id = &"crossbow_crank_in" if phase_t < go_s else &"crossbow_crank_turn"
				u = phase_t / go_s if phase_t < go_s else fposmod(phase_t * t.crank_turns_per_s, 1.0)
				if not _cranking and _drawn_aim > 0.01:
					rig.break_ranged(FpRig.TAKE_UP_S)  # the crank is taken up from a raised weapon: the arms travel to it
				_drawn_aim = 0.0
				_cranking = true
				_crank_out_s = 99.0
			else:
				if _cranking:
					_cranking = false
					if loaded:
						_crank_out_s = 0.0
					else:
						broken = true
				var back_s: float = RangedArms.state(&"crossbow_crank_out").seconds
				if _crank_out_s < back_s:
					id = &"crossbow_crank_out"
					u = _crank_out_s / back_s
					_crank_out_s += delta
				elif not broken:
					_drawn_aim = minf(aim_t, _drawn_aim + delta * t.aim_blend_per_s * 0.7)
					if _drawn_aim > 0.0:
						if phase == Phase.RECOVER and _drawn_aim >= 1.0:
							id = &"crossbow_shot"
							u = phase_t / maxf(t.crossbow_release_s, 0.01)
						else:
							id = &"crossbow_raise"
							u = _drawn_aim
		Kind.BOW:
			if aim_t > 0.0 and aim_t < 1.0:
				id = &"bow_raise"
				u = aim_t
		Kind.KNIFE:
			var whole: float = RangedArms.state(&"knife_throw").seconds
			broken = _winding_up and phase != Phase.WINDUP and phase != Phase.RECOVER
			_winding_up = phase == Phase.WINDUP
			if phase == Phase.WINDUP:
				id = &"knife_throw"
				u = phase_t / whole
			elif phase == Phase.RECOVER:
				id = &"knife_throw"
				u = (t.throw_windup_s + phase_t) / whole
			elif aim_t > 0.0:
				id = &"knife_throw"
				u = smoothstep(0.0, 1.0, aim_t) * t.knife_aim_share * t.throw_windup_s / whole      # aimed, the arm is drawn back a little
	_drive_crank_hand(id)
	if broken:
		rig.break_ranged()
	if phase == Phase.STAB:
		return written
	var carried: Transform3D = carried_transform()
	if id == &"":
		if kind == Kind.BOW:
			var states: Array[FpPoseTable.BowState] = FpPoseTable.bow_states()
			return carried.interpolate_with(transform_of(states[0].bow.idle_pose), smooth_aim)
		return carried
	rig.ranged_sample = RangedArms.state(id).sample(clampf(u, 0.0, 1.0))
	var out: Transform3D = rig.ranged_sample.frame
	if aiming and kind != Kind.KNIFE:
		var sw: Vector2 = current_sway() * 0.5
		out.basis = Basis.from_euler(Vector3(sw.x, sw.y, 0.0)) * out.basis
	return out


## Outside the AIM state the recover of a shot still runs out (the knife comes back into the hand).
func _tick_idle(delta: float) -> void:
	phase_t += delta
	if phase == Phase.STAB and phase_t >= t.stab_s:
		_set_phase(Phase.READY)
	if phase != Phase.RECOVER:
		return
	var span: float = t.bow_release_s
	if kind == Kind.CROSSBOW:
		span = t.crossbow_release_s
	elif kind == Kind.KNIFE:
		span = t.throw_recover_s
	if phase_t >= span:
		_set_phase(Phase.READY)


## The stab: the hand draws back, the point is driven forward, and it comes home.
func _stab_target() -> Transform3D:
	var carried: Transform3D = carried_transform()
	var wind: Transform3D = transform_of(t.stab_wind)
	var thrust: Transform3D = transform_of(t.stab_thrust)
	var u: float = phase_t / maxf(t.stab_s, 0.01)
	var hit_u: float = clampf(t.stab_hit_frac, 0.2, 0.9)
	var wind_u: float = hit_u * 0.6
	if u < wind_u:
		return carried.interpolate_with(wind, smoothstep(0.0, 1.0, u / wind_u))
	if u < hit_u:
		return wind.interpolate_with(thrust, smoothstep(0.0, 1.0, (u - wind_u) / (hit_u - wind_u)))
	var back: float = clampf((u - hit_u - 0.08) / maxf(1.0 - hit_u - 0.08, 0.05), 0.0, 1.0)
	return thrust.interpolate_with(carried, smoothstep(0.0, 1.0, back))


func _crossbow_target(delta: float, smooth_aim: float) -> Transform3D:
	var carried: Transform3D = carried_transform()
	var aim: Transform3D = transform_of(t.crossbow_aim)
	var base: Transform3D = carried.interpolate_with(aim, smooth_aim)
	var want: float = 1.0 if phase == Phase.CRANK else 0.0
	_crank_w = move_toward(_crank_w, want, delta * 6.0)
	var crank: Transform3D = transform_of(t.crossbow_crank)
	var out: Transform3D = base.interpolate_with(crank, smoothstep(0.0, 1.0, _crank_w))
	return out


## The winding handle turns with the hand on it (the arms are authored with it, RangedArms.Sample.crank_turn); shown while the crank runs and the hand leaves it.
func _drive_crank_hand(id: StringName) -> void:
	var rig: FpRig = player.combat.rig
	rig.crank_w = smoothstep(0.0, 1.0, _crank_w)
	rig.crank_axle_local = t.crank_hand_centre
	if id == &"crossbow_crank_in" or id == &"crossbow_crank_turn" or id == &"crossbow_crank_out":
		var u: float = phase_t / RangedArms.state(id).seconds if id == &"crossbow_crank_in" else 0.0
		if id == &"crossbow_crank_turn":
			u = fposmod(phase_t * t.crank_turns_per_s, 1.0)
		elif id == &"crossbow_crank_out":
			u = _crank_out_s / RangedArms.state(id).seconds
		var turn: float = RangedArms.state(id).sample(clampf(u, 0.0, 1.0)).crank_turn * TAU
		rig.crank_hand_local = t.crank_hand_centre + Vector3(0.0, cos(turn), sin(turn)) * t.crank_hand_radius


func _knife_target(_delta: float) -> Transform3D:
	var carried: Transform3D = carried_transform()
	match phase:
		Phase.WINDUP:
			var k: float = smoothstep(0.0, 1.0, phase_t / maxf(t.throw_windup_s, 0.01))
			return carried.interpolate_with(transform_of(t.knife_cock), k)
		Phase.RECOVER:
			var r: float = phase_t / maxf(t.throw_recover_s, 0.01)
			if r < 0.3:
				return transform_of(t.knife_throw_pose)
			return transform_of(t.knife_throw_pose).interpolate_with(carried, smoothstep(0.0, 1.0, (r - 0.3) / 0.7))
	return carried.interpolate_with(transform_of(t.knife_cock).interpolate_with(carried, 0.7), smoothstep(0.0, 1.0, aim_t) * 0.35)


## True while a ranged weapon in hand writes the camera's field of view (on top of Player.base_fov).
func holds_fov() -> bool:
	return _fov_set


func _update_fov() -> void:
	var fov: float = player.base_fov() * lerpf(1.0, t.aim_fov_factor, steady_t)
	player.camera.fov = fov
	_fov_set = true


func _restore_fov() -> void:
	if _fov_set:
		player.camera.fov = player.base_fov()
		_fov_set = false
	steady_t = 0.0


# --- visuals on the held model ---------------------------------------------------------------------------------------

## The journal takes the hands (PlayerCombat.hold_book): what hangs on the model goes before it does. What is loaded stays so.
func set_down() -> void:
	_restore_fov()
	_clear_visuals()


## The weapon is in the hands again, on a new model.
func take_up() -> void:
	if kind == Kind.NONE:
		return
	_clear_visuals()
	_pose_cur = carried_transform()
	_build_visuals()
	if kind == Kind.KNIFE and phase == Phase.RECOVER:
		_apply_knife_visible(false)          # the next knife is not in the hand yet

func _build_visuals() -> void:
	var rig: FpRig = player.combat.rig
	if rig == null or rig.model == null:
		return
	match kind:
		Kind.BOW:
			var gt: Node3D = rig.model.get_node_or_null("string_top") as Node3D
			var gb: Node3D = rig.model.get_node_or_null("string_bottom") as Node3D
			_off_rest = (rig.grip_off.position if rig.grip_off != null else Vector3(0.0, 0.0, 0.1)) + Vector3(0.0, NOCK_RISE_M, 0.0)
			_string_top = gt.position if gt != null else Vector3(0.0, 0.485, 0.1)
			_string_bottom = gb.position if gb != null else Vector3(0.0, -0.485, 0.1)
			arrow_vis = ProjectileModel.build(_spec_arrow)
			arrow_vis.name = "NockedArrow"
			rig.model.add_child(arrow_vis)
			string_a = _make_string("StringUpper")
			string_b = _make_string("StringLower")
			rig.model.add_child(string_a)
			rig.model.add_child(string_b)
		Kind.CROSSBOW:
			if rig.grip_off != null:
				rig.grip_off.position = t.crossbow_off_hand
			bolt_vis = ProjectileModel.build(_spec_bolt)
			bolt_vis.name = "LoadedBolt"
			bolt_vis.position = t.crossbow_bolt_rest
			_muzzle = t.crossbow_muzzle
			rig.model.add_child(bolt_vis)
			_refresh_bolt()
	if kind == Kind.BOW or kind == Kind.CROSSBOW:
		stab_vis = ProjectileModel.build(_spec_arrow if kind == Kind.BOW else _spec_bolt)
		stab_vis.name = "StabPoint"
		stab_vis.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, t.stab_point_m, 0.0))
		stab_vis.visible = false
		rig.view.add_child(stab_vis)
	_update_visuals()


func _make_string(node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var cord: CylinderMesh = CylinderMesh.new()
	cord.top_radius = STRING_RADIUS_M
	cord.bottom_radius = STRING_RADIUS_M
	cord.height = 1.0
	cord.radial_segments = 8
	cord.rings = 1
	mi.mesh = cord
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = STRING_COLOR
	mat.roughness = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _clear_visuals() -> void:
	for n: Node3D in [arrow_vis, bolt_vis, string_a, string_b, stab_vis]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	arrow_vis = null
	bolt_vis = null
	string_a = null
	string_b = null
	stab_vis = null


func _refresh_bolt() -> void:
	if bolt_vis != null:
		bolt_vis.visible = loaded


func _apply_knife_visible(v: bool) -> void:
	var rig: FpRig = player.combat.rig
	if rig != null and rig.model != null:
		rig.model.visible = v


func _update_visuals() -> void:
	var rig: FpRig = player.combat.rig
	if rig == null or rig.model == null:
		return
	var stabbing: bool = phase == Phase.STAB
	if kind != Kind.KNIFE:
		rig.model.visible = not stabbing                  # the bow or crossbow is put aside: the point in the hand does the work
	if stab_vis != null:
		stab_vis.visible = stabbing
	if stabbing and rig.grip_off != null:
		rig.grip_off.position = rig.model.transform.affine_inverse() * t.stab_off_hand
		return
	match kind:
		Kind.BOW:
			var hand: float = draw
			if phase == Phase.RECOVER:
				hand = 0.0
			var tremble: Vector3 = Vector3.ZERO
			if phase == Phase.DRAW and hold_s > 0.0:
				var amp: float = 0.0016 * minf(hold_s, 3.0)
				tremble = Vector3(sin(_clock * 31.0), cos(_clock * 27.0), 0.0) * amp
			var nock: Vector3 = _off_rest + Vector3(hand * t.bow_draw_side_m, 0.0, hand * t.bow_draw_len_m) + tremble
			if rig.grip_off != null:
				rig.grip_off.position = nock
			rig.bow_draw = move_toward(rig.bow_draw, hand, _visual_dt / CombatFeel.BOW_HAND_BACK_S)   # P3-V: the string hand does not jump back at the release
			rig.string_w = move_toward(rig.string_w, 1.0 if (phase == Phase.NOCK or phase == Phase.DRAW) else 0.0, _visual_dt / maxf(t.bow_nock_s, 0.01))
			var arrow_len: float = ProjectileModel.length_of(arrow_vis) if arrow_vis != null else 0.7
			_muzzle = nock + (SHOT_REST - nock).normalized() * arrow_len
			if arrow_vis != null:
				arrow_vis.visible = nocked
				# P3-K: the arrow lies from the nock on the string to the rest on the bow (it is no longer parallel to the bow when the hand draws out)
				var along: Vector3 = (ARROW_REST - nock).normalized()
				arrow_vis.transform = Transform3D(Basis.looking_at(along, Vector3.UP), nock + along * arrow_len)
			_set_string(string_a, _string_top, nock)
			_set_string(string_b, nock, _string_bottom)
		Kind.CROSSBOW:
			if rig.grip_off != null:
				rig.grip_off.position = t.crossbow_off_hand
		Kind.KNIFE:
			if phase == Phase.RECOVER and phase_t / maxf(t.throw_recover_s, 0.01) > 0.62:
				_apply_knife_visible(true)
			elif phase != Phase.RECOVER:
				_apply_knife_visible(true)


func _arrow_muzzle() -> Vector3:
	return _shot_from(arrow_vis)


## Where a shot leaves: the muzzle of the weapon that carries `vis` (the bolt or the arrow), on the written frame, not on the drawn one.
func _shot_from(vis: Node3D) -> Vector3:
	if vis == null:
		return player.camera.global_position
	return player.combat.rig.shot_point(player.combat.rig.model.global_transform * _muzzle)


static func _set_string(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	if mi == null:
		return
	var d: Vector3 = b - a
	var dist: float = d.length()
	if dist < 0.0001:
		return
	var turned: Basis = Basis.looking_at(d / dist, Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)     # the cord's mesh stands along Y
	mi.transform = Transform3D(turned * Basis.from_scale(Vector3(1.0, dist, 1.0)), (a + b) * 0.5)
