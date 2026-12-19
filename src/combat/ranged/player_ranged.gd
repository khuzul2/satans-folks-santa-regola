class_name PlayerRanged
extends RefCounted
## The player's bow, crossbow and throwing knives (game-design.md 8.2, 8.5; architecture.md 6.1, 6.2). Player owns one;
## PlayerCombat asks it for the grip pose while a ranged weapon is drawn; StateAim (the AIM state) runs it.
##
## Bow        hold ATTACK to draw (free for 1 s, then 6 stamina per second; at 0 the string relaxes), let go to loose. The
##            shot's speed and damage grow with the draw, the sway with the time held at full draw. Needs both hands.
## Crossbow   four crank stages, ATTACK starts each one (a stage takes crank_stage_s and is noisy); a hit, a sprint, a
##            dodge or putting the weapon away interrupts the stage in progress (its progress is lost, the stages already
##            wound stay); the fourth lays the bolt. ATTACK then looses it. Slow and strong.
## Knives     ATTACK throws one, quickly, silently. One hand.
## BLOCK held = steady aim (narrower view, a third of the sway). All numbers: content/rules/ranged.tres and the WeaponDef.

signal shot(spec_id: StringName, speed: float, damage: float)
signal stage_done(stage: int)
signal crank_interrupted(stage: int, reason: StringName)
signal loaded_changed(is_loaded: bool)

enum Kind { NONE, BOW, CROSSBOW, KNIFE }
enum Phase { READY, NOCK, DRAW, RECOVER, CRANK, WINDUP }

const SPEC_ARROW: StringName = &"proj_arrow"
const SPEC_BOLT: StringName = &"proj_bolt"
const SPEC_KNIFE: StringName = &"proj_throwing_knife"
const CUE_BOW_DRAW: StringName = &"bow_draw"
const CUE_BOW_RELEASE: StringName = &"bow_release"
const CUE_CROSSBOW_RELEASE: StringName = &"crossbow_release"
const CUE_KNIFE_THROW: StringName = &"throwing_knife_throw"
const STRING_COLOR: Color = Color(0.78, 0.72, 0.58)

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
var crank_stage: int = 0                 # crossbow: stages wound so far (0..4)
var aiming: bool = false                 # the AIM state is running
var aim_t: float = 0.0                   # 0 carried .. 1 raised
var steady_t: float = 0.0
var shots_fired: int = 0
var interrupts: int = 0
var last_projectile: Projectile
var last_speed: float = 0.0
var last_damage: float = 0.0
var last_sway_deg: float = 0.0
var cue_log: Array[StringName] = []
var arrow_vis: Node3D
var bolt_vis: Node3D
var string_a: MeshInstance3D
var string_b: MeshInstance3D

var _clock: float = 0.0
var _idle_s: float = 0.0
var _pose_cur: Transform3D = Transform3D.IDENTITY
var _crank_w: float = 0.0
var _throw_pose_t: float = 99.0
var _off_rest: Vector3 = Vector3.ZERO
var _string_top: Vector3 = Vector3.ZERO
var _string_bottom: Vector3 = Vector3.ZERO
var _spec_arrow: ProjectileSpec
var _spec_bolt: ProjectileSpec
var _spec_knife: ProjectileSpec
var _fov_set: bool = false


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
func wants_aim(cmd: PlayerCommand, buffer: InputBuffer) -> bool:
	if kind == Kind.NONE:
		return false
	return (buffer.has(InputActions.ATTACK) or cmd.is_held(InputActions.BLOCK)) and can_aim()


func move_factor() -> float:
	return t.aim_move_factor


func is_busy() -> bool:
	return phase != Phase.READY


func is_steady() -> bool:
	return aiming and player.last_command.is_held(InputActions.BLOCK)


# --- state entry and exit --------------------------------------------------------------------------------------------

func begin(_cmd: PlayerCommand) -> void:
	aiming = true
	_idle_s = 0.0
	if kind == Kind.BOW and phase == Phase.READY and not nocked and ammo_count() > 0:
		_set_phase(Phase.NOCK)
		nocked = true


## Leaving AIM: a stage, a draw or a throw in progress is dropped; the string relaxes and the arrow goes back.
func end() -> void:
	if aiming and (phase == Phase.CRANK or phase == Phase.DRAW or phase == Phase.WINDUP):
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
			crank_interrupted.emit(crank_stage, reason)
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
	var speed: float = ProjectileRules.draw_value(t.bow_speed_min, t.bow_speed_max, f)
	var damage: float = ProjectileRules.draw_value(weapon.draw_damage_min, weapon.draw_damage_max, f)
	var info: HitInfo = _info(weapon, Enums.MoveKind.SHOT, damage, t.bow_stagger)
	_shoot(SPEC_ARROW, _arrow_muzzle(), speed, info, 1.0, t.bow_noise_m)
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
			if phase_t >= t.crank_stage_s:
				_finish_stage()
		Phase.RECOVER:
			if phase_t >= t.crossbow_release_s:
				_set_phase(Phase.READY)
		Phase.READY:
			if buffer.has(InputActions.ATTACK):
				if loaded:
					buffer.consume(InputActions.ATTACK)
					_loose_crossbow()
				elif can_start_stage():
					buffer.consume(InputActions.ATTACK)
					_start_stage()


