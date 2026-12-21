class_name EnemySilhouette
extends EnemySheets
## P3-M proof: the 20 m night silhouette lineup of every night-ambush type (walk row and attack row), the lit night lineup, and one strip per type with
## its walk and each of its attacks frame by frame.
##   python tools/gd.py capture enemy_silhouette --out C:\dev\sfsr-review\p3m --size=1600x900 --mode=sil,night,strips --phase=after
## phase=before names the clips the archetypes used before P3-M (the library sword swings, the old walks); after names the new ones.
## after mounts the brigand's real torch (flame particles and an OmniLight, as CombatActor does) on the model's left hand.

const ORDER: Array[String] = ["en_struck", "en_shade", "en_demon", "en_brigand", "en_revived", "en_elite_struck", "en_elite_brigand", "en_elite_revived",
		"en_straw_man", "en_penitent", "en_cross_bearer", "en_sister", "en_thrall"]
const SHORT: Dictionary[String, String] = {"en_struck": "struck", "en_shade": "shade", "en_demon": "demon", "en_brigand": "brigand", "en_revived": "revived",
		"en_elite_struck": "el_struck", "en_elite_brigand": "el_brig", "en_elite_revived": "el_rev", "en_straw_man": "straw", "en_penitent": "penitent",
		"en_cross_bearer": "cross", "en_sister": "sister", "en_thrall": "thrall"}
## id -> [walk clip, attack clips...]
const BEFORE: Dictionary[String, Array] = {
	"en_struck": ["Struck_Walk", "Struck_Flail"],
	"en_shade": ["Shade_Skitter", "Shade_Lunge"],
	"en_demon": ["Demon_Walk", "Demon_Smash"],
	"en_brigand": ["Brigand_Walk", "Brigand_Thrust", "Brigand_Overhead", "Punch_Jab"],
	"en_revived": ["Revived_Walk", "Revived_Swipe"],
	"en_elite_struck": ["Struck_Walk", "Sword_Regular_A", "Sword_Attack", "Punch_Jab"],
	"en_elite_brigand": ["Brigand_Walk", "Sword_Regular_A", "Sword_Attack", "Punch_Jab"],
	"en_elite_revived": ["Revived_Walk", "Sword_Regular_A", "Sword_Attack", "Punch_Jab"],
	"en_straw_man": ["Straw_Walk", "Zombie_Scratch"],
	"en_penitent": ["Penitent_Walk", "Melee_Hook", "Sword_Attack"],
	"en_cross_bearer": ["Cross_Walk", "Sword_Regular_A", "Sword_Attack"],
	"en_sister": ["Sister_Walk", "Sword_Regular_A", "Sword_Attack"],
	"en_thrall": ["Thrall_Walk", "Punch_Cross"],
}
const AFTER: Dictionary[String, Array] = {
	"en_struck": ["Struck_Walk", "Struck_Flail"],
	"en_shade": ["Shade_Skitter", "Shade_Lunge"],
	"en_demon": ["Demon_Walk", "Demon_Smash"],
	"en_brigand": ["Brigand_Walk", "Brigand_Sweep", "Brigand_Overhead", "Brigand_Bash"],
	"en_revived": ["Revived_Walk", "Revived_Swipe"],
	"en_elite_struck": ["Struck_Heavy_Walk", "Struck_Chain", "Struck_Slam", "Struck_Bite"],
	"en_elite_brigand": ["Brigand_Stride", "Brigand_Cleave", "Brigand_Hew", "Brigand_Bash"],
	"en_elite_revived": ["Revived_Glide", "Revived_Bless", "Revived_Smite", "Revived_Shove"],
	"en_straw_man": ["Straw_Walk", "Zombie_Scratch"],
	"en_penitent": ["Penitent_Walk", "Penitent_Flail", "Penitent_Slam"],
	"en_cross_bearer": ["Cross_Walk", "Cross_Sweep", "Cross_Topple"],
	"en_sister": ["Sister_Walk", "Sword_Regular_A", "Sword_Attack"],
	"en_thrall": ["Thrall_Walk", "Thrall_Attack"],
}

var _maps: Dictionary[String, Array] = AFTER
var _after: bool = true


