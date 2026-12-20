class_name AmbushSheet
extends GarmentCapture
## P2-E proof sheets for the night-ambush bodies (en_struck, en_shade, en_demon, en_brigand, en_revived) on master_skin.
##   python tools/gd.py capture ambush_sheet --out <dir> --size=1600x900 --mode=turn,yard,clips,eyes30
## turn: four sides under the lantern at night and four at noon, plus a head close-up. yard: the five in a row at 10 m in the combat yard at night.
## clips: Sprint (run) and Sword_Attack on each body. eyes30: the five at 30 m at night, no lantern on them.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const AMBUSH_IDS: Array[String] = ["en_struck", "en_shade", "en_demon", "en_brigand", "en_revived"]
const RUN_CLIP: StringName = &"Sprint"
const ATTACK_CLIP: StringName = &"Sword_Attack"

var _arena: Node3D


func _ready() -> void:
	size = Vector2i(1600, 900)
	super._ready()


func _build_scene() -> void:
	await super._build_scene()
	if arg("ids", "") == "":
		_ids = AMBUSH_IDS.duplicate()
	_lantern.light_energy = 6.0
	_lantern.omni_range = 10.0
	_lantern.omni_attenuation = 1.6
	_lantern.shadow_enabled = true


func _spawn_at(id: String, at: Vector3, yaw_deg: float) -> Node3D:
	var s: Node3D = instance_subject(_path(id))
	if s == null:
		return null
	s.position = at
	s.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	return s


## Skinned meshes report their T-pose bounds, so the framing box is made by hand: a man, or 1.25 times a man.
func _box_for(id: String) -> AABB:
	var k: float = 1.25 if id == "en_demon" else 1.0
	return AABB(Vector3(-0.55, 0.0, -0.45) * k, Vector3(1.1, 1.95, 0.9) * k)


func _pose_at(s: Node3D, clip: StringName, phase: float) -> void:
	var lib: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	if lib == null or not lib.has_animation(clip):
		return
	_pose(s, clip, lib.get_animation(clip).length * phase)


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "turn,yard,clips,eyes30").split(",")
	if "turn" in modes:
		await _turn()
	if "yard" in modes or "eyes30" in modes:
		await _open_arena()
	if "yard" in modes:
		await _yard()
	if "eyes30" in modes:
		await _eyes30()
	if "clips" in modes:
		await _clips()
	if "faces" in modes:
		await _faces_close()


func _tile_sheet(name_: String, tiles: Array[Image], cols: int, tile: Vector2i) -> void:
	var rows: int = (tiles.size() + cols - 1) / cols
	var sheet: Image = Image.create(tile.x * cols, tile.y * rows, false, Image.FORMAT_RGB8)
	for i: int in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(Vector2i.ZERO, tile), Vector2i((i % cols) * tile.x, (i / cols) * tile.y))
	if sheet.save_png(out_dir.path_join(name_ + ".png")) == OK:
		outputs.append(name_ + ".png")


func _turn() -> void:
	var full: Vector2i = viewport.size
	var tile: Vector2i = Vector2i(360, 560)
	viewport.size = tile
	for id: String in _ids:
		var s: Node3D = _spawn_at(id, Vector3.ZERO, 0.0)
		if s == null:
			continue
		_pose(s, &"Idle", 0.4)
		var box: AABB = _box_for(id)
		var tiles: Array[Image] = []
		var dirs: Array[Vector3] = [Vector3(0, 0.1, 1), Vector3(1, 0.1, 0), Vector3(0, 0.1, -1), Vector3(-1, 0.1, 0)]
		for row: int in range(2):
			apply_hour(23.0 if row == 0 else 12.0)
			_lantern.visible = row == 0
			for col: int in range(4):
				frame_box(box, dirs[col], 0.95)
				_lantern.global_position = camera.global_position + Vector3(-0.5, 0.4, 0.0)
				var img: Image = await capture_image("tmp", 3, false)
				img.convert(Image.FORMAT_RGB8)
				tiles.append(img)
		_tile_sheet("turn_" + id, tiles, 4, tile)
		s.queue_free()
		await get_tree().process_frame
	viewport.size = full


func _open_arena() -> void:
	apply_hour(23.0)
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as Node3D
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	if "spawn_player" in _arena:
		_arena.set("spawn_player", false)
	world_root.add_child(_arena)
	for i: int in range(6):
		await get_tree().physics_frame


