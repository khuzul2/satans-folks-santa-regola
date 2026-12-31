class_name TellFigure
extends Node3D
## A man or a straw man seen far off before the wave comes: the actor's own light body and clips, with no brain, no capsule and
## no group, so that nothing but the eye knows of it. Faces its -Z. The origin is between the feet.

const BLEND_S: float = 0.4
const IDLE_BELOW_MPS: float = 0.12

var skeleton: Skeleton3D
var anim: AnimationPlayer
var clip: StringName = &""
var stride: float = 0.0                    # where in the clip this one starts

var _arch: ArchetypeDef
var _model: Node3D


## Null when the actor has no body to show, or `body` is not read yet.
static func make(d: WaveDirector, actor_id: StringName, index: int) -> TellFigure:
	var arch: ArchetypeDef = TellKit.archetype_of(actor_id)
	var files: Array[String] = TellKit.light_bodies(arch)
	if files.is_empty():
		return null
	var scene: PackedScene = TellKit.take(d, files[index % files.size()]) as PackedScene
	var shared: AnimationLibrary = TellKit.take(d, ActorAnimator.LIBRARY_PATH) as AnimationLibrary
	var own: AnimationLibrary = null
	if arch.clip_library != "" and ResourceLoader.exists(arch.clip_library):
		own = TellKit.take(d, arch.clip_library) as AnimationLibrary
		if own == null:
			return null
	if scene == null or shared == null:
		return null
	var f: TellFigure = TellFigure.new()
	f.stride = fposmod(float(index) * 0.618034, 1.0)
	f._arch = arch
	f._model = scene.instantiate() as Node3D
	f._model.rotation.y = PI                      # the forged bodies look to +Z
	f.add_child(f._model)
	var skels: Array[Node] = f._model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return f
	f.skeleton = skels[0] as Skeleton3D
	var root: Node = f.skeleton.get_parent().get_parent()
	for old: Node in root.find_children("*", "AnimationPlayer", false, false):
		old.free()
	f.anim = AnimationPlayer.new()
	f.anim.add_animation_library(&"", shared)
	if own != null:
		f.anim.add_animation_library(&"own", own)
	root.add_child(f.anim)
	f.anim.root_node = f.anim.get_path_to(root)
	return f


func _name_of(logical: StringName) -> StringName:
	var n: StringName = _arch.clips.get(logical, &"")
	if n == &"" or anim == null:
		return &""
	var mine: StringName = StringName("own/%s" % n)
	if anim.has_animation(mine):
		return mine
	return n if anim.has_animation(n) else &""


## Walks or stands as the speed over the ground says, the step matched to it so that the feet do not slide.
func move_at(mps: float) -> void:
	var walk: bool = mps >= IDLE_BELOW_MPS
	_play(&"walk" if walk else &"idle")
	if anim != null:
		anim.speed_scale = clampf(mps / maxf(_arch.walk_speed, 0.1), 0.25, 1.7) if walk else 1.0


func _play(logical: StringName) -> void:
	var n: StringName = _name_of(logical)
	if n == &"" or n == clip:
		return
	clip = n
	anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.play(n, BLEND_S)
	anim.advance(anim.get_animation(n).length * stride)       # no two men in step


## One held pose, `at` of the way through the clip: a thing that only stands, and costs nothing after.
func freeze(logical: StringName, at: float) -> void:
	var n: StringName = _name_of(logical)
	if n == &"":
		return
	clip = n
	anim.play(n)
	anim.seek(anim.get_animation(n).length * at, true)
	anim.pause()
	anim.active = false
