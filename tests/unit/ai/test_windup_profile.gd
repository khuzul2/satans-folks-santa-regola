extends TestCase
## AN-6: the shape of an enemy windup (WindupProfile): ease into the apex, hold, strike fast, the blow lands at windup_s.
## Also the content rule: every AttackDef of every archetype passes the telegraph rules of MotionLint (except the waived AN-13 clip cases).

const SHAPES: Array[Vector3] = [Vector3(0.5, 0.45, 0.3), Vector3(0.8, 0.8, 0.7), Vector3(0.45, 0.9, 0.5), Vector3(0.62, 0.35, 0.2), Vector3(1.0, 0.6, 0.5)]   # windup, hit, apex


func _rules() -> MotionRules:
	return load("res://content/moves/motion_rules.tres") as MotionRules


func test_the_clip_lands_on_its_hit_exactly_at_windup() -> void:
	for s: Vector3 in SHAPES:
		var p: WindupProfile = WindupProfile.build(s.x, s.y, s.z, _rules())
		assert_almost(p.clip_time(0.0), 0.0, 0.0001)
		assert_almost(p.clip_time(s.x), s.y, 0.0001, "hit at %.2f" % s.x)
		assert_almost(p.ease_s + p.hold_s + p.strike_s, s.x, 0.0001, "the three phases fill the windup")


func test_it_never_runs_backwards_and_holds_at_the_apex() -> void:
	var r: MotionRules = _rules()
	for s: Vector3 in SHAPES:
		var p: WindupProfile = WindupProfile.build(s.x, s.y, s.z, r)
		var last: float = -1.0
		var t: float = 0.0
		while t <= s.x:
			var c: float = p.clip_time(t)
			assert_true(c >= last - 0.000001, "monotonic at %.3f" % t)
			last = c
			t += 0.004
		assert_true(p.hold_s >= r.enemy_hold_min_s - 0.0001, "hold %.3f s" % p.hold_s)
		var moved: float = p.clip_time(p.ease_s + p.hold_s) - p.clip_time(p.ease_s)
		var most: float = minf(WindupProfile.CREEP_CLIP_S, WindupProfile.CREEP_SPEED * p.hold_s) + 0.0001       # a moving hold: a slow drift
		assert_true(moved <= most, "the clip advances at most %.3f s during the hold, got %.4f" % [most, moved])
		assert_almost(p.clip_time(p.ease_s + p.hold_s * 0.5), p.apex_s, 0.011, "the hold sits on the apex")


func test_it_eases_in_and_strikes_fast() -> void:
	for s: Vector3 in SHAPES:
		var p: WindupProfile = WindupProfile.build(s.x, s.y, s.z, _rules())
		var mid: float = p.speed_at(p.ease_s * 0.5, 0.016)
		var start: float = p.speed_at(0.0, 0.016)
		var near_top: float = p.speed_at(p.ease_s - 0.02, 0.016)
		assert_true(near_top < mid * 0.3, "slow in: %.2f at the top against %.2f midway" % [near_top, mid])
		assert_true(start < mid * 0.3, "slow out of the guard: %.2f at the start against %.2f midway" % [start, mid])
		var strike: float = p.speed_at(s.x - 0.016, 0.016)       # it gathers speed; at the hit window it has it
		assert_true(strike >= 1.0 - 0.001, "the strike is not slower than the clip: %.2f" % strike)


func test_the_clip_speed_never_steps() -> void:
	for s: Vector3 in SHAPES:
		var p: WindupProfile = WindupProfile.build(s.x, s.y, s.z, _rules())
		var last: float = 0.0
		var t: float = 0.0
		var top: float = maxf(p.strike_speed(), p.ease_peak_speed())
		while t <= s.x:
			var v: float = p.speed_at(t, 0.001)
			# the strike's smooth rise is the steepest thing: its slope is at most 1.5 times the rise over its time
			var limit: float = maxf(1.5 * top / (WindupProfile.STRIKE_ACCEL_SHARE * p.strike_s), PI * p.ease_peak_speed() / p.ease_s) * 0.001 + 0.01
			assert_true(t == 0.0 or absf(v - last) <= limit, "speed step at %.3f: %.3f to %.3f" % [t, last, v])
			last = v
			t += 0.001


