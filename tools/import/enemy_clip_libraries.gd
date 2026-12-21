class_name EnemyClipLibraries
extends Node
## Turns the per-creature clip sets of tools/forge/enemy_clips.py into AnimationLibraries (task P3-E).
## Run: python tools/gd.py tool res://tools/import/enemy_clip_libraries.tscn
## Reads assets/forged/characters/clips/<set>_clips.glb + .json, sets loop modes, adds `hit_start` / `hit_end` markers from the clip's hit window and
## `footstep_l` / `footstep_r` markers from its step times, and saves assets/forged/characters/clips/<set>_clips.res. An archetype names the .res in
## `clip_library`; ActorAnimator adds its clips to the shared humanoid library for that actor only.

const DIR: String = "res://assets/forged/characters/clips/"


func _ready() -> void:
	var names: PackedStringArray = PackedStringArray()
	for f: String in DirAccess.get_files_at(DIR):
		if f.ends_with("_clips.json"):
			names.append(f.trim_suffix("_clips.json"))
	names.sort()
	var failed: int = 0
	for set_name: String in names:
		failed += _build(set_name)
	print("[ENEMYCLIPS] sets=", names.size(), " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _build(set_name: String) -> int:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + set_name + "_clips.json"))
	var clips_meta: Dictionary = meta["clips"]
	var scene: PackedScene = load(DIR + set_name + "_clips.glb") as PackedScene
	if scene == null:
		push_error("no glb for " + set_name)
		return 1
	var root: Node = scene.instantiate()
	add_child(root)
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var lib: AnimationLibrary = AnimationLibrary.new()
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
	var path: String = DIR + set_name + "_clips.res"
	var err: Error = ResourceSaver.save(lib, path)
	print("[ENEMYCLIPS] ", set_name, " clips=", lib.get_animation_list().size(), " err=", err)
	return 0 if err == OK else 1
