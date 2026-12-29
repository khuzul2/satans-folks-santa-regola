extends TestCase
## The authored blows of the human enemies (tools/forge/enemy_blows.py): they are in the libraries beside every clip that was there, start and
## end in the body's guard, and each archetype has kinds of blows that differ: no clip twice, no blow over half of the choices.

const DIR: String = "res://assets/forged/characters/clips/"
const ARCHETYPES: Dictionary[String, int] = {"villager": 3, "brigand": 4, "elite_brigand": 4, "zealot": 3, "watchman": 3}      # archetype -> least number of blows
const GUARD_DEG: float = 0.5
const GUARD_M: float = 0.002


func _library(set_name: String) -> AnimationLibrary:
	return load(DIR + set_name + "_clips.res") as AnimationLibrary


func _sets() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for f: String in DirAccess.get_files_at(DIR):
		if f.ends_with("_blows.json"):
			out.append(f.trim_suffix("_blows.json"))
	return out


func test_the_libraries_hold_the_blows_and_every_clip_of_the_other_sources() -> void:
	var sets: PackedStringArray = _sets()
	assert_true(sets.size() >= 1, "no authored blows")
	for set_name: String in sets:
		var shared: bool = set_name == "shared"          # those clips go into the library of every body
		var lib: AnimationLibrary = load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary if shared else _library(set_name)
		var wanted: int = 0
		for source: String in ["_clips.json", "_recorded.json", "_stance.json", "_blows.json", "_held.json", "_burial.json"]:
			if not FileAccess.file_exists(DIR + set_name + source):
				continue
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + set_name + source))
			var clips: Dictionary = data["clips"]
			for clip: String in clips:
				wanted += 1
				assert_true(lib.has_animation(clip), "%s is missing from the %s library" % [clip, set_name])
		if not shared:
			assert_eq(lib.get_animation_list().size(), wanted, "clips in the %s library" % set_name)


func test_a_blow_starts_and_ends_in_the_guard() -> void:
	for id: String in ARCHETYPES:
		var arch: ArchetypeDef = load("res://content/actors/arch_%s.tres" % id) as ArchetypeDef
		var lib: AnimationLibrary = _library(arch.clip_library.get_file().trim_suffix("_clips.res"))
		var idle: StringName = arch.clips.get(&"guard", arch.clips[&"idle"])        # the fighting stance, for a body that has one
		var shared: AnimationLibrary = load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary
		var guard: Animation = lib.get_animation(idle) if lib.has_animation(idle) else shared.get_animation(idle)
		var blows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + arch.clip_library.get_file().trim_suffix("_clips.res") + "_blows.json"))
		var names: Dictionary = blows["clips"]
		for atk: AttackDef in arch.attacks:
			if not names.has(String(atk.clip)):
				continue
			var anim: Animation = lib.get_animation(atk.clip)
			for at: float in [0.0, anim.length]:
				for i: int in range(anim.get_track_count()):
					var other: int = guard.find_track(anim.track_get_path(i), anim.track_get_type(i))
					if other < 0:
						continue
					if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
						var off: float = rad_to_deg(anim.rotation_track_interpolate(i, at).angle_to(guard.rotation_track_interpolate(other, 0.0)))
						assert_true(off < GUARD_DEG, "%s at %.2f s: %s is %.1f deg off the guard" % [atk.clip, at, anim.track_get_path(i), off])
					else:
						var gap: float = anim.position_track_interpolate(i, at).distance_to(guard.position_track_interpolate(other, 0.0))
						assert_true(gap < GUARD_M, "%s at %.2f s: the pelvis is %.3f m off the guard" % [atk.clip, at, gap])


func test_each_kind_of_blow_is_its_own_and_none_is_over_half_of_the_choices() -> void:
	for id: String in ARCHETYPES:
		var arch: ArchetypeDef = load("res://content/actors/arch_%s.tres" % id) as ArchetypeDef
		assert_true(arch.attacks.size() >= ARCHETYPES[id], "%s has %d blows" % [id, arch.attacks.size()])
		var mults: Array[float] = [1.0]
		for m: FightManner in arch.manners:
			mults.append(m.heavy_weight_mult)
		for mult: float in mults:
			var total: float = 0.0
			var most: float = 0.0
			for atk: AttackDef in arch.attacks:
				var w: float = atk.weight * (mult if atk.kind == Enums.MoveKind.HEAVY else 1.0)
				total += w
				most = maxf(most, w)
			assert_true(most <= total * 0.5 + 0.0001, "%s: one blow is %.0f%% of the choices (heavy weight x%.1f)" % [id, 100.0 * most / total, mult])
		var clips: Dictionary[StringName, bool] = {}
		var windups: Dictionary[float, bool] = {}
		for atk: AttackDef in arch.attacks:
			assert_true(not clips.has(atk.clip), "%s plays %s for two blows" % [id, atk.clip])
			clips[atk.clip] = true
			assert_true(not windups.has(atk.windup_s), "%s: two blows with a windup of %.2f s" % [id, atk.windup_s])
			windups[atk.windup_s] = true
			assert_true(atk.windup_s >= 0.45 and atk.windup_s <= 0.95, "%s/%s windup %.2f s" % [id, atk.id, atk.windup_s])