func test_apex_is_the_back_of_the_strike() -> void:
	# a hand that rises to y = 1 at 0.5 s of 1.0 s, then drops (the strike): the apex is the top
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in range(WindupProfile.APEX_SAMPLES + 1):
		var u: float = float(i) / float(WindupProfile.APEX_SAMPLES)
		pts.append(Vector3(0.0, sin(minf(u, 0.5) * PI) if u <= 0.5 else maxf(1.0 - (u - 0.5) * 8.0, -1.0), 0.0))
	var apex: float = WindupProfile.apex_of(pts, 1.0, 0.8)
	assert_almost(apex, 0.5, 0.05, "the raised hand")


func test_every_attack_of_every_archetype_has_a_held_telegraph() -> void:
	var lint: MotionLint = MotionLint.new(_rules(), load("res://content/moves/combat_feel.tres") as CombatFeel)
	var dir: DirAccess = DirAccess.open("res://content/actors")
	var checked: int = 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tools/validate/content_waivers.json"))
	var all_waivers: Dictionary = parsed
	var waived: Dictionary = all_waivers["motion"]
	for n: String in dir.get_files():
		if not (n.begins_with("arch_") and n.ends_with(".tres")):
			continue
		var arch: ArchetypeDef = load("res://content/actors/" + n) as ArchetypeDef
		var list: Array[AttackDef] = arch.attacks.duplicate()
		if arch.unarmed_attack != null:
			list.append(arch.unarmed_attack)
		for atk: AttackDef in list:
			var found: Array[Dictionary] = lint.check_attack(arch, atk)
			for f: Dictionary in found:
				if waived.has("%s:%s" % [f["id"], f["rule"]]):    # the clip-content cases handed to AN-13 (content_waivers.json)
					continue
				fail("%s: %s" % [f["rule"], f["detail"]])
			checked += 1
	assert_true(checked >= 30, "checked %d attacks" % checked)


func test_the_lint_flags_a_windup_that_cannot_hold() -> void:
	var lint: MotionLint = MotionLint.new(_rules(), load("res://content/moves/combat_feel.tres") as CombatFeel)
	var snap: WindupProfile = WindupProfile.build(0.3, 0.9, 0.5, _rules())
	var rules_hit: Array[String] = []
	for f: Dictionary in lint.check_profile("x", snap):
		rules_hit.append(str(f["rule"]))
	assert_true(rules_hit.has("attack_ease_in"), "a 0.3 s windup over a 0.5 s raise is a snap: %s" % str(rules_hit))
	var crawl: WindupProfile = WindupProfile.build(0.8, 0.14, 0.14, _rules())
	rules_hit.clear()
	for f: Dictionary in lint.check_profile("y", crawl):
		rules_hit.append(str(f["rule"]))
	assert_true(rules_hit.has("attack_ease_speed"), "a 0.14 s raise stretched over 0.5 s crawls: %s" % str(rules_hit))


func test_the_peak_is_the_last_fast_burst_not_a_faster_raise() -> void:
	# a raise at 10 m/s (0.1 s), a still stretch, then the blow at 8 m/s: the peak is the blow
	var pts: PackedVector3Array = PackedVector3Array()
	var y: float = 0.0
	var n: int = WindupProfile.APEX_SAMPLES
	for i: int in range(n + 1):
		var u: float = float(i) / float(n)
		var v: float = 10.0 if u > 0.1 and u < 0.2 else (8.0 if u > 0.6 and u < 0.7 else 0.0)
		y += v * (1.0 / float(n))
		pts.append(Vector3(0.0, y, 0.0))
	var peak: float = WindupProfile.peak_of(pts, 1.0)
	assert_true(peak > 0.55 and peak < 0.75, "the blow at 0.6 to 0.7 s, got %.2f" % peak)


func test_the_lint_reads_the_wolfs_profile_too() -> void:
	var lint: MotionLint = MotionLint.new(_rules(), load("res://content/moves/combat_feel.tres") as CombatFeel)
	var arch: ArchetypeDef = load("res://content/actors/arch_wolf.tres") as ArchetypeDef
	var atk: AttackDef = (arch.attacks[0] as AttackDef).duplicate() as AttackDef
	atk.windup_s = 0.2
	var seen: Array[String] = []
	for f: Dictionary in lint.check_attack(arch, atk):
		seen.append(str(f["rule"]))
	assert_true(seen.has("attack_ease_in"), "a 0.2 s wolf windup cannot ease in: %s" % str(seen))
