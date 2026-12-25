extends AiTestBase
## AN-3 (art-direction.md 5.6, architecture.md 6.5): the camera budget. (1) No move and no blow on the player kicks the camera
## beyond MotionRules.camera_kick_max_deg. (2) While a bow or crossbow is aimed nothing (a shot, a blow taken, a shake) rotates the camera
## beyond camera_aimed_rot_max_deg. (3) Every camera effect scales with its setting: head bob has one (Settings.head_bob); kick and
## shake have none yet (AN-9): the test says so, and proves that their tuning at 0 removes them.
## Known violations are waived in tools/validate/content_waivers.json ("motion_camera"), each naming its owner.

const ARENA_SPAWN: Vector3 = Vector3(0.0, 0.05, 9.0)
const EPS_DEG: float = 0.0005

var rules: MotionRules = load(MotionPopDetector.RULES_PATH) as MotionRules
var waivers: MotionWaivers = MotionWaivers.new(MotionWaivers.SECTION_CAMERA)
var rig: MotionPlayerRig
var _saved_bob: int = 2


func before_each() -> void:
	_saved_bob = Settings.head_bob


func after_each() -> void:
	Settings.head_bob = _saved_bob
	super.after_each()


func _world() -> void:
	await make_world()
	player.global_position = ARENA_SPAWN
	player.set_look(0.0, 0.0)
	player.set_lantern_lit(true)
	rig = MotionPlayerRig.new(player, MotionPopDetector.new())
	rig.sampling = false
	rig.steps(60)


func _cam_deg() -> float:
	var r: Vector3 = player.camera.rotation
	return rad_to_deg(maxf(maxf(absf(r.x), absf(r.y)), absf(r.z)))


## Steps `n` frames and returns the largest camera rotation (degrees, largest axis) seen.
func _peak(n: int, c: PlayerCommand = null) -> float:
	var peak: float = 0.0
	for i: int in range(n):
		rig.step(c)
		peak = maxf(peak, _cam_deg())
	return peak


## A verdict: a failure, unless a waiver names the case. Returns true when the case was within budget.
func _check(case_key: String, value: float, limit: float, unit: String) -> bool:
	if value <= limit + EPS_DEG:
		return true
	if waivers.covers(case_key):
		print("[MOTION] waived %s: %.3f %s over the limit %.3f -- %s" % [case_key, value, unit, limit, waivers.reason(case_key)])
		return false
	fail("%s: camera %.3f %s (limit %.3f)" % [case_key, value, unit, limit])
	return false


func _hit(severity: int) -> HitResult:
	var info: HitInfo = hit_info(10.0, 10.0, Enums.BodyPart.TORSO)
	info.severity = severity
	info.attacker_id = &"budget"
	info.point = player.camera.global_position + player.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.severity = severity
	result.damage_dealt = 10.0
	player.apply_hit(info, result)
	return result


# --- 1. the kick of every move ----------------------------------------------------------------------------------------------------

## The kick a source of `kick_deg` leaves on the camera: the real CameraKick with the real feel, from rest, the largest axis in degrees.
func _kick_peak(feel: CombatFeel, kick_deg: Vector3, scale_by: float) -> float:
	var k: CameraKick = CameraKick.new(feel.kick_stiffness, feel.kick_damping, feel.kick_max_deg)
	k.impulse(kick_deg, scale_by)
	var peak: float = 0.0
	for i: int in range(180):
		var p: Vector3 = k.tick(1.0 / rules.sample_hz)
		peak = maxf(peak, rad_to_deg(maxf(maxf(absf(p.x), absf(p.y)), absf(p.z))))
	return peak


