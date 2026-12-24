class_name PaleDetailCapture
extends EnemySheets
## LOOK-9 proof: the pale detail from the player's eyes in the real combat yard at night, the real actors posed in their own clips.
##   python tools/gd.py capture pale_detail_capture --out <dir> --size=960x540 [--ids=en_demon] [--dist=8,12,16] [--weather=clear,fog]
##   [--extra=1] [--veil=1] [--moonfill=0] [--set=tone:0.2,dim:0.8,sphere_radius:0.2,form_floor:0.3] [--settle=12]
## Each view is taken without the body (none), without the detail (before), with it (after) and with the body painted flat (mask);
## tools/capture/pale_sheets.py measures and lays them out. --extra=1: the lantern lit at 3 m and the attack's wind-up at 6 m.

const ARENA_PATH: String = "res://scenes/arenas/combat_arena.tscn"
const WINDUP: Dictionary[String, String] = {"en_demon": "Demon_Smash", "en_shade": "Shade_Lunge", "en_revived": "Revived_Swipe", "en_penitent": "Penitent_Flail"}

var _arena_node: CombatArena
var _p: Player
var _screen: Dictionary = {}
var _warm: int = 0
const SIDE_M: float = 1.1                          # off the middle: a post of the yard stands on the line of sight at 16 m


func _build_scene() -> void:
	Game.new_game(7)
	Rng.configure(7, 1)
	world_root.process_mode = Node.PROCESS_MODE_INHERIT
	_arena_node = (load(ARENA_PATH) as PackedScene).instantiate() as CombatArena
	_arena_node.hour = 23.0
	_arena_node.spawn_player = false
	var baked: Node = _arena_node.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena_node.remove_child(baked)
		baked.free()
	world_root.add_child(_arena_node)
	Settings.subtitles = false
	Settings.film_grain = 0                       # the grain moves from picture to picture and would read as change
	if arg("moonfill", "1") == "0":
		var fill: Light3D = _arena_node.get_node_or_null("MoonFill") as Light3D
		if fill != null:
			fill.visible = false
	_p = _arena_node.spawn()
	_p.global_position = (_arena_node.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, -0.04)
	YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN)
	_p.set_lantern_lit(false)
	_p.camera.make_current()
	for i: int in range(20):
		await get_tree().physics_frame
	_p.set_physics_process(false)


func _run_shots() -> void:
	apply_hour(23.0)
	var ids: PackedStringArray = arg("ids", "en_revived,en_penitent,en_demon,en_shade").split(",")
	var dists: PackedStringArray = arg("dist", "8,12,16").split(",", false)
	for w: String in arg("weather", "clear,fog").split(","):
		light.force_state(Enums.Weather.FOG if w == "fog" else Enums.Weather.CLEAR, shadow_grade)
		apply_hour(23.0)
		_warm = 16
		for id: String in ids:
			for d: String in dists:
				await _view(id, d.to_float(), w, "%s_%s_%sm" % [id, w, d], StringName(WALK[id]), 0.3)
			if arg("extra", "0") == "1" and w == "clear":
				_p.set_lantern_lit(true)
				await _view(id, 3.0, w, "%s_lit_3m" % id, StringName(WALK[id]), 0.3)
				_p.set_lantern_lit(false)
				await _view(id, 6.0, w, "%s_windup_6m" % id, StringName(WINDUP[id]), -1.0)
	if arg("veil", "0") == "1":
		light.force_state(Enums.Weather.CLEAR, shadow_grade)
		apply_hour(23.0)
		var veil: AmbushDarkness = AmbushDarkness.make(_p, AmbushTuning.load_default())
		veil.set_amount(1.0)
		_warm = 16
		await _view("en_demon", 12.0, "clear", "en_demon_veil_12m", StringName(WALK["en_demon"]), 0.3)


