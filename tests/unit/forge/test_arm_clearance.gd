extends TestCase
## Fighters' forearms and hands stay out of their own bodies in every clip they wear (tools/import/arm_clearance.gd). After a new body or clip:
## godot --headless --path . res://tools/import/enemy_clip_libraries.tscn -- --arms

const HZ: float = 20.0
const IN_BODY_M: float = 0.05          # a forearm's axis this deep in the cloth still shows its sleeve


func test_no_arm_runs_through_its_own_body() -> void:
	var seen: Dictionary[String, bool] = {}
	for f: String in DirAccess.get_files_at("res://content/actors/"):
		if not f.begins_with("arch_") or not f.ends_with(".tres"):
			continue
		var arch: ArchetypeDef = load("res://content/actors/" + f) as ArchetypeDef
		if arch.clip_library.is_empty():
			continue
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		for path: String in arch.model_candidates:
			var b: ArmClearance.Body = ArmClearance.measure((Engine.get_main_loop() as SceneTree).root, path)
			assert_true(b.front.size() > 300, "%s has a front" % path.get_file())
			for clip: StringName in ArmClearance.clips_of(arch):
				if lib.has_animation(clip):
					_look(b, lib.get_animation(clip), "%s in %s" % [path.get_file().get_basename(), clip])
					seen[path] = true
			b.skeleton.free()
	assert_true(seen.size() > 20, "%d bodies looked at" % seen.size())


func _look(b: ArmClearance.Body, anim: Animation, what: String) -> void:
	var worst: float = 0.0
	var at_s: float = 0.0
	for k: int in range(ceili(anim.length * HZ)):
		for side: String in ArmClearance.SIDES:
			var p: ArmClearance.Pose = ArmClearance.pose_at(b.skeleton, anim, k / HZ, side)
			for n: int in range(ArmClearance.SAMPLES):
				var at: Vector3 = p.elbow.lerp(p.wrist, float(n) / float(ArmClearance.SAMPLES - 2))
				var deep: float = ArmClearance.push_out(b, p.trunk, at, side).w - ArmClearance.LIMB_M
				if deep > worst:
					worst = deep
					at_s = k / HZ
	assert_true(worst < IN_BODY_M, "%s: an arm %.0f cm in the body at %.2f s" % [what, worst * 100.0, at_s])
