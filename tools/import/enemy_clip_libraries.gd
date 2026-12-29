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
##   <set>_stance.json         fighting stances of tools/forge/mocap/stance.py, in the same form
##   <set>_blows.json          authored blows of tools/forge/enemy_blows.py, added last: hit markers, a key every 1/60 s.
##                             shared_blows.json goes into the shared humanoid library instead (AnimLibraryBuilder puts it there too).
##   <set>_seated.json         authored seated clips of tools/forge/seat_clips.py, in the form of the blows; a clip that says so loops.
##   <set>_held.json           clips of a woman with an infant in her arms, by tools/forge/hold_infant_clips.py: keys on an even grid, full bodies
##                             (the walk has the legs, hips and footsteps of the set's recorded walk). Added last.
##   <set>_burial.json         villagers who dig, fill, carry and bury, by tools/forge/burial_clips.py: as the held clips, with markers by name.
## With `-- --held` only the clips of the <set>_held.json files are put into the present <set>_clips.res, with `-- --burial` only those of the
## <set>_burial.json files.
## With `-- --seated` only the libraries of the <set>_seated.json files are built. With `-- --blows` the present <set>_clips.res are loaded and only the clips of the <set>_blows.json files are put in: every other clip
## stays as it is. Without it the libraries are built anew from all three sources.
## Last, arms that run into the bodies wearing the set are brought out of them (arm_clearance.gd); `-- --arms [--set=<set>]` does only that.
## Saves <set>_clips.res. An archetype names the .res in `clip_library`; ActorAnimator adds its clips to the shared humanoid library for
## that actor only.

