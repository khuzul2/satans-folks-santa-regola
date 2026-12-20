class_name EnemySheets
extends AmbushSheet
## P3-E proof sheets: every night-ambush creature side by side, and its own walk and attack clips frame by frame.
##   python tools/gd.py capture enemy_sheets --out C:\dev\sfsr-review\p3e --size=1600x900 --mode=night20,day5,motion,variants
## night20: all types in a row 20 m from the player at night with the lantern lit (the real yard). day5: the same at 5 m at noon, two rows.
## motion: four frames of the walk and four of the attack per type (page a and b). variants: every body variant of a type at 6 m, noon.

const CLIP_DIR: String = "res://assets/forged/characters/clips/"
## per creature: its clip set, idle, walk and attack clips, and the framing box scale (width, height)
const SET: Dictionary[String, String] = {
	"en_struck": "struck",
	"en_shade": "shade",
	"en_demon": "demon",
	"en_brigand": "brigand",
	"en_revived": "revived",
	"en_elite_struck": "struck",
	"en_elite_brigand": "brigand",
	"en_elite_revived": "revived",
	"en_straw_man": "straw_man",
	"en_penitent": "penitent",
	"en_cross_bearer": "cross_bearer",
	"en_sister": "sister",
	"en_thrall": "thrall",
}
const IDLE: Dictionary[String, String] = {
	"en_struck": "Struck_Idle",
	"en_shade": "Shade_Idle",
	"en_demon": "Demon_Idle",
	"en_brigand": "Brigand_Idle",
	"en_revived": "Revived_Idle",
	"en_elite_struck": "Struck_Idle",
	"en_elite_brigand": "Brigand_Idle",
	"en_elite_revived": "Revived_Idle",
	"en_straw_man": "Straw_Idle",
	"en_penitent": "Penitent_Idle",
	"en_cross_bearer": "Cross_Idle",
	"en_sister": "Sister_Idle",
	"en_thrall": "Thrall_Idle",
}
const WALK: Dictionary[String, String] = {
	"en_struck": "Struck_Walk",
	"en_shade": "Shade_Skitter",
	"en_demon": "Demon_Walk",
	"en_brigand": "Brigand_Walk",
	"en_revived": "Revived_Walk",
	"en_elite_struck": "Struck_Walk",
	"en_elite_brigand": "Brigand_Walk",
	"en_elite_revived": "Revived_Walk",
	"en_straw_man": "Straw_Walk",
	"en_penitent": "Penitent_Walk",
	"en_cross_bearer": "Cross_Walk",
	"en_sister": "Sister_Walk",
	"en_thrall": "Thrall_Walk",
}
const ATTACK: Dictionary[String, String] = {
	"en_struck": "Struck_Flail",
	"en_shade": "Shade_Lunge",
	"en_demon": "Demon_Smash",
	"en_brigand": "Brigand_Overhead",
	"en_revived": "Revived_Swipe",
	"en_elite_struck": "Struck_Grab",
	"en_elite_brigand": "Brigand_Thrust",
	"en_elite_revived": "Revived_Swipe",
	"en_straw_man": "Straw_Attack",
	"en_penitent": "Penitent_Attack",
	"en_cross_bearer": "Cross_Attack",
	"en_sister": "Sister_Attack",
	"en_thrall": "Thrall_Attack",
}
const BOX_W: Dictionary[String, float] = {
	"en_struck": 1.0,
	"en_shade": 0.9,
	"en_demon": 1.55,
	"en_brigand": 1.1,
	"en_revived": 1.0,
	"en_elite_struck": 1.3,
	"en_elite_brigand": 1.2,
	"en_elite_revived": 1.1,
	"en_straw_man": 1.5,
	"en_penitent": 1.0,
	"en_cross_bearer": 1.0,
	"en_sister": 1.0,
	"en_thrall": 1.0,
}
const BOX_H: Dictionary[String, float] = {
	"en_struck": 1.0,
	"en_shade": 1.27,
	"en_demon": 1.3,
	"en_brigand": 1.0,
	"en_revived": 1.0,
	"en_elite_struck": 1.2,
	"en_elite_brigand": 1.0,
	"en_elite_revived": 1.1,
	"en_straw_man": 1.05,
	"en_penitent": 1.0,
	"en_cross_bearer": 1.35,
	"en_sister": 1.17,
	"en_thrall": 1.0,
}
const VARIANTS: Dictionary[String, String] = {
	"struck": "en_struck,en_struck_b,en_struck_c,en_elite_struck",
	"shade": "en_shade,en_shade_b",
	"demon": "en_demon,en_demon_b",
	"brigand": "en_brigand,en_brigand_b,en_brigand_c,en_elite_brigand",
	"revived": "en_revived,en_revived_b,en_revived_c,en_elite_revived",
}