## The next stage may start: the fourth lays the bolt, so it needs one.
func can_start_stage() -> bool:
	if loaded or kind != Kind.CROSSBOW:
		return false
	if crank_stage + 1 >= t.crank_stages and ammo_count() <= 0:
		return false
	return true


func _start_stage() -> void:
	_set_phase(Phase.CRANK)
	var n: int = crank_stage + 1
	_cue(StringName("crossbow_crank_%d" % n))
	Bus.noise_made.emit(player.global_position, t.crank_noise_m, &"player")


func _finish_stage() -> void:
	crank_stage += 1
	_set_phase(Phase.READY)
	stage_done.emit(crank_stage)
	if crank_stage >= t.crank_stages:
		if Game.take_item(weapon.ammo_item, 1):
			loaded = true
			loaded_changed.emit(true)
			_refresh_bolt()
		else:
			crank_stage = t.crank_stages - 1          # the bolt is gone: the last stage was not done


func _loose_crossbow() -> void:
	var spread: float = 1.0 if is_steady() else t.crossbow_hip_spread
	var rules: CombatTuning = Projectile.combat_rules()
	var stagger: float = CombatRules.stagger_for(Enums.MoveKind.SHOT, 0, rules) * t.crossbow_stagger_mult
	var info: HitInfo = _info(weapon, Enums.MoveKind.SHOT, weapon.damage_light, stagger)
	var muzzle: Vector3 = bolt_vis.global_position if bolt_vis != null else player.camera.global_position
	_shoot(SPEC_BOLT, muzzle, t.crossbow_speed, info, spread, t.crossbow_noise_m)
	loaded = false
	crank_stage = 0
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
	var frame: Transform3D = player.combat.rig.weapon_frame()
	var muzzle: Vector3 = frame * Vector3(0.0, 0.12, 0.0)
	_shoot(SPEC_KNIFE, muzzle, t.knife_speed, info, 1.0, 0.0)
	Game.take_item(weapon.ammo_item, weapon.throw_count)
	_cue(CUE_KNIFE_THROW, muzzle)
	player.combat.kick.impulse(t.kick_throw, 1.0)
	_throw_pose_t = 0.0
	_set_phase(Phase.RECOVER)
	_apply_knife_visible(false)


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
	return h


## The shot: aim point from the eye (sway included), arc solved for the muzzle, projectile fired.
func _shoot(spec_id: StringName, muzzle: Vector3, speed: float, info: HitInfo, spread: float, noise_m: float) -> void:
	var spec: ProjectileSpec = Content.get_def(spec_id) as ProjectileSpec
	var dir: Vector3 = aim_direction(muzzle, speed, spec, spread)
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


## The direction a shot from `muzzle` takes: toward what the crosshair is on (up to zero_range_m, at least
## zero_range_min_m), lifted for the drop, turned by the sway.
func aim_direction(muzzle: Vector3, speed: float, spec: ProjectileSpec, spread: float) -> Vector3:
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
	var reach: float = t.zero_range_m
	if not r.is_empty():
		var at: Vector3 = r["position"]
		reach = clampf(eye.distance_to(at), t.zero_range_min_m, t.zero_range_m)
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
	if not aiming:
		_tick_idle(delta)
	aim_t = move_toward(aim_t, 1.0 if aiming else 0.0, delta * t.aim_blend_per_s * 0.7)
	var steady: float = 1.0 if (aiming and is_steady()) else 0.0
	steady_t = move_toward(steady_t, steady, delta * t.aim_blend_per_s)
	var target: Transform3D
	var smooth_aim: float = smoothstep(0.0, 1.0, aim_t)
	match kind:
		Kind.BOW:
			target = transform_of(t.bow_carried).interpolate_with(transform_of(t.bow_aim), smooth_aim)
		Kind.CROSSBOW:
			target = _crossbow_target(delta, smooth_aim)
		Kind.KNIFE:
			target = _knife_target(delta)
		_:
			target = Transform3D.IDENTITY
	var rate: float = 1.0 - exp(-delta * (22.0 if kind == Kind.KNIFE else 16.0))
	_pose_cur = _pose_cur.interpolate_with(target, rate)
	var out: Transform3D = _pose_cur
	if aiming and kind != Kind.KNIFE:
		var sw: Vector2 = current_sway() * 0.5
		out.basis = Basis.from_euler(Vector3(sw.x, sw.y, 0.0)) * out.basis
	_update_visuals()
	_update_fov()
	return out


## Outside the AIM state the recover of a shot still runs out (the knife comes back into the hand).
func _tick_idle(delta: float) -> void:
	phase_t += delta
	if phase != Phase.RECOVER:
		return
	var span: float = t.bow_release_s
	if kind == Kind.CROSSBOW:
		span = t.crossbow_release_s
	elif kind == Kind.KNIFE:
		span = t.throw_recover_s
	if phase_t >= span:
		_set_phase(Phase.READY)


