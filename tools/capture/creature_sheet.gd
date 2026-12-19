class_name CreatureSheet
extends CaptureRunner
## Creature proof (M2-16). Args: --scene=res://x.tscn, --frames=12, --tile=320, --anims=a,b (default: every clip), --nosides=1.
## Writes sides_wide.png (4 sides next to a 1.8 m reference capsule), sides_close.png (4 sides framed on the creature)
## and filmstrip_<clip>.png (frames side by side, side view, the whole clip framed at once), plus clips.json (measured lengths).


func _ready() -> void:
	size = Vector2i(640, 640)
	super._ready()


var _subject: Node3D
var _player: AnimationPlayer
var _capsule: MeshInstance3D


func _build_scene() -> void:
	use_fog = false
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	_subject = instance_subject(arg("scene", ""))
	if _subject == null:
		return
	_player = _find_player(_subject)
	_capsule = MeshInstance3D.new()
	var cap: CapsuleMesh = CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.8
	_capsule.mesh = cap
	_capsule.material_override = CaptureDemo.mat("#8A8F94", 0.8)
	world_root.add_child(_capsule)


func _find_player(root: Node) -> AnimationPlayer:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var found: AnimationPlayer = current as AnimationPlayer
		if found != null:
			return found
		for child: Node in current.get_children():
			todo.append(child)
	return null


func _view_dir(yaw_deg: float) -> Vector3:
	var yaw: float = deg_to_rad(yaw_deg)
	return Vector3(sin(yaw), 0.12, cos(yaw))


func _run_shots() -> void:
	if _player == null:
		fail("no AnimationPlayer")
		return
	_player.play("Idle" if _player.has_animation("Idle") else _player.get_animation_list()[0])
	_player.seek(0.0, true)
	_player.pause()
	var rest_box: AABB = subject_aabb(_subject)
	extra_report["subject_aabb_size"] = [snappedf(rest_box.size.x, 0.001), snappedf(rest_box.size.y, 0.001), snappedf(rest_box.size.z, 0.001)]
	if arg("nosides", "0") == "0":
		await _sides(rest_box)
	var wanted: PackedStringArray = _player.get_animation_list()
	if arg("anims", "") != "":
		wanted = PackedStringArray(arg("anims", "").split(","))
	var lengths: Dictionary = {}
	for clip: String in wanted:
		await _filmstrip(clip)
		lengths[clip] = snappedf(_player.get_animation(clip).length, 0.001)
	extra_report["clip_lengths_s"] = lengths


func _sides(rest_box: AABB) -> void:
	var tile: int = 480
	var wide: Image = Image.create(tile * 4, tile, false, Image.FORMAT_RGBA8)
	var close: Image = Image.create(tile * 4, tile, false, Image.FORMAT_RGBA8)
	var centre: Vector3 = rest_box.get_center()
	var lateral: float = maxf(rest_box.size.x, rest_box.size.z) * 0.5 + 0.7
	var views: Array[float] = [0.0, 90.0, 180.0, 270.0]
	var names: PackedStringArray = ["front", "right", "back", "left"]
	for i: int in range(4):
		var yaw: float = views[i]
		var dir: Vector3 = _view_dir(yaw)
		var right: Vector3 = Vector3(dir.z, 0.0, -dir.x).normalized()
		_capsule.position = Vector3(centre.x, 0.9, centre.z) + right * lateral
		var cap_box: AABB = AABB(Vector3(_capsule.position.x - 0.3, 0.0, _capsule.position.z - 0.3), Vector3(0.6, 1.8, 0.6))
		_capsule.visible = true
		frame_box(rest_box.merge(cap_box), dir, 1.0)
		var img: Image = await capture_image("sides_wide_" + names[i], 3, false)
		img.convert(Image.FORMAT_RGBA8)
		img.resize(tile, tile, Image.INTERPOLATE_LANCZOS)
		wide.blit_rect(img, Rect2i(0, 0, tile, tile), Vector2i(i * tile, 0))
		_capsule.visible = false
		frame_box(rest_box, _view_dir(yaw), 0.85)
		var img2: Image = await capture_image("sides_close_" + names[i], 3, false)
		img2.convert(Image.FORMAT_RGBA8)
		img2.resize(tile, tile, Image.INTERPOLATE_LANCZOS)
		close.blit_rect(img2, Rect2i(0, 0, tile, tile), Vector2i(i * tile, 0))
	wide.save_png(out_dir.path_join("sides_wide.png"))
	close.save_png(out_dir.path_join("sides_close.png"))
	outputs.append("sides_wide.png")
	outputs.append("sides_close.png")
	_capsule.visible = false


func _seek(clip: String, t: float) -> void:
	_player.play(clip)
	_player.seek(t, true)
	_player.pause()


func _filmstrip(clip: String) -> void:
	var count: int = maxi(arg("frames", "12").to_int(), 2)
	var anim: Animation = _player.get_animation(clip)
	var looping: bool = anim.loop_mode != Animation.LOOP_NONE
	var step: float = anim.length / float(count if looping else count - 1)
	var box: AABB = AABB()
	for i: int in range(count):
		_seek(clip, step * float(i))
		var pose: AABB = _pose_box()
		box = pose if i == 0 else box.merge(pose)
	var tile_w: int = maxi(arg("tile", "320").to_int(), 16)
	var strip: Image = Image.create(tile_w * count, tile_w, false, Image.FORMAT_RGBA8)
	frame_box(box, _strip_dir(), 0.9)
	for i: int in range(count):
		_seek(clip, step * float(i))
		var frame: Image = await capture_image("f_%s_%02d" % [clip, i], 2, false)
		frame.convert(Image.FORMAT_RGBA8)
		frame.resize(tile_w, tile_w, Image.INTERPOLATE_LANCZOS)
		strip.blit_rect(frame, Rect2i(0, 0, tile_w, tile_w), Vector2i(i * tile_w, 0))
	var file_name: String = "filmstrip_%s.png" % clip
	strip.save_png(out_dir.path_join(file_name))
	outputs.append(file_name)
	extra_report["loop_" + clip] = looping


func _strip_dir() -> Vector3:
	if arg("view", "side") == "3q":
		return Vector3(0.8, 0.25, -0.6)
	return Vector3(1.0, 0.1, 0.0)


## Posed bounds from the bone positions (the mesh AABB of a skinned mesh stays at the rest pose), grown by a margin.
func _pose_box() -> AABB:
	var box: AABB = subject_aabb(_subject)
	var skeleton: Skeleton3D = _find_skeleton(_subject)
	if skeleton == null:
		return box
	var first: bool = true
	var bones: AABB = AABB()
	for i: int in range(skeleton.get_bone_count()):
		var p: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(i).origin
		if first:
			bones = AABB(p, Vector3.ZERO)
			first = false
		else:
			bones = bones.expand(p)
	return bones.grow(0.12).merge(AABB(Vector3(box.position.x, 0.0, box.position.z), Vector3(box.size.x, 0.01, box.size.z)))


func _find_skeleton(root: Node) -> Skeleton3D:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var found: Skeleton3D = current as Skeleton3D
		if found != null:
			return found
		for child: Node in current.get_children():
			todo.append(child)
	return null