var _libs: Dictionary[String, AnimationLibrary] = {}


func _build_scene() -> void:
	await super._build_scene()
	if arg("ids", "") == "":
		_ids = []
		for id: String in SET:
			_ids.append(id)


func _lib_for(id: String) -> AnimationLibrary:
	var set_name: String = SET[id] if SET.has(id) else ""
	var key: String = set_name
	if _libs.has(key):
		return _libs[key]
	var base: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	var merged: AnimationLibrary = AnimationLibrary.new()
	for c: StringName in base.get_animation_list():
		merged.add_animation(c, base.get_animation(c))
	var extra_path: String = CLIP_DIR + set_name + "_clips.res"
	if set_name != "" and ResourceLoader.exists(extra_path):
		var extra: AnimationLibrary = load(extra_path) as AnimationLibrary
		for c2: StringName in extra.get_animation_list():
			merged.add_animation(c2, extra.get_animation(c2))
	_libs[key] = merged
	return merged


func _pose_id(s: Node3D, id: String, clip: StringName, at: float) -> void:
	var lib: AnimationLibrary = _lib_for(id)
	if not lib.has_animation(clip):
		push_warning("no clip " + String(clip))
		return
	var player: AnimationPlayer = AnimationPlayer.new()
	s.add_child(player)
	player.root_node = player.get_path_to(s)
	player.add_animation_library(&"", lib)
	player.play(clip)
	player.seek(at, true)
	player.pause()


func _box_of(id: String) -> AABB:
	var w: float = 1.0
	var h: float = 1.0
	if BOX_W.has(id):
		w = BOX_W[id]
		h = BOX_H[id]
	return AABB(Vector3(-0.55 * w, 0.0, -0.45 * w), Vector3(1.1 * w, 1.95 * h, 0.9 * w))


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "night20,day5,motion,variants").split(",")
	if "night20" in modes:
		await _night20()
	if "day5" in modes:
		await _day5()
	if "motion" in modes:
		await _motion()
	if "variants" in modes:
		await _variants()