## `frac` < 0: the end of the wind-up (just before hit_start).
func _view(id: String, dist: float, _w: String, label: String, clip: StringName, frac: float) -> void:
	if FileAccess.file_exists(out_dir.path_join(label + "_mask.png")):
		return                                     # a run cut short is taken up where it stopped
	var at: Vector3 = Vector3(_p.global_position.x + SIDE_M, 0.0, _p.global_position.z - dist)
	var a: CombatActor = EnemySpawner.spawn(_arena_node, StringName(id), at, false, _p.global_position, 0)
	a.set_physics_process(false)
	a.global_position = at
	a.rotation.y = atan2(at.x - _p.global_position.x, at.z - _p.global_position.z)
	a.animator.tree.active = false
	var lib: AnimationLibrary = _lib_for(id)
	var anim: Animation = lib.get_animation(clip)
	var t: float = anim.length * frac if frac >= 0.0 else (anim.get_marker_time(&"hit_start") * 0.85 if anim.has_marker(&"hit_start") else anim.length * 0.35)
	_pose_id(a.model_root, id, clip, t)
	if frac < 0.0:
		a.brain.state = Brain.S.WINDUP
	var pale: PaleDetail = a.get_node_or_null(^"PaleDetail") as PaleDetail
	if pale != null:
		_override(pale)
		pale.process_mode = Node.PROCESS_MODE_DISABLED
	var meshes: Array[Node] = a.model_root.find_children("*", "MeshInstance3D", true, false)
	for i: int in range(3):
		await get_tree().process_frame
	a.visible = false
	for i: int in range(_warm):
		await RenderingServer.frame_post_draw
	_warm = 0
	await _save(label + "_none")
	a.visible = true
	_bare(pale, meshes)
	await _save(label + "_before")
	if pale != null:
		pale.refresh(INF)
	await _save(label + "_after")
	if pale != null:                               # where the detail itself lies: painted bright, the body left alone
		var tone: Color = pale.material.get_shader_parameter(&"pale_color")
		var dim: float = pale.material.get_shader_parameter(&"body_dim")
		pale.material.set_shader_parameter(&"pale_color", Color(0.0, 3.0, 0.0))
		pale.material.set_shader_parameter(&"body_dim", 0.0)
		await _save(label + "_part")
		pale.material.set_shader_parameter(&"pale_color", tone)
		pale.material.set_shader_parameter(&"body_dim", dim)
	var flat: StandardMaterial3D = StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = Color(1.0, 0.0, 1.0)
	_bare(pale, meshes)
	for n: Node in meshes:
		(n as MeshInstance3D).material_override = flat
	await _save(label + "_mask")
	var top: Vector2 = _p.camera.unproject_position(at + Vector3(0.0, 2.3, 0.0))
	var foot: Vector2 = _p.camera.unproject_position(at)
	_screen[label] = [foot.x, top.y, foot.y, pale.level if pale != null else 0.0]
	var f: FileAccess = FileAccess.open(out_dir.path_join("screen_%s_%s.json" % [arg("tag", "a"), label]), FileAccess.WRITE)
	f.store_string(JSON.stringify({label: _screen[label]}))
	f.close()
	a.free()


func _bare(pale: PaleDetail, meshes: Array[Node]) -> void:
	for n: Node in meshes:
		var mi: MeshInstance3D = n as MeshInstance3D
		if pale != null and mi.material_overlay == pale.material:
			mi.material_overlay = null


## Tuning the look without saving.
func _override(pale: PaleDetail) -> void:
	for pair: String in arg("set", "").split(",", false):
		var kv: PackedStringArray = pair.split(":")
		var v: float = kv[1].to_float()
		match kv[0]:
			"tone":
				pale.material.set_shader_parameter(&"pale_color", Color(v, v * 1.1, v * 1.22))
			"dim":
				pale.material.set_shader_parameter(&"body_dim", v)
			_:
				pale.material.set_shader_parameter(StringName(kv[0]), v)


func _save(label: String) -> void:
	for i: int in range(arg("settle", "3").to_int()):
		await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(out_dir.path_join(label + ".png"))
	outputs.append(label + ".png")


func _write_report() -> void:
	pass
