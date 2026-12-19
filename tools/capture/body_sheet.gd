class_name BodySheet
extends CaptureRunner
## Proof sheets for segmented bodies (tools/forge/forge_segment_body.py). Args: --glb=res://...glb,
## --modes=sides,segments,caps (default all), --tile=360. Writes <name>_sides.png, <name>_segments.png, <name>_caps.png.
## Uses tools/forge/segment_debug.gdshader (a proof shader, not master_skin).

const SHADER: Shader = preload("res://tools/forge/segment_debug.gdshader")

var _subject: Node3D
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _box: AABB = AABB()


func _ready() -> void:
	size = Vector2i(420, 640)
	super._ready()


func _build_scene() -> void:
	use_fog = false
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	_subject = instance_subject(arg("glb", "res://assets/forged/characters/en_villager/en_villager.glb"))
	if _subject == null:
		return
	_mesh = _find_mesh(_subject)
	if _mesh == null:
		fail("no MeshInstance3D in the body")
		return
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mesh.material_override = _mat
	_box = subject_aabb(_subject)


func _find_mesh(root: Node) -> MeshInstance3D:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var mi: MeshInstance3D = current as MeshInstance3D
		if mi != null:
			return mi
		for child: Node in current.get_children():
			todo.append(child)
	return null


func _view(mode: int, severed: int, keep: int) -> void:
	_mat.set_shader_parameter("mode", mode)
	_mat.set_shader_parameter("severed_mask", severed)
	_mat.set_shader_parameter("keep_only", keep)


func _tile(dir: Vector3, margin: float = 0.82) -> Image:
	frame_box(_box, dir, margin)
	var img: Image = await capture_image("tmp", 3, false)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _sheet(name_: String, images: Array[Image], cols: int) -> void:
	var tw: int = images[0].get_width()
	var th: int = images[0].get_height()
	var rows: int = (images.size() + cols - 1) / cols
	var sheet: Image = Image.create(tw * cols, th * rows, false, Image.FORMAT_RGBA8)
	for i: int in range(images.size()):
		sheet.blit_rect(images[i], Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
	var file_name: String = name_ + ".png"
	if sheet.save_png(out_dir.path_join(file_name)) != OK:
		fail("could not save " + file_name)
	else:
		outputs.append(file_name)


func _run_shots() -> void:
	var base: String = arg("glb", "res://assets/forged/characters/en_villager/en_villager.glb").get_file().get_basename()
	var modes: PackedStringArray = arg("modes", "sides,segments,caps").split(",")
	var views: Array[Vector3] = [Vector3(0, 0.1, 1), Vector3(1, 0.1, 0), Vector3(0, 0.1, -1), Vector3(-1, 0.1, 0)]
	if "sides" in modes:
		var tiles: Array[Image] = []
		_view(0, 0, 0)
		for v: Vector3 in views:
			tiles.append(await _tile(v))
		_view(1, 0, 0)
		for v: Vector3 in views:
			tiles.append(await _tile(v))
		_sheet(base + "_sides", tiles, 4)
	if "segments" in modes:
		var tiles2: Array[Image] = []
		_view(1, 0, 0)
		tiles2.append(await _tile(views[0]))
		for s: int in range(13):
			_view(1, 0, 1 << s)
			tiles2.append(await _tile(views[0]))
		_sheet(base + "_segments", tiles2, 7)
	if "clip" in modes:
		await _clip_strip(base)
	if "caps" in modes:
		var tiles3: Array[Image] = []
		var hides: Array[int] = [1 << 1, (1 << 3) | (1 << 4) | (1 << 5), 1 << 4, (1 << 10) | (1 << 12), 1 << 2, 1 << 0 | 1 << 1]
		_view(2, 0, 0)
		for h: int in hides:
			_view(2, h, 0)
			tiles3.append(await _tile(views[0], 0.82))
		for h: int in hides:
			_view(2, h, 0)
			tiles3.append(await _tile(Vector3(1, 0.3, 1), 0.82))
		_sheet(base + "_caps", tiles3, 6)


## --modes=clip --clip=Name [--lib=res://...res] [--frames=8]: filmstrip of one library clip on the body, front and 3/4 rows.
func _clip_strip(base: String) -> void:
	var clip: StringName = StringName(arg("clip", "Walk"))
	var lib: AnimationLibrary = load(arg("lib", "res://assets/forged/characters/humanoid_animations.res")) as AnimationLibrary
	if lib == null or not lib.has_animation(clip):
		fail("clip not in the library: " + String(clip))
		return
	var player: AnimationPlayer = AnimationPlayer.new()
	_subject.add_child(player)
	player.root_node = player.get_path_to(_subject)
	player.add_animation_library(&"", lib)
	_view(0, 0, 0)
	var anim: Animation = lib.get_animation(clip)
	var count: int = maxi(arg("frames", "8").to_int(), 2)
	var looping: bool = anim.loop_mode != Animation.LOOP_NONE
	var step: float = anim.length / float(count if looping else count - 1)
	var box: AABB = AABB()
	for i: int in range(count):
		player.play(clip)
		player.seek(step * float(i), true)
		player.pause()
		box = subject_aabb(_subject) if i == 0 else box.merge(subject_aabb(_subject))
	_box = box
	var tiles: Array[Image] = []
	for dir: Vector3 in [Vector3(0.8, 0.2, 0.8), Vector3(1, 0.1, 0)]:
		for i: int in range(count):
			player.play(clip)
			player.seek(step * float(i), true)
			player.pause()
			tiles.append(await _tile(dir, 0.95))
	_sheet("%s_%s_clip" % [base, String(clip)], tiles, count)