func _line_up(dist: float, spacing: float, yaw: float, origin: Vector3, forward: Vector3, clip: StringName, phase: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	for k: int in range(_ids.size()):
		var at: Vector3 = origin + forward * dist + right * (float(k) - float(_ids.size() - 1) * 0.5) * spacing
		var s: Node3D = _spawn_at(_ids[k], at, yaw)
		if s != null:
			_pose_at(s, clip, phase + 0.13 * float(k))
			out.append(s)
	return out


func _yard() -> void:
	var spawn: Vector3 = (_arena.get_node("PlayerSpawn") as Marker3D).global_position
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	var subs: Array[Node3D] = _line_up(10.0, 1.6, 0.0, spawn, fwd, RUN_CLIP, 0.1)
	_lantern.visible = true
	_lantern.omni_range = 11.0
	_lantern.global_position = spawn + Vector3(-0.3, 1.5, -0.4)
	point_camera(spawn + Vector3(0.0, 1.6, 0.0), spawn + Vector3(0.0, 1.0, -10.0), 32.0)
	await save_shot("yard_10m_row")
	point_camera(spawn + Vector3(0.0, 1.6, 0.0), spawn + Vector3(-2.4, 1.0, -10.0), 14.0)
	await save_shot("yard_10m_left")
	point_camera(spawn + Vector3(0.0, 1.6, 0.0), spawn + Vector3(2.4, 1.0, -10.0), 14.0)
	await save_shot("yard_10m_right")
	for s: Node3D in subs:
		s.queue_free()
	await get_tree().process_frame


func _eyes30() -> void:
	var from: Vector3 = Vector3(-17.0, 0.0, 17.0)
	var fwd: Vector3 = (Vector3(8.0, 0.0, -8.0) - from).normalized()
	var subs: Array[Node3D] = _line_up(30.0, 1.4, 45.0 + 180.0, from, fwd, &"Zombie_Walk_Fwd", 0.2)
	_lantern.visible = false
	var target: Vector3 = from + fwd * 30.0
	point_camera(from + Vector3(0.0, 1.6, 0.0), target + Vector3(0.0, 1.0, 0.0), 22.0)
	await save_shot("eyes_30m")
	for s: Node3D in subs:
		s.queue_free()
	await get_tree().process_frame


func _clips() -> void:
	var full: Vector2i = viewport.size
	var tile: Vector2i = Vector2i(400, 560)
	viewport.size = tile
	apply_hour(23.0)
	for id: String in _ids:
		var tiles: Array[Image] = []
		for clip: StringName in [RUN_CLIP, ATTACK_CLIP]:
			for phase: float in [0.1, 0.35, 0.6]:
				var s: Node3D = _spawn_at(id, Vector3(0.0, 0.0, 30.0), 0.0)
				_pose_at(s, clip, phase)
				_lantern.visible = true
				var box: AABB = _box_for(id)
				box.position += s.position
				frame_box(box, Vector3(0.7, 0.15, 1.0), 0.95)
				_lantern.global_position = camera.global_position + Vector3(-0.4, 0.4, 0.0)
				var img: Image = await capture_image("tmp", 3, false)
				img.convert(Image.FORMAT_RGB8)
				tiles.append(img)
				s.queue_free()
				await get_tree().process_frame
		_tile_sheet("clips_" + id, tiles, 3, tile)
	viewport.size = full


func _faces_close() -> void:
	var full: Vector2i = viewport.size
	var tile: Vector2i = Vector2i(400, 400)
	viewport.size = tile
	apply_hour(23.0)
	var tiles: Array[Image] = []
	for id: String in _ids:
		var s: Node3D = _spawn_at(id, Vector3(0.0, 0.0, 40.0), 0.0)
		_pose(s, &"Idle", 0.4)
		var k: float = 1.25 if id == "en_demon" else 1.0
		var head: Vector3 = Vector3(0.0, 1.62 * k, 40.0)
		_lantern.visible = true
		_lantern.global_position = head + Vector3(-0.4, 0.2, 0.9)
		point_camera(head + Vector3(0.0, 0.05, 0.85 * k), head + Vector3(0.0, 0.05, 0.0), 30.0)
		var img: Image = await capture_image("tmp", 3, false)
		img.convert(Image.FORMAT_RGB8)
		tiles.append(img)
		s.queue_free()
		await get_tree().process_frame
	_tile_sheet("faces_night", tiles, tiles.size(), tile)
	viewport.size = full