const DIR: String = "res://assets/forged/characters/clips/"
const SHARED: String = "res://assets/forged/characters/humanoid_animations.res"
const TRACK_ROOT: String = "Armature/Skeleton3D:"


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--blows"):
		_blows_only()
		return
	if OS.get_cmdline_user_args().has("--held"):
		_held_only("_held.json")
		return
	if OS.get_cmdline_user_args().has("--burial"):
		_held_only("_burial.json")
		return
	if OS.get_cmdline_user_args().has("--arms"):
		_arms_only()
		return
	if OS.get_cmdline_user_args().has("--seated"):
		var amiss: int = _build_seated()
		get_tree().quit(0 if amiss == 0 else 1)
		return
	var names: PackedStringArray = PackedStringArray()
	for f: String in DirAccess.get_files_at(DIR):
		for suffix: String in ["_clips.json", "_recorded.json"]:
			if f.ends_with(suffix) and not names.has(f.trim_suffix(suffix)):
				names.append(f.trim_suffix(suffix))
	names.sort()
	var failed: int = 0
	for set_name: String in names:
		failed += _build(set_name)
	failed += _build_seated()
	failed += _build_shared()
	print("[ENEMYCLIPS] sets=", names.size(), " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _build(set_name: String) -> int:
	var lib: AnimationLibrary = AnimationLibrary.new()
	if FileAccess.file_exists(DIR + set_name + "_clips.json") and not _add_keyframed(lib, set_name):
		return 1
	for kind: String in ["_recorded.json", "_stance.json"]:
		if FileAccess.file_exists(DIR + set_name + kind) and not _add_recorded(lib, set_name + kind):
			return 1
	add_blows(lib, set_name)
	_add_held(lib, set_name, "_held.json")
	_add_held(lib, set_name, "_burial.json")
	var path: String = DIR + set_name + "_clips.res"
	var moved: int = ArmClearance.clear(self, lib, path)
	var err: Error = ResourceSaver.save(lib, path)
	print("[ENEMYCLIPS] ", set_name, " clips=", lib.get_animation_list().size(), " arms moved in ", moved, " err=", err)
	return 0 if err == OK else 1


## The present libraries with the arms brought out of the bodies that wear them now (after new bodies).
func _arms_only() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			only = a.trim_prefix("--set=")
	for f: String in DirAccess.get_files_at(DIR):
		if not f.ends_with("_clips.res") or (not only.is_empty() and f != only + "_clips.res"):
			continue
		var lib: AnimationLibrary = load(DIR + f) as AnimationLibrary
		var moved: int = ArmClearance.clear(self, lib, DIR + f)
		if moved > 0:
			print("[ENEMYCLIPS] ", f, " arms moved in ", moved, " err=", ResourceSaver.save(lib, DIR + f))
	get_tree().quit()


func _build_seated() -> int:
	var failed: int = 0
	for f: String in DirAccess.get_files_at(DIR):
		if not f.ends_with("_seated.json"):
			continue
		var set_name: String = f.trim_suffix("_seated.json")
		var lib: AnimationLibrary = AnimationLibrary.new()
		_add_authored(lib, DIR + f)
		var err: Error = ResourceSaver.save(lib, DIR + set_name + "_clips.res")
		failed += 0 if err == OK else 1
		print("[ENEMYCLIPS] ", set_name, " clips=", lib.get_animation_list().size(), " err=", err)
	return failed


func _build_shared() -> int:
	var lib: AnimationLibrary = load(SHARED) as AnimationLibrary
	add_blows(lib, "shared")
	var err: Error = ResourceSaver.save(lib, SHARED)
	print("[ENEMYCLIPS] shared clips=", lib.get_animation_list().size(), " err=", err)
	return 0 if err == OK else 1


func _blows_only() -> void:
	var failed: int = _build_shared()
	for f: String in DirAccess.get_files_at(DIR):
		if not f.ends_with("_blows.json") or f.begins_with("shared_"):
			continue
		var set_name: String = f.trim_suffix("_blows.json")
		var path: String = DIR + set_name + "_clips.res"
		var lib: AnimationLibrary = load(path) as AnimationLibrary
		if lib == null:
			push_error("no library " + path)
			failed += 1
			continue
		var before: int = lib.get_animation_list().size()
		add_blows(lib, set_name)
		ArmClearance.clear(self, lib, path)
		var err: Error = ResourceSaver.save(lib, path)
		failed += 0 if err == OK else 1
		print("[ENEMYCLIPS] ", set_name, " clips ", before, " -> ", lib.get_animation_list().size(), " err=", err)
	get_tree().quit(0 if failed == 0 else 1)


func _held_only(kind: String) -> void:
	var failed: int = 0
	for f: String in DirAccess.get_files_at(DIR):
		if not f.ends_with(kind):
			continue
		var set_name: String = f.trim_suffix(kind)
		var path: String = DIR + set_name + "_clips.res"
		var lib: AnimationLibrary = load(path) as AnimationLibrary
		var before: int = lib.get_animation_list().size()
		_add_held(lib, set_name, kind)
		var err: Error = ResourceSaver.save(lib, path)
		failed += 0 if err == OK else 1
		print("[ENEMYCLIPS] ", set_name, " clips ", before, " -> ", lib.get_animation_list().size(), " err=", err)
	get_tree().quit(0 if failed == 0 else 1)


static func _add_held(lib: AnimationLibrary, set_name: String, kind: String) -> void:
	var path: String = DIR + set_name + kind
	if not FileAccess.file_exists(path):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var clips: Dictionary = data["clips"]
	for clip: String in clips:
		if lib.has_animation(clip):
			lib.remove_animation(clip)
		var cm: Dictionary = clips[clip]
		var pelvis: Array = cm["pelvis"]
		var length: float = cm["length"]
		var anim: Animation = blow_clip(cm, float(pelvis.size() - 1) / length)
		var steps: Array = cm.get("steps", [])
		for landing: Array in steps:
			var side: String = landing[0]
			var at: float = landing[1]
			anim.add_marker(StringName("footstep_" + side), at)
		var markers: Dictionary = cm.get("markers", {})
		for marker: String in markers:
			var when: float = markers[marker]
			anim.add_marker(StringName(marker), when)
		lib.add_animation(clip, anim)
	if data.has("tables"):
		var tables: Dictionary = data["tables"]
		_save_tables(tables, path.trim_suffix(".json") + "_tracks.res")


## What the hands hold in those clips, for the solver in the game (BurialTracks).
static func _save_tables(tables: Dictionary, path: String) -> void:
	var out: BurialTracks = BurialTracks.new()
	for clip: String in tables:
		var named: Dictionary = tables[clip]
		for table: String in named:
			var rows: Array = named[table]
			var first: Array = rows[0]
			var keys: PackedFloat32Array = PackedFloat32Array()
			for row: Array in rows:
				for number: float in row:
					keys.append(number)
			out.tables["%s/%s" % [clip, table]] = keys
			out.widths["%s/%s" % [clip, table]] = first.size()
	var err: Error = ResourceSaver.save(out, path)
	print("[ENEMYCLIPS] tables ", out.tables.size(), " err=", err)


static func add_blows(lib: AnimationLibrary, set_name: String) -> void:
	var path: String = DIR + set_name + "_blows.json"
	if FileAccess.file_exists(path):
		_add_authored(lib, path)


static func _add_authored(lib: AnimationLibrary, path: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var hz: float = data["hz"]
	var clips: Dictionary = data["clips"]
	for clip: String in clips:
		if lib.has_animation(clip):
			lib.remove_animation(clip)
		var cm: Dictionary = clips[clip]
		lib.add_animation(clip, blow_clip(cm, hz))


## One clip of a <set>_blows.json or <set>_seated.json: pelvis position and bone rotations with a key every 1 / hz seconds (one key for a
## bone that never moves).
static func blow_clip(cm: Dictionary, hz: float) -> Animation:
	var anim: Animation = Animation.new()
	var length: float = cm["length"]
	anim.length = length
	if cm.has("loop"):
		anim.loop_mode = Animation.LOOP_LINEAR
	var track: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(track, TRACK_ROOT + "pelvis")
	var pelvis: Array = cm["pelvis"]
	for k: int in range(pelvis.size()):
		var p: Array = pelvis[k]
		var px: float = p[0]
		var py: float = p[1]
		var pz: float = p[2]
		anim.position_track_insert_key(track, k / hz, Vector3(px, py, pz))
	var rot: Dictionary = cm["rot"]
	for bone: String in rot:
		track = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, TRACK_ROOT + bone)
		var keys: Array = rot[bone]
		for k: int in range(keys.size()):
			var q: Array = keys[k]
			var w: float = q[0]
			var x: float = q[1]
			var y: float = q[2]
			var z: float = q[3]
			anim.rotation_track_insert_key(track, k / hz, Quaternion(x, y, z, w).normalized())
	if not cm.has("hit"):
		return anim                              # no blow
	var hit: Array = cm["hit"]
	var h0: float = hit[0]
	var h1: float = hit[1]
	anim.add_marker(&"hit_start", h0)
	anim.add_marker(&"hit_end", h1)
	return anim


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


func _add_recorded(lib: AnimationLibrary, file: String) -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
	var clips: Dictionary = data["clips"]
	for clip: String in clips:
		var cm: Dictionary = clips[clip]
		var hands: StringName = StringName(str(cm["hands"]))
		var source: AnimationLibrary = lib if lib.has_animation(hands) else load(SHARED) as AnimationLibrary
		if lib.has_animation(clip) or not source.has_animation(hands):
			push_error("%s: clip %s is taken or its hands clip %s is missing" % [file, clip, hands])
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
