extends CaptureRunner
## Filmstrip. Args: --scene=res://x.tscn (default: built-in animated primitive), --anim=name (default: first),
## --frames=12, --tile=480 (tile width in px), --player=<node name> (default: first AnimationPlayer).
## Writes filmstrip.png (all frames side by side). Camera: from +X (a side view), framed on all poses.


func _ready() -> void:
	size = Vector2i(640, 720)
	super._ready()


var _player: AnimationPlayer
var _anim_name: String = ""
var _subject: Node3D


func _build_scene() -> void:
	use_fog = arg("fog", "0") != "0"
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	var scene_path: String = arg("scene", "")
	if scene_path != "":
		_subject = instance_subject(scene_path)
		if _subject == null:
			return
	else:
		_subject = CaptureDemo.animated()
		world_root.add_child(_subject)
	_player = _find_player(_subject, arg("player", ""))
	if _player == null:
		fail("no AnimationPlayer found")
		return
	_anim_name = arg("anim", "")
	if _anim_name == "":
		var list: PackedStringArray = _player.get_animation_list()
		if list.is_empty():
			fail("AnimationPlayer has no animations")
			return
		_anim_name = list[0]
	if not _player.has_animation(_anim_name):
		fail("animation not found: " + _anim_name)


func _find_player(root: Node, wanted: String) -> AnimationPlayer:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var player: AnimationPlayer = current as AnimationPlayer
		if player != null and (wanted == "" or String(player.name) == wanted):
			return player
		for child: Node in current.get_children():
			todo.append(child)
	return null


func _seek(t: float) -> void:
	_player.play(_anim_name)
	_player.seek(t, true)
	_player.pause()


func _run_shots() -> void:
	var count: int = maxi(arg("frames", "12").to_int(), 2)
	var anim: Animation = _player.get_animation(_anim_name)
	var looping: bool = anim.loop_mode != Animation.LOOP_NONE
	var step: float = anim.length / float(count if looping else count - 1)
	var box: AABB = AABB()
	for i: int in range(count):
		_seek(step * float(i))
		var pose: AABB = subject_aabb(_subject)
		box = pose if i == 0 else box.merge(pose)
	frame_box(box, Vector3(1.0, 0.1, 0.0), 0.8)
	var tile_w: int = maxi(arg("tile", "480").to_int(), 16)
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var strip: Image = Image.create(tile_w * count, tile_h, false, Image.FORMAT_RGBA8)
	for i: int in range(count):
		_seek(step * float(i))
		var frame: Image = await capture_image("frame_%02d" % i, 3, false)
		frame.convert(Image.FORMAT_RGBA8)
		frame.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		strip.blit_rect(frame, Rect2i(0, 0, tile_w, tile_h), Vector2i(i * tile_w, 0))
	var err: Error = strip.save_png(out_dir.path_join("filmstrip.png"))
	if err != OK:
		fail("could not save filmstrip.png")
	else:
		outputs.append("filmstrip.png")
