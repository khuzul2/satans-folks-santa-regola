extends Node
## Pictures of the confessional (studio/talk/plan.md step 6) in the running game: the box stands in the nave, the player before
## it, inside it while they wait, and in the talk. Arguments: --out=<folder> --hour=<h> --at=x,y,z (in the church's frame)
## --who=priest|unholy|guest (whose talk is opened). Nothing is saved; the 3D picture stays off until it is wanted.

const SCENE: String = "res://scenes/props/forged/confessional.tscn"
const SETTLE: int = 14

var _out: String = "user://confessional_shots"
var _hour: float = 22.0
var _at: Vector3 = Vector3(3.75, 0.13, -7.0)
var _who: StringName = &"unholy"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--hour="):
			_hour = a.trim_prefix("--hour=").to_float()
		elif a.begins_with("--who="):
			_who = StringName(a.trim_prefix("--who="))
		elif a.begins_with("--at="):
			var parts: PackedFloat64Array = a.trim_prefix("--at=").split_floats(",")
			_at = Vector3(parts[0], parts[1], parts[2])
	DirAccess.make_dir_recursive_absolute(_out)
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	_run.call_deferred()


func _run() -> void:
	var main: GameMain = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameMain
	add_child(main)
	while not main.is_ready_to_play:
		await get_tree().physics_frame
	main.opening.stage = OpeningDirector.Stage.DONE
	Clock.set_hour(_hour)
	var church: Node3D = PlaceLoader.current(get_tree()).place(&"poi_church")
	var box: Confessional = church.find_child("Confessional", true, false) as Confessional
	if box == null:
		box = (load(SCENE) as PackedScene).instantiate() as Confessional
		box.position = _at
		box.rotation.y = -PI * 0.5
		church.add_child(box)
	var p: Player = main.player
	p.feed(PlayerCommand.new())
	p.global_position = box.to_global(Vector3(-0.9, 0.05, 3.2))
	for i: int in range(90):
		await get_tree().physics_frame
	_look(p, box.to_global(Vector3(-0.1, 1.2, 0.8)))
	await _shot("before")
	p.global_position = box.to_global(Vector3(-0.5, 0.05, 1.7))
	if not box.enter(p):
		print("[BOXSHOT] refused")
		get_tree().quit(1)
		return
	for i: int in range(30):
		await get_tree().physics_frame
	await _shot("waiting")
	box.due = _who
	box.wait_s = box.wait_of(_who)
	box.call(&"_begin")
	for i: int in range(45):
		await get_tree().physics_frame
	if box.sign_shown != null and is_instance_valid(box.sign_shown):
		box.sign_shown.pin()
	await _shot("talk_%s" % _who)
	if box.sign_shown != null and is_instance_valid(box.sign_shown):
		print("[BOXSHOT] eyes seen: ", box.sign_shown.dots.map(func(d: MeshInstance3D) -> bool: return d.visible))
	print("[BOXSHOT] done")
	get_tree().quit()


func _look(p: Player, at: Vector3) -> void:
	var to: Vector3 = at - p.camera.global_position
	p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _shot(shot_name: String) -> void:
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(SETTLE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("%s.png" % shot_name))
	RenderingServer.render_loop_enabled = false
	print("[BOXSHOT] ", shot_name)
