extends Node
## Pictures of a talk in the running game: the first line, then after each answer of --picks (numbers from 1).
## With --sins also the Avarice marks and the needle. Arguments: --out=<folder> --hour=<h> --npc=<id> --picks=1,1 --sins. Nothing is saved; the 3D picture stays off until it is wanted (software rendering).

const SETTLE: int = 14

var _out: String = "user://talk_shots"
var _hour: float = 9.0
var _npc: StringName = &"npc_innkeeper"
var _picks: Array[int] = [1, 1]
var _sins: bool = false


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--hour="):
			_hour = a.trim_prefix("--hour=").to_float()
		elif a.begins_with("--npc="):
			_npc = StringName(a.trim_prefix("--npc="))
		elif a.begins_with("--picks="):
			_picks.clear()
			for n: String in a.trim_prefix("--picks=").split(","):
				_picks.append(n.to_int())
		elif a == "--sins":
			_sins = true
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
	var ahead: Vector3 = man.forward()
	var best: Vector3 = man.global_position + ahead * 1.6
	p.global_position = best + Vector3.UP * 0.1
	for i: int in range(40):
		await get_tree().physics_frame
	var talk: Talk = main.talks.open(TalkService.dialogue_for(_npc), man)
	if talk == null:
		print("[TALKSHOT] refused at %.2f m" % p.global_position.distance_to(man.global_position))
		get_tree().quit(1)
		return
	for i: int in range(45):
		await get_tree().physics_frame
	await _shot("first")
	for i: int in range(_picks.size()):
		talk.choose(_picks[i] - 1)
		for k: int in range(20):
			await get_tree().physics_frame
		await _shot("pick_%d" % (i + 1))
	if _sins:
		talk.close(&"left")
		await get_tree().physics_frame
		var ctx: CedeContext = CedeContext.new()
		ctx.situation = Enums.CedeSituation.EXPLORE
		Soul.cede(Enums.Sin.AVARICE, ctx)
		await _shot("avarice")
		Soul.debug_set_shadow(3)
		Soul.debug_set_sin(Enums.Sin.AVARICE, 2)
		Soul.begin_temptation(Enums.Sin.AVARICE, ctx)
		for k: int in range(10):
			await get_tree().physics_frame
		await _shot("needle")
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
