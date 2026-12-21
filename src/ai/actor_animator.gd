class_name ActorAnimator
extends RefCounted
## The AnimationTree of an actor (architecture.md 6.5): one state machine over the clips of the shared humanoid library
## (or the creature's own), a TimeScale node in front so that an attack clip can be stretched until its hit marker lands
## on the AttackDef's windup, and crossfades between any two clips. Locomotion is chosen by the brain by speed.

const LIBRARY_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const FADE_S: float = 0.18

var tree: AnimationTree
var current: StringName = &""
var speed: float = 1.0

var _playback: AnimationNodeStateMachinePlayback
var _then_clip: StringName = &""
var _then_in_s: float = -1.0
var _library: AnimationLibrary
var _clips: Array[StringName] = []


## `root`: the node the clip tracks are relative to (the glb root for the humanoids, the Model for the wolf).
## `library`: null = the humanoid library; otherwise the creature's own.
func _init(parent: Node, root: Node, library: AnimationLibrary, clips: Array[StringName], extra_library_path: String = "") -> void:
	_library = library if library != null else (load(LIBRARY_PATH) as AnimationLibrary)
	if library == null and extra_library_path != "" and ResourceLoader.exists(extra_library_path):
		var extra: AnimationLibrary = load(extra_library_path) as AnimationLibrary
		var merged: AnimationLibrary = AnimationLibrary.new()
		for shared: StringName in _library.get_animation_list():
			merged.add_animation(shared, _library.get_animation(shared))
		for own: StringName in extra.get_animation_list():
			merged.add_animation(own, extra.get_animation(own))
		_library = merged
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.add_animation_library(&"", _library)
	parent.add_child(tree)
	tree.root_node = tree.get_path_to(root)
	if library == null:
		var skels: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
		if not skels.is_empty():
			RiseClip.ensure(_library, root, skels[0] as Skeleton3D)
	for c: StringName in clips:
		if _library.has_animation(c) and not _clips.has(c):
			_clips.append(c)
	var machine: AnimationNodeStateMachine = AnimationNodeStateMachine.new()
	var i: int = 0
	for c: StringName in _clips:
		var node: AnimationNodeAnimation = AnimationNodeAnimation.new()
		node.animation = c
		machine.add_node(c, node, Vector2(float(i % 6) * 220.0, floorf(float(i) / 6.0) * 90.0))
		i += 1
	for a: StringName in _clips:
		for b: StringName in _clips:
			if a != b:
				var t: AnimationNodeStateMachineTransition = AnimationNodeStateMachineTransition.new()
				t.xfade_time = FADE_S
				machine.add_transition(a, b, t)
	var blend: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	blend.add_node(&"sm", machine, Vector2(0.0, 0.0))
	blend.add_node(&"ts", AnimationNodeTimeScale.new(), Vector2(300.0, 0.0))
	blend.connect_node(&"ts", 0, &"sm")
	blend.connect_node(&"output", 0, &"ts")
	tree.tree_root = blend
	tree.active = true
	_playback = tree.get(&"parameters/sm/playback")


func has_clip(clip: StringName) -> bool:
	return _clips.has(clip)


func length_of(clip: StringName) -> float:
	return _library.get_animation(clip).length if _library.has_animation(clip) else 0.0


## Seconds into the current clip (the playhead of the state machine).
func playhead() -> float:
	return _playback.get_current_play_position() if _playback != null else 0.0


func animation_of(clip: StringName) -> Animation:
	return _library.get_animation(clip) if _library.has_animation(clip) else null


func marker_time(clip: StringName, marker: StringName) -> float:
	if not _library.has_animation(clip):
		return -1.0
	var a: Animation = _library.get_animation(clip)
	return a.get_marker_time(marker) if a.has_marker(marker) else -1.0


## Plays `clip` at `time_scale`. Asking for the clip that is already playing keeps it going unless `restart`.
func play(clip: StringName, time_scale: float = 1.0, restart: bool = false) -> void:
	if not _clips.has(clip) or _playback == null:
		return
	if time_scale != speed:
		speed = time_scale
		tree.set(&"parameters/ts/scale", time_scale)
	if clip == current and not restart:
		return
	_then_in_s = -1.0
	if restart or _playback.get_current_node() == StringName(""):
		_playback.start(clip, true)
	elif clip == current:
		_playback.start(clip, true)
	else:
		_playback.travel(clip)
	current = clip


## Plays `clip`, and `next` when it has run out (a stagger that ends in an idle instead of holding its last frame).
func play_then(clip: StringName, next: StringName, time_scale: float = 1.0) -> void:
	play(clip, time_scale, true)
	_then_clip = next
	_then_in_s = length_of(clip) / maxf(time_scale, 0.01)


func tick(delta: float) -> void:
	if _then_in_s < 0.0:
		return
	_then_in_s -= delta
	if _then_in_s <= 0.0:
		_then_in_s = -1.0
		play(_then_clip, 1.0)


func stop() -> void:
	tree.active = false
