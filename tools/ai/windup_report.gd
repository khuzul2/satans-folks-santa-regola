extends Node
## Developer report: for every enemy AttackDef the windup profile (WindupProfile) and the lint findings.
## Run: python tools/gd.py tool res://tools/ai/windup_report.tscn

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules: MotionRules = load("res://content/moves/motion_rules.tres") as MotionRules
	var feel: CombatFeel = load("res://content/moves/combat_feel.tres") as CombatFeel
	var lint: MotionLint = MotionLint.new(rules, feel)
	var dir: DirAccess = DirAccess.open("res://content/actors")
	var names: PackedStringArray = dir.get_files()
	names.sort()
	for n: String in names:
		if not (n.begins_with("arch_") and n.ends_with(".tres")):
			continue
		var arch: ArchetypeDef = load("res://content/actors/" + n) as ArchetypeDef
		var list: Array[AttackDef] = arch.attacks.duplicate()
		if arch.unarmed_attack != null:
			list.append(arch.unarmed_attack)
		for atk: AttackDef in list:
			var travel: float = lint.hand_travel(arch, atk)
			var pts: PackedVector3Array = lint._last_points
			var hit: float = lint._last_hit
			var apex: float = lint._last_apex
			var prof: WindupProfile = WindupProfile.build(atk.windup_s, hit, apex, rules, arch.hold_drift)
			var speeds: PackedFloat32Array = PackedFloat32Array()
			var peak_i: int = 0
			var peak_v: float = 0.0
			for i: int in range(1, pts.size()):
				var v: float = pts[i].distance_to(pts[i - 1]) / (hit / float(WindupProfile.SAMPLES))
				if v > peak_v:
					peak_v = v
					peak_i = i
			var fnd: Array[Dictionary] = lint.check_attack(arch, atk)
			var rules_hit: PackedStringArray = PackedStringArray()
			for f: Dictionary in fnd:
				rules_hit.append(str(f["rule"]))
			if OS.get_environment("WR_PATHS") != "":
				var line: String = ""
				for i: int in range(0, pts.size(), 4):
					var sp: float = pts[i].distance_to(pts[maxi(i - 1, 0)]) / (hit / float(WindupProfile.SAMPLES))
					line += " %.2f:(%.2f,%.2f,%.2f)%.1f" % [hit * float(i) / float(WindupProfile.SAMPLES), pts[i].x, pts[i].y, pts[i].z, sp]
				print("[WP] %s/%s%s" % [arch.id, atk.id, line])
			print("[WR] %s/%s clip=%s W=%.2f hit=%.2f-%.2f peak=%.2f@%.1fm/s apex=%.2f travel=%.0fcm peak@%.2f(%.1fm/s) ease=%.2f@%.1fx hold=%.2f strike=%.2f@%.1fx cue=%s %s" % [arch.id, atk.id, atk.clip, atk.windup_s, hit, lint._last_end, lint._last_peak, lint._last_peak_mps, apex, travel * 100.0, hit * float(peak_i) / float(WindupProfile.SAMPLES), peak_v, prof.ease_s, prof.ease_mean_speed(), prof.hold_s, prof.strike_s, prof.strike_speed(), str(atk.start_cue != &"" or arch.cue_attack != &""), ",".join(rules_hit)])
	get_tree().quit(0)
