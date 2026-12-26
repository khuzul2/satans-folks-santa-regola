class_name MocapDump
extends Node
## What tools/forge/mocap/convert.py needs to know of the game: each recorded body's rest skeleton (with the world
## scale of its armature) and the keyframed clips whose posture the recipes blend in, sampled at 60 Hz.
## Run: godot --headless --path . res://tools/import/mocap_dump.tscn -- --out=<folder outside the repository>

const RECIPES: String = "res://content_src/characters/mocap/recorded_moves.json"
const BODY_DIR: String = "res://assets/forged/characters/"
const SHARED: String = "res://assets/forged/characters/humanoid_animations.res"
const CLIP_DIR: String = "res://assets/forged/characters/clips/"
const HZ: float = 60.0


func _ready() -> void:
	var out: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if out == "" or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("usage: -- --out=<folder>")
		get_tree().quit(1)
		return
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPES))
	var bodies: Dictionary = recipes["bodies"]
	var clips: Dictionary = {}
	var failed: int = 0
	for id: String in bodies:
		var spec: Dictionary = bodies[id]
		var body: String = spec["body"]
		failed += _dump_skeleton(body, out.path_join("skel_%s.json" % body))
		for kind: String in ["walk", "run", "advance", "strafe_l", "strafe_r", "walk_back"]:
			if not spec.has(kind):
				continue
			var move: Dictionary = spec[kind]
			if move["pose"] == null:
				continue
			var clip: String = move["pose"]
			var anim: Animation = _find_clip(str(spec["set"]), StringName(clip))
			if anim == null:
				push_error("no clip " + clip)
				failed += 1
			else:
				clips[clip] = _sample(anim)
	_write(out.path_join("pose_clips.json"), clips)
	print("[MOCAPDUMP] done bodies=", bodies.size(), " clips=", clips.size(), " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _dump_skeleton(body: String, path: String) -> int:
	var scene: PackedScene = load(BODY_DIR + body + "/" + body + ".glb") as PackedScene
	if scene == null:
		push_error("no body " + body)
		return 1
	var root: Node3D = scene.instantiate() as Node3D
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var to_root: Transform3D = skeleton.transform
	var up: Node = skeleton.get_parent()
	while up is Node3D:
		to_root = (up as Node3D).transform * to_root
		up = up.get_parent()
	var bones: Array = []
	for i: int in range(skeleton.get_bone_count()):
		var rest: Transform3D = skeleton.get_bone_rest(i)
		var q: Quaternion = rest.basis.get_rotation_quaternion()
		bones.append({"n": skeleton.get_bone_name(i), "p": skeleton.get_bone_parent(i), "q": [q.w, q.x, q.y, q.z],
				"t": [rest.origin.x, rest.origin.y, rest.origin.z]})
	_write(path, {"scale": to_root.basis.get_scale().y, "bones": bones})
	root.free()
	return 0


## The set's own library first (its clips are the ones the body plays), then the shared humanoid library.
func _find_clip(set_name: String, clip: StringName) -> Animation:
	for path: String in [CLIP_DIR + set_name + "_clips.res", SHARED]:
		if ResourceLoader.exists(path):
			var lib: AnimationLibrary = load(path) as AnimationLibrary
			if lib.has_animation(clip):
				return lib.get_animation(clip)
	return null


func _sample(anim: Animation) -> Dictionary:
	var tracks: Dictionary = {}
	var frames: int = roundi(anim.length * HZ) + 1
	for i: int in range(anim.get_track_count()):
		var bone: String = String(anim.track_get_path(i).get_concatenated_subnames())
		var values: Array = []
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			for k: int in range(frames):
				var q: Quaternion = anim.rotation_track_interpolate(i, minf(k / HZ, anim.length))
				values.append([q.w, q.x, q.y, q.z])
			tracks["r:" + bone] = values
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == "pelvis":
			for k: int in range(frames):
				var p: Vector3 = anim.position_track_interpolate(i, minf(k / HZ, anim.length))
				values.append([p.x, p.y, p.z])
			tracks["p:pelvis"] = values
	return {"len": anim.length, "tracks": tracks}


func _write(path: String, data: Dictionary) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
