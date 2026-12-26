class_name BlowDump
extends Node
## What tools/forge/enemy_blows.py needs to know of the game, per archetype: the rest skeleton of its body, where the weapon sits in the hand
## bone, the guard the blows start from and end in (first frame of the fighting stance, or of the idle clip where a body has none), and the clips it has now, sampled at 60 Hz to compare with.
## Run: godot --headless --path . res://tools/import/blow_dump.tscn -- --out=<folder outside the repository>

const ARCHETYPES: PackedStringArray = ["villager", "brigand", "elite_brigand", "zealot", "watchman", "penitent", "revived", "struck", "thrall", "sister", "cross_bearer", "demon", "elite_revived", "elite_struck"]

## The clips of the libraries whose leaps enemy_blows.py takes out (its `calmed`): they are not the ones the archetype names any more.
const CALMED: Dictionary[String, PackedStringArray] = {
	"villager": ["Zombie_Scratch", "Hit_Knockback", "Hit_Head"], "watchman": ["Pole_Thrust"], "zealot": ["Pole_Thrust"], "brigand": ["Brigand_Thrust"], "sister": ["Zombie_Scratch", "Melee_Hook"],
	"thrall": ["Zombie_Scratch"], "penitent": ["Penitent_Flail", "Penitent_Slam"], "revived": ["Revived_Smite"], "struck": ["Struck_Flail"], "demon": ["Demon_Smash"],
	"cross_bearer": ["Cross_Sweep", "Cross_Topple", "Cross_Attack"], "elite_revived": ["Sword_Attack", "Revived_Smite", "Pole_Thrust"], "elite_struck": ["Struck_Chain", "Struck_Slam", "Struck_Bite"]}


func _ready() -> void:
	var out: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if out == "" or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("usage: -- --out=<folder>")
		get_tree().quit(1)
		return
	var lint: MotionLint = MotionLint.new(load("res://content/moves/motion_rules.tres") as MotionRules, load("res://content/moves/combat_feel.tres") as CombatFeel)
	for id: String in ARCHETYPES:
		var arch: ArchetypeDef = load("res://content/actors/arch_%s.tres" % id) as ArchetypeDef
		var root: Node3D = lint.body_scene(arch).instantiate() as Node3D
		var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var library: AnimationLibrary = lint.library_of(arch, root)
		var data: Dictionary = _skeleton(skeleton)
		var place: Transform3D = ActorGrip.weapon_place_in_clip(arch)
		data["place"] = {"x": _v(place.basis.x), "y": _v(place.basis.y), "z": _v(place.basis.z), "at": _v(place.origin)}
		data["tip"] = _v(WeaponTip.of(arch))
		var clips: Dictionary = {"idle": _sample(library.get_animation(arch.clips[&"idle"]))}
		clips["guard"] = _sample(library.get_animation(arch.clips[&"guard"])) if arch.clips.has(&"guard") else clips["idle"]
		for atk: AttackDef in arch.attacks:
			clips[String(atk.clip)] = _sample(library.get_animation(atk.clip))
		if arch.unarmed_attack != null:
			clips[String(arch.unarmed_attack.clip)] = _sample(library.get_animation(arch.unarmed_attack.clip))
		for old: String in CALMED.get(id, PackedStringArray()):
			clips[old] = _sample(library.get_animation(old))
		data["clips"] = clips
		var f: FileAccess = FileAccess.open(out.path_join(id + ".json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(data))
		f.close()
		root.free()
	print("[BLOWDUMP] done archetypes=", ARCHETYPES.size())
	get_tree().quit(0)


func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _skeleton(skeleton: Skeleton3D) -> Dictionary:
	var to_root: Transform3D = skeleton.transform
	var up: Node = skeleton.get_parent()
	while up is Node3D:
		to_root = (up as Node3D).transform * to_root
		up = up.get_parent()
	var bones: Array = []
	for i: int in range(skeleton.get_bone_count()):
		var rest: Transform3D = skeleton.get_bone_rest(i)
		var q: Quaternion = rest.basis.get_rotation_quaternion()
		bones.append({"n": skeleton.get_bone_name(i), "p": skeleton.get_bone_parent(i), "q": [q.w, q.x, q.y, q.z], "t": _v(rest.origin)})
	return {"scale": to_root.basis.get_scale().y, "bones": bones}


func _sample(anim: Animation) -> Dictionary:
	var tracks: Dictionary = {}
	var frames: int = roundi(anim.length * 60.0) + 1
	for i: int in range(anim.get_track_count()):
		var bone: String = String(anim.track_get_path(i).get_concatenated_subnames())
		var values: Array = []
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			for k: int in range(frames):
				var q: Quaternion = anim.rotation_track_interpolate(i, minf(k / 60.0, anim.length))
				values.append([q.w, q.x, q.y, q.z])
			tracks["r:" + bone] = values
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == "pelvis":
			for k: int in range(frames):
				values.append(_v(anim.position_track_interpolate(i, minf(k / 60.0, anim.length))))
			tracks["p:pelvis"] = values
	var hit: Array = [anim.get_marker_time(&"hit_start"), anim.get_marker_time(&"hit_end")] if anim.has_marker(&"hit_start") else []
	return {"len": anim.length, "tracks": tracks, "hit": hit}