func test_kick_of_every_move_and_blow_within_budget() -> void:
	var feel: CombatFeel = load(FpRig.FEEL_PATH) as CombatFeel
	var limit: float = rules.camera_kick_max_deg
	assert_true(feel.kick_max_deg <= limit, "the spring's own clamp (%.2f deg) is within the budget (%.2f)" % [feel.kick_max_deg, limit])
	var worst: float = 0.0
	var worst_id: String = ""
	var count: int = 0
	var seen: Dictionary[String, bool] = {}
	# every weapon: the kicks of each of its moves with the weapon's own profile (MeleeProfile: heavy windup kick, shake_mult)
	for wid: StringName in CombatArena.WEAPON_IDS:
		var weapon: WeaponDef = Content.weapon(wid)
		var profile: MeleeProfile = MeleeProfile.for_weapon(wid)
		var sources: Dictionary[String, float] = {"%s:windup_heavy" % wid: _kick_peak(feel, profile.windup_kick_heavy, 1.0)}
		for mid: StringName in weapon.move_ids:
			var mv: MoveDef = Content.get_def(mid) as MoveDef
			if mv == null:
				continue
			seen[String(mid)] = true
			count += 1
			var nominal: float = maxf(maxf(absf(mv.camera_kick.x), absf(mv.camera_kick.y)), absf(mv.camera_kick.z))
			_check("kick:%s:nominal" % mid, nominal, limit, "deg")
			# the swing, a landed blow of the heaviest weight with the weapon's shake_mult (player_combat 709), a wall bounce (608), a parried and a blocked blow
			sources["%s:swing" % mid] = _kick_peak(feel, mv.camera_kick, feel.kick_swing_frac)
			sources["%s:hit" % mid] = _kick_peak(feel, mv.camera_kick, feel.kick_hit_frac * feel.weight_max * profile.shake_mult)
			sources["%s:wall" % mid] = _kick_peak(feel, mv.camera_kick * -0.8, feel.wall_kick_frac * feel.weight_max)
			sources["%s:parried" % mid] = _kick_peak(feel, mv.camera_kick * -1.0, feel.kick_hit_frac)
			sources["%s:blocked" % mid] = _kick_peak(feel, mv.camera_kick, feel.kick_hit_frac * feel.blocked_kick_frac)
		for src: String in sources:
			var v: float = sources[src]
			_check("kick:%s" % src, v, limit, "deg")
			if v > worst:
				worst = v
				worst_id = src
	# moves no weapon lists still count
	for f: String in DirAccess.get_files_at("res://content/moves"):
		if f.begins_with("mv_") and f.ends_with(".tres") and not seen.has(f.get_basename()):
			var mv2: MoveDef = load("res://content/moves/" + f) as MoveDef
			count += 1
			_check("kick:%s:nominal" % f.get_basename(), maxf(maxf(absf(mv2.camera_kick.x), absf(mv2.camera_kick.y)), absf(mv2.camera_kick.z)), limit, "deg")
			_check("kick:%s:hit" % f.get_basename(), _kick_peak(feel, mv2.camera_kick, feel.kick_hit_frac * feel.weight_max), limit, "deg")
	assert_true(count >= 20, "moves found: %d" % count)
	# the guard and the ranged weapons: read from the tuning
	var ranged: RangedTuning = load("res://content/rules/ranged.tres") as RangedTuning
	var fixed: Dictionary[String, Vector3] = {
		"block": feel.block_kick, "parry": feel.parry_kick, "charge_full": feel.charge_full_kick, "bow": ranged.kick_bow, "crossbow": ranged.kick_crossbow, "throw": ranged.kick_throw,
		"stab": ranged.kick_stab, "arrow_hit": ranged.hit_kick,
	}
	for src: String in fixed:
		var v: float = _kick_peak(feel, fixed[src], 1.0)
		_check("kick:fixed:%s" % src, v, limit, "deg")
		worst = maxf(worst, v)
	print("[MOTION] camera kick: %d moves, worst %.2f deg (%s), budget %.2f deg" % [count, worst, worst_id, limit])
	for k: String in waivers.unused_matching("kick:"):
		fail("unused waiver %s" % k)


## The kicks the player's own states and a shove throw, measured on the real Player: being hurt at each severity, stagger, knock-down, the
## shove that lands (player_combat 951). Their values are in the states, not in a tuning: read them from the camera.
func test_being_hit_kicks_the_camera_within_budget() -> void:
	await _world()
	var worst: float = 0.0
	for severity: int in [1, 2, 3]:
		rig.settle(60)
		_hit(severity)
		var peak: float = _peak(90)
		worst = maxf(worst, peak)
		_check("hit:severity_%d" % severity, peak, rules.camera_kick_max_deg, "deg")
	rig.settle(60)
	player.wounds.stagger_for(0.8)
	var stag: float = _peak(70)
	_check("hit:stagger", stag, rules.camera_kick_max_deg, "deg")
	rig.settle(30)
	player.request_state(PlayerFsm.Id.DOWN)
	var down: float = _peak(70)
	_check("hit:knockdown", down, rules.camera_kick_max_deg, "deg")
	player.request_state(PlayerFsm.Id.FREE)
	rig.settle(30)
	var victim: CombatActor = spawn(&"en_dummy", player.global_position + Vector3(0.0, 0.0, -0.9))
	await frames(2)
	var shove: Array[StringName] = [InputActions.SHOVE]
	rig.step(rig.cmd(shove, shove))
	var shoved: float = _peak(60)
	_check("hit:shove_landed", shoved, rules.camera_kick_max_deg, "deg")
	print("[MOTION] camera while being hit: worst %.2f deg, stagger %.2f, knockdown %.2f, shove %.2f (budget %.2f)" % [worst, stag, down, shoved, rules.camera_kick_max_deg])
	if is_instance_valid(victim):
		victim.queue_free()
	for k: String in waivers.unused_matching("hit:"):
		fail("unused waiver %s" % k)