func _build_scene() -> void:
	await super._build_scene()
	_after = arg("phase", "after") != "before"
	_maps = AFTER if _after else BEFORE
	_ids = ORDER.duplicate()


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "sil,night,strips").split(",")
	if "sil" in modes:
		await _sil()
	if "night" in modes:
		await _night()
	if "strips" in modes:
		await _strips()


func _clip_time(id: String, clip: StringName, frac: float) -> float:
	var lib: AnimationLibrary = _lib_for(id)
	if not lib.has_animation(clip):
		return 0.0
	var a: Animation = lib.get_animation(clip)
	if a.has_marker(&"hit_start"):
		return a.get_marker_time(&"hit_start") + 0.4 * (a.get_marker_time(&"hit_end") - a.get_marker_time(&"hit_start"))
	return a.length * frac


func _mount_torch(s: Node3D) -> void:
	var skels: Array[Node] = s.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel: Skeleton3D = skels[0] as Skeleton3D
	if skel.find_bone(&"hand_l") < 0:
		return
	var src: Node = (load(PlayerLantern.TORCH_SCENE) as PackedScene).instantiate()
	var mesh: Node3D = src.get_node("Mesh") as Node3D
	var lamp: HeldFlame = src.get_node("Light") as HeldFlame
	src.remove_child(mesh)
	src.remove_child(lamp)
	src.free()
	var attach: BoneAttachment3D = BoneAttachment3D.new()
	attach.bone_name = &"hand_l"
	skel.add_child(attach)
	mesh.scale = Vector3.ONE * 0.8
	attach.add_child(mesh)
	lamp.remove_from_group(GroupNames.LAMP)
	lamp.omni_range = 6.0
	lamp.base_energy = 1.6
	lamp.shadow_enabled = false
	attach.add_child(lamp)
	lamp.position = mesh.position + Vector3(0.0, 0.38, 0.0)
	for p: Node in mesh.find_children("*", "CPUParticles3D", true, false):
		(p as CPUParticles3D).preprocess = 0.6


func _spawn(id: String, at: Vector3, clip: StringName, t: float) -> Node3D:
	var s: Node3D = _spawn_at(id, at, 0.0)
	if s == null:
		return null
	if _after and id == "en_brigand":
		_mount_torch(s)
	_pose_id(s, id, clip, t)
	return s


func _silhouette(s: Node3D) -> void:
	var black: StandardMaterial3D = StandardMaterial3D.new()
	black.albedo_color = Color(0.01, 0.01, 0.012)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	for n: Node in s.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		mi.material_override = black
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n2: Node in s.find_children("*", "CPUParticles3D", true, false):
		(n2 as CPUParticles3D).visible = false
	for n3: Node in s.find_children("*", "Light3D", true, false):
		(n3 as Light3D).visible = false


