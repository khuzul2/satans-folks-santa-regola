extends Node
## Pictures of a talk in the running game: the first line, then after each answer of --picks (numbers from 1).
## With --words=<id>,<id> instead: a word of small talk from each, and the character page with a hood on.
## A silence is taken in its pause too. With --last the person dies at the end, for their last words.
## With --sins also the Avarice marks and the needle. Arguments: --out=<folder> --hour=<h> --npc=<id> --picks=1,1 --sins --last --known-as=<rumour id>. Nothing is saved; the 3D picture stays off until it is wanted (software rendering).

const SETTLE: int = 14

var _out: String = "user://talk_shots"
var _hour: float = 9.0
var _npc: StringName = &"npc_innkeeper"
var _picks: Array[int] = [1, 1]
var _sins: bool = false
var _last: bool = false
var _words: PackedStringArray = []
var _known_as: StringName = &""              # the village's name, with its rumour at the last stage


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
		elif a.begins_with("--words="):
			_words = a.trim_prefix("--words=").split(",")
		elif a.begins_with("--known-as="):
			_known_as = StringName(a.trim_prefix("--known-as="))
		elif a == "--last":
			_last = true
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
	if _known_as != &"":
		Rumours.start(_known_as, false)
		if Game.state.run.rumours.has(_known_as):
			Game.state.run.rumours[_known_as]["stage"] = RumourRules.LAST_STAGE
			Game.state.run.known_as = _known_as
	if not _words.is_empty():
		for id: String in _words:
			var who: CombatActor = await _go_to(StringName(id), p, village)
			print("[TALKSHOT] %s speaks: %s" % [id, SmallTalk.current().speak(who)])
			for i: int in range(40):
				var to: Vector3 = who.global_position + Vector3.UP * 0.8 * (1.0 if who.actor_def.age_years > 0 else 1.9) - p.camera.global_position
				p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
				await get_tree().physics_frame
			await _shot("word_" + id)
		Game.add_item(&"itm_hood", 1)
		Game.state.player.equipped[&"head"] = &"itm_hood"
		main.character_menu.open()
		await _shot("character")
		get_tree().quit()
		return
	var man: CombatActor = await _go_to(_npc, p, village)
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
		if talk.line != null and talk.line.paused:
			await _shot("pause_%d" % (i + 1))
			while talk.line != null and talk.line.paused:
				await get_tree().physics_frame
		await _shot("pick_%d" % (i + 1))
	if _last:
		talk.close(&"left")
		man.die(HitInfo.new(), null, &"player")
		for k: int in range(75):
			await get_tree().physics_frame
		await _shot("last_words")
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


## Puts the player before this person, once they have a body and can be spoken to.
func _go_to(id: StringName, p: Player, village: VillageDirector) -> CombatActor:
	p.global_position = village.rule_position(id) + Vector3(0.0, 0.1, 5.0)
	var tries: int = 0
	while (village.body_of(id) == null or not village.may_talk(id)) and tries < 1800:
		tries += 1
		await get_tree().physics_frame
	var man: CombatActor = village.body_of(id)
	if man == null:
		return null
	var ahead: Vector3 = man.forward()
	var best: Vector3 = man.global_position + ahead * 1.6
	p.global_position = best + Vector3.UP * 0.1
	for i: int in range(40):
		await get_tree().physics_frame
	return man


func _shot(shot_name: String) -> void:
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(SETTLE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	RenderingServer.render_loop_enabled = false
	print("[TALKSHOT] ", shot_name)