# --- 2. aimed: no camera rotation -------------------------------------------------------------------------------------------------

func _aimed_case(weapon_index: int, name_of: String) -> void:
	var limit: float = rules.camera_aimed_rot_max_deg
	var hold: Array[StringName] = [InputActions.BLOCK]
	# fire
	rig.equip(weapon_index)
	rig.settle(60)
	var peak: float = 0.0
	if weapon_index == 5:                     # bow: draw with attack held, steady with block held, loose by letting go
		var both: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
		rig.step(rig.cmd(both, MotionPlayerRig.ATTACK))
		peak = maxf(peak, _peak(80, rig.cmd(both)))
		peak = maxf(peak, _peak(40, rig.cmd(hold)))
	else:                                     # crossbow: wind, then loose
		rig.step(rig.cmd(MotionPlayerRig.ATTACK, MotionPlayerRig.ATTACK))
		peak = maxf(peak, _peak(200, rig.cmd(hold)))
		rig.step(rig.cmd(hold + MotionPlayerRig.ATTACK, MotionPlayerRig.ATTACK))
		peak = maxf(peak, _peak(40, rig.cmd(hold)))
	assert_true(player.combat.ranged.shots_fired >= 1 or player.combat.ranged.loaded or weapon_index == 5, "%s fired or loaded" % name_of)
	_check("aimed:%s:fire" % name_of, peak, limit, "deg")
	# a blow taken while the weapon is raised
	rig.settle(60)
	if weapon_index == 5:
		var both2: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
		rig.step(rig.cmd(both2, MotionPlayerRig.ATTACK))
		rig.steps(80, rig.cmd(both2))
	else:
		rig.step(rig.cmd(hold, hold))
		rig.steps(10, rig.cmd(hold))
	_hit(1)
	var peak_hit: float = _peak(80, rig.cmd(hold))
	_check("aimed:%s:hit" % name_of, peak_hit, limit, "deg")
	rig.settle(60)


func test_aimed_bow_and_crossbow_add_no_camera_rotation() -> void:
	await _world()
	player.combat.set_loadout(CombatArena.loadout(), 4)
	_aimed_case(5, "bow")
	player.set_look(0.0, 0.0)
	_aimed_case(6, "crossbow")
	for prefix: String in ["aimed:bow", "aimed:crossbow"]:
		for k: String in waivers.unused_matching(prefix):
			fail("unused waiver %s" % k)


func test_aimed_with_wounds_adds_no_camera_sway() -> void:
	await _world()
	var hold: Array[StringName] = [InputActions.BLOCK]
	rig.equip(5)
	rig.settle(60)
	var worst: float = 0.0
	for points: int in [2, 4, 6]:
		Game.state.player.wound_points = points
		var both: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
		rig.step(rig.cmd(both, MotionPlayerRig.ATTACK))
		var peak: float = _peak(80, rig.cmd(both))
		peak = maxf(peak, _peak(10, rig.cmd(hold)))
		worst = maxf(worst, peak)
		_check("aimed:wounded_%d:sway" % points, peak, rules.camera_aimed_rot_max_deg, "deg")
		rig.settle(60)
	Game.state.player.wound_points = 0
	print("[MOTION] aimed with wounds: worst camera rotation %.3f deg (limit %.3f)" % [worst, rules.camera_aimed_rot_max_deg])
	for k: String in waivers.unused_matching("aimed:wounded"):
		fail("unused waiver %s" % k)


# --- 3. every camera effect scales with its setting ---------------------------------------------------------------------------------