func _line(attack: bool, dist: float, spacing: float, sil: bool, labels: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var base: Vector3 = Vector3(0.0, 0.0, 30.0)
	for k: int in range(ORDER.size()):
		var id: String = ORDER[k]
		var clips: Array = _maps[id]
		var clip: StringName = _cn(clips, 0)
		var t: float = 0.13 * float(k) * _clip_len(id, clip) * 0.5
		if attack:
			clip = _cn(clips, 1 + (k % maxi(1, clips.size() - 1)))
			t = _clip_time(id, clip, 0.5)
		var at: Vector3 = base + Vector3((float(k) - float(ORDER.size() - 1) * 0.5) * spacing, 0.0, -dist)
		var s: Node3D = _spawn(id, at, clip, t)
		if s == null:
			continue
		if sil:
			_silhouette(s)
		if labels:
			var lab: Label3D = Label3D.new()
			lab.text = SHORT[id]
			lab.modulate = Color(1.0, 0.9, 0.2)
			lab.pixel_size = 0.008
			lab.no_depth_test = true
			lab.shaded = false
			lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lab.position = at + Vector3(0.0, -0.18, 0.9)
			world_root.add_child(lab)
			out.append(lab)
		out.append(s)
	return out


func _cn(clips: Array, i: int) -> StringName:
	var n: String = clips[i]
	return StringName(n)


func _clip_len(id: String, clip: StringName) -> float:
	var lib: AnimationLibrary = _lib_for(id)
	return lib.get_animation(clip).length if lib.has_animation(clip) else 1.0


func _free_all(list: Array[Node3D]) -> void:
	for n: Node3D in list:
		n.queue_free()


func _sil() -> void:
	apply_hour(23.0)
	_lantern.visible = false
	var backdrop: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(240.0, 80.0)
	backdrop.mesh = quad
	var grey: StandardMaterial3D = StandardMaterial3D.new()
	grey.albedo_color = Color(0.56, 0.59, 0.63)
	grey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	backdrop.material_override = grey
	backdrop.position = Vector3(0.0, 30.0, -4.0)
	world_root.add_child(backdrop)
	var ground: Node = world_root.get_node_or_null("Ground")
	if ground != null:
		var dirt: StandardMaterial3D = StandardMaterial3D.new()
		dirt.albedo_color = Color(0.29, 0.26, 0.24)
		dirt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(ground as MeshInstance3D).material_override = dirt
	var imgs: Array[Image] = []
	for pass_i: int in range(2):
		var list: Array[Node3D] = _line(pass_i == 1, 20.0, 2.0, true, true)
		point_camera(Vector3(0.0, 1.6, 30.0), Vector3(0.0, 1.0, 10.0), 40.0)
		var img: Image = await capture_image("tmp", 4, false)
		img.convert(Image.FORMAT_RGB8)
		imgs.append(img)
		_free_all(list)
		await get_tree().process_frame
	var crop: Rect2i = Rect2i(0, 340, imgs[0].get_width(), 220)
	var sheet: Image = Image.create(crop.size.x, crop.size.y * 2, false, Image.FORMAT_RGB8)
	sheet.blit_rect(imgs[0], crop, Vector2i.ZERO)
	sheet.blit_rect(imgs[1], crop, Vector2i(0, crop.size.y))
	if sheet.save_png(out_dir.path_join("silhouette20_" + ("after" if _after else "before") + ".png")) == OK:
		outputs.append("silhouette20.png")
	backdrop.queue_free()
	if ground != null:
		(ground as MeshInstance3D).material_override = null


func _night() -> void:
	apply_hour(23.0)
	for pass_i: int in range(2):
		var list: Array[Node3D] = _line(pass_i == 1, 20.0, 2.0, false, false)
		_lantern.visible = true
		_lantern.omni_range = 45.0
		_lantern.light_energy = 60.0
		_lantern.light_color = Color(1.0, 0.7, 0.4)
		_lantern.global_position = Vector3(0.0, 2.2, 18.0)
		point_camera(Vector3(0.0, 1.6, 30.0), Vector3(0.0, 1.0, 10.0), 40.0)
		await save_shot("night20_" + ("attack_" if pass_i == 1 else "walk_") + ("after" if _after else "before"))
		_free_all(list)
		await get_tree().process_frame


func _strips() -> void:
	var full: Vector2i = viewport.size
	var tile: Vector2i = Vector2i(200, 290)
	viewport.size = tile
	apply_hour(23.0)
	_lantern.visible = true
	_lantern.light_energy = 3.0
	var only: String = arg("only", "")
	for id: String in ORDER:
		if only != "" and only != id:
			continue
		var clips: Array = _maps[id]
		var tiles: Array[Image] = []
		for ci: int in range(clips.size()):
			var clip: StringName = _cn(clips, ci)
			var length: float = _clip_len(id, clip)
			for f: int in range(8):
				var ph: float = float(f) / 8.0 if ci == 0 else float(f) / 7.0
				var s: Node3D = _spawn(id, Vector3(0.0, 0.0, 30.0), clip, length * ph * (1.0 if ci == 0 else 0.97))
				var box: AABB = _box_of(id)
				box.position += s.position
				frame_box(box, Vector3(0.8, 0.12, 1.0), 0.97)
				_lantern.global_position = camera.global_position + Vector3(-0.5, 0.5, 0.0)
				var img: Image = await capture_image("tmp", 3, false)
				img.convert(Image.FORMAT_RGB8)
				tiles.append(img)
				s.queue_free()
				await get_tree().process_frame
		_tile_sheet("strip_" + id.trim_prefix("en_") + "_" + ("after" if _after else "before"), tiles, 8, tile)
	viewport.size = full