func _row(ids: Array[String], dist: float, spacing: float, yaw: float, origin: Vector3, fwd: Vector3, lateral: float, phase: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	for k: int in range(ids.size()):
		var at: Vector3 = origin + fwd * dist + right * ((float(k) - float(ids.size() - 1) * 0.5) * spacing + lateral)
		var s: Node3D = _spawn_at(ids[k], at, yaw)
		if s != null:
			_pose_id(s, ids[k], StringName(WALK[ids[k]]), phase + 0.11 * float(k))
			out.append(s)
	return out


func _typed_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in _ids:
		if SET.has(id):
			out.append(id)
	return out


func _night20() -> void:
	apply_hour(23.0)
	var spawn: Vector3 = Vector3(0.0, 0.0, 30.0)
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	var ids: Array[String] = _typed_ids()
	var half: int = (ids.size() + 1) / 2
	var a: Array[String] = ids.slice(0, half)
	var b: Array[String] = ids.slice(half)
	var subs: Array[Node3D] = _row(a, 20.0, 3.4, 0.0, spawn, fwd, 0.0, 0.1)
	subs.append_array(_row(b, 22.5, 3.4, 0.0, spawn, fwd, 1.7, 0.3))
	_lantern.visible = true
	_lantern.omni_range = 45.0
	_lantern.light_energy = 60.0
	_lantern.light_color = Color(1.0, 0.7, 0.4)
	_lantern.global_position = spawn + Vector3(0.0, 2.2, -12.0)
	point_camera(spawn + Vector3(0.0, 1.6, 0.0), spawn + Vector3(0.0, 1.0, -20.0), 30.0)
	await save_shot("lineup_night_20m")
	for s: Node3D in subs:
		s.queue_free()
	await get_tree().process_frame


func _day5() -> void:
	apply_hour(13.0)
	var spawn: Vector3 = Vector3(0.0, 0.0, 30.0)
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	var ids: Array[String] = _typed_ids()
	var half: int = (ids.size() + 1) / 2
	var a: Array[String] = ids.slice(0, half)
	var b: Array[String] = ids.slice(half)
	var subs: Array[Node3D] = _row(a, 7.5, 1.6, 0.0, spawn, fwd, 0.0, 0.1)
	subs.append_array(_row(b, 5.0, 1.6, 0.0, spawn, fwd, 0.0, 0.3))
	_lantern.visible = false
	point_camera(spawn + Vector3(0.0, 1.5, 1.5), spawn + Vector3(0.0, 1.0, -6.0), 52.0)
	await save_shot("lineup_day_5m")
	for s: Node3D in subs:
		s.queue_free()
	await get_tree().process_frame


func _frame_tile(s: Node3D, id: String) -> Image:
	var box: AABB = _box_of(id)
	box.position += s.position
	frame_box(box, Vector3(0.75, 0.15, 1.0), 0.95)
	_lantern.global_position = camera.global_position + Vector3(-0.5, 0.5, 0.0)
	var img: Image = await capture_image("tmp", 3, false)
	img.convert(Image.FORMAT_RGB8)
	return img


func _motion() -> void:
	var full: Vector2i = viewport.size
	var tile: Vector2i = Vector2i(240, 340)
	viewport.size = tile
	apply_hour(23.0)
	_lantern.visible = true
	_lantern.light_energy = 3.0
	var ids: Array[String] = _typed_ids()
	var pages: Array[Array] = [ids.slice(0, 5), ids.slice(5, 9), ids.slice(9)]
	var page_i: int = 0
	for page: Array in pages:
		var tiles: Array[Image] = []
		for id: String in page:
			for clip_i: int in [2, 3]:
				var clip: StringName = StringName(WALK[id] if clip_i == 2 else ATTACK[id])
				var lib: AnimationLibrary = _lib_for(id)
				if not lib.has_animation(clip):
					continue
				var length: float = lib.get_animation(clip).length
				for f: int in range(4):
					var s: Node3D = _spawn_at(id, Vector3(0.0, 0.0, 30.0 + 3.0 * float(f)), 0.0)
					var ph: float = float(f) / 4.0 if clip_i == 2 else 0.18 + 0.78 * float(f) / 3.0
					_pose_id(s, id, clip, length * ph)
					var box: AABB = _box_of(id)
					box.position += s.position
					frame_box(box, Vector3(0.8, 0.12, 1.0), 0.97)
					_lantern.global_position = camera.global_position + Vector3(-0.5, 0.5, 0.0)
					var img: Image = await capture_image("tmp", 3, false)
					img.convert(Image.FORMAT_RGB8)
					tiles.append(img)
					s.queue_free()
					await get_tree().process_frame
		_tile_sheet("motion_" + str(page_i), tiles, 8, tile)
		page_i += 1
	viewport.size = full


func _variants() -> void:
	apply_hour(13.0)
	_lantern.visible = false
	var spawn: Vector3 = Vector3(0.0, 0.0, 30.0)
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	for set_name: String in VARIANTS:
		var ids: PackedStringArray = VARIANTS[set_name].split(",")
		var subs: Array[Node3D] = []
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		for k: int in range(ids.size()):
			var at: Vector3 = spawn + fwd * 6.0 + right * (float(k) - float(ids.size() - 1) * 0.5) * 2.2
			var s: Node3D = _spawn_at(ids[k], at, 0.0)
			if s != null:
				var key: String = ids[k]
				if not SET.has(key):
					key = ids[0]
				_pose_id(s, key, StringName(IDLE[key]), 0.5)
				subs.append(s)
		point_camera(spawn + Vector3(0.0, 1.5, 0.5), spawn + Vector3(0.0, 1.1, -6.0), 36.0)
		await save_shot("variants_" + set_name)
		for s2: Node3D in subs:
			s2.queue_free()
		await get_tree().process_frame