func _walk_peaks(frames_n: int) -> Vector2:
	var peak_y: float = 0.0
	var peak_roll: float = 0.0
	var forward: PlayerCommand = rig.cmd(MotionPlayerRig.NONE, MotionPlayerRig.NONE, Vector2(0.0, 1.0))
	for i: int in range(frames_n):
		rig.step(forward)
		peak_y = maxf(peak_y, absf(player.head_motion.offset.y))
		peak_roll = maxf(peak_roll, absf(rad_to_deg(player.head_motion.roll)))
	return Vector2(peak_y, peak_roll)


func test_head_bob_scales_with_its_setting() -> void:
	await _world()
	var full: Vector2 = Vector2.ZERO
	var half: Vector2 = Vector2.ZERO
	var off: Vector2 = Vector2.ZERO
	for setting: int in [2, 1, 0]:
		Settings.head_bob = setting
		rig.settle(60)
		var m: Vector2 = _walk_peaks(150)
		rig.settle(40)
		match setting:
			2:
				full = m
			1:
				half = m
			0:
				off = m
	assert_true(full.x > 0.002, "full head bob moves the head: %.4f m" % full.x)
	assert_true(off.x < 0.0005 and off.y < 0.01, "head bob Off removes it: %.5f m, %.4f deg" % [off.x, off.y])
	assert_true(absf(half.x / maxf(full.x, 0.0001) - 0.5) < 0.1, "Reduced is half of Full: %.3f" % (half.x / maxf(full.x, 0.0001)))
	print("[MOTION] head bob: full %.4f m / %.3f deg, reduced %.4f m, off %.5f m" % [full.x, full.y, half.x, off.x])


## Finds a Settings property for a camera effect (by name part).
func _setting_for(part: String) -> String:
	for info: Dictionary in Settings.get_property_list():
		var n: String = info["name"]
		if n.contains(part):
			return n
	return ""


func test_kick_and_shake_have_a_setting_or_are_reported_missing() -> void:
	await _world()
	for effect: String in ["kick", "shake"]:
		var setting: String = _setting_for(effect)
		var key: String = "setting:camera_%s" % effect
		if setting != "":
			if waivers.covers(key):
				pass
			fail("Settings.%s exists: extend this test to measure %s against it (and delete the waiver %s)" % [setting, effect, key])
		elif waivers.covers(key):
			print("[MOTION] MISSING SETTING camera %s -- %s" % [effect, waivers.reason(key)])
		else:
			fail("no setting scales the camera %s (task AN-9): add the waiver %s once it is reported" % [effect, key])
	# without a setting, at least the tuning at 0 removes the effect
	var feel: CombatFeel = player.combat.feel
	var dead_kick: CameraKick = CameraKick.new(feel.kick_stiffness, feel.kick_damping, 0.0)
	dead_kick.impulse(Vector3(5.0, 2.0, 2.0), 1.0)
	var peak: float = 0.0
	for i: int in range(60):
		peak = maxf(peak, dead_kick.tick(1.0 / 60.0).length())
	assert_almost(peak, 0.0, 0.00001, "kick with its clamp at 0 deg leaves no rotation")
	var zero_impulse: CameraKick = CameraKick.new(feel.kick_stiffness, feel.kick_damping, feel.kick_max_deg)
	zero_impulse.impulse(Vector3(5.0, 2.0, 2.0), 0.0)
	assert_true(zero_impulse.is_still(), "kick scaled by 0 leaves no motion")
	_hit(3)
	var tuning: WoundTuning = player.wounds.tuning
	var saved_sway: Array[float] = tuning.sway_deg.duplicate()
	var saved_tilt: Array[float] = tuning.tilt_deg.duplicate()
	Game.state.player.wound_points = 6
	var wounded: float = 0.0
	for i: int in range(120):
		rig.step()
		wounded = maxf(wounded, player.wounds.sway_rotation().length())
	tuning.sway_deg = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	tuning.tilt_deg = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var scaled: float = 0.0
	for i: int in range(120):
		rig.step()
		scaled = maxf(scaled, player.wounds.sway_rotation().length())
	tuning.sway_deg = saved_sway
	tuning.tilt_deg = saved_tilt
	Game.state.player.wound_points = 0
	assert_true(wounded > 0.0, "a wounded body sways (%.5f rad): the test measures something" % wounded)
	assert_almost(scaled, 0.0, 0.00001, "shake with its tuning at 0 leaves no sway")
