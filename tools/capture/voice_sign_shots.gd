extends Node
## Pictures of Satan's sign (studio/talk/plan.md step 2) in the running game: the player 1.6 m before a person, one picture
## without the sign and one with the eyes and the leaning flames held at their height. Arguments: --out=<folder> --hour=<h>
## --npc=<id> --fov=<degrees>. Nothing is saved; the 3D picture stays off until it is wanted (software rendering).

const SETTLE: int = 14
const NEAR_M: float = 1.6
const SENTENCE_S: float = 2.8

var _out: String = "user://voice_sign_shots"
var _hour: float = 21.0
var _npc: StringName = &"npc_innkeeper"
var _fov: float = 0.0                        # a narrower view, to look at the eyes; 0 = the game's


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--hour="):
			_hour = a.trim_prefix("--hour=").to_float()
		elif a.begins_with("--fov="):
			_fov = a.trim_prefix("--fov=").to_float()
		elif a.begins_with("--npc="):
			_npc = StringName(a.trim_prefix("--npc="))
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
	var p: Player = main.player
	p.feed(PlayerCommand.new())
	var village: VillageDirector = VillageDirector.current()
	p.global_position = village.rule_position(_npc) + Vector3(0.0, 0.1, 5.0)
	var tries: int = 0
	while (village.body_of(_npc) == null or not village.may_talk(_npc)) and tries < 1800:
		tries += 1
		await get_tree().physics_frame
	var man: CombatActor = village.body_of(_npc)
	if man == null:
		print("[VOICESHOT] %s has no body at %.1f h" % [_npc, _hour])
		get_tree().quit(1)
		return
	p.global_position = man.global_position + man.forward() * NEAR_M + Vector3.UP * 0.1
	var brain: VillagerBrain = man.brain as VillagerBrain
	brain.heed_left_s = 600.0                    # they stand and face the player
	for i: int in range(90):
		await get_tree().physics_frame
	var head: int = man.skeleton.find_bone(VoiceEyes.HEAD)
	var face: Vector3 = man.skeleton.global_transform * man.skeleton.get_bone_global_pose(head).origin
	var to: Vector3 = face - p.camera.global_position
	p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	for i: int in range(20):
		await get_tree().physics_frame
	if _fov > 0.0:
		p.camera.fov = _fov
	await _shot("without")
	var sign_node: VoiceSign = SatanVoice.current().start_sign(man, SENTENCE_S)
	sign_node.pin()
	for i: int in range(10):
		await get_tree().physics_frame
	print("[VOICESHOT] eyes: %d dots, seen %s" % [sign_node.dots.size(),
			sign_node.dots.any(func(d: MeshInstance3D) -> bool: return d.visible)])
	await _shot("with")
	sign_node.end()
	print("[VOICESHOT] done")
	get_tree().quit()


func _shot(shot_name: String) -> void:
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(SETTLE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [_npc, shot_name]))
	RenderingServer.render_loop_enabled = false
	print("[VOICESHOT] ", shot_name)
