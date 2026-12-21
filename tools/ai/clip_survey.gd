extends Node
## Developer survey: for an archetype (env SV_ARCH, default arch_watchman) every clip of its library, measured at the held weapon's tip:
## peak speed, the biggest one-tick speed jump (a pop) and the reach. Filter with SV_PREFIX (comma separated clip name starts).

func _env(name: String, fallback: String) -> String:
	var v: String = OS.get_environment(name)
	return v if v != "" else fallback


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules: MotionRules = load("res://content/moves/motion_rules.tres") as MotionRules
	var lint: MotionLint = MotionLint.new(rules, load("res://content/moves/combat_feel.tres") as CombatFeel)
	var arch: ArchetypeDef = load("res://content/actors/%s.tres" % _env("SV_ARCH", "arch_watchman")) as ArchetypeDef
	var prefixes: PackedStringArray = OS.get_environment("SV_PREFIX").split(",", false)
	var packed: PackedScene = lint.body_scene(arch)
	if packed == null:
		print("[SV] %s has no body" % arch.id)
		get_tree().quit()
		return
	var root: Node = packed.instantiate()
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var lib: AnimationLibrary = lint.library_of(arch, root)
	var bone: int = skeleton.find_bone(arch.hand_bone)
	var tip: Vector3 = WeaponTip.of(arch)
	for c: StringName in lib.get_animation_list():
		var ok: bool = prefixes.is_empty()
		for p: String in prefixes:
			ok = ok or String(c).begins_with(p)
		if not ok:
			continue
		var anim: Animation = lib.get_animation(c)
		var n: int = maxi(int(anim.length * 60.0), 4)
		var pts: PackedVector3Array = WindupProfile.hand_points(skeleton, bone, anim, anim.length, n, tip)
		var dt: float = anim.length / float(n)
		var vmax: float = 0.0
		var at: int = 0
		var jump: float = 0.0
		var jat: int = 0
		var prev: float = 0.0
		var back: float = 0.0
		for i: int in range(1, n + 1):
			var v: float = pts[i].distance_to(pts[i - 1]) / dt
			if v > vmax:
				vmax = v
				at = i
			if i > 1 and absf(v - prev) > jump:
				jump = absf(v - prev)
				jat = i
			prev = v
		for i: int in range(0, at):
			back = maxf(back, pts[i].distance_to(pts[at]))
		if OS.get_environment("SV_TRACE") == String(c):
			for i: int in range(1, n + 1, 2):
				print("[SV] %s t=%.2f v=%.1f y=%.2f z=%.2f" % [c, anim.length * float(i) / float(n), pts[i].distance_to(pts[i - 1]) / dt, pts[i].y, pts[i].z])
		print("[SV] %s len=%.2f peak=%.1f@%.2f jump=%.1f@%.2f reach_before_peak=%.0fcm" % [c, anim.length, vmax, anim.length * float(at) / float(n), jump, anim.length * float(jat) / float(n), back * 100.0])
	root.free()
	get_tree().quit()
