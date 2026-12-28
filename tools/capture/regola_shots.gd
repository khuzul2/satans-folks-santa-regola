extends Node
## Pictures of the Regola (studio/talk/plan.md step 7) in the running game: the ring while somebody speaks, the open answer
## with its rows, the raised hands. Day four is set shortly before Sext and the people come on their own legs.
## Arguments: --out=<folder> --shot=<ring, answer or hands; all without it> --status=<-2..2, how the village thinks of the player: it decides the hands>.
## Nothing is saved; the 3D picture stays off until it is wanted. Headless it only goes through the steps.

const SETTLE: int = 14
const HOUR: float = 11.95
const TIMEOUT: int = 14000
const BY_SPEAKER: Vector3 = Vector3(0.9, 0.0, -2.2)
const BY_CALLER: Vector3 = Vector3(-2.2, 0.0, -1.6)

var _out: String = "user://regola_shots"
var _status: int = 1
var _only: String = ""                     # one picture a run: seventy people drawn twice need more than 15 GB here
var _main: GameMain


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--shot="):
			_only = a.trim_prefix("--shot=")
		elif a.begins_with("--status="):
			_status = clampi(a.trim_prefix("--status=").to_int(), -2, 2)
	DirAccess.make_dir_recursive_absolute(_out)
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	_run.call_deferred()


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().physics_frame
	_main.opening.stage = OpeningDirector.Stage.DONE
	Game.state.time.day = Regola.tuning().day
	Soul.add_standing(_status * 100)
	Game.state.run.flags[&"robbed_blacksmith"] = 1          # somebody with an exchange of their own
	var p: Player = _main.player
	p.feed(PlayerCommand.new())
	p.off_hand.put_aside(true)
	var well: Vector3 = (Content.get_def(Regola.tuning().hub_place) as PlaceDef).position
	_stand(p, well + Vector3(-6.0, 0.0, 2.0))
	Clock.set_hour(HOUR)
	var regola: Regola = Regola.current()
	if not await _until(func() -> bool: return regola.phase != Regola.Phase.OFF):
		_fail("the bell called nobody: %s" % str(Game.state.run.regola))
		return
	print("[REGOLA] called ", regola.attendees.size(), ", caller ", regola.caller)
	if not await _until(func() -> bool: return regola.phase == Regola.Phase.SPEAK and regola.at >= 1):
		_fail("nobody spoke")
		return
	var director: VillageDirector = VillageDirector.current()
	_stand(p, director.position_of(regola.caller) + BY_CALLER)
	_look(p, regola.centre + Vector3.UP)
	await _wait(30)
	await _shot("ring")
	# the answer: beside whoever takes one, in the window after their line
	if not await _until(func() -> bool:
			if regola.at >= 1 and regola.at <= regola.statements.size():
				_stand_before(p, director.body_of(regola.speaking))
			return regola.phase == Regola.Phase.WINDOW and regola.statements[regola.at - 1].line_key != &""):
		_fail("no prompt")
		return
	if not regola.answer():
		_fail("the exchange was refused")
		return
	await _wait(45)
	await _shot("answer")
	var talks: TalkService = TalkService.current()
	if talks.talk != null:
		talks.talk.choose(0)
	await _wait(150)
	talks.close(&"left")
	if not await _until(func() -> bool: return regola.at == regola.statements.size() + 1):
		_fail("no hands")
		return
	_stand(p, director.position_of(regola.caller) + BY_CALLER)
	_look(p, regola.centre + Vector3.UP)
	await _wait(75)
	print("[REGOLA] hands ", regola.raised.size())
	await _shot("hands")
	print("[REGOLA] done")
	get_tree().quit()


func _until(done: Callable) -> bool:
	for i: int in range(TIMEOUT):
		if done.call():
			return true
		await get_tree().physics_frame
	return false


func _wait(ticks: int) -> void:
	for i: int in range(ticks):
		await get_tree().physics_frame


func _fail(why: String) -> void:
	print("[REGOLA] ", why)
	get_tree().quit(1)


func _stand(p: Player, at: Vector3) -> void:
	p.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.z) + 0.05, at.z)


func _stand_before(p: Player, body: CombatActor) -> void:
	if body == null:
		return
	_stand(p, body.global_position + BY_SPEAKER)
	_look(p, body.global_position + Vector3.UP * 1.5)


func _look(p: Player, at: Vector3) -> void:
	var to: Vector3 = at - p.camera.global_position
	p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _shot(shot_name: String) -> void:
	if _only != "" and _only != shot_name:
		return
	if DisplayServer.get_name() == "headless":
		print("[REGOLA] (no picture) ", shot_name)
		return
	for n: Node in get_tree().root.find_children("*", "WorldEnvironmentController", true, false):
		var sky: WorldEnvironmentController = n as WorldEnvironmentController
		if sky != null:
			sky.force_state(Enums.Weather.CLEAR, 0)
			sky.snap()
	get_viewport().disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i: int in range(SETTLE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("%s.png" % shot_name))
	RenderingServer.render_loop_enabled = false
	print("[REGOLA] ", shot_name)
	if _only != "":
		get_tree().quit()
