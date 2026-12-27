extends Node
## The bone poses of the game's clips at the moments listed in recipes/clip_moments.json, for poses.py (check.py, leg_poses.py).
## Per moment every bone's local rotation (x, y, z, w), and the pelvis's position after it.
## `godot --headless --path . res://tools/forge/people/clip_poses.tscn -- [out.json [moments.json]]`; without a path:
## $PEOPLE_WORK/poses.json, else /tmp/people/poses.json.

const MOMENTS: String = "res://tools/forge/people/recipes/clip_moments.json"
## Any body on the library's skeleton does: legs and hips are the same on all of them.
const BODY: String = "res://assets/forged/characters/en_villager_film/en_villager_film.glb"
const LIBRARIES: Array[String] = ["clips/villager_clips", "clips/watchman_clips", "clips/brigand_clips", "clips/penitent_clips",
	"clips/cross_bearer_clips", "clips/sister_clips", "clips/revived_clips", "clips/struck_clips", "clips/thrall_clips", "clips/mestema_clips",
	"clips/shade_clips", "clips/straw_man_clips", "clips/demon_clips", "clips/zealot_clips", "humanoid_animations"]


func _ready() -> void:
	get_tree().quit(_run())


func _run() -> int:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var work: String = OS.get_environment("PEOPLE_WORK")
	var out_path: String = args[0] if not args.is_empty() else (work if not work.is_empty() else "/tmp/people").path_join("poses.json")
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1] if args.size() > 1 else MOMENTS))
	var body: Node = (load(BODY) as PackedScene).instantiate()
	add_child(body)
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var libraries: Array[AnimationLibrary] = []
	for path: String in LIBRARIES:
		libraries.append(load("res://assets/forged/characters/%s.res" % path) as AnimationLibrary)
	var out: Array[Dictionary] = []
	var moments: Array = job["poses"]
	for moment: Array in moments:
		var clip: String = moment[0]
		var share: float = moment[1]
		var animation: Animation = null
		for library: AnimationLibrary in libraries:
			if library.has_animation(clip):
				animation = library.get_animation(clip)
				break
		if animation == null:
			push_error("clip_poses: no clip " + clip)
			return 1
		_pose(skeleton, animation, share * animation.length)
		var bones: Dictionary[String, Array] = {}
		for b: int in range(skeleton.get_bone_count()):
			var turn: Quaternion = skeleton.get_bone_pose_rotation(b)
			var values: Array = [turn.x, turn.y, turn.z, turn.w]
			if skeleton.get_bone_name(b) == "pelvis":
				var at: Vector3 = skeleton.get_bone_pose_position(b)
				values.append_array([at.x, at.y, at.z])
			bones[skeleton.get_bone_name(b)] = values
		out.append({"clip": clip, "t": share, "m": bones})
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var file: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		push_error("clip_poses: cannot write " + out_path)
		return 1
	file.store_string(JSON.stringify(out))
	file.close()
	print("clip_poses: ", out.size(), " poses -> ", out_path)
	return 0


func _pose(skeleton: Skeleton3D, animation: Animation, at_s: float) -> void:
	skeleton.reset_bone_poses()
	for i: int in range(animation.get_track_count()):
		var bone: int = skeleton.find_bone(str(animation.track_get_path(i)).get_slice(":", 1))
		if bone < 0:
			continue
		if animation.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			skeleton.set_bone_pose_rotation(bone, animation.rotation_track_interpolate(i, at_s))
		elif animation.track_get_type(i) == Animation.TYPE_POSITION_3D:
			skeleton.set_bone_pose_position(bone, animation.position_track_interpolate(i, at_s))
