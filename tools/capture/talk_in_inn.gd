extends Node
## Pictures of a talk in the running game: the innkeeper at his counter, his first line and the line that tempts.
## Arguments: --out=<folder> --hour=<h>. Nothing is saved; the 3D picture stays off until it is wanted (software rendering).

const NPC: StringName = &"npc_innkeeper"
const SETTLE: int = 14

var _out: String = "user://talk_in_inn"
var _hour: float = 9.0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--hour="):
			_hour = a.trim_prefix("--hour=").to_float()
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
	p.global_position = village.rule_position(NPC) + Vector3(0.0, 0.1, 5.0)
	var tries: int = 0
	while (village.body_of(NPC) == null or not village.may_talk(NPC)) and tries < 1800:
		tries += 1
		await get_tree().physics_frame
	var man: CombatActor = village.body_of(NPC)
	var ahead: Vector3 = man.forward()
	var best: Vector3 = man.global_position + ahead * 1.6
	p.global_position = best + Vector3.UP * 0.1
	for i: int in range(40):
		await get_tree().physics_frame
	var talk: Talk = main.talks.open(TalkService.dialogue_for(NPC), man)
	if talk == null:
		print("[TALKSHOT] refused at %.2f m" % p.global_position.distance_to(man.global_position))
		get_tree().quit(1)
		return
	for i: int in range(45):
		await get_tree().physics_frame
	await _shot("first")
	while talk.is_open() and talk.line.cede_sin < 0:
		talk.choose(0)
	for i: int in range(20):
		await get_tree().physics_frame
	await _shot("tempted")
	print("[TALKSHOT] done")
	get_tree().quit()


func _shot(shot_name: String) -> void:
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(SETTLE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	RenderingServer.render_loop_enabled = false
	print("[TALKSHOT] ", shot_name)
