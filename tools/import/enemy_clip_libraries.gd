class_name EnemyClipLibraries
extends Node
## Turns the per-creature clip sets into AnimationLibraries (task P3-E).
## Run: python tools/gd.py tool res://tools/import/enemy_clip_libraries.tscn
## Sources in assets/forged/characters/clips/, each optional:
##   <set>_clips.glb + .json   keyframed clips of tools/forge/enemy_clips.py. Sets loop modes, adds `hit_start` / `hit_end` markers from the
##                             clip's hit window and `footstep_l` / `footstep_r` markers from its step times.
##   <set>_recorded.json       recorded walks and runs of tools/forge/mocap/convert.py, added after the glb clips as looping clips with a
##                             footstep marker where each foot lands (further strides of one loop: `footstep_l_2`, ...). A recording drives
##                             no fingers: the other bones are held as in the clip named by `hands` (of this set or the shared library).
## Saves <set>_clips.res. An archetype names the .res in `clip_library`; ActorAnimator adds its clips to the shared humanoid library for
## that actor only.

const DIR: String = "res://assets/forged/characters/clips/"
const SHARED: String = "res://assets/forged/characters/humanoid_animations.res"
const TRACK_ROOT: String = "Armature/Skeleton3D:"


func _ready() -> void:
	var names: PackedStringArray = PackedStringArray()
	for f: String in DirAccess.get_files_at(DIR):
		for suffix: String in ["_clips.json", "_recorded.json"]:
			if f.ends_with(suffix) and not names.has(f.trim_suffix(suffix)):
				names.append(f.trim_suffix(suffix))
	names.sort()
	var failed: int = 0
	for set_name: String in names:
		failed += _build(set_name)
	print("[ENEMYCLIPS] sets=", names.size(), " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _build(set_name: String) -> int:
	var lib: AnimationLibrary = AnimationLibrary.new()
	if FileAccess.file_exists(DIR + set_name + "_clips.json") and not _add_keyframed(lib, set_name):
		return 1
	if FileAccess.file_exists(DIR + set_name + "_recorded.json") and not _add_recorded(lib, set_name):
		return 1
	var path: String = DIR + set_name + "_clips.res"
	var err: Error = ResourceSaver.save(lib, path)
	print("[ENEMYCLIPS] ", set_name, " clips=", lib.get_animation_list().size(), " err=", err)
	return 0 if err == OK else 1


func _add_keyframed(lib: AnimationLibrary, set_name: String) -> bool:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + set_name + "_clips.json"))
	var clips_meta: Dictionary = meta["clips"]
	var scene: PackedScene = load(DIR + set_name + "_clips.glb") as PackedScene
	if scene == null:
		push_error("no glb for " + set_name)
		return false
	var root: Node = scene.instantiate()
	add_child(root)
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip: StringName in player.get_animation_list():
		if not clips_meta.has(String(clip)):
			continue
		var cm: Dictionary = clips_meta[String(clip)]
		var anim: Animation = player.get_animation(clip).duplicate(true) as Animation
		var is_loop: bool = cm["loop"]
		anim.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE
		if cm.has("hit"):
			var hit: Array = cm["hit"]
			var h0: float = hit[0]
			var h1: float = hit[1]
			anim.add_marker(&"hit_start", h0)
			anim.add_marker(&"hit_end", h1)
		if cm.has("steps"):
			var steps: Array = cm["steps"]
			if steps.size() > 0:
				var s0: float = steps[0]
				anim.add_marker(&"footstep_l", s0)
			if steps.size() > 1:
				var s1: float = steps[1]
				anim.add_marker(&"footstep_r", s1)
		lib.add_animation(clip, anim)
	root.queue_free()
	return true


func _add_recorded(lib: AnimationLibrary, set_name: String) -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + set_name + "_recorded.json"))
	var clips: Dictionary = data["clips"]
	for clip: String in clips:
		var cm: Dictionary = clips[clip]
		var hands: StringName = StringName(str(cm["hands"]))
		var source: AnimationLibrary = lib if lib.has_animation(hands) else load(SHARED) as AnimationLibrary
		if lib.has_animation(clip) or not source.has_animation(hands):
			push_error("%s: clip %s is taken or its hands clip %s is missing" % [set_name, clip, hands])
			return false
		lib.add_animation(clip, recorded_clip(cm, source.get_animation(hands)))
	return true


## One clip of a <set>_recorded.json: keys on an even grid over `length`, the last equal to the first.
static func recorded_clip(cm: Dictionary, hands: Animation) -> Animation:
	var anim: Animation = Animation.new()
	var length: float = cm["length"]
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	var pelvis: Array = cm["pelvis"]
	var step: float = length / float(pelvis.size() - 1)
	var track: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(track, TRACK_ROOT + "pelvis")
	for k: int in range(pelvis.size()):
		var p: Array = pelvis[k]
		var px: float = p[0]
		var py: float = p[1]
		var pz: float = p[2]
		anim.position_track_insert_key(track, step * k, Vector3(px, py, pz))
	var rot: Dictionary = cm["rot"]
	for bone: String in rot:
		var keys: Array = rot[bone]
		track = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, TRACK_ROOT + bone)
		for k: int in range(keys.size()):
			var q: Array = keys[k]
			var w: float = q[0]
			var x: float = q[1]
			var y: float = q[2]
			var z: float = q[3]
			anim.rotation_track_insert_key(track, step * k, Quaternion(x, y, z, w).normalized())
	for i: int in range(hands.get_track_count()):
		var bone_name: String = String(hands.track_get_path(i).get_concatenated_subnames())
		if hands.track_get_type(i) != Animation.TYPE_ROTATION_3D or bone_name == "pelvis" or rot.has(bone_name):
			continue
		track = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, hands.track_get_path(i))
		anim.rotation_track_insert_key(track, 0.0, hands.rotation_track_interpolate(i, 0.0))
	var seen: Dictionary[String, int] = {}
	var steps: Array = cm["steps"]
	for landing: Array in steps:
		var side: String = landing[0]
		var at: float = landing[1]
		seen[side] = seen.get(side, 0) + 1
		var marker: String = "footstep_" + side + ("" if seen[side] == 1 else "_%d" % seen[side])
		anim.add_marker(StringName(marker), at)
	return anim
