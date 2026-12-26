class_name AnimLibraryBuilder
extends Node
## Builds the shared humanoid AnimationLibrary (architecture.md 6.5, art-direction.md 5.4; tasks M0-09, M2-C).
## Run: python tools/gd.py tool tools/import/anim_library.tscn
## Reads the two library files (never the root-motion versions) once, copies every clip into one AnimationLibrary and
## adds marker tracks: `footstep_l` / `footstep_r` on locomotion loops (foot bone touches down, measured on the skeleton),
## `hit_start` / `hit_end` on attack clips (a fixed share of the clip: the NPC weapon event table refines them, AR 6.2).
## Output: res://assets/forged/characters/humanoid_animations.res (+ .json report). Extra clips from
## tools/forge/pose_clips.py are merged from res://assets/forged/characters/pose_clips.glb when it exists.

const SOURCES: Array[String] = [
	"res://assets/library/quaternius-universal-animation-library/models/characters/quaternius-universal-animation-library/lowpoly_character_quaternius-universal-animation-library_mannequin-animations_rigged-animated.glb",
	"res://assets/library/quaternius-universal-animation-library-2/models/characters/quaternius-universal-animation-library-2/lowpoly_character_quaternius-universal-animation-library-2_mannequin-animations_rigged-animated.glb",
]
const OUT_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const REPORT_PATH: String = "res://assets/forged/characters/humanoid_animations.json"
const POSE_PATH: String = "res://assets/forged/characters/pose_clips.glb"
const POSE_REPORT_PATH: String = "res://assets/forged/characters/pose_clips.json"
const LOCOMOTION: Array[String] = ["walk", "jog", "sprint", "run", "crouch_fwd", "creep", "limp", "zombie_walk", "carry"]
const ATTACK: Array[String] = ["attack", "punch", "kick", "slash", "stab", "swing", "chop", "sword_regular", "throw", "bash"]
const SAMPLES: int = 48
const PLANT_BAND_M: float = 0.045
const HIT_START_SHARE: float = 0.32
const HIT_END_SHARE: float = 0.58


func _ready() -> void:
	var lib: AnimationLibrary = AnimationLibrary.new()
	var report: Dictionary = {"clips": {}, "sources": SOURCES.map(func(s: String) -> String: return s.get_file())}
	for src: String in SOURCES:
		var root: Node = (load(src) as PackedScene).instantiate()
		add_child(root)
		var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for clip: StringName in player.get_animation_list():
			if lib.has_animation(clip):
				continue
			var anim: Animation = player.get_animation(clip).duplicate(true) as Animation
			var info: Dictionary = {"length": snappedf(anim.length, 0.001), "loop": anim.loop_mode != Animation.LOOP_NONE, "markers": []}
			var lower: String = String(clip).to_lower()
			if _has_word(lower, LOCOMOTION) and anim.loop_mode != Animation.LOOP_NONE:
				_footsteps(player, skel, clip, anim, info)
			elif _has_word(lower, ATTACK) and not lower.ends_with("_rec") and anim.loop_mode == Animation.LOOP_NONE:
				anim.add_marker(&"hit_start", anim.length * HIT_START_SHARE)
				anim.add_marker(&"hit_end", anim.length * HIT_END_SHARE)
				info["markers"] = ["hit_start", "hit_end"]
			lib.add_animation(clip, anim)
			report["clips"][String(clip)] = info
		root.queue_free()
	if ResourceLoader.exists(POSE_PATH):
		var extra_root: Node = (load(POSE_PATH) as PackedScene).instantiate()
		add_child(extra_root)
		var extra: AnimationPlayer = extra_root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POSE_REPORT_PATH))
		var clips_meta: Dictionary = meta["clips"]
		for clip: StringName in extra.get_animation_list():
			if not clips_meta.has(String(clip)):
				continue
			var anim2: Animation = extra.get_animation(clip).duplicate(true) as Animation
			var cm: Dictionary = clips_meta[String(clip)]
			var is_loop: bool = cm["loop"]
			anim2.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE
			lib.add_animation(clip, anim2)
			report["clips"][String(clip)] = {"length": snappedf(anim2.length, 0.001), "loop": is_loop, "source": "pose_clips.py", "markers": []}
		extra_root.queue_free()
	EnemyClipLibraries.add_blows(lib, "shared")
	var err: Error = ResourceSaver.save(lib, OUT_PATH)
	report["count"] = lib.get_animation_list().size()
	var f: FileAccess = FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  ", true) + "\n")
	f.close()
	print("[ANIMLIB] saved ", OUT_PATH, " clips=", lib.get_animation_list().size(), " err=", err)
	get_tree().quit(0 if err == OK else 1)


func _has_word(lower: String, words: Array[String]) -> bool:
	for w: String in words:
		if lower.contains(w):
			return true
	return false


## Samples both feet along the clip; a footstep is where a foot first drops into the lowest 4.5 cm band of its own range.
func _footsteps(player: AnimationPlayer, skel: Skeleton3D, clip: StringName, anim: Animation, info: Dictionary) -> void:
	player.play(clip)
	player.pause()
	var marks: Array[String] = []
	for side: String in ["l", "r"]:
		var bone: int = skel.find_bone("foot_" + side)
		var ys: PackedFloat32Array = PackedFloat32Array()
		for i: int in range(SAMPLES):
			player.seek(anim.length * float(i) / float(SAMPLES), true)
			ys.append((skel.global_transform * skel.get_bone_global_pose(bone)).origin.y)
		var low: float = ys[0]
		var high: float = ys[0]
		for y: float in ys:
			low = minf(low, y)
			high = maxf(high, y)
		if high - low < 0.04:
			continue
		var band: float = low + PLANT_BAND_M
		var last_t: float = -1.0
		for i: int in range(SAMPLES):
			var prev: float = ys[(i + SAMPLES - 1) % SAMPLES]
			var t: float = anim.length * float(i) / float(SAMPLES)
			if ys[i] <= band and prev > band and (last_t < 0.0 or t - last_t > anim.length * 0.3):
				last_t = t
				var name_: StringName = StringName("footstep_" + side)
				anim.add_marker(name_, anim.length * float(i) / float(SAMPLES))
				marks.append(String(name_))
	player.stop()
	info["markers"] = marks