func _crossbow_target(delta: float, smooth_aim: float) -> Transform3D:
	var carried: Transform3D = transform_of(t.crossbow_carried)
	var aim: Transform3D = transform_of(t.crossbow_aim)
	var base: Transform3D = carried.interpolate_with(aim, smooth_aim)
	var want: float = 1.0 if phase == Phase.CRANK else 0.0
	_crank_w = move_toward(_crank_w, want, delta * 6.0)
	var crank: Transform3D = transform_of(t.crossbow_crank)
	var out: Transform3D = base.interpolate_with(crank, smoothstep(0.0, 1.0, _crank_w))
	_drive_crank_hand()
	if _crank_w > 0.01:
		var wob: float = sin(phase_t * TAU * (1.4 + 0.35 * float(crank_stage)))
		out.basis = out.basis * Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(4.0) * wob * _crank_w))
		out.origin += Vector3(0.0, 0.012 * absf(wob) * _crank_w, 0.0)
	return out


## The left hand works the winding handle: it leaves the fore-end and turns a circle on the stock (FpRig.crank_hand_local), one turn
## per stage-quarter. Held outside the CRANK phase it hands the hand back to the fore-end.
func _drive_crank_hand() -> void:
	var rig: FpRig = player.combat.rig if player != null and player.combat != null else null
	if rig == null:
		return
	var turn: float = phase_t * TAU * t.crank_turns_per_s
	rig.crank_w = smoothstep(0.0, 1.0, _crank_w)
	rig.crank_hand_local = t.crank_hand_centre + Vector3(0.0, cos(turn), sin(turn)) * t.crank_hand_radius


func _knife_target(_delta: float) -> Transform3D:
	var carried: Transform3D = transform_of(t.knife_carried)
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


func _update_fov() -> void:
	var fov: float = Settings.fov * lerpf(1.0, t.aim_fov_factor, steady_t)
	player.camera.fov = fov
	_fov_set = true


func _restore_fov() -> void:
	if _fov_set:
		player.camera.fov = Settings.fov
		_fov_set = false
	steady_t = 0.0


# --- visuals on the held model ---------------------------------------------------------------------------------------

func _build_visuals() -> void:
	var rig: FpRig = player.combat.rig
	if rig == null or rig.model == null:
		return
	match kind:
		Kind.BOW:
			var gt: Node3D = rig.model.get_node_or_null("string_top") as Node3D
			var gb: Node3D = rig.model.get_node_or_null("string_bottom") as Node3D
			_off_rest = rig.grip_off.position + Vector3(0.0, 0.03, 0.0) if rig.grip_off != null else Vector3(0.0, 0.03, 0.1)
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
			rig.model.add_child(bolt_vis)
			_refresh_bolt()
	_update_visuals()


func _make_string(node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.0035, 0.0035, 1.0)
	mi.mesh = box
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = STRING_COLOR
	mat.roughness = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _clear_visuals() -> void:
	for n: Node3D in [arrow_vis, bolt_vis, string_a, string_b]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	arrow_vis = null
	bolt_vis = null
	string_a = null
	string_b = null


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
	match kind:
		Kind.BOW:
			var hand: float = draw
			if phase == Phase.RECOVER:
				hand = 0.0
			var tremble: Vector3 = Vector3.ZERO
			if phase == Phase.DRAW and hold_s > 0.0:
				var amp: float = 0.0016 * minf(hold_s, 3.0)
				tremble = Vector3(sin(_clock * 31.0), cos(_clock * 27.0), 0.0) * amp
			var nock: Vector3 = _off_rest + Vector3(0.0, 0.0, hand * t.bow_draw_len_m) + tremble
			if rig.grip_off != null:
				rig.grip_off.position = nock
			var arrow_len: float = ProjectileModel.length_of(arrow_vis) if arrow_vis != null else 0.7
			if arrow_vis != null:
				arrow_vis.visible = nocked
				arrow_vis.position = nock + Vector3(0.0, 0.0, -arrow_len)
			_set_string(string_a, _string_top, nock)
			_set_string(string_b, nock, _string_bottom)
		Kind.CROSSBOW:
			if rig.grip_off != null:
				var pump: float = 0.0
				if phase == Phase.CRANK:
					pump = sin(phase_t * TAU * (1.4 + 0.35 * float(crank_stage))) * 0.06
				rig.grip_off.position = t.crossbow_off_hand + Vector3(0.0, pump * 0.5, pump)
		Kind.KNIFE:
			if phase == Phase.RECOVER and phase_t / maxf(t.throw_recover_s, 0.01) > 0.62:
				_apply_knife_visible(true)
			elif phase != Phase.RECOVER:
				_apply_knife_visible(true)


func _arrow_muzzle() -> Vector3:
	if arrow_vis != null:
		return arrow_vis.global_position
	return player.camera.global_position


static func _set_string(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	if mi == null:
		return
	var d: Vector3 = b - a
	var dist: float = d.length()
	if dist < 0.0001:
		return
	var turned: Basis = Basis.looking_at(d / dist, Vector3.RIGHT)
	mi.transform = Transform3D(turned * Basis.from_scale(Vector3(1.0, 1.0, dist)), (a + b) * 0.5)
